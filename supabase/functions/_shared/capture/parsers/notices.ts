import { fold } from "../text.ts";
import type { EmailParser, ParseContext, ParseResult } from "../types.ts";

/** Account security and service notices that never carry a movement. */
const NOTICE = new RegExp(
  [
    "inicio de sesion",
    "cambio de contrasena",
    "contrasena (?:fue )?(?:cambiada|actualizada|restablecida)",
    "confirmacion de reenvio",
    "reenviar automaticamente el correo",
    "codigo de (?:verificacion|seguridad|acceso)",
    "actualizacion de datos",
    "dispositivo nuevo",
  ].join("|"),
);

/** Words of a real movement: a notice that has them is not skipped. */
const MOVEMENT = /\b(?:monto|comercio|debito|credito|transferencia|deposito|compra)\b/;

/**
 * Runs before the bank parsers: logins, password changes, verification
 * codes and Gmail's forwarding confirmation are ignored instead of being
 * left as unparsed.
 */
export const noticeParser: EmailParser = {
  name: "notice",
  parse(ctx: ParseContext): ParseResult {
    const subject = fold(ctx.subject);
    const text = fold(`${ctx.subject}\n${ctx.body}`);
    if (!NOTICE.test(subject) && !NOTICE.test(text)) return null;
    if (MOVEMENT.test(text)) return null;
    return { skip: "aviso sin movimiento" };
  },
};
