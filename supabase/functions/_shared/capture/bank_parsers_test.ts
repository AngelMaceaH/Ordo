// Run: npx deno test supabase/functions/_shared/capture
import { assertEquals } from "jsr:@std/assert@1";
import * as F from "./fixtures/banks.ts";
import { originalSender } from "./pipeline.ts";
import { parsersFor } from "./parsers/registry.ts";
import { amountOf, field } from "./parsers/util.ts";
import { emailAddress, htmlToText, normalizeText } from "./text.ts";
import type { ParseResult } from "./types.ts";

const RECEIVED = new Date("2026-12-20T16:00:00Z");

/** Mirrors the pipeline: first parser with a non-null answer wins. */
async function run(f: { from: string; subject: string; html: string }) {
  const ctx = {
    sender: emailAddress(f.from),
    subject: f.subject,
    body: normalizeText(htmlToText(f.html)),
    receivedAt: RECEIVED,
    utcOffsetMinutes: -360,
  };
  for (const p of parsersFor(ctx.sender)) {
    const r: ParseResult = await p.parse(ctx);
    if (r) return { parser: p.name, result: r };
  }
  return null;
}

Deno.test("BAC: card purchase with header/value row layout", async () => {
  assertEquals(await run(F.BAC_PURCHASE), {
    parser: "bac",
    result: {
      direction: "expense",
      amountMinor: 10600,
      currency: "HNL",
      merchant: "PULPERIA EJEMPLO",
      occurredAt: new Date("2026-12-20T00:43:59Z"),
      cardLast4: "1111",
    },
  });
});

Deno.test("BAC: real forwarded plain-text notice", async () => {
  const f = F.BAC_PURCHASE_FORWARDED_TEXT;
  const body = normalizeText(f.text);
  const ctx = {
    sender: originalSender(f.from, body),
    subject: f.subject,
    body,
    receivedAt: RECEIVED,
    utcOffsetMinutes: -360,
  };
  assertEquals(ctx.sender, "notificacion_hn@baccredomatic.com");
  const bac = parsersFor(ctx.sender).find((p) => p.name === "bac")!;
  assertEquals(await parsersFor(ctx.sender)[0].parse(ctx), null);
  assertEquals(await bac.parse(ctx), {
    direction: "expense",
    amountMinor: 10600,
    currency: "HNL",
    merchant: "PULPERIA EJEMPLO",
    occurredAt: new Date("2026-12-20T00:43:59Z"),
    cardLast4: "1111",
  });
});

Deno.test("BAC: account movement notice from alerta@", async () => {
  assertEquals(await run(F.BAC_ACCOUNT_MOVEMENT), {
    parser: "bac",
    result: {
      direction: "expense",
      amountMinor: 15000,
      currency: "HNL",
      merchant: "Transferencia enviada BAC",
      occurredAt: new Date("2026-12-21T14:11:27Z"),
      cardLast4: "1111",
    },
  });
});

Deno.test("BAC: declined purchases are skipped", async () => {
  const declined = {
    ...F.BAC_PURCHASE,
    html: F.BAC_PURCHASE.html.replace("Aprobada", "Rechazada"),
  };
  assertEquals((await run(declined))?.result, { skip: "transacción no aprobada" });
});

Deno.test("BAC: label/value block layout also parses", async () => {
  const blocks = {
    ...F.BAC_PURCHASE,
    html: `<p>VISA 2222</p><div>Comercio</div><div>SUPER EJEMPLO</div><div>Monto</div>
<div>USD 12.50</div><div>Horario</div><div>2026/12/18-07:05:00</div><div>Estado</div><div>Aprobada</div>`,
  };
  const r = await run(blocks);
  assertEquals(r?.parser, "bac");
  assertEquals(r?.result, {
    direction: "expense",
    amountMinor: 1250,
    currency: "USD",
    merchant: "SUPER EJEMPLO",
    occurredAt: new Date("2026-12-18T13:05:00Z"),
    cardLast4: "2222",
  });
});

Deno.test("ELGA: purchase receipt", async () => {
  assertEquals(await run(F.ELGA_PURCHASE), {
    parser: "elga",
    result: {
      direction: "expense",
      amountMinor: 600000,
      currency: "HNL",
      merchant: "KASH HNusuario1 Kash TEGUCIGALPA",
      occurredAt: new Date("2026-12-20T15:54:22Z"),
      cardLast4: null,
    },
  });
});

Deno.test("Kash: receipt names recipient, paying card and bank", async () => {
  assertEquals(await run(F.KASH_TRANSFER), {
    parser: "kash",
    result: {
      direction: "expense",
      amountMinor: 600000,
      currency: "HNL",
      merchant: "Kash a Usuario Ejemplo",
      occurredAt: new Date("2026-12-20T15:54:00Z"),
      cardLast4: "6219",
      institution: "ELGA",
      kashRecipient: "usuario2",
    },
  });
  assertEquals(await run(F.KASH_TO_OTHER), {
    parser: "kash",
    result: {
      direction: "expense",
      amountMinor: 24000,
      currency: "HNL",
      merchant: "Kash a Hermana Ejemplo",
      occurredAt: new Date("2026-10-17T02:37:00Z"),
      cardLast4: "5030",
      institution: "BAC",
      kashRecipient: "hermana",
    },
  });
});

Deno.test("Banpaís: ACH debit to a beneficiary", async () => {
  assertEquals(await run(F.BANPAIS_ACH), {
    parser: "banpais",
    result: {
      direction: "expense",
      amountMinor: 296000,
      currency: "HNL",
      merchant: "Persona Ejemplo",
      occurredAt: new Date("2026-12-03T15:01:44Z"),
      cardLast4: "2222",
    },
  });
});

Deno.test("Banpaís: credits are income", async () => {
  const credit = {
    ...F.BANPAIS_ACH,
    html: F.BANPAIS_ACH.html.replace("un débito a tu cuenta", "un crédito a tu cuenta")
      .replace(/<li><b>Beneficiario:<\/b>[^<]*<\/li>/, ""),
  };
  const r = await run(credit);
  assertEquals(r?.parser, "banpais");
  assertEquals(r?.result && "direction" in r.result ? r.result.direction : null, "income");
  assertEquals(
    r?.result && "merchant" in r.result ? r.result.merchant : null,
    "Transferencias ACH",
  );
});

Deno.test("Ficohsa: own-account transfers are skipped", async () => {
  assertEquals(await run(F.FICOHSA_OWN_TRANSFER), {
    parser: "ficohsa",
    result: { skip: "transferencia entre cuentas propias" },
  });
});

Deno.test("Ficohsa: other notices fall through to the generic parser", async () => {
  const purchase = {
    from: "alertas@ficohsa.com",
    subject: "Compra aprobada",
    html:
      "<p>Compra con tarjeta terminada en 3333</p><p>Comercio: Farmacia</p><p>Monto: L 75.00</p>",
  };
  assertEquals((await run(purchase))?.parser, "generic");
});

Deno.test("security notices are ignored, not left unparsed", async () => {
  for (const f of [F.FICOHSA_LOGIN, F.BANPAIS_PASSWORD, F.GMAIL_FORWARDING]) {
    assertEquals(await run(f), {
      parser: "notice",
      result: { skip: "aviso sin movimiento" },
    });
  }
});

Deno.test("a notice word does not hide a real movement", async () => {
  const r = await run({
    from: "notificacion_hn@baccredomatic.com",
    subject: "BAC Credomatic Informa",
    html: "<p>Nuevo inicio de sesión</p><p>Comercio</p><p>Monto</p><p>TIENDA</p><p>L 50</p>" +
      "<p>Horario</p><p>2026/12/19-18:43:59</p>",
  });
  assertEquals(r?.parser, "bac");
});

Deno.test("field and amountOf helpers", () => {
  const body = "TIPO TRANSACCIÓN COMPRA\nMontos varios\nMonto\nL6,000.00\nNúmero de cuenta: XX12";
  assertEquals(field(body, "tipo"), "TRANSACCIÓN COMPRA");
  assertEquals(field(body, "Monto"), "L6,000.00");
  assertEquals(field(body, "numero de cuenta"), "XX12");
  assertEquals(field(body, "Estado"), null);
  assertEquals(amountOf("L6,000.00"), { minor: 600000, currency: "HNL" });
  assertEquals(amountOf("HNL 3,000.00"), { minor: 300000, currency: "HNL" });
  assertEquals(amountOf("2,960.00", "HNL"), { minor: 296000, currency: "HNL" });
  assertEquals(amountOf("2,960.00"), null);
  assertEquals(amountOf("L 106"), { minor: 10600, currency: "HNL" });
});
