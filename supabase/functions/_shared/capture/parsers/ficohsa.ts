import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";

/**
 * Ficohsa. Transfers between the user's own accounts move money without
 * spending it, so they are skipped. Other Ficohsa notices fall through to
 * the generic parser until real samples of them are available.
 */
export const ficohsaParser: EmailParser = {
  name: "ficohsa",
  parse(ctx: ParseContext): ParseResult {
    if (fold(`${ctx.subject}\n${ctx.body}`).includes("entre cuentas propias")) {
      return { skip: "transferencia entre cuentas propias" };
    }
    return null;
  },
};
