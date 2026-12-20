import type { EmailParser } from "../types.ts";
import { bacParser } from "./bac.ts";
import { banpaisParser } from "./banpais.ts";
import { elgaParser } from "./elga.ts";
import { ficohsaParser } from "./ficohsa.ts";
import { genericParser } from "./generic.ts";
import { kashParser } from "./kash.ts";

/** Bank-specific parsers, keyed by the sender domains they handle. */
const BANK_PARSERS: Array<{ domains: string[]; parser: EmailParser }> = [
  { domains: ["baccredomatic.com", "bac.net"], parser: bacParser },
  { domains: ["banpais.hn"], parser: banpaisParser },
  { domains: ["coopelga.hn"], parser: elgaParser },
  { domains: ["ficohsa.com", "ficohsa.hn"], parser: ficohsaParser },
  { domains: ["kashlatam.com"], parser: kashParser },
];

/** Parsers to try, most specific first. */
export function parsersFor(sender: string): EmailParser[] {
  const domain = sender.split("@")[1] ?? "";
  const specific = BANK_PARSERS
    .filter((p) => p.domains.some((d) => domain === d || domain.endsWith(`.${d}`)))
    .map((p) => p.parser);
  return [...specific, genericParser];
}
