import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";

const DECLINED = /rechazad|declinad|denegad|no aprobad|no autorizad|fondos insuficientes/;

/** Bank apps also announce charges that did not go through. */
export const declinedParser: EmailParser = {
  name: "declined",
  parse(ctx: ParseContext): ParseResult {
    return DECLINED.test(fold(`${ctx.subject}\n${ctx.body}`))
      ? { skip: "transacción no aprobada" }
      : null;
  },
};
