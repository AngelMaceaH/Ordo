import { currencyFromToken, fold, parseAmountMinor } from "../text.ts";
import type {
  Currency,
  Direction,
  EmailParser,
  ParseContext,
  ParsedTransaction,
} from "../types.ts";

/**
 * Bank-agnostic heuristics for Spanish-language card/account notifications.
 * Deliberately conservative: returns null unless it finds both a transaction
 * keyword and an amount with a currency, so the LLM fallback can try instead.
 */
export const genericParser: EmailParser = { name: "generic", parse: parseGeneric };

export function parseGeneric(ctx: ParseContext): ParsedTransaction | null {
  const folded = fold(`${ctx.subject}\n${ctx.body}`);
  if (!TRANSACTION_KEYWORDS.some((k) => folded.includes(k))) return null;
  if (NOT_TRANSACTION_KEYWORDS.some((k) => folded.includes(k))) return null;

  const amount = findAmount(ctx.body) ?? findAmount(ctx.subject);
  if (!amount) return null;

  return {
    direction: detectDirection(folded),
    amountMinor: amount.minor,
    currency: amount.currency,
    merchant: findMerchant(ctx.body),
    occurredAt: findDate(ctx.body, ctx.utcOffsetMinutes) ?? ctx.receivedAt,
    cardLast4: findLast4(ctx.body),
  };
}

const TRANSACTION_KEYWORDS = [
  "compra",
  "consumo",
  "cargo",
  "transaccion",
  "pago",
  "retiro",
  "debito",
  "deposito",
  "abono",
  "acreditado",
  "transferencia",
];

/** Marketing, statements and OTPs mention money words but are not movements. */
const NOT_TRANSACTION_KEYWORDS = [
  "estado de cuenta",
  "codigo de verificacion",
  "codigo de seguridad",
  "clave temporal",
  "promocion",
];

const INCOME_KEYWORDS = [
  "deposito",
  "abono",
  "acreditado",
  "acreditamos",
  "transferencia recibida",
  "recibiste",
  "ha recibido",
  "credito a su cuenta",
];

function detectDirection(folded: string): Direction {
  return INCOME_KEYWORDS.some((k) => folded.includes(k)) ? "income" : "expense";
}

const NUMBER = String.raw`\d{1,3}(?:[.,\s]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?`;
const CURRENCY = String.raw`US\$|USD|HNL|Lps?\.?|L\.?|\$`;
const AMOUNT_BEFORE = new RegExp(String.raw`(${CURRENCY})\s?(${NUMBER})(?![\d])`, "gi");
const AMOUNT_AFTER = new RegExp(String.raw`(?<![\w.])(${NUMBER})\s?(USD|HNL|Lps?\b\.?)`, "gi");
const AMOUNT_LABELS = ["monto", "total", "valor", "importe", "por un", "por "];

interface Amount {
  minor: number;
  currency: Currency;
  index: number;
}

function findAmount(text: string): Amount | null {
  const candidates: Amount[] = [];
  for (const m of text.matchAll(AMOUNT_BEFORE)) {
    // "L" alone must not be the tail of a word ("Total: 12" has no currency).
    if (/^L\.?$/i.test(m[1]) && /[a-z]/i.test(text[m.index! - 1] ?? "")) continue;
    push(candidates, m[1], m[2], m.index!);
  }
  for (const m of text.matchAll(AMOUNT_AFTER)) push(candidates, m[2], m[1], m.index!);
  if (candidates.length === 0) return null;

  // Prefer an amount on a line that has an amount label.
  const lines = text.split("\n");
  let offset = 0;
  for (const line of lines) {
    const end = offset + line.length;
    if (AMOUNT_LABELS.some((l) => fold(line).includes(l))) {
      const hit = candidates.find((c) => c.index >= offset && c.index <= end);
      if (hit) return hit;
    }
    offset = end + 1;
  }
  return candidates.sort((a, b) => a.index - b.index)[0];
}

function push(out: Amount[], currencyToken: string, number: string, index: number) {
  const currency = currencyFromToken(currencyToken);
  const minor = parseAmountMinor(number);
  if (currency && minor) out.push({ minor, currency, index });
}

const MERCHANT_LABELS =
  /^(?:comercio|establecimiento|lugar|negocio|merchant|descripcion|detalle)\s*:?\s*(.+)$/i;
const MERCHANT_INLINE =
  /\b(?:compra|consumo|pago|cargo)\s+(?:realizad[oa]\s+)?en\s+(.+?)(?:\s+por\s|\s+el\s+\d|[.,]\s|$)/i;

function findMerchant(body: string): string | null {
  for (const line of body.split("\n")) {
    const m = MERCHANT_LABELS.exec(fold(line));
    if (m) {
      // Re-slice the original (accented) line using the folded match length.
      const value = line.slice(line.length - m[1].length).trim();
      if (value) return clean(value);
    }
  }
  const inline = MERCHANT_INLINE.exec(body);
  return inline ? clean(inline[1]) : null;
}

function clean(s: string): string | null {
  const v = s.replace(/[*_]+/g, " ").replace(/\s+/g, " ").trim().slice(0, 120);
  return v.length >= 2 ? v : null;
}

const LAST4 = [
  /terminad[ao]\s+en\s+(\d{4})\b/i,
  /(?:\*{2,}|x{2,}|•{2,})[\s-]?(\d{4})\b/i,
  /tarjeta[^\n\d]{0,40}(\d{4})\b/i,
];

function findLast4(body: string): string | null {
  for (const re of LAST4) {
    const m = re.exec(body);
    if (m) return m[1];
  }
  return null;
}

const DATE =
  /\b(\d{1,2})[\/-](\d{1,2})[\/-](\d{2,4})(?:[^\d\n]{1,6}(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(a\.?\s?m\.?|p\.?\s?m\.?)?)?/i;

/** dd/mm/yyyy [hh:mm[:ss] [am|pm]] in local time → UTC. */
function findDate(body: string, utcOffsetMinutes: number): Date | null {
  const m = DATE.exec(body);
  if (!m) return null;
  const day = Number(m[1]);
  const month = Number(m[2]);
  let year = Number(m[3]);
  if (year < 100) year += 2000;
  let hour = m[4] ? Number(m[4]) : 12;
  const minute = m[5] ? Number(m[5]) : 0;
  const second = m[6] ? Number(m[6]) : 0;
  const meridiem = m[7]?.toLowerCase().replace(/[.\s]/g, "");
  if (meridiem === "pm" && hour < 12) hour += 12;
  if (meridiem === "am" && hour === 12) hour = 0;
  if (month < 1 || month > 12 || day < 1 || day > 31 || hour > 23 || minute > 59) return null;

  // Reject impossible dates such as 31/02 that Date.UTC silently rolls over.
  if (new Date(Date.UTC(year, month - 1, day)).getUTCMonth() !== month - 1) return null;
  const utc = Date.UTC(year, month - 1, day, hour, minute, second) - utcOffsetMinutes * 60_000;
  return new Date(utc);
}
