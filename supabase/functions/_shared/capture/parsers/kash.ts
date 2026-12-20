import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";
import { amountOf, field, localDate } from "./util.ts";

/**
 * Kash receipt ("¡Transferencia realizada!"). It is the record of the
 * transfer: the pipeline ignores it when the recipient is one of the user's
 * own Kash users, and ignores the paying bank's "KASH ..." charge always.
 */
export const kashParser: EmailParser = {
  name: "kash",
  parse(ctx: ParseContext): ParseResult {
    const body = ctx.body;
    if (!fold(body).includes("transferencia realizada")) {
      return { skip: "Kash: aviso sin transferencia" };
    }
    const amount = amountOf(field(body, "Monto transferido") ?? "", "HNL");
    const when = kashDate(body, ctx.utcOffsetMinutes);
    const to = /Destinatario\s*:?\s*([^#\n]*?)\s*#([A-Za-z0-9._-]{2,40})/i.exec(body);
    if (!amount || !when || !to) return null;
    const card = /Tarjeta\s*[*•xX]*\s*(\d{4})\s*\n?\s*([A-Za-zÁÉÍÓÚáéíóúÑñ ]{2,40})?/.exec(body);
    const name = to[1].trim();
    const handle = to[2].toLowerCase();
    return {
      direction: "expense",
      amountMinor: amount.minor,
      currency: amount.currency,
      merchant: `Kash a ${name || `#${handle}`}`,
      occurredAt: when,
      cardLast4: card?.[1] ?? null,
      ...(card?.[2] ? { institution: bankName(card[2]) } : {}),
      kashRecipient: handle,
    };
  },
};

/** "20/12/2026 09:54 am" (date and time may be on separate lines). */
function kashDate(body: string, offset: number): Date | null {
  const m = /(\d{1,2})\/(\d{1,2})\/(\d{4})\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([ap])\.?\s*m/i
    .exec(body);
  if (!m) return null;
  let hour = +m[4] % 12;
  if (m[7].toLowerCase() === "p") hour += 12;
  return localDate(+m[3], +m[2], +m[1], hour, +m[5], +(m[6] ?? 0), offset);
}

/** Kash's bank label to the institution names used for accounts. */
function bankName(raw: string): string {
  const f = fold(raw);
  if (/\bbac\b/.test(f)) return "BAC";
  if (f.includes("banpais")) return "Banpaís";
  if (f.includes("elga")) return "ELGA";
  if (f.includes("ficohsa")) return "Ficohsa";
  return raw.trim();
}
