import { extractAlias } from "./alias.ts";
import { institutionFor, notificationParsersFor, parsersFor } from "./parsers/registry.ts";
import { emailAddress, htmlToText, normalizeText } from "./text.ts";
import {
  type CapturedNotification,
  type CaptureSource,
  type EmailParser,
  type InboundEmail,
  isSkip,
  type ParseContext,
  type ParsedTransaction,
} from "./types.ts";

export type CaptureStatus = "parsed" | "unparsed" | "ignored" | "failed";

export interface CaptureRecord {
  source: CaptureSource;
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

/** A parsed movement ready to be stored, with the account it belongs to. */
export interface NewCapturedTransaction extends ParsedTransaction {
  accountId: string | null;
  /** Bank that reported it, to recognize the other source's report. */
  institution?: string;
}

/** Persistence port, implemented with the service-role Supabase client. */
export interface CaptureStore {
  userIdForAlias(alias: string): Promise<string | null>;
  /** True if this provider message was already processed. */
  alreadyProcessed(source: CaptureSource, providerMessageId: string): Promise<boolean>;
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
  /**
   * Saves a parsed capture and its pending_review transaction atomically.
   * Links to the existing transaction (merged) when the other source already
   * reported the same movement.
   */
  recordTransaction(
    record: CaptureRecord,
    tx: NewCapturedTransaction,
  ): Promise<{ transactionId: string; merged: boolean }>;
  /** Saves a capture that produced no transaction. */
  saveCapture(record: CaptureRecord): Promise<void>;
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
  /** The movement was already there, reported by the other source. */
  merged?: boolean;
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
  if (await store.alreadyProcessed("email", email.providerMessageId)) {
    return { status: "duplicate" };
  }

  const body = normalizeText(email.text.trim() ? email.text : htmlToText(email.html ?? ""));
  const alias = extractAlias(email.recipients, config.inboxAddress);
  const userId = alias ? await store.userIdForAlias(alias) : null;
  const sender = originalSender(email.from, body);
  const record: CaptureRecord = {
    source: "email",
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
    await store.saveCapture({ ...record, error: alias ? "unknown alias" : "no alias" });
    return { status: "ignored" };
  }

  const ctx: ParseContext = {
    sender,
    subject: email.subject,
    body,
    receivedAt: email.receivedAt,
    utcOffsetMinutes: config.utcOffsetMinutes,
  };

  return await capture(record, userId, ctx, store, {
    parsers: [...parsersFor(sender), ...(config.fallback ? [config.fallback] : [])],
    institution: institutionFor(sender),
  });
}

/**
 * Processes one notification from a bank app chosen by the user, who is
 * already authenticated. Idempotent per notification id.
 */
export async function processNotification(
  n: CapturedNotification,
  userId: string,
  store: CaptureStore,
  config: Omit<PipelineConfig, "inboxAddress">,
): Promise<PipelineResult> {
  // Ids come from the phone; the prefix keeps users apart.
  const providerMessageId = `${userId}:${n.id}`;
  if (await store.alreadyProcessed("notification", providerMessageId)) {
    return { status: "duplicate" };
  }

  const body = normalizeText(n.text);
  const record: CaptureRecord = {
    source: "notification",
    userId,
    providerMessageId,
    recipient: null,
    sender: n.app,
    subject: n.title.slice(0, 500),
    receivedAt: n.postedAt,
    bodyText: body.slice(0, MAX_BODY),
    status: "ignored",
    parser: null,
    error: null,
  };
  const parsers = notificationParsersFor(n.institution);
  return await capture(
    record,
    userId,
    {
      sender: n.institution,
      subject: n.title,
      body,
      receivedAt: n.postedAt,
      utcOffsetMinutes: config.utcOffsetMinutes,
    },
    store,
    {
      parsers: parsers.length > 0 && config.fallback ? [...parsers, config.fallback] : parsers,
      institution: n.institution,
      // A notification is posted when the movement happens; a date without a
      // time would only make it less exact.
      occurredAt: /\d{1,2}:\d{2}/.test(body) ? undefined : n.postedAt,
    },
  );
}

interface CaptureOptions {
  parsers: EmailParser[];
  institution: string | null;
  /** Overrides the parsed time. */
  occurredAt?: Date;
}

async function capture(
  record: CaptureRecord,
  userId: string,
  ctx: ParseContext,
  store: CaptureStore,
  options: CaptureOptions,
): Promise<PipelineResult> {
  const ignore = async (parser: string, reason: string): Promise<PipelineResult> => {
    await store.saveCapture({
      ...record,
      status: "ignored",
      parser,
      error: reason.slice(0, 1000),
    });
    return { status: "ignored" };
  };

  try {
    for (const parser of options.parsers) {
      const parsed = await parser.parse(ctx);
      if (parsed && isSkip(parsed)) return await ignore(parser.name, parsed.skip);
      if (!parsed || !isValid(parsed)) continue;

      const skip = kashSkip(parser.name, parsed, record);
      if (skip) return await ignore(parser.name, skip);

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

      const institution = parsed.institution ?? options.institution;
      const accountId = await store.accountFor(userId, {
        last4: parsed.cardLast4,
        institution,
      });
      const { transactionId, merged } = await store.recordTransaction(
        { ...record, status: "parsed", parser: parser.name },
        {
          ...parsed,
          occurredAt: options.occurredAt ?? parsed.occurredAt,
          institution: institution ?? undefined,
          accountId,
        },
      );
      return { status: "parsed", transactionId, merged };
    }
    await store.saveCapture({ ...record, status: "unparsed" });
    return { status: "unparsed" };
  } catch (e) {
    // The phone still has the notification and sends it again.
    if (record.source === "notification") throw e;
    const message = e instanceof Error ? e.message : String(e);
    await store.saveCapture({ ...record, status: "failed", error: message.slice(0, 1000) });
    return { status: "failed" };
  }
}

/**
 * Kash's receipt is the record of a Kash transfer: it names the recipient,
 * which tells an own-account move from a payment to someone else. The paying
 * bank's notice of the same charge ("KASH ...") is therefore ignored.
 */
function kashSkip(
  parserName: string,
  parsed: ParsedTransaction,
  record: CaptureRecord,
): string | null {
  // Notifications are one or two lines and may not label the merchant.
  const text = record.source === "notification"
    ? `${record.subject} ${record.bodyText}`
    : parsed.merchant ?? "";
  return parserName !== "kash" && /\bkash\b/i.test(text)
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
