// wearable-ingest: what the phone sends still arrives whole, the first sync and a year's absence included, and nobody fills the table with it.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { load, member } from "./door.ts"

const ingest = await load("../../wearable-ingest/index.ts")
const day = (i: number) => new Date(Date.UTC(2026, 0, 1) + i * 86_400_000).toISOString().slice(0, 10)
/** The Swift app's rows for so many days: 26 daily ones a day and two workouts, every field filled. */
const phone = (days: number) => ({
  daily: Array.from({ length: days * 26 }, (_, i) => ({
    day: day(Math.floor(i / 26)), data_type_name: `ThryveMainSleepAwakeAfterWakeup${i % 26}`, data_type_id: 2300 + (i % 26), data_source_id: 1000001, value: 12345.67, value_type: "DOUBLE", timezone_offset: 120,
    recorded_at: "2026-01-01T00:00:00Z", source_record_id: "11111111-1111-4111-8111-111111111111", source_device_id: "com.apple.health.11111111-1111-4111-8111-111111111111",
  })),
  epoch: Array.from({ length: days * 2 }, (_, i) => ({
    start_ts: `${day(Math.floor(i / 2))}T0${i % 2}:00:00Z`, end_ts: `${day(Math.floor(i / 2))}T0${i % 2}:45:00Z`, data_type_name: "workout", data_type_id: 0, data_source_id: 1000001, value: 45, value_text: "Traditional strength training",
    value_type: "DOUBLE", timezone_offset: 120, details: { duration_min: 45, energy_kcal: 300, distance_m: 5000 }, source_record_id: "11111111-1111-4111-8111-111111111111", source_device_id: "com.apple.health",
  })),
  connection: "connected",
})

async function send(body: unknown, today = 0) {
  const kept = { raw: [] as Record<string, unknown>[], daily: 0, epoch: 0, biggest: 0 }
  const json = (d: unknown, status = 200) => new Response(JSON.stringify(d), { status, headers: { "content-type": "application/json" } })
  const r = await ingest(body, member({ answer: (method, url, sent) => {
    const table = url.pathname.replace("/rest/v1/", "")
    if (table === "patients") return json([{ id: "p1" }])
    if (method === "HEAD") return new Response(null, { status: 200, headers: { "content-range": `*/${today}` } })
    if (table === "wearable_raw_events") { kept.raw.push(sent.payload as Record<string, unknown>); return json({ id: "raw1" }, 201) }
    if (table === "wearable_daily" || table === "wearable_epoch") {
      const n = (sent as unknown as unknown[]).length
      kept[table === "wearable_daily" ? "daily" : "epoch"] += n
      kept.biggest = Math.max(kept.biggest, n)
      return json([], 201)
    }
    return undefined
  } }))
  return { ...r, kept }
}

Deno.test("a first sync (30 days): every row written, the submission kept word for word", async () => {
  const body = phone(31), r = await send(body)
  assertEquals([r.status, r.kept.daily, r.kept.epoch, r.body.daily], [200, 806, 62, 806])
  assert(JSON.stringify(body).length < 1024 * 1024)
  assertEquals(r.kept.raw, [{ daily: body.daily, epoch: body.epoch }])
})

Deno.test("a phone back after a year and a half: every row written, in pieces, the submission not kept twice", async () => {
  const r = await send(phone(550))
  assertEquals([r.status, r.kept.daily, r.kept.epoch, r.kept.biggest], [200, 14_300, 1100, 1000])
  assertEquals(r.kept.raw, [{ not_kept: true, daily: 14_300, epoch: 1100 }])
})

Deno.test("beyond that: 413, and nothing written", async () => {
  for (const body of [{ epoch: Array(20_001).fill({ start_ts: "x", data_type_name: "y" }) }, { daily: [{ day: "2026-01-01", data_type_name: "x", value_text: "a".repeat(8 * 1024 * 1024) }] }]) {
    const r = await send(body)
    assertEquals([r.status, r.body, r.kept.raw.length, r.kept.daily + r.kept.epoch], [413, { error: "too_large" }, 0, 0])
  }
})

Deno.test("many a day: the rows are still written, the copies stop at 200, the syncs at 1000", async () => {
  const busy = await send(phone(4), 200)
  assertEquals([busy.status, busy.kept.daily, busy.kept.raw], [200, 104, [{ not_kept: true, daily: 104, epoch: 8 }]])
  const flood = await send(phone(4), 1000)
  assertEquals([flood.status, flood.kept.daily, flood.kept.raw.length], [429, 0, 0])
})

Deno.test("a phone that only connects, bad JSON and null are answered as before; nobody signed in: 401", async () => {
  assertEquals((await send({ connection: "disconnected" })).status, 200)
  assertEquals([(await send("not json")).status, (await send("null")).status], [400, 400])
  assertEquals((await ingest(phone(1), null)).status, 401)
})
