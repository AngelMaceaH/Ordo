import { llmParser } from "./parsers/llm.ts";
import type { PipelineConfig } from "./pipeline.ts";

/** Reads pipeline settings from edge function secrets. */
export function pipelineConfigFromEnv(): PipelineConfig {
  const inboxAddress = Deno.env.get("CAPTURE_INBOX_ADDRESS");
  if (!inboxAddress) throw new Error("Missing CAPTURE_INBOX_ADDRESS");
  return { inboxAddress, ...notificationConfigFromEnv() };
}

/** The settings that do not depend on the email inbox. */
export function notificationConfigFromEnv(): Omit<PipelineConfig, "inboxAddress"> {
  const anthropicKey = Deno.env.get("ANTHROPIC_API_KEY");
  return {
    // Honduras: UTC-6, no daylight saving time.
    utcOffsetMinutes: Number(Deno.env.get("CAPTURE_UTC_OFFSET_MINUTES") ?? "-360"),
    fallback: anthropicKey ? llmParser(anthropicKey) : undefined,
  };
}

/** Constant-time comparison for shared secrets. */
export function safeEqual(a: string, b: string): boolean {
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  if (ea.length !== eb.length) return false;
  let diff = 0;
  for (let i = 0; i < ea.length; i++) diff |= ea[i] ^ eb[i];
  return diff === 0;
}
