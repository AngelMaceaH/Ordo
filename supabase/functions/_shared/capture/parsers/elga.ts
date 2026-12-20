import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";
import { amountOf, dmyDate, field, isApproved } from "./util.ts";

const INCOME = ["deposito", "credito", "abono", "reverso", "devolucion"];

/** Cooperativa ELGA "Comprobante electrónico" (TIPO, COMERCIO, MONTO, ESTADO...). */
export const elgaParser: EmailParser = {
  name: "elga",
  parse(ctx: ParseContext): ParseResult {
    const tipo = field(ctx.body, "Tipo");
    const montoRaw = field(ctx.body, "Monto");
    if (!tipo || !montoRaw) return null;

    if (!isApproved(field(ctx.body, "Estado"))) return { skip: "transacción no aprobada" };
    const amount = amountOf(montoRaw, "HNL");
    if (!amount) return null;

    const fecha = field(ctx.body, "Fecha y Hora");
    const merchant = (field(ctx.body, "Comercio") ?? field(ctx.body, "Beneficiario"))
      ?.replace(/\s+HND$/i, "")
      .trim();
    const folded = fold(tipo);

    return {
      direction: INCOME.some((k) => folded.includes(k)) ? "income" : "expense",
      amountMinor: amount.minor,
      currency: amount.currency,
      merchant: merchant?.slice(0, 120) || null,
      occurredAt: (fecha && dmyDate(fecha, ctx.utcOffsetMinutes)) || ctx.receivedAt,
      cardLast4: null, // ELGA notices do not show the card or account
    };
  },
};
