// retry-meal-analysis: the rows are written by members and the worker reads with the service role. Whose photo may be opened, and how many meals of one
// member are analysed. The real index.ts, on a network that never leaves the test.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { load, member } from "../../tests/door.ts"
import { DUE_ROWS, fairShare, MEALS_A_DAY, MEALS_A_RUN, ownPhotoPath } from "../worker-guard.ts"

Deno.env.set("REPORT_SECRET", "s3cret")
const run = await load("../../retry-meal-analysis/index.ts")

const LOGIN = "11111111-1111-4111-8111-111111111111", PATIENT = "22222222-2222-4222-8222-222222222222", OTHER = "33333333-3333-4333-8333-333333333333"
const model = { status: 200, text: JSON.stringify({ dish_name: "Empty", items: [], confidence: 0.9, coverage: "full" }) }
type Row = Record<string, unknown> & { id: string; patient_id: string }
const row = (id: string, more: Partial<Row> = {}): Row => ({
  id, patient_id: PATIENT, name: null, source: "photo", photo_url: `${LOGIN}/1766900000000.jpg`, photo_urls: null, logged_at: "2026-12-28T08:00:00Z", analysis_status: "queued", analysis_attempts: 0, ...more,
})

/** One run of the worker over these rows. `today`: how many meals the count finds; `broken`: the table that cannot be read. */
async function tick(rows: Row[], more: { today?: number; broken?: string; login?: string | null } = {}) {
  const settled: Record<string, unknown> = {}
  const json = (d: unknown, headers: Record<string, string> = {}) => new Response(JSON.stringify(d), { status: 200, headers: { "content-type": "application/json", ...headers } })
  const r = await run({}, member({ model, answer: (method, url, body) => {
    const table = url.pathname.replace("/rest/v1/", ""), q = url.searchParams
    if (url.pathname.startsWith("/storage/")) return new Response(new Uint8Array([1, 2, 3]), { status: 200, headers: { "content-type": "image/jpeg" } })
    if (more.broken === table && (table === "patients" || method === "HEAD")) return new Response(method === "HEAD" ? null : "{}", { status: 500 })
    if (table === "patients") return json([{ auth_user_id: more.login === undefined ? LOGIN : more.login }])
    if (table !== "nb_meal_logs") return undefined
    if (method === "HEAD") return new Response(null, { status: 200, headers: { "content-range": `*/${more.today ?? 0}` } })
    if (method === "PATCH") {
      const id = q.get("id")!.slice(3)
      settled[id] = body.analysis_status === "needs_input" ? String(body.analysis_last_error).split(":")[0] : body.analysis_status
      return json([{ id }])
    }
    // The second read asks for the picked rows by id, under the same condition as the first.
    if (!q.get("or")?.includes("analysis_status.eq.queued")) return undefined
    const ids = q.get("id")
    return json(ids ? rows.filter((x) => ids.includes(x.id)) : rows.slice(0, Number(q.get("limit"))).map(({ id, patient_id }) => ({ id, patient_id })))
  } }), { "x-report-secret": "s3cret" })
  return { ...r, settled, opened: r.own.filter((c) => c.includes("/storage/")) }
}

Deno.test("only the owner's own folder: login id, or patient id for the first app's photos", () => {
  const owners = [LOGIN, PATIENT]
  for (const p of [`${LOGIN}/1766900000000.jpg`, `${PATIENT}/1766900000000.jpg`, `${LOGIN}/1766900000000-2.jpeg`, `${LOGIN}/2026/a.jpg`]) assert(ownPhotoPath(p, owners), p)
  for (const p of [
    `${OTHER}/1.jpg`, `${LOGIN}/../${OTHER}/1.jpg`, `${LOGIN}/..%2f${OTHER}/1.jpg`, `${LOGIN}%2F1.jpg`, `${LOGIN}/%2e%2e/${OTHER}/1.jpg`, `${LOGIN}\\..\\${OTHER}\\1.jpg`, `/${LOGIN}/1.jpg`, `${LOGIN}//1.jpg`,
    `../member-records/${LOGIN}/1.jpg`, `meal-images/${LOGIN}/1.jpg`, `https://own.example/storage/v1/object/public/meal-images/${LOGIN}/1.jpg`, `file:///${LOGIN}/1.jpg`, `${LOGIN}`, `${LOGIN}/`, `${LOGIN}x/1.jpg`,
    `${LOGIN}/1.jpg?download=../x`, `${LOGIN}/1.jpg\n`, `${LOGIN}/a..b.jpg`, `${LOGIN}/${"a".repeat(300)}`, "",
  ]) assert(!ownPhotoPath(p, owners), p)
  assert(!ownPhotoPath("null/1.jpg", [null, undefined]) && !ownPhotoPath("/1.jpg", [""]))
})

Deno.test("the worker analyses the member's own photos, new and old folder, and words", async () => {
  const r = await tick([row("m1"), row("m2", { photo_url: `${PATIENT}/1.jpg` }), row("m3", { photo_url: null, source: "text", name: "two eggs" })])
  assertEquals([r.status, r.opened.length, r.paid.length], [200, 2, 3])
  assertEquals(r.settled, { m1: "NO_FOOD_IDENTIFIED", m2: "NO_FOOD_IDENTIFIED", m3: "NO_FOOD_IDENTIFIED" })
  // A member whose login is not linked: the patient id still opens their folder, and words need none.
  assertEquals((await tick([row("m2", { photo_url: `${PATIENT}/1.jpg` })], { login: null })).paid.length, 1)
})

Deno.test("somebody else's photo: the member is asked, nothing is opened or analysed, no path in the log", async () => {
  for (const photo of [{ photo_url: `${OTHER}/1.jpg` }, { photo_url: `${LOGIN}/1.jpg`, photo_urls: [`${LOGIN}/1.jpg`, `${OTHER}/1.jpg`] }, { photo_url: `${LOGIN}/../${OTHER}/1.jpg` }, { photo_url: `https://x.example/${OTHER}/1.jpg` }]) {
    const r = await tick([row("m1", { ...photo, name: "eggs" })])
    assertEquals([r.settled, r.opened, r.paid.length], [{ m1: "PHOTO_REFUSED" }, [], 0])
    assert(r.logged.includes("PHOTO_REFUSED") && !r.logged.includes(OTHER) && !r.logged.includes(".jpg"), r.logged)
  }
})

Deno.test("one member: three meals a run and sixty a day; the others do not wait behind them", async () => {
  const flood = Array.from({ length: 400 }, (_, i) => row(`flood${i}`))
  const r = await tick([...flood, row("other", { patient_id: OTHER, photo_url: `${OTHER}/1.jpg` })])
  assertEquals([Object.keys(r.settled), r.paid.length], [["flood0", "flood1", "flood2", "other"], MEALS_A_RUN + 1])
  assertEquals((await tick([row("m1")], { today: MEALS_A_DAY - 1 })).paid.length, 1)
  const full = await tick([row("m1"), row("m2", { photo_url: null, source: "text", name: "two eggs" })], { today: MEALS_A_DAY })
  assertEquals([full.settled, full.opened, full.paid.length], [{ m1: "DAILY_LIMIT", m2: "DAILY_LIMIT" }, [], 0])
  assertEquals(full.own.filter((c) => c.startsWith("HEAD")).length, 1)
})

Deno.test("the owner or the count cannot be read: the row waits for the next run, untouched", async () => {
  for (const broken of ["patients", "nb_meal_logs"]) {
    const r = await tick([row("m1")], { broken })
    assertEquals([broken, r.status, r.settled, r.opened, r.paid.length], [broken, 200, {}, [], 0])
  }
})

Deno.test("no secret, or a wrong one: 401 and nothing read", async () => {
  for (const headers of [{}, { "x-report-secret": "s3creT" }] as Record<string, string>[]) {
    const r = await run({}, member({ model }), headers)
    assertEquals([r.status, r.own, r.paid.length], [401, [], 0])
  }
})

Deno.test("fairShare keeps the order, and a full run is still twenty rows", () => {
  const rows = Array.from({ length: DUE_ROWS }, (_, i) => ({ id: i, patient_id: `p${i % 10}` }))
  assertEquals(fairShare(rows, 20).map((r) => r.id), Array.from({ length: 20 }, (_, i) => i))
  assertEquals(fairShare(rows.filter((r) => r.patient_id === "p1"), 20).length, MEALS_A_RUN)
})
