import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.120.1";
import type { CaptureRecord, CaptureStore, NewCapturedTransaction } from "./pipeline.ts";

/** Service-role client. Bypasses RLS, so every query filters by user explicitly. */
export function serviceClient(): SupabaseClient {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) throw new Error("Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY");
  return createClient(url, key, { auth: { persistSession: false } });
}

export class SupabaseCaptureStore implements CaptureStore {
  constructor(private readonly db: SupabaseClient) {}

  async userIdForAlias(alias: string): Promise<string | null> {
    const { data, error } = await this.db
      .from("capture_aliases")
      .select("user_id")
      .eq("alias", alias)
      .eq("active", true)
      .maybeSingle();
    if (error) throw error;
    return data?.user_id ?? null;
  }

  async alreadyProcessed(providerMessageId: string): Promise<boolean> {
    const { count, error } = await this.db
      .from("raw_captures")
      .select("id", { count: "exact", head: true })
      .eq("source", "email")
      .eq("provider_message_id", providerMessageId);
    if (error) throw error;
    return (count ?? 0) > 0;
  }

  async accountFor(
    userId: string,
    hint: { last4: string | null; institution: string | null },
  ): Promise<string | null> {
    if (hint.last4) {
      const { data, error } = await this.db
        .from("accounts")
        .select("id, institution")
        .eq("user_id", userId)
        .contains("match_last4", [hint.last4])
        .is("archived_at", null);
      if (error) throw error;
      const rows = data ?? [];
      const sameBank = rows.filter((r) => sameInstitution(r.institution, hint.institution));
      const match = (sameBank[0] ?? rows[0])?.id;
      if (match) return match;
      // Unknown digits (e.g. a card not registered yet): fall back to the bank.
    }
    if (!hint.institution) return null;
    const { data, error } = await this.db
      .from("accounts")
      .select("id, institution")
      .eq("user_id", userId)
      .in("kind", ["debit", "credit", "savings"])
      .is("archived_at", null);
    if (error) throw error;
    const atBank = (data ?? []).filter((r) => sameInstitution(r.institution, hint.institution));
    return atBank.length === 1 ? atBank[0].id : null;
  }

  async kashHandles(userId: string): Promise<string[]> {
    const { data, error } = await this.db
      .from("profiles")
      .select("kash_handles")
      .eq("id", userId)
      .maybeSingle();
    if (error) throw error;
    return (data?.kash_handles as string[] | undefined) ?? [];
  }

  async insertTransaction(tx: NewCapturedTransaction, accountId: string | null): Promise<string> {
    const { data, error } = await this.db
      .from("transactions")
      .upsert(
        {
          user_id: tx.userId,
          account_id: accountId,
          direction: tx.direction,
          amount_minor: tx.amountMinor,
          currency: tx.currency,
          merchant: tx.merchant,
          occurred_at: tx.occurredAt.toISOString(),
          source: "email",
          status: "pending_review",
          external_ref: tx.externalRef,
        },
        { onConflict: "user_id,source,external_ref", ignoreDuplicates: true },
      )
      .select("id");
    if (error) throw error;
    if (data && data.length > 0) return data[0].id as string;

    // Already existed (duplicate delivery): return the existing row.
    const existing = await this.db
      .from("transactions")
      .select("id")
      .eq("user_id", tx.userId)
      .eq("source", "email")
      .eq("external_ref", tx.externalRef)
      .single();
    if (existing.error) throw existing.error;
    return existing.data.id as string;
  }

  async saveCapture(r: CaptureRecord, transactionId: string | null): Promise<void> {
    const { error } = await this.db.from("raw_captures").upsert(
      {
        user_id: r.userId,
        source: "email",
        provider_message_id: r.providerMessageId,
        recipient: r.recipient,
        sender: r.sender.slice(0, 320),
        subject: r.subject,
        received_at: r.receivedAt.toISOString(),
        body_text: r.bodyText,
        status: r.status,
        parser: r.parser,
        error: r.error,
        transaction_id: transactionId,
      },
      { onConflict: "source,provider_message_id" },
    );
    if (error) throw error;
  }
}

export async function getState(db: SupabaseClient, key: string): Promise<string | null> {
  const { data, error } = await db.from("capture_state").select("value").eq("key", key)
    .maybeSingle();
  if (error) throw error;
  return data?.value ?? null;
}

export async function setState(db: SupabaseClient, key: string, value: string): Promise<void> {
  const { error } = await db.from("capture_state").upsert({
    key,
    value,
    updated_at: new Date().toISOString(),
  });
  if (error) throw error;
}

function sameInstitution(a: string | null, b: string | null): boolean {
  if (!a || !b) return false;
  const norm = (s: string) => s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
  return norm(a) === norm(b);
}
