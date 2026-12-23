// Answers a question about the user's money, habits or rewards. Called by the app with the
// signed-in user's JWT, which is checked here:
// POST { "question", "facts": [string], "history": [{ "question", "answer" }] }
// -> { "advice": string } | 429 { "error": "daily limit" } | 503.
// Nothing the user asks or is answered is stored or logged.

import { explain, parseRequest } from "../_shared/advisor/advice.ts";
import { chatModelFromEnv } from "../_shared/advisor/chat_model.ts";
import { serviceClient } from "../_shared/capture/supabase_store.ts";

const MAX_BYTES = 32 * 1024;
const QUESTIONS_PER_DAY = 30;

Deno.serve(async (req) => {
  if (req.method !== "POST") return Response.json({ error: "method not allowed" }, { status: 405 });

  const db = serviceClient();
  const token = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data } = await db.auth.getUser(token);
  if (!data.user) return Response.json({ error: "unauthorized" }, { status: 401 });

  const raw = await req.text();
  if (raw.length > MAX_BYTES) return Response.json({ error: "payload too large" }, { status: 413 });
  let request;
  try {
    request = parseRequest(JSON.parse(raw));
  } catch (e) {
    const message = e instanceof Error ? e.message : "invalid payload";
    return Response.json({ error: message }, { status: 400 });
  }

  const model = chatModelFromEnv();
  if (!model) return Response.json({ error: "not configured" }, { status: 503 });

  const { data: allowed, error } = await db.rpc("use_advisor_question", {
    p_user: data.user.id,
    p_limit: QUESTIONS_PER_DAY,
  });
  if (error) {
    console.error("purchase-advice quota failed", error.code);
    return Response.json({ error: "unavailable" }, { status: 503 });
  }
  if (allowed !== true) return Response.json({ error: "daily limit" }, { status: 429 });

  try {
    return Response.json({ advice: await explain(request, model) });
  } catch (e) {
    console.error("purchase-advice failed", e instanceof Error ? e.message : "unknown");
    return Response.json({ error: "unavailable" }, { status: 503 });
  }
});
