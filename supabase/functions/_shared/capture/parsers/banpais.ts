import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";
import { amountOf, dmyDate, field, last4 } from "./util.ts";

/**
 * Banpaís "BP en Línea te informa": debits/credits to an account, with a
 * bullet list (Referencia, Fecha y Hora, Monto, Banco destino, Beneficiario).
 */
export const banpaisParser: EmailParser = {
  name: "banpais",
  parse(ctx: ParseContext): ParseResult {
    const flat = ctx.body.replace(/\n/g, " ");
    const folded = fold(flat);
    const movement = /(debito|credito|deposito|abono)\s+(?:a|en)\s+(?:tu|su)\s+cuenta\s*(\d{4,})?/
      .exec(folded);
    if (!movement) return null;

    const montoRaw = field(ctx.body, "Monto");
    // Amounts come without currency unless the account is in dollars.
    const amount = montoRaw
      ? amountOf(montoRaw, /\b(usd|dolares)\b/.test(folded) ? "USD" : "HNL")
      : null;
    if (!amount) return null;

    const concept = /por concepto de\s+(.+?)(?:\s+por medio|[.,]|$)/i.exec(flat)?.[1]?.trim() ??
      null;
    const beneficiary = field(ctx.body, "Beneficiario");
    const fecha = field(ctx.body, "Fecha y Hora") ?? field(ctx.body, "Fecha");

    return {
      direction: movement[1] === "debito" ? "expense" : "income",
      amountMinor: amount.minor,
      currency: amount.currency,
      merchant: (beneficiary || concept || null)?.slice(0, 120) ?? null,
      occurredAt: (fecha && dmyDate(fecha, ctx.utcOffsetMinutes)) || ctx.receivedAt,
      cardLast4: last4(movement[2] ?? null),
    };
  },
};
