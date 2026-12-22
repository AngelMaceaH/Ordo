import type { EmailParser } from "../types.ts";
import { bacParser } from "./bac.ts";
import { banpaisParser } from "./banpais.ts";
import { declinedParser } from "./declined.ts";
import { elgaParser } from "./elga.ts";
import { ficohsaParser } from "./ficohsa.ts";
import { genericParser } from "./generic.ts";
import { kashParser } from "./kash.ts";
import { noticeParser } from "./notices.ts";

/** Bank-specific parsers, keyed by the sender domains they handle. */
/** `institution` matches the names the app offers for accounts. */
const BANK_PARSERS: Array<{ domains: string[]; institution: string; parser: EmailParser }> = [
  { domains: ["baccredomatic.com", "bac.net"], institution: "BAC", parser: bacParser },
  { domains: ["banpais.hn"], institution: "Banpaís", parser: banpaisParser },
  { domains: ["coopelga.hn"], institution: "ELGA", parser: elgaParser },
  { domains: ["ficohsa.com", "ficohsa.hn"], institution: "Ficohsa", parser: ficohsaParser },
  { domains: ["kashlatam.com"], institution: "Kash", parser: kashParser },
];

function banksFor(sender: string) {
  const domain = sender.split("@")[1] ?? "";
  return BANK_PARSERS.filter((p) =>
    p.domains.some((d) => domain === d || domain.endsWith(`.${d}`))
  );
}

/** Institution that sent the email, if it is a known bank. */
export function institutionFor(sender: string): string | null {
  return banksFor(sender)[0]?.institution ?? null;
}

/** Parsers to try: notices without a movement first, then most specific. */
export function parsersFor(sender: string): EmailParser[] {
  return [noticeParser, ...banksFor(sender).map((p) => p.parser), genericParser];
}

/** Name of the bank as used for accounts, or null when Ordo does not know it. */
export function knownInstitution(name: string): string | null {
  return BANK_PARSERS.find((p) => p.institution === name)?.institution ?? null;
}

/**
 * Parsers for a bank app's notification. Kash has none until there are real
 * samples: whether a Kash transfer is an expense depends on its recipient, so
 * guessing would record moves between the user's own accounts as spending.
 * Its email receipt still records it.
 */
export function notificationParsersFor(institution: string): EmailParser[] {
  if (institution === "Kash") return [];
  const bank = BANK_PARSERS.filter((p) => p.institution === institution).map((p) => p.parser);
  return [noticeParser, declinedParser, ...bank, genericParser];
}
