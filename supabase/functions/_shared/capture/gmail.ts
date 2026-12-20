import type { InboundEmail } from "./types.ts";

/** Minimal Gmail REST client (read-only scope) for the dedicated Ordo inbox. */

export interface GmailCredentials {
  clientId: string;
  clientSecret: string;
  refreshToken: string;
}

const API = "https://gmail.googleapis.com/gmail/v1/users/me";

export async function accessToken(c: GmailCredentials): Promise<string> {
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "refresh_token",
      client_id: c.clientId,
      client_secret: c.clientSecret,
      refresh_token: c.refreshToken,
    }),
  });
  if (!res.ok) throw new Error(`Google token refresh failed: ${res.status}`);
  const body = await res.json() as { access_token?: string };
  if (!body.access_token) throw new Error("Google token refresh returned no token");
  return body.access_token;
}

export class GmailHistoryExpired extends Error {}

/** Ids of messages added to INBOX since `startHistoryId`, plus the latest history id. */
export async function messagesAddedSince(
  token: string,
  startHistoryId: string,
): Promise<{ ids: string[]; historyId: string }> {
  const ids = new Set<string>();
  let pageToken: string | undefined;
  let historyId = startHistoryId;
  do {
    const url = new URL(`${API}/history`);
    url.searchParams.set("startHistoryId", startHistoryId);
    url.searchParams.set("historyTypes", "messageAdded");
    url.searchParams.set("labelId", "INBOX");
    if (pageToken) url.searchParams.set("pageToken", pageToken);
    const res = await fetch(url, { headers: { authorization: `Bearer ${token}` } });
    if (res.status === 404) throw new GmailHistoryExpired("startHistoryId too old");
    if (!res.ok) throw new Error(`Gmail history.list failed: ${res.status}`);
    const body = await res.json() as {
      history?: Array<{ messagesAdded?: Array<{ message: { id: string } }> }>;
      nextPageToken?: string;
      historyId?: string;
    };
    for (const h of body.history ?? []) {
      for (const m of h.messagesAdded ?? []) ids.add(m.message.id);
    }
    if (body.historyId) historyId = body.historyId;
    pageToken = body.nextPageToken;
  } while (pageToken);
  return { ids: [...ids], historyId };
}

/** Recovery path when history expired: recent inbox messages (idempotent). */
export async function recentMessageIds(token: string): Promise<string[]> {
  const url = new URL(`${API}/messages`);
  url.searchParams.set("q", "in:inbox newer_than:3d");
  url.searchParams.set("maxResults", "200");
  const res = await fetch(url, { headers: { authorization: `Bearer ${token}` } });
  if (!res.ok) throw new Error(`Gmail messages.list failed: ${res.status}`);
  const body = await res.json() as { messages?: Array<{ id: string }> };
  return (body.messages ?? []).map((m) => m.id);
}

export async function currentHistoryId(token: string): Promise<string> {
  const res = await fetch(`${API}/profile`, { headers: { authorization: `Bearer ${token}` } });
  if (!res.ok) throw new Error(`Gmail getProfile failed: ${res.status}`);
  return ((await res.json()) as { historyId: string }).historyId;
}

/** (Re)starts push notifications; Gmail requires renewing at least every 7 days. */
export async function watchInbox(token: string, topicName: string): Promise<string> {
  const res = await fetch(`${API}/watch`, {
    method: "POST",
    headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
    body: JSON.stringify({ topicName, labelIds: ["INBOX"], labelFilterBehavior: "INCLUDE" }),
  });
  if (!res.ok) throw new Error(`Gmail watch failed: ${res.status} ${await res.text()}`);
  return ((await res.json()) as { historyId: string }).historyId;
}

interface GmailPart {
  mimeType?: string;
  headers?: Array<{ name: string; value: string }>;
  body?: { data?: string };
  parts?: GmailPart[];
}

export async function fetchMessage(token: string, id: string): Promise<InboundEmail> {
  const res = await fetch(`${API}/messages/${encodeURIComponent(id)}?format=full`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!res.ok) throw new Error(`Gmail messages.get failed: ${res.status}`);
  const msg = await res.json() as { id: string; internalDate: string; payload: GmailPart };
  return toInboundEmail(msg);
}

/** Exported for tests. */
export function toInboundEmail(
  msg: { id: string; internalDate: string; payload: GmailPart },
): InboundEmail {
  const headers = msg.payload.headers ?? [];
  const all = (name: string) =>
    headers.filter((h) => h.name.toLowerCase() === name).map((h) => h.value);
  const one = (name: string) => all(name)[0] ?? "";

  let text = "";
  let html = "";
  const walk = (p: GmailPart) => {
    if (p.body?.data) {
      if (p.mimeType === "text/plain" && !text) text = decodeBase64Url(p.body.data);
      if (p.mimeType === "text/html" && !html) html = decodeBase64Url(p.body.data);
    }
    p.parts?.forEach(walk);
  };
  walk(msg.payload);

  return {
    providerMessageId: msg.id,
    recipients: [...all("delivered-to"), ...all("to"), ...all("cc")],
    from: one("from"),
    subject: one("subject"),
    text,
    html,
    receivedAt: new Date(Number(msg.internalDate)),
  };
}

export function decodeBase64Url(data: string): string {
  const b64 = data.replace(/-/g, "+").replace(/_/g, "/");
  const bin = atob(b64 + "=".repeat((4 - (b64.length % 4)) % 4));
  return new TextDecoder().decode(Uint8Array.from(bin, (c) => c.charCodeAt(0)));
}
