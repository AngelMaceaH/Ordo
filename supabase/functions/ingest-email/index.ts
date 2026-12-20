// Generic inbound-email webhook (plan B to Gmail, and used for local tests).
// POST JSON with header `x-ordo-capture-secret: <CAPTURE_WEBHOOK_SECRET>`:
// { "message_id", "to": string | string[], "from", "subject", "text", "html"?, "date"? }

import { pipelineConfigFromEnv, safeEqual } from "../_shared/capture/config.ts";
import { processEmail } from "../_shared/capture/pipeline.ts";
import { serviceClient, SupabaseCaptureStore } from "../_shared/capture/supabase_store.ts";
import type { InboundEmail } from "../_shared/capture/types.ts";

const MAX_BYTES = 512 * 1024;

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method not allowed" }, 405);

  const secret = Deno.env.get("CAPTURE_WEBHOOK_SECRET");
  const given = req.headers.get("x-ordo-capture-secret") ?? "";
  if (!secret || !safeEqual(given, secret)) return json({ error: "unauthorized" }, 401);

  const raw = await req.text();
  if (raw.length > MAX_BYTES) return json({ error: "payload too large" }, 413);

  let email: InboundEmail;
  try {
    email = toInboundEmail(JSON.parse(raw));
  } catch (e) {
    return json({ error: e instanceof Error ? e.message : "invalid payload" }, 400);
  }

  try {
    const result = await processEmail(
      email,
      new SupabaseCaptureStore(serviceClient()),
      pipelineConfigFromEnv(),
    );
    return json(result, 200);
  } catch (e) {
    console.error("ingest-email failed", e);
    return json({ error: "internal error" }, 500);
  }
});

function toInboundEmail(body: unknown): InboundEmail {
  if (typeof body !== "object" || body === null) throw new Error("body must be an object");
  const b = body as Record<string, unknown>;
  const str = (k: string, required = true): string => {
    const v = b[k];
    if (typeof v === "string") return v;
    if (!required && (v === undefined || v === null)) return "";
    throw new Error(`${k} must be a string`);
  };
  const to = Array.isArray(b.to) ? b.to : [b.to];
  if (!to.every((t) => typeof t === "string")) throw new Error("to must be string(s)");
  const messageId = str("message_id");
  if (!messageId || messageId.length > 200) throw new Error("invalid message_id");

  const date = str("date", false);
  const receivedAt = date ? new Date(date) : new Date();
  if (Number.isNaN(receivedAt.getTime())) throw new Error("invalid date");

  return {
    providerMessageId: messageId,
    recipients: to as string[],
    from: str("from"),
    subject: str("subject", false),
    text: str("text", false),
    html: str("html", false),
    receivedAt,
  };
}

function json(body: unknown, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json" },
  });
}
