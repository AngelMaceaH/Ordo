/** Provider-neutral email, as delivered by Gmail or an inbound webhook. */
export interface InboundEmail {
  /** Stable provider id (Gmail message id). Idempotency key. */
  providerMessageId: string;
  /** Addresses the message was delivered to (Delivered-To, To, Cc). */
  recipients: string[];
  from: string;
  subject: string;
  /** Plain text body; may be empty if only HTML is available. */
  text: string;
  html?: string;
  receivedAt: Date;
}

/** A bank app's notification, as read on the user's phone. */
export interface CapturedNotification {
  /** Stable id computed on the phone. Idempotency key within the user. */
  id: string;
  /** Android package of the app that posted it. */
  app: string;
  /** Bank the user assigned to that app. */
  institution: string;
  title: string;
  text: string;
  postedAt: Date;
}

export type CaptureSource = "email" | "notification";

export type Currency = "HNL" | "USD";
/** "transfer": between two of the user's own accounts. */
export type Direction = "expense" | "income" | "transfer";

/** What a parser extracted. Amounts are integer minor units. */
export interface ParsedTransaction {
  direction: Direction;
  amountMinor: number;
  currency: Currency;
  merchant: string | null;
  occurredAt: Date;
  cardLast4: string | null;
  /**
   * Bank that holds the card, when the email comes from someone else (Kash
   * names the paying bank). Defaults to the sender's institution.
   */
  institution?: string;
  /** Kash user that received the money, without "#", lowercase. */
  kashRecipient?: string;
}

export interface ParseContext {
  /** Original sender (unwrapped from a manual forward when possible). */
  sender: string;
  subject: string;
  /** Normalized plain text. */
  body: string;
  receivedAt: Date;
  /** Offset used for dates without a time zone, in minutes (UTC-6 = -360). */
  utcOffsetMinutes: number;
}

/**
 * A parser that recognizes an email but knows it must not create a
 * transaction (own-account transfers, declined charges, duplicates of
 * another bank's notice) returns a skip, which stops the parser chain.
 */
export interface Skip {
  skip: string;
}

export type ParseResult = ParsedTransaction | Skip | null;

export function isSkip(r: ParseResult): r is Skip {
  return r !== null && "skip" in r;
}

export interface EmailParser {
  /** Stored in raw_captures.parser. */
  readonly name: string;
  /** Returns null when the email is not something this parser knows. */
  parse(ctx: ParseContext): ParseResult | Promise<ParseResult>;
}
