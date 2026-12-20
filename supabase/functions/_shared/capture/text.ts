import type { Currency } from "./types.ts";

const ENTITIES: Record<string, string> = {
  "&nbsp;": " ",
  "&amp;": "&",
  "&lt;": "<",
  "&gt;": ">",
  "&quot;": '"',
  "&#39;": "'",
  "&aacute;": "á",
  "&eacute;": "é",
  "&iacute;": "í",
  "&oacute;": "ó",
  "&uacute;": "ú",
  "&ntilde;": "ñ",
  "&Aacute;": "Á",
  "&Eacute;": "É",
  "&Iacute;": "Í",
  "&Oacute;": "Ó",
  "&Uacute;": "Ú",
  "&Ntilde;": "Ñ",
};

/** Very small HTML-to-text conversion; enough for bank notifications. */
export function htmlToText(html: string): string {
  return html
    .replace(/<(script|style)[\s\S]*?<\/\1>/gi, " ")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|div|tr|li|h\d|table)>/gi, "\n")
    .replace(/<\/t[dh]>/gi, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/&[a-zA-Z]+;|&#\d+;/g, (e) => {
      if (ENTITIES[e]) return ENTITIES[e];
      const m = /^&#(\d+);$/.exec(e);
      return m ? String.fromCharCode(Number(m[1])) : " ";
    });
}

/** Collapses whitespace per line and drops blank lines. */
export function normalizeText(text: string): string {
  return text
    .replace(/\r\n?/g, "\n")
    .split("\n")
    .map((l) => l.replace(/[ \t\u00a0]+/g, " ").trim())
    .filter((l) => l.length > 0)
    .join("\n");
}

/**
 * Parses an amount string into minor units without floating point.
 * Accepts "1,234.56", "1.234,56", "1234.5", "1 234,56" and "1234".
 * Returns null when ambiguous or invalid.
 */
export function parseAmountMinor(raw: string): number | null {
  const s = raw.replace(/[\s\u00a0]/g, "");
  if (!/^\d[\d.,]*$/.test(s)) return null;

  const lastDot = s.lastIndexOf(".");
  const lastComma = s.lastIndexOf(",");
  const sepIndex = Math.max(lastDot, lastComma);
  let whole = s;
  let fraction = "";
  if (sepIndex >= 0) {
    const decimals = s.length - sepIndex - 1;
    const sep = s[sepIndex];
    const otherSepUsed = sep === "." ? lastComma >= 0 : lastDot >= 0;
    const sepCount = s.split(sep).length - 1;
    // "1,234" or "1.234.567" are thousands separators, not decimals.
    const isDecimal = decimals > 0 && decimals <= 2 && (sepCount === 1 || otherSepUsed);
    if (isDecimal) {
      whole = s.slice(0, sepIndex);
      fraction = s.slice(sepIndex + 1);
    } else if (decimals !== 3) {
      return null;
    }
  }
  const digits = whole.replace(/[.,]/g, "");
  if (!/^\d+$/.test(digits) || digits.length > 13) return null;
  const minor = Number(digits) * 100 + Number(fraction.padEnd(2, "0") || "0");
  return Number.isSafeInteger(minor) && minor > 0 ? minor : null;
}

const CURRENCY_TOKENS: Array<[RegExp, Currency]> = [
  [/^(US\$|USD|U\.S\.D\.?|\$)$/i, "USD"],
  [/^(HNL|LPS?\.?|L\.?)$/i, "HNL"],
];

export function currencyFromToken(token: string): Currency | null {
  const t = token.trim();
  for (const [re, c] of CURRENCY_TOKENS) if (re.test(t)) return c;
  return null;
}

/** Extracts a bare email address from "Name <addr>" forms, lowercased. */
export function emailAddress(header: string): string {
  const m = /<([^>]+)>/.exec(header);
  return (m ? m[1] : header).trim().toLowerCase();
}

/** Strips accents so keyword matching is accent-insensitive. */
export function fold(s: string): string {
  return s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
}
