import { currencyFromToken, fold, parseAmountMinor } from "../text.ts";
import type { Currency } from "../types.ts";

/**
 * Value of a "Label: value" or "LABEL value" line, accent- and
 * case-insensitive. When the label sits alone on its line (two-column
 * layouts rendered as separate blocks), the next line is the value.
 */
export function field(body: string, label: string): string | null {
  const want = fold(label);
  const lines = body.split("\n");
  for (let i = 0; i < lines.length; i++) {
    const rest = afterLabel(lines[i], want);
    if (rest === null) continue;
    if (rest) return rest;
    if (i + 1 < lines.length) return lines[i + 1].trim();
  }
  return null;
}

function afterLabel(line: string, want: string): string | null {
  let acc = "";
  let i = 0;
  while (i < line.length && acc.length < want.length) acc += fold(line[i++]);
  if (acc !== want) return null;
  const rest = line.slice(i);
  if (rest && !/^[\s:]/.test(rest)) return null; // "Monto" must not match "Montos"
  return rest.replace(/^[\s:]+/, "").trim();
}

const AMOUNT = /^(US\$|USD|HNL|Lps?\.?|L\.?|\$)?\s?(\d[\d.,]*)\s*(USD|HNL)?$/i;

/** "L6,000.00", "HNL 3,000.00", "2,960.00" (default currency), "US$ 5". */
export function amountOf(
  raw: string,
  defaultCurrency: Currency | null = null,
): { minor: number; currency: Currency } | null {
  const m = AMOUNT.exec(raw.trim());
  if (!m) return null;
  const token = m[1] ?? m[3];
  const currency = token ? currencyFromToken(token) : defaultCurrency;
  const minor = parseAmountMinor(m[2]);
  return currency && minor ? { minor, currency } : null;
}

/** Wall-clock time in the bank's zone to UTC; null for impossible dates. */
export function localDate(
  year: number,
  month: number,
  day: number,
  hour: number,
  minute: number,
  second: number,
  utcOffsetMinutes: number,
): Date | null {
  if (hour > 23 || minute > 59 || second > 59) return null;
  const probe = new Date(Date.UTC(year, month - 1, day));
  if (probe.getUTCMonth() !== month - 1 || probe.getUTCDate() !== day) return null;
  return new Date(
    Date.UTC(year, month - 1, day, hour, minute, second) - utcOffsetMinutes * 60_000,
  );
}

/** "20/12/2026 09:54:22", "03/12/2026 09:01", "10/12/2026". */
export function dmyDate(raw: string, utcOffsetMinutes: number): Date | null {
  const m = /(\d{1,2})\/(\d{1,2})\/(\d{4})(?:\s+(\d{1,2}):(\d{2})(?::(\d{2}))?)?/.exec(raw);
  if (!m) return null;
  return localDate(+m[3], +m[2], +m[1], +(m[4] ?? 0), +(m[5] ?? 0), +(m[6] ?? 0), utcOffsetMinutes);
}

/** Last 4 digits of a masked or full account/card number. */
export function last4(raw: string | null): string | null {
  const digits = (raw ?? "").replace(/\D/g, "");
  return digits.length >= 4 ? digits.slice(-4) : null;
}

export function isApproved(status: string | null): boolean {
  if (status === null) return true; // no status line: assume a completed movement
  const f = fold(status);
  return f.startsWith("aprobad") || f.startsWith("procesad") || f.startsWith("exitos");
}
