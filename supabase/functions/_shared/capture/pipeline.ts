import { extractAlias } from "./alias.ts";
import { institutionFor, parsersFor } from "./parsers/registry.ts";
import { emailAddress, htmlToText, normalizeText } from "./text.ts";
import {
  type EmailParser,
  type InboundEmail,
  isSkip,
  type ParseContext,
  type ParsedTransaction,
} from "./types.ts";

export type CaptureStatus = "parsed" | "unparsed" | "ignored" | "failed";

export interface CaptureRecord {
  userId: string | null;
  providerMessageId: string;
  recipient: string | null;
  sender: string;
  subject: string;
  receivedAt: Date;
  bodyText: string;
  status: CaptureStatus;
  parser: string | null;
  error: string | null;
}

export interface NewCapturedTransaction extends ParsedTransaction {
  userId: string;
  /** Provider message id; makes the insert idempotent. */
  externalRef: string;
}

/** Persistence port, implemented with the service-role Supabase client. */
export interface CaptureStore {
  userIdForAlias(alias: string): Promise<string | null>;
  /** True if this provider message was already processed. */
  alreadyProcessed(providerMessageId: string): Promise<boolean>;
  /**
   * The user's account for this movement: by last-4 digits (preferring the
   * sending institution when several match), or, without digits, the only
   * debit, credit or savings account at that institution.
   */
  accountFor(
    userId: string,
    hint: { last4: string | null; institution: string | null },
  ): Promise<string | null>;
  /** The user's own Kash users (lowercase, without "#"). */
  kashHandles(userId: string): Promise<string[]>;
  /** Inserts a pending_review transaction; returns its id (existing on conflict). */
  insertTransaction(tx: NewCapturedTransaction, accountId: string | null): Promise<string>;
  saveCapture(record: CaptureRecord, transactionId: string | null): Promise<void>;
}

export interface PipelineConfig {
  /** Base inbox, e.g. `ordo@gmail.com`; aliases are `ordo+<alias>@gmail.com`. */
  inboxAddress: string;
  utcOffsetMinutes: number;
  /** Optional last resort when no rule-based parser matched. */
  fallback?: EmailParser;
}

export interface PipelineResult {
  status: CaptureStatus | "duplicate";
  transactionId?: string;
}

const MAX_BODY = 20_000;

/**
 * Processes one email end to end. Idempotent per provider message id, so the
 * same notification can be delivered twice without creating duplicates.
 */
export async function processEmail(
  email: InboundEmail,
  store: CaptureStore,
  config: PipelineConfig,
): Promise<PipelineResult> {
  if (await store.alreadyProcessed(email.providerMessageId)) return { status: "duplicate" };

  const body = normalizeText(email.text.trim() ? email.text : htmlToText(email.html ?? ""));
  const alias = extractAlias(email.recipients, config.inboxAddress);
  const userId = alias ? await store.userIdForAlias(alias) : null;
  const sender = originalSender(email.from, body);
  const record: CaptureRecord = {
    userId,
    providerMessageId: email.providerMessageId,
    recipient: alias,
    sender,
    subject: email.subject.slice(0, 500),
    receivedAt: email.receivedAt,
    bodyText: body.slice(0, MAX_BODY),
    status: "ignored",
    parser: null,
    error: null,
  };

  // Unknown alias: keep a trace (without a user) but create nothing.
  if (!userId) {
    await store.saveCapture({ ...record, error: alias ? "unknown alias" : "no alias" }, null);
    return { status: "ignored" };
  }

  const ctx: ParseContext = {
    sender,
    subject: email.subject,
    body,
    receivedAt: email.receivedAt,
    utcOffsetMinutes: config.utcOffsetMinutes,
  };

  try {
    const parsers = [...parsersFor(sender), ...(config.fallback ? [config.fallback] : [])];
    for (const parser of parsers) {
      const parsed = await parser.parse(ctx);
      if (parsed && isSkip(parsed)) {
        await store.saveCapture(
          { ...record, status: "ignored", parser: parser.name, error: parsed.skip.slice(0, 1000) },
          null,
        );
        return { status: "ignored" };
      }
      if (!parsed || !isValid(parsed)) continue;

      const skip = await kashSkip(parser.name, parsed);
      if (skip) {
        await store.saveCapture(
          { ...record, status: "ignored", parser: parser.name, error: skip },
          null,
        );
        return { status: "ignored" };
      }

      // A Kash transfer to one of the user's own Kash users moves money
      // between their accounts. The receipt names only the paying card, so
      // the user picks the destination when reviewing it.
      if (
        parser.name === "kash" && parsed.kashRecipient &&
        (await store.kashHandles(userId)).includes(parsed.kashRecipient)
      ) {
        parsed.direction = "transfer";
        parsed.merchant = `Kash entre tus cuentas (#${parsed.kashRecipient})`;
      }

      const accountId = await store.accountFor(userId, {
        last4: parsed.cardLast4,
        institution: parsed.institution ?? institutionFor(sender),
      });
      const transactionId = await store.insertTransaction(
        { ...parsed, userId, externalRef: email.providerMessageId },
        accountId,
      );
      await store.saveCapture({ ...record, status: "parsed", parser: parser.name }, transactionId);
      return { status: "parsed", transactionId };
    }
    await store.saveCapture({ ...record, status: "unparsed" }, null);
    return { status: "unparsed" };
  } catch (e) {
    const message = e instanceof Error ? e.message : String(e);
    await store.saveCapture({ ...record, status: "failed", error: message.slice(0, 1000) }, null);
    return { status: "failed" };
  }
}

/**
 * Kash's receipt is the record of a Kash transfer: it names the recipient,
 * which tells an own-account move from a payment to someone else. The paying
 * bank's notice of the same charge ("KASH ...") is therefore ignored.
 */
function kashSkip(parserName: string, parsed: ParsedTransaction): string | null {
  return parserName !== "kash" && /\bkash\b/i.test(parsed.merchant ?? "")
    ? "Cargo de Kash: se registra con el recibo de Kash"
    : null;
}

function isValid(p: ParsedTransaction): boolean {
  return Number.isSafeInteger(p.amountMinor) &&
    p.amountMinor > 0 &&
    p.amountMinor <= 100_000_000_000 &&
    !Number.isNaN(p.occurredAt.getTime()) &&
    (p.cardLast4 === null || /^\d{4}$/.test(p.cardLast4));
}

/**
 * For manual forwards the envelope sender is the user; the bank appears in the
 * forwarded header block ("De: Banco <alertas@banco.hn>").
 */
export function originalSender(from: string, body: string): string {
  const m = /^(?:de|from)\s*:\s*(.*<?[^\s<>]+@[^\s<>]+>?.*)$/im.exec(body);
  return emailAddress(m ? m[1] : from);
}
