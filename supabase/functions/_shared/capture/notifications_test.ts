// The notification texts here are INVENTED to exercise the rules; no real bank
// notification has been seen yet. Replace them with anonymized samples.

import { assertEquals, assertRejects, assertThrows } from "jsr:@std/assert@1";
import { parseNotifications } from "./notifications.ts";
import {
  type CaptureRecord,
  type CaptureStore,
  type NewCapturedTransaction,
  processNotification,
} from "./pipeline.ts";
import type { CapturedNotification } from "./types.ts";

const POSTED = new Date("2026-12-22T18:30:00Z");
const ID = "a".repeat(64);
const CONFIG = { utcOffsetMinutes: -360 };

class FakeStore implements CaptureStore {
  saved: CaptureRecord[] = [];
  txs: NewCapturedTransaction[] = [];
  userIdForAlias = () => Promise.resolve(null);
  alreadyProcessed = (source: string, id: string) =>
    Promise.resolve(this.saved.some((r) => r.source === source && r.providerMessageId === id));
  accountFor = () => Promise.resolve(null);
  kashHandles = () => Promise.resolve([]);
  recordTransaction(record: CaptureRecord, tx: NewCapturedTransaction) {
    this.saved.push(record);
    this.txs.push(tx);
    return Promise.resolve({ transactionId: "tx", merged: false });
  }
  saveCapture(record: CaptureRecord) {
    this.saved.push(record);
    return Promise.resolve();
  }
}

function notification(over: Partial<CapturedNotification> = {}): CapturedNotification {
  return {
    id: ID,
    app: "com.example.bank",
    institution: "BAC",
    title: "Compra aprobada",
    text: "Compra en FARMACIA por L 99.90 con tarjeta ****4321",
    postedAt: POSTED,
    ...over,
  };
}

Deno.test("a bank notification becomes a pending movement at the time it was posted", async () => {
  const store = new FakeStore();
  const r = await processNotification(notification(), "user-1", store, CONFIG);
  assertEquals(r.status, "parsed");
  assertEquals(store.txs[0].amountMinor, 9990);
  assertEquals(store.txs[0].merchant, "FARMACIA");
  assertEquals(store.txs[0].institution, "BAC");
  assertEquals(store.txs[0].occurredAt, POSTED);
  assertEquals(store.saved[0].providerMessageId, `user-1:${ID}`);

  const again = await processNotification(notification(), "user-1", store, CONFIG);
  assertEquals(again.status, "duplicate");
  assertEquals(store.txs.length, 1);
});

Deno.test("a date without time keeps the posting time; a full one is used", async () => {
  const store = new FakeStore();
  const at = async (id: string, text: string) => {
    await processNotification(notification({ id, text }), "u", store, CONFIG);
    return store.txs.at(-1)!.occurredAt;
  };
  assertEquals(await at("1", "Compra por L 10.00 el 22/12/2026"), POSTED);
  assertEquals(
    await at("2", "Compra por L 10.00 el 22/12/2026 09:15"),
    new Date("2026-12-22T15:15:00Z"),
  );
});

Deno.test("declined charges and the bank's Kash charge create nothing", async () => {
  const store = new FakeStore();
  const declined = notification({ id: "1", title: "Compra rechazada" });
  assertEquals((await processNotification(declined, "u", store, CONFIG)).status, "ignored");
  const kash = notification({ id: "2", text: "Cargo por L 500.00 KASH HN" });
  assertEquals((await processNotification(kash, "u", store, CONFIG)).status, "ignored");
  assertEquals(store.txs.length, 0);
});

Deno.test("Kash notifications are kept as samples, never guessed", async () => {
  const store = new FakeStore();
  let calls = 0;
  const fallback = {
    name: "llm",
    parse: () => {
      calls++;
      return null;
    },
  };
  const r = await processNotification(
    notification({ institution: "Kash", text: "Transferencia por L 500.00" }),
    "u",
    store,
    { ...CONFIG, fallback },
  );
  assertEquals(r.status, "unparsed");
  assertEquals(calls, 0);
  assertEquals(store.saved[0].bodyText, "Transferencia por L 500.00");
});

Deno.test("a storage failure is reported so the phone sends it again", async () => {
  const store = new FakeStore();
  store.recordTransaction = () => Promise.reject(new Error("db down"));
  await assertRejects(
    () => processNotification(notification(), "u", store, CONFIG),
    Error,
    "db down",
  );
  assertEquals(store.saved.length, 0);
});

Deno.test("payload validation drops bad items and rejects bad batches", () => {
  const ok = {
    id: ID,
    app: "com.example.bank",
    institution: "BAC",
    title: "",
    text: "x",
    posted_at: POSTED.toISOString(),
  };
  assertEquals(parseNotifications({ notifications: [ok] })[0].notification?.postedAt, POSTED);
  for (const bad of [{ institution: "WhatsApp" }, { posted_at: "ayer" }, { text: 1 }]) {
    assertEquals(parseNotifications({ notifications: [{ ...ok, ...bad }] })[0].notification, null);
  }
  assertThrows(() => parseNotifications({ notifications: [{ ...ok, id: "x" }] }));
  assertThrows(() => parseNotifications({ notifications: Array(51).fill(ok) }));
  assertThrows(() => parseNotifications(null));
});
