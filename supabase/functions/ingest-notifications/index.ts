// Bank notifications read by the Android app. Sent by the app with the
// signed-in user's JWT, or by the phone's background job with its own key in
// "x-ordo-device" (see capture_devices). Both are checked here:
// POST { "notifications": [{ "id", "app", "institution", "title", "text", "posted_at" }] }
// -> { "results": [{ "id", "status" }] }. The app keeps the ones with status
// "error" and retries them; processing is idempotent per id.

import { notificationConfigFromEnv } from "../_shared/capture/config.ts";
import { parseNotifications } from "../_shared/capture/notifications.ts";
import { processNotification } from "../_shared/capture/pipeline.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.120.1";
import { serviceClient, SupabaseCaptureStore } from "../_shared/capture/supabase_store.ts";
import type { CapturedNotification } from "../_shared/capture/types.ts";

const MAX_BYTES = 512 * 1024;

Deno.serve(async (req) => {
  if (req.method !== "POST") return Response.json({ error: "method not allowed" }, { status: 405 });

  const db = serviceClient();
  let userId: string | null;
  try {
    userId = await authenticate(req, db);
  } catch (e) {
    // Not a 401: the phone would throw away a good key.
    console.error("ingest-notifications auth failed", e);
    return Response.json({ error: "unavailable" }, { status: 503 });
  }
  if (!userId) return Response.json({ error: "unauthorized" }, { status: 401 });

  const raw = await req.text();
  if (raw.length > MAX_BYTES) return Response.json({ error: "payload too large" }, { status: 413 });

  let items: Array<{ id: string; notification: CapturedNotification | null }>;
  try {
    items = parseNotifications(JSON.parse(raw));
  } catch (e) {
    const message = e instanceof Error ? e.message : "invalid payload";
    return Response.json({ error: message }, { status: 400 });
  }

  const store = new SupabaseCaptureStore(db);
  const config = notificationConfigFromEnv();
  const results: Array<{ id: string; status: string }> = [];
  for (const { id, notification } of items) {
    if (!notification) {
      results.push({ id, status: "invalid" });
      continue;
    }
    try {
      const { status } = await processNotification(notification, userId, store, config);
      results.push({ id, status });
    } catch (e) {
      console.error("ingest-notifications failed", e);
      results.push({ id, status: "error" });
    }
  }
  return Response.json({ results });
});

async function authenticate(req: Request, db: SupabaseClient): Promise<string | null> {
  const key = req.headers.get("x-ordo-device");
  if (key) {
    const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(key));
    const hash = Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join(
      "",
    );
    const { data, error } = await db
      .from("capture_devices")
      .select("user_id")
      .eq("token_hash", hash)
      .maybeSingle();
    if (error) throw error;
    return data?.user_id ?? null;
  }
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data, error } = await db.auth.getUser(token);
  return error ? null : data.user?.id ?? null;
}
