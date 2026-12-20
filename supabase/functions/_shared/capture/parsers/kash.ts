import type { EmailParser, ParseResult } from "../types.ts";

/**
 * Kash moves money between accounts using a card from another bank, and that
 * bank already notifies the debit (e.g. ELGA "KASH ..." purchase). Capturing
 * Kash's own receipt too would count the same money twice.
 */
export const kashParser: EmailParser = {
  name: "kash",
  parse(): ParseResult {
    return { skip: "Kash: el banco de origen ya notifica este movimiento" };
  },
};
