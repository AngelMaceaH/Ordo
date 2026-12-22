// Run: npx deno test supabase/functions/_shared/capture
// Fixtures below are SYNTHETIC examples written for these tests, not real
// bank emails. Add real (anonymized) samples per bank as they arrive.

import { assertEquals, assertExists } from "jsr:@std/assert@1";
import { extractAlias } from "./alias.ts";
import { toInboundEmail } from "./gmail.ts";
import { parseGeneric } from "./parsers/generic.ts";
import { toParsed } from "./parsers/llm.ts";
import {
  type CaptureRecord,
  type CaptureStore,
  type NewCapturedTransaction,
  originalSender,
  processEmail,
} from "./pipeline.ts";
import { htmlToText, normalizeText, parseAmountMinor } from "./text.ts";
import type { CaptureSource, EmailParser, InboundEmail, ParseContext } from "./types.ts";

const RECEIVED = new Date("2026-12-20T20:00:00Z");

function ctx(body: string, subject = "Notificación de transacción"): ParseContext {
  return {
    sender: "alertas@banco.example",
    subject,
    body: normalizeText(body),
    receivedAt: RECEIVED,
    utcOffsetMinutes: -360,
  };
}

Deno.test("parseAmountMinor handles both decimal conventions exactly", () => {
  assertEquals(parseAmountMinor("1,234.56"), 123456);
  assertEquals(parseAmountMinor("1.234,56"), 123456);
  assertEquals(parseAmountMinor("0.10"), 10);
  assertEquals(parseAmountMinor("150"), 15000);
  assertEquals(parseAmountMinor("1,234"), 123400);
  assertEquals(parseAmountMinor("12,5"), 1250);
  assertEquals(parseAmountMinor("1,2345"), null);
  assertEquals(parseAmountMinor("abc"), null);
  assertEquals(parseAmountMinor("0"), null);
});

Deno.test("extractAlias finds the plus-alias in any recipient header", () => {
  const base = "ordo.capturas@gmail.com";
  assertEquals(extractAlias(["Angel <ordo.capturas+angel@gmail.com>"], base), "angel");
  assertEquals(extractAlias(["yo@correo.com", "ordo.capturas+maria.p@gmail.com"], base), "maria.p");
  assertEquals(extractAlias(["ordo.capturas@gmail.com"], base), null);
  assertEquals(extractAlias(["ordoXcapturas+angel@gmail.com"], base), null);
  assertEquals(extractAlias(["ordo.capturas+angel@evil.com"], base), null);
});

Deno.test("generic parser: card purchase in lempiras", () => {
  const p = parseGeneric(ctx(`
    Estimado cliente:
    Le informamos que se realizó una compra con su tarjeta terminada en 4321.
    Comercio: Supermercado La Colonia
    Monto: L 1,250.75
    Fecha: 19/12/2026 14:35
  `));
  assertExists(p);
  assertEquals(p, {
    direction: "expense",
    amountMinor: 125075,
    currency: "HNL",
    merchant: "Supermercado La Colonia",
    // 14:35 in UTC-6 is 20:35 UTC.
    occurredAt: new Date("2026-12-19T20:35:00Z"),
    cardLast4: "4321",
  });
});

Deno.test("generic parser: inline merchant, USD and pm time", () => {
  const p = parseGeneric(ctx(
    "Compra realizada en AMAZON MKTPLACE por US$ 23.99 el 18/12/2026 08:10 p.m. con tarjeta ****9876.",
  ));
  assertExists(p);
  assertEquals(p.currency, "USD");
  assertEquals(p.amountMinor, 2399);
  assertEquals(p.merchant, "AMAZON MKTPLACE");
  assertEquals(p.cardLast4, "9876");
  assertEquals(p.occurredAt, new Date("2026-12-19T02:10:00Z"));
});

Deno.test("generic parser: deposits are income", () => {
  const p = parseGeneric(ctx(
    "Se ha acreditado un depósito a su cuenta XXXX-5555 por un valor de HNL 15,000.00",
    "Depósito recibido",
  ));
  assertExists(p);
  assertEquals(p.direction, "income");
  assertEquals(p.amountMinor, 1500000);
  assertEquals(p.cardLast4, "5555");
  assertEquals(p.occurredAt, RECEIVED);
});

Deno.test("generic parser: prefers the labelled amount over others", () => {
  const p = parseGeneric(ctx(`
    Compra aprobada. Saldo disponible: L 9,999.00
    Monto de la compra: L 300.00
  `));
  assertEquals(p?.amountMinor, 30000);
});

Deno.test("generic parser: ignores statements, OTPs and amount-less mails", () => {
  assertEquals(parseGeneric(ctx("Su estado de cuenta con pago mínimo de L 500.00")), null);
  assertEquals(parseGeneric(ctx("Su código de verificación para la compra es 123456")), null);
  assertEquals(parseGeneric(ctx("Gracias por su compra")), null);
  assertEquals(parseGeneric(ctx("Hola, nos vemos mañana", "Saludos")), null);
});

Deno.test("htmlToText keeps table cells readable", () => {
  const text = normalizeText(htmlToText(
    "<table><tr><td>Comercio:</td><td>Caf&eacute; Paradiso</td></tr><tr><td>Monto:</td><td>L&nbsp;85.00</td></tr></table>",
  ));
  assertEquals(text, "Comercio: Café Paradiso\nMonto: L 85.00");
  const p = parseGeneric(ctx(`Compra\n${text}`));
  assertEquals(p?.merchant, "Café Paradiso");
  assertEquals(p?.amountMinor, 8500);
});

Deno.test("originalSender unwraps manual forwards", () => {
  const body =
    "---------- Forwarded message ---------\nDe: Banco Ejemplo <Alertas@Banco.Example>\nAsunto: Compra";
  assertEquals(originalSender("Angel <angel@gmail.com>", body), "alertas@banco.example");
  assertEquals(originalSender("Banco <alertas@banco.example>", "Compra"), "alertas@banco.example");
});

Deno.test("llm toParsed validates model output", () => {
  const base = {
    is_transaction: true,
    direction: "expense" as const,
    amount: "1,050.50",
    currency: "HNL" as const,
    merchant: " Tienda ",
    occurred_at_local: "2026-12-20T09:15",
    card_last4: "1234",
  };
  assertEquals(toParsed(base, ctx("")), {
    direction: "expense",
    amountMinor: 105050,
    currency: "HNL",
    merchant: "Tienda",
    occurredAt: new Date("2026-12-20T15:15:00Z"),
    cardLast4: "1234",
  });
  assertEquals(toParsed({ ...base, is_transaction: false }, ctx("")), null);
  assertEquals(toParsed({ ...base, currency: "OTHER" }, ctx("")), null);
  assertEquals(toParsed({ ...base, amount: "mucho" }, ctx("")), null);
  // Implausible dates fall back to the received time.
  assertEquals(
    toParsed({ ...base, occurred_at_local: "2020-01-01T00:00" }, ctx(""))?.occurredAt,
    RECEIVED,
  );
  assertEquals(toParsed({ ...base, card_last4: "12" }, ctx(""))?.cardLast4, null);
});

Deno.test("gmail toInboundEmail decodes multipart bodies and headers", () => {
  const b64 = (s: string) =>
    btoa(String.fromCharCode(...new TextEncoder().encode(s)))
      .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  const email = toInboundEmail({
    id: "msg-1",
    internalDate: String(RECEIVED.getTime()),
    payload: {
      mimeType: "multipart/alternative",
      headers: [
        { name: "Delivered-To", value: "ordo+angel@gmail.com" },
        { name: "To", value: "angel@correo.com" },
        { name: "From", value: "Banco <alertas@banco.example>" },
        { name: "Subject", value: "Compra aprobada" },
      ],
      parts: [
        { mimeType: "text/plain", body: { data: b64("Compra en Café por L 50.00") } },
        { mimeType: "text/html", body: { data: b64("<p>Compra</p>") } },
      ],
    },
  });
  assertEquals(email.recipients, ["ordo+angel@gmail.com", "angel@correo.com"]);
  assertEquals(email.text, "Compra en Café por L 50.00");
  assertEquals(email.html, "<p>Compra</p>");
  assertEquals(email.receivedAt, RECEIVED);
});

// ---------------------------------------------------------------------------
// Pipeline
// ---------------------------------------------------------------------------

class FakeStore implements CaptureStore {
  aliases = new Map([["angel", "user-1"]]);
  captures = new Map<string, { record: CaptureRecord; transactionId: string | null }>();
  transactions = new Map<string, NewCapturedTransaction & { externalRef: string }>();

  userIdForAlias(alias: string) {
    return Promise.resolve(this.aliases.get(alias) ?? null);
  }
  alreadyProcessed(_source: CaptureSource, id: string) {
    return Promise.resolve(this.captures.has(id));
  }
  hints: Array<{ last4: string | null; institution: string | null }> = [];
  ownKash: string[] = [];
  kashHandles(_userId: string) {
    return Promise.resolve(this.ownKash);
  }
  accountFor(_userId: string, hint: { last4: string | null; institution: string | null }) {
    this.hints.push(hint);
    return Promise.resolve(hint.last4 === "4321" ? "acc-visa" : null);
  }
  recordTransaction(record: CaptureRecord, tx: NewCapturedTransaction) {
    const externalRef = record.providerMessageId;
    const transactionId = `tx-${externalRef}`;
    this.transactions.set(transactionId, { ...tx, externalRef });
    this.captures.set(externalRef, { record, transactionId });
    return Promise.resolve({ transactionId, merged: false });
  }
  saveCapture(record: CaptureRecord) {
    this.captures.set(record.providerMessageId, { record, transactionId: null });
    return Promise.resolve();
  }
}

const CONFIG = { inboxAddress: "ordo@gmail.com", utcOffsetMinutes: -360 };

function email(overrides: Partial<InboundEmail> = {}): InboundEmail {
  return {
    providerMessageId: "m1",
    recipients: ["ordo+angel@gmail.com"],
    from: "Banco <alertas@banco.example>",
    subject: "Compra aprobada",
    text: "Compra con tarjeta terminada en 4321\nComercio: Farmacia\nMonto: L 99.90",
    receivedAt: RECEIVED,
    ...overrides,
  };
}

Deno.test("pipeline creates a pending transaction linked to the card's account", async () => {
  const store = new FakeStore();
  const result = await processEmail(email(), store, CONFIG);

  assertEquals(result, { status: "parsed", transactionId: "tx-m1", merged: false });
  const tx = store.transactions.get("tx-m1")!;
  assertEquals(store.captures.get("m1")?.record.userId, "user-1");
  assertEquals(tx.amountMinor, 9990);
  assertEquals(tx.accountId, "acc-visa");
  assertEquals(tx.externalRef, "m1");
  assertEquals(store.captures.get("m1")?.record.parser, "generic");
});

Deno.test("pipeline is idempotent per provider message", async () => {
  const store = new FakeStore();
  await processEmail(email(), store, CONFIG);
  const again = await processEmail(email(), store, CONFIG);
  assertEquals(again.status, "duplicate");
  assertEquals(store.transactions.size, 1);
});

Deno.test("pipeline ignores unknown aliases without creating anything", async () => {
  const store = new FakeStore();
  const r = await processEmail(email({ recipients: ["ordo+nadie@gmail.com"] }), store, CONFIG);
  assertEquals(r.status, "ignored");
  assertEquals(store.transactions.size, 0);
  assertEquals(store.captures.get("m1")?.record.userId, null);
});

Deno.test("pipeline uses the fallback only when rules fail, and records failures", async () => {
  const store = new FakeStore();
  let calls = 0;
  const fallback: EmailParser = {
    name: "llm",
    parse: (c) => {
      calls++;
      return {
        direction: "expense",
        amountMinor: 5000,
        currency: "HNL",
        merchant: "X",
        occurredAt: c.receivedAt,
        cardLast4: null,
      };
    },
  };
  await processEmail(email(), store, { ...CONFIG, fallback });
  assertEquals(calls, 0);

  const odd = email({ providerMessageId: "m2", text: "Movimiento registrado: cincuenta lempiras" });
  const r = await processEmail(odd, store, { ...CONFIG, fallback });
  assertEquals(r.status, "parsed");
  assertEquals(calls, 1);
  assertEquals(store.captures.get("m2")?.record.parser, "llm");

  const broken: EmailParser = { name: "llm", parse: () => Promise.reject(new Error("timeout")) };
  const f = await processEmail(email({ providerMessageId: "m3", text: "???" }), store, {
    ...CONFIG,
    fallback: broken,
  });
  assertEquals(f.status, "failed");
  assertEquals(store.captures.get("m3")?.record.error, "timeout");
});

Deno.test("pipeline reads HTML-only emails", async () => {
  const store = new FakeStore();
  const r = await processEmail(
    email({ text: "", html: "<div>Compra aprobada</div><div>Monto: L 10.00</div>" }),
    store,
    CONFIG,
  );
  assertEquals(r.status, "parsed");
  assertEquals(store.transactions.get("tx-m1")?.amountMinor, 1000);
});

Deno.test("pipeline stops on a bank parser's skip without trying the fallback", async () => {
  const store = new FakeStore();
  let calls = 0;
  const fallback: EmailParser = {
    name: "llm",
    parse: () => {
      calls++;
      return null;
    },
  };
  const r = await processEmail(
    email({ from: "no-reply@kashlatam.com", text: "Tu código de verificación es 1234" }),
    store,
    { ...CONFIG, fallback },
  );
  assertEquals(r.status, "ignored");
  assertEquals(calls, 0);
  assertEquals(store.transactions.size, 0);
  assertEquals(store.captures.get("m1")?.record.parser, "kash");
});

Deno.test("pipeline passes the sending institution to account matching", async () => {
  const store = new FakeStore();
  await processEmail(
    email({
      from: "NOTIFICACION ELGA <notificaciones@coopelga.hn>",
      text: "TIPO TRANSACCIÓN COMPRA\nCOMERCIO TIENDA\nMONTO L50.00\nESTADO APROBADO",
    }),
    store,
    CONFIG,
  );
  assertEquals(store.hints, [{ last4: null, institution: "ELGA" }]);
});

const KASH_RECEIPT = [
  "¡Transferencia realizada, Angel!",
  "MONTO TRANSFERIDO",
  "L6000",
  "Fecha y hora",
  "20/12/2026",
  "09:54 am",
  "Destinatario",
  "Angel Ejemplo",
  "#yo2",
  "Método de pago",
  "Tarjeta ****6219",
  "ELGA",
].join("\n");

Deno.test("Kash transfer to one of the user's own Kash users is a transfer from the paying card", async () => {
  const store = new FakeStore();
  store.ownKash = ["yo2"];
  const r = await processEmail(
    email({ from: "no-reply@kashlatam.com", text: KASH_RECEIPT }),
    store,
    CONFIG,
  );
  assertEquals(r.status, "parsed");
  const tx = store.transactions.get("tx-m1");
  assertEquals(tx?.direction, "transfer");
  assertEquals(tx?.merchant, "Kash entre tus cuentas (#yo2)");
  assertEquals(store.hints, [{ last4: "6219", institution: "ELGA" }]);
});

Deno.test("Kash transfer to someone else is an expense on the paying bank", async () => {
  const store = new FakeStore();
  store.ownKash = ["otro"];
  const r = await processEmail(
    email({ from: "no-reply@kashlatam.com", text: KASH_RECEIPT }),
    store,
    CONFIG,
  );
  assertEquals(r.status, "parsed");
  assertEquals(store.transactions.get("tx-m1")?.merchant, "Kash a Angel Ejemplo");
  assertEquals(store.hints, [{ last4: "6219", institution: "ELGA" }]);
});

Deno.test("the paying bank's KASH charge is ignored", async () => {
  const store = new FakeStore();
  const r = await processEmail(
    email({
      from: "NOTIFICACION ELGA <notificaciones@coopelga.hn>",
      text: "TIPO TRANSACCION COMPRA\nCOMERCIO KASH HNyo2 Kash TEGUCIGALPA HND\n" +
        "MONTO L6,000.00\nESTADO APROBADO\nFECHA Y HORA 20/12/2026 09:54:22",
    }),
    store,
    CONFIG,
  );
  assertEquals(r.status, "ignored");
  assertEquals(store.transactions.size, 0);
});
