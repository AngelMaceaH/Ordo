import { emailAddress } from "./text.ts";

/**
 * Finds the capture alias in the recipients: `ordo+angel@gmail.com` with base
 * address `ordo@gmail.com` yields `angel`. Returns null if none matches.
 */
export function extractAlias(recipients: string[], baseAddress: string): string | null {
  const base = emailAddress(baseAddress);
  const at = base.indexOf("@");
  if (at < 1) throw new Error(`Invalid capture inbox address: ${baseAddress}`);
  const local = base.slice(0, at);
  const domain = base.slice(at + 1);
  const re = new RegExp(`^${escape(local)}\\+([a-z0-9][a-z0-9._-]{1,30})@${escape(domain)}$`);

  for (const r of recipients) {
    for (const part of r.split(",")) {
      const m = re.exec(emailAddress(part));
      if (m) return m[1];
    }
  }
  return null;
}

function escape(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}
