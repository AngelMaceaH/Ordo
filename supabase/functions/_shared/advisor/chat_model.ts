import type { ChatModel } from "./advice.ts";

const MODEL = "@cf/openai/gpt-oss-120b";
const TIMEOUT_MS = 20_000;

/**
 * Cloudflare Workers AI through its OpenAI-style endpoint. Another provider
 * with the same API only needs a different URL, key and model here.
 */
export function chatModelFromEnv(): ChatModel | null {
  const account = Deno.env.get("CLOUDFLARE_ACCOUNT_ID")?.trim();
  const key = Deno.env.get("CLOUDFLARE_AI_TOKEN")?.trim();
  if (!account || !key) return null;
  return openAiStyleModel(
    `https://api.cloudflare.com/client/v4/accounts/${encodeURIComponent(account)}/ai/v1`,
    key,
    MODEL,
  );
}

export function openAiStyleModel(baseUrl: string, key: string, model: string): ChatModel {
  return async (messages) => {
    const response = await fetch(`${baseUrl}/chat/completions`, {
      method: "POST",
      headers: { authorization: `Bearer ${key}`, "content-type": "application/json" },
      // Room for the model's reasoning, which counts as output.
      body: JSON.stringify({ model, messages, max_tokens: 2500, temperature: 0.3 }),
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
    if (!response.ok) {
      // Only the status: the body could repeat the user's data.
      await response.body?.cancel();
      throw new Error(`model answered ${response.status}`);
    }
    const choice = (await response.json())?.choices?.[0];
    if (choice?.finish_reason === "length" || typeof choice?.message?.content !== "string") {
      throw new Error("incomplete answer");
    }
    return choice.message.content;
  };
}
