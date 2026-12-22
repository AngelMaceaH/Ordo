import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";
import { amountOf, dmyDate, last4, localDate } from "./util.ts";

const CUR = String.raw`US\$|USD|HNL|Lps?\.?|L\.?|\$`;
const NUM = String.raw`\d[\d.,]*`;
const DATE = String.raw`(\d{4})\/(\d{2})\/(\d{2})-(\d{2}):(\d{2}):(\d{2})`;
// Header row then value row: "Comercio Monto Horario PULPERIA X L 106 2026/12/19-18:43:59"
const ROW = new RegExp(String.raw`horario\s+(.+?)\s+(${CUR})\s?(${NUM})\s+${DATE}`, "i");
// Plain-text part: "Comercio Monto PULPERIA X L 106 Horario 2026/12/19-18:43:59"
const TEXT = new RegExp(
  String.raw`comercio\s+monto\s+(.+?)\s+(${CUR})\s?(${NUM})\s+horario\s+${DATE}`,
  "i",
);
// Label/value blocks: "Comercio PULPERIA X Monto L 106 Horario 2026/12/19-18:43:59"
const BLOCKS = new RegExp(
  String.raw`comercio\s+(.+?)\s+monto\s+(${CUR})\s?(${NUM})\s+horario\s+${DATE}`,
  "i",
);

/** BAC Credomatic card notifications ("BAC Credomatic Informa: VISA 1234"). */
export const bacParser: EmailParser = {
  name: "bac",
  parse(ctx: ParseContext): ParseResult {
    // The plain-text part marks bold labels with asterisks: "*Comercio*".
    const flat = ctx.body.replace(/\*/g, "").replace(/\n/g, " ").replace(/ {2,}/g, " ");
    const m = TEXT.exec(flat) ?? ROW.exec(flat) ?? BLOCKS.exec(flat);
    if (!m) return accountMovement(flat, ctx);

    if (/rechazad|declinad|denegad|no aprobad/.test(fold(flat))) {
      return { skip: "transacción no aprobada" };
    }
    const amount = amountOf(`${m[2]} ${m[3]}`);
    if (!amount) return null;
    const occurredAt = localDate(+m[4], +m[5], +m[6], +m[7], +m[8], +m[9], ctx.utcOffsetMinutes);
    const card = /\b(?:visa|mastercard|master card|amex|mc)\s*(?:\*+|x+)?\s*(\d{4})\b/i.exec(flat);
    const refund = /reverso|devoluci[oó]n|reembolso/.test(fold(flat));

    return {
      direction: refund ? "income" : "expense",
      amountMinor: amount.minor,
      currency: amount.currency,
      merchant: m[1].trim().slice(0, 120) || null,
      occurredAt: occurredAt ?? ctx.receivedAt,
      cardLast4: card ? card[1] : null,
    };
  },
};

// "Notificación Movimiento Monetario" (alerta@baccredomatic.com): a movement
// on the bank account itself, named by the account number, not the card.
const MOVEMENT = new RegExp(
  String.raw`transacci[oó]n en su cuenta en (LPS|USD|HNL)\S*\s*,?\s*n[uú]mero\s+([*\d]+)\s*,\s*` +
    String.raw`por un monto de (${NUM})`,
  "i",
);
const WHEN = /fecha\s+(\d{1,2}\/\d{1,2}\/\d{4})\s+a las\s+(\d{1,2}:\d{2}(?::\d{2})?)/i;

function accountMovement(flat: string, ctx: ParseContext): ParseResult {
  const m = MOVEMENT.exec(flat);
  if (!m) return null;
  const amount = amountOf(`${m[3]} ${m[1].toUpperCase() === "USD" ? "USD" : "HNL"}`);
  if (!amount) return null;
  const when = WHEN.exec(flat);
  const occurredAt = when ? dmyDate(`${when[1]} ${when[2]}`, ctx.utcOffsetMinutes) : null;
  const text = fold(flat);
  const income = /monto (?:recibido|acreditado|depositado)|deposito|credito a su cuenta/.test(text);
  return {
    direction: income ? "income" : "expense",
    amountMinor: amount.minor,
    currency: amount.currency,
    merchant: income ? "Transferencia recibida BAC" : "Transferencia enviada BAC",
    occurredAt: occurredAt ?? ctx.receivedAt,
    cardLast4: last4(m[2]),
  };
}
