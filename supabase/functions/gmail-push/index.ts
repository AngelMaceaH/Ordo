// Gmail -> Pub/Sub push endpoint for the dedicated Ordo inbox.
//
//   POST /gmail-push?token=<GMAIL_PUSH_TOKEN>                    Pub/Sub push delivery
//   POST /gmail-push?token=<GMAIL_PUSH_TOKEN>&action=renew-watch  (re)start Gmail watch
//
// Gmail notifications carry only a history id, so each push lists what changed
// since the last processed history id. Processing is idempotent per message.

import { pipelineConfigFromEnv, safeEqual } from "../_shared/capture/config.ts";
import {
  accessToken,
  currentHistoryId,
  fetchMessage,
  type GmailCredentials,
  GmailHistoryExpired,
  messagesAddedSince,
  recentMessageIds,
  watchInbox,
} from "../_shared/capture/gmail.ts";
import { processEmail } from "../_shared/capture/pipeline.ts";
import {
  getState,
  serviceClient,
  setState,
  SupabaseCaptureStore,
} from "../_shared/capture/supabase_store.ts";

const HISTORY_KEY = "gmail_history_id";

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });

  const url = new URL(req.url);
  const expected = Deno.env.get("GMAIL_PUSH_TOKEN");
  if (!expected || !safeEqual(url.searchParams.get("token") ?? "", expected)) {
    return new Response("unauthorized", { status: 401 });
  }

  try {
    const db = serviceClient();
    const token = await accessToken(credentials());

    if (url.searchParams.get("action") === "renew-watch") {
      const topic = requireEnv("GMAIL_PUBSUB_TOPIC");
      const historyId = await watchInbox(token, topic);
      if (!(await getState(db, HISTORY_KEY))) await setState(db, HISTORY_KEY, historyId);
      return Response.json({ ok: true, historyId });
    }

    const start = await getState(db, HISTORY_KEY);
    if (!start) {
      // First notification before any watch bookkeeping: start from now.
      await setState(db, HISTORY_KEY, await currentHistoryId(token));
      return Response.json({ processed: 0 });
    }

    let ids: string[];
    let nextHistoryId: string;
    try {
      ({ ids, historyId: nextHistoryId } = await messagesAddedSince(token, start));
    } catch (e) {
      if (!(e instanceof GmailHistoryExpired)) throw e;
      ids = await recentMessageIds(token);
      nextHistoryId = await currentHistoryId(token);
    }

    const store = new SupabaseCaptureStore(db);
    const config = pipelineConfigFromEnv();
    const results: Record<string, number> = {};
    for (const id of ids) {
      const email = await fetchMessage(token, id);
      const { status } = await processEmail(email, store, config);
      results[status] = (results[status] ?? 0) + 1;
    }

    // Advance only after every message was handled; a failure above makes
    // Pub/Sub retry and the idempotent pipeline skips what was done.
    await setState(db, HISTORY_KEY, nextHistoryId);
    return Response.json({ processed: ids.length, results });
  } catch (e) {
    console.error("gmail-push failed", e);
    return new Response("internal error", { status: 500 });
  }
});

function credentials(): GmailCredentials {
  return {
    clientId: requireEnv("GMAIL_CLIENT_ID"),
    clientSecret: requireEnv("GMAIL_CLIENT_SECRET"),
    refreshToken: requireEnv("GMAIL_REFRESH_TOKEN"),
  };
}

function requireEnv(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`Missing ${name}`);
  return v;
}
