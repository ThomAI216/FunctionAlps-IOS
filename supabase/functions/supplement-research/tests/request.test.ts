// From the request to its answer: what may leave, the gates in their order, one search per product.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { fakeDb, withEnv, type World, world } from "../../food-day/tests/fixtures.ts"
import { isBarcode } from "../../supplement-identify/open.ts"
import { type Asked, cleanName, keyOf, readAsked } from "../query.ts"
import { dailyMax, runResearch } from "../research.ts"
import type { Bank } from "../work.ts"
import { ON } from "./fixtures.ts"

Deno.test("a name is a name: emails, phones, dates, long numbers, links and people are left out", () => {
  for (const [typed, kept] of [
    ["Burgerstein Magnesiumvital", "Burgerstein Magnesiumvital"], ["Omega-3 1000 mg", "Omega-3 1000 mg"], ["Dr. Jacob's Vitamin D3 K2", "Dr. Jacob's Vitamin D3 K2"], ["Vitamin B12 1000 µg", "Vitamin B12 1000 µg"],
    ["zinc anna.muster@example.org", "zinc"], ["zinc +41 79 123 45 67", "zinc"], ["zinc 756.1234.5678.97", "zinc"], ["zinc 12.03.1985", "zinc"], ["zinc https://x.example/anna", "zinc"],
    ["Magnesium pour ma mère qui dort mal", "Magnesium"], ["magnesium for my anxiety", "magnesium"], ["Magnesium gegen meine Migräne", "Magnesium"], ["MyProtein Creatine", "MyProtein Creatine"],
    ["I take magnesium every night", undefined], ["je cherche un magnésium", undefined], ["Frau Muster", undefined], ["Ich nehme Zink", undefined], ["Is it good? tell me", undefined],
    ["one two three four five six seven eight nine ten eleven twelve thirteen", undefined], ["0791234567", undefined], ["  ", undefined], [5, undefined],
  ] as const) assertEquals(cleanName(typed, 120), kept, String(typed))
  assertEquals(cleanName("x".repeat(300), 80)?.length, 80)
})

Deno.test("what is asked, and one key per product", () => {
  assertEquals(readAsked({ query: "Magnesiumvital", brand: "Burgerstein", barcode: "7610000000011", locale: "fr-CH", patient: "p1", lines: ["Anna"] }), { name: "Magnesiumvital", brand: "Burgerstein", barcode: "7610000000011", locale: "fr" })
  assertEquals(readAsked({ query: "7610 0000 00011" }), { barcode: "7610000000011", locale: "en" })
  for (const nothing of [null, [], "x", {}, { brand: "Burgerstein" }, { query: "anna@example.org" }, { barcode: "12ab" }]) assertEquals(readAsked(nothing), null)
  assertEquals([isBarcode("7610000000011"), isBarcode("7610000000017"), isBarcode("036000291452"), isBarcode("0791234567")], [true, false, true, false])
  const key = (a: Partial<Asked>) => keyOf({ locale: "en", ...a })
  assertEquals(key({ name: "Créatine  MONOHYDRATE", brand: "Sponser" }), "sponser creatine monohydrate")
  assertEquals(key({ name: "Sponser Créatine Monohydrate", brand: "Sponser" }), key({ name: "créatine-monohydrate", brand: "sponser" }))
  assertEquals([key({ barcode: "033674156151" }), key({ barcode: "0033674156151", name: "x" })], ["0033674156151", "0033674156151"])
})

type Started = Record<string, unknown> | null
async function ask(body: unknown, more: { world?: Partial<World>; env?: Record<string, string | undefined>; start?: Started } = {}) {
  const { db, log } = fakeDb(world(more.world)), sent: Record<string, unknown>[] = [], worked: unknown[] = [], waiting: Promise<void>[] = []
  const bank: Bank = {
    rpc: (name, args) => { log.push(name); sent.push(args); return Promise.resolve({ data: more.start === undefined ? { id: "L1", status: "queued", created: true } : more.start, error: null }) },
    store: () => Promise.resolve(true),
  }
  let result = { status: 0, body: {} as unknown }
  await withEnv({ ...ON, FOOD_LIFE_AI_ENABLED: undefined, INFOMANIAK_AI_API_KEY: undefined, ...more.env }, async () => {
    result = await runResearch(body, db, { bank: () => bank, later: (w) => void waiting.push(w), work: (id, asked) => { worked.push([id, asked]); return Promise.resolve() } })
  })
  return { ...result, log, sent, worked, waiting }
}
const BODY = { query: "Magnesiumvital", brand: "Burgerstein", locale: "fr" }

Deno.test("202 at once, the work behind it, and nothing about the member in either", async () => {
  const r = await ask(BODY)
  assertEquals([r.status, r.body, r.waiting.length], [202, { id: "L1", status: "queued" }, 1])
  assertEquals(r.sent, [{ p_key: "burgerstein magnesiumvital", p_query: "Magnesiumvital", p_brand: "Burgerstein", p_barcode: null, p_locale: "fr", p_max: 40 }])
  assertEquals(r.worked, [["L1", { name: "Magnesiumvital", brand: "Burgerstein", locale: "fr" }]])
  assert(!JSON.stringify([r.sent, r.worked]).includes("p1"))
  // The food pages' switch and key are not this one's.
  assertEquals(r.log.filter((l) => l.startsWith("member_ai_take")), ["member_ai_take:supplement_web"])
})

Deno.test("already searched, or found lately: the same lookup, no second search", async () => {
  for (const status of ["searching", "done"]) {
    const r = await ask(BODY, { start: { id: "L0", status, created: false } })
    assertEquals([r.status, r.body, r.worked.length], [202, { id: "L0", status }, 0])
  }
})

Deno.test("off is off: refused before anything is read or counted", async () => {
  for (const env of [{ SUPPLEMENT_RESEARCH_ENABLED: undefined }, { SUPPLEMENT_RESEARCH_ENABLED: "1" }, { ANTHROPIC_API_KEY: undefined }]) {
    const r = await ask(BODY, { env })
    assertEquals([r.status, r.body, r.log, r.sent], [503, { error: "unavailable" }, [], []] as unknown[])
  }
})

Deno.test("the refusals, and none of them starts anything", async () => {
  const off = { tables: { nb_patient_app_profiles: [{ patient_id: "p1", ai_processing_opted_out_at: "2026-01-01" }] } }
  for (const [body, given, status, error] of [
    [{ query: "I take zinc" }, {}, 400, "bad_request"], [BODY, { patient: null }, 403, "no_member"], [BODY, { consents: [] }, 403, "consent_required"], [BODY, off, 403, "ai_off"], [BODY, { take: false }, 429, "daily_limit"],
  ] as [unknown, Partial<World>, number, string][]) {
    const r = await ask(body, { world: given })
    assertEquals([r.status, r.body, r.sent.length, r.worked.length], [status, { error }, 0, 0])
  }
  const full = await ask(BODY, { start: { status: "daily_limit" } })
  assertEquals([full.status, full.body, full.worked.length], [429, { error: "daily_limit" }, 0])
  for (const start of [null, { id: 5, status: "queued" }, { id: "L1", status: "odd" }]) {
    let failed = false
    await ask(BODY, { start }).catch(() => { failed = true })
    assert(failed, "an answer we do not know is an error, never a lookup")
  }
})

Deno.test("the maximum for everyone", async () => {
  for (const [given, most] of [[undefined, 40], ["12", 12], ["0", 0], ["-1", 40], ["lots", 40]] as const) await withEnv({ SUPPLEMENT_RESEARCH_DAILY_MAX: given }, () => { assertEquals(dailyMax(), most); return Promise.resolve() })
})
