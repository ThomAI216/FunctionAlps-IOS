// wearable-vendor-webhook from the outside, on a network that never leaves the test: how much a delivery may carry, and what an unsigned Withings
// message can do (one short pull) and cannot (be stored, disconnect anybody, name a window of fifty years).
import { assert, assertEquals } from "jsr:@std/assert@1"
import { load, member } from "../../tests/door.ts"
import { classifyError, hmacSha256, readCapped, sha256Hex, WEBHOOK_BODY_BYTES } from "../core.ts"
import { adapters } from "../registry.ts"

const call = await load("../../wearable-vendor-webhook/index.ts")
const ago = (days: number) => new Date(Date.now() - days * 86_400_000).toISOString().slice(0, 10)
const unix = (days: number) => String(Math.floor(Date.now() / 1000) - days * 86_400)
type Seen = { status: number; writes: string[]; pulls: Record<string, unknown>[] }

async function deliver(vendor: string, body: string, more: { query?: string; meta?: Record<string, unknown>; status?: string; known?: boolean; headers?: Record<string, string> } = {}): Promise<Seen> {
  const writes: string[] = [], pulls: Record<string, unknown>[] = []
  const json = (d: unknown, status = 200) => new Response(JSON.stringify(d), { status, headers: { "content-type": "application/json" } })
  const r = await call(body, member({ answer: (method, url, sent) => {
    const table = url.pathname.replace("/rest/v1/", "")
    if (table === "rpc/wearable_queue_enqueue") { pulls.push(sent); return json("job") }
    if (method !== "GET") { writes.push(`${method} ${table} ${sent.status ?? ""}`.trim()); return json({ id: "raw1" }, 201) }
    if (table === "wearable_vendor_accounts") return json(more.known === false ? [] : [{ id: "acc1", patient_id: "p1", vendor, vendor_user_id: "12345", status: more.status ?? "connected", meta: more.meta ?? {} }])
    return undefined
  } }), more.headers, `wearable-vendor-webhook/${vendor}${more.query ?? ""}`)
  assert(!r.logged.includes("SECRET"), r.logged)
  return { status: r.status, writes, pulls }
}
const window = (p: Record<string, unknown>) => [String(p.p_window_start).slice(0, 10), String(p.p_window_end).slice(0, 10)]

Deno.test("Withings before anything is set up: today's account still gets its pull, and nothing else happens", async () => {
  Deno.env.delete("WITHINGS_WEBHOOK_TOKEN")
  const r = await deliver("withings", `userid=12345&appli=1&startdate=${unix(5)}&enddate=${unix(5)}&comment=SECRET`)
  assertEquals([r.status, r.writes, r.pulls.length, window(r.pulls[0])], [200, [], 1, [ago(5), ago(0)]])
})

Deno.test("an unsigned unlink disconnects nobody: it is one more pull", async () => {
  for (const body of ["userid=12345&appli=46&action=unlink", "userid=12345&appli=46&action=delete"]) {
    const r = await deliver("withings", body)
    assertEquals([r.status, r.writes, r.pulls.map(window)], [200, [], [[ago(3), ago(0)]]])
  }
})

Deno.test("an unsigned message cannot name fifty years, nor a day to come", async () => {
  assertEquals((await deliver("withings", `userid=12345&appli=44&startdate=0&enddate=${unix(0)}`)).pulls.map(window), [[ago(14), ago(0)]])
  assertEquals((await deliver("withings", "userid=12345&appli=16&date=2999-01-01")).pulls.map(window), [[ago(0), ago(0)]])
})

Deno.test("nobody we know, or an account that is not live: nothing stored, nothing queued", async () => {
  assertEquals(await deliver("withings", "userid=999&appli=1", { known: false }), { status: 200, writes: [], pulls: [] })
  assertEquals(await deliver("withings", "userid=12345&appli=1", { status: "disconnected" }), { status: 200, writes: [], pulls: [] })
})

Deno.test("with the secret set: right token → stored with a receipt and pulled, still no revocation; wrong → 401; the old address only until the account has moved", async () => {
  Deno.env.set("WITHINGS_WEBHOOK_TOKEN", "tok")
  try {
    const right = await deliver("withings", `userid=12345&appli=46&action=unlink&startdate=${unix(40)}&enddate=${unix(39)}`, { query: "?token=tok" })
    assertEquals([right.status, right.pulls.map(window)], [200, [[ago(40), ago(39)]]])
    assertEquals(right.writes, ["POST wearable_raw_events", "POST wearable_webhook_receipts", "PATCH wearable_vendor_accounts"])
    assertEquals(await deliver("withings", "userid=12345&appli=1", { query: "?token=tox" }), { status: 401, writes: [], pulls: [] })
    assertEquals(await deliver("withings", "userid=12345&appli=1", { query: "?token=" }), { status: 401, writes: [], pulls: [] })
    assertEquals((await deliver("withings", "userid=12345&appli=1")).pulls.length, 1)
    assertEquals(await deliver("withings", "userid=12345&appli=1", { meta: { notify_key: (await sha256Hex("tok")).slice(0, 12) } }), { status: 200, writes: [], pulls: [] })
  } finally { Deno.env.delete("WITHINGS_WEBHOOK_TOKEN") }
})

Deno.test("a body over the vendor's limit is 413, whoever sends it; nothing is asked or written", async () => {
  assertEquals(Object.values(adapters).map((a) => [a.key, a.maxBodyBytes ?? WEBHOOK_BODY_BYTES]).sort(), [
    ["garmin", 20 * 1024 * 1024], ["google", 1024 * 1024], ["oura", 65_536], ["polar", 65_536], ["suunto", 5 * 1024 * 1024], ["whoop", 65_536], ["withings", 16_384],
  ])
  for (const [vendor, bytes] of [["withings", 16_384], ["oura", 65_536], ["whoop", 65_536], ["polar", 65_536], ["google", 1024 * 1024]] as const) {
    const r = await deliver(vendor, "userid=12345&x=" + "a".repeat(bytes))
    assertEquals([vendor, r], [vendor, { status: 413, writes: [], pulls: [] }])
  }
  // Garmin's token is asked before its twenty megabytes are read.
  Deno.env.set("GARMIN_WEBHOOK_TOKEN", "g")
  assertEquals((await deliver("garmin", "a".repeat(1000))).status, 401)
  Deno.env.delete("GARMIN_WEBHOOK_TOKEN")
})

Deno.test("a signed vendor is as before: WHOOP's delivery is stored, receipted and pulled; about nobody it is not stored", async () => {
  Deno.env.set("WHOOP_CLIENT_ID", "c"); Deno.env.set("WHOOP_CLIENT_SECRET", "s")
  const body = JSON.stringify({ user_id: 12345, id: "x", type: "sleep.updated", trace_id: "t1" }), ts = String(Date.now())
  const headers = { "X-WHOOP-Signature-Timestamp": ts, "X-WHOOP-Signature": await hmacSha256("s", ts + body, "base64") }
  const r = await deliver("whoop", body, { headers })
  assertEquals([r.status, r.writes.slice(0, 2), r.pulls.length], [200, ["POST wearable_raw_events", "POST wearable_webhook_receipts"], 1])
  assertEquals(await deliver("whoop", body, { headers, known: false }), { status: 200, writes: [], pulls: [] })
})

Deno.test("readCapped: whole at the limit, null above it; a vendor that hangs is a network failure, tried again", async () => {
  const req = (n: number) => new Request("https://f/", { method: "POST", body: "a".repeat(n) })
  assertEquals([(await readCapped(req(100), 100))?.length, await readCapped(req(101), 100), (await readCapped(new Request("https://f/", { method: "POST" }), 100))?.length], [100, null, 0])
  const c = classifyError(new DOMException("Signal timed out.", "TimeoutError"), 1, 0)
  assertEquals([c.code, c.retry], ["network", true])
})
