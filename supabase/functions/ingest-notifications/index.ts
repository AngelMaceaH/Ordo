// Bank notifications read by the Android app, sent with the signed-in user's
// JWT, which is checked here:
// POST { "notifications": [{ "id", "app", "institution", "title", "text", "posted_at" }] }
// -> { "results": [{ "id", "status" }] }. The app keeps the ones with status
// "error" and retries them; processing is idempotent per id.

import { notificationConfigFromEnv } from "../_shared/capture/config.ts";
import { parseNotifications } from "../_shared/capture/notifications.ts";
import { processNotification } from "../_shared/capture/pipeline.ts";
import { serviceClient, SupabaseCaptureStore } from "../_shared/capture/supabase_store.ts";
import type { CapturedNotification } from "../_shared/capture/types.ts";

const MAX_BYTES = 512 * 1024;

Deno.serve(async (req) => {
  if (req.method !== "POST") return Response.json({ error: "method not allowed" }, { status: 405 });

  const db = serviceClient();
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data, error } = await db.auth.getUser(token);
  if (error || !data.user) return Response.json({ error: "unauthorized" }, { status: 401 });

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
      const { status } = await processNotification(notification, data.user.id, store, config);
      results.push({ id, status });
    } catch (e) {
      console.error("ingest-notifications failed", e);
      results.push({ id, status: "error" });
    }
  }
  return Response.json({ results });
});
