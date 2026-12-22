import { knownInstitution } from "./parsers/registry.ts";
import type { CapturedNotification } from "./types.ts";

export const MAX_NOTIFICATIONS = 50;

/**
 * Validates the app's payload. Throws when it is not a batch; a malformed
 * item comes back as null so it can be dropped without blocking the rest.
 */
export function parseNotifications(
  body: unknown,
): Array<{ id: string; notification: CapturedNotification | null }> {
  const list = (body as { notifications?: unknown } | null)?.notifications;
  if (!Array.isArray(list)) throw new Error("notifications must be an array");
  if (list.length > MAX_NOTIFICATIONS) throw new Error("too many notifications");
  return list.map((item) => {
    const id = (item as { id?: unknown } | null)?.id;
    if (typeof id !== "string" || !/^[0-9a-f]{64}$/.test(id)) throw new Error("invalid id");
    return { id, notification: parseOne(id, item as Record<string, unknown>) };
  });
}

function parseOne(id: string, o: Record<string, unknown>): CapturedNotification | null {
  const { app, institution, title, text, posted_at } = o;
  if (
    typeof app !== "string" || !/^[\w.]{1,200}$/.test(app) ||
    typeof institution !== "string" || !knownInstitution(institution) ||
    typeof title !== "string" || title.length > 1_000 ||
    typeof text !== "string" || text.length > 5_000 ||
    typeof posted_at !== "string"
  ) return null;
  const postedAt = new Date(posted_at);
  if (Number.isNaN(postedAt.getTime())) return null;
  return { id, app, institution, title, text, postedAt };
}
