// analyze-meal from the outside: who may use the model on our key, how much one request may carry, and which addresses the provider is told to fetch.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { load, member, NOT_COUNTED_YET, OWN } from "../../tests/door.ts"
import { MEAL_LIMITS, ownStorageUrl } from "../meal-bounds.ts"

const ask = await load("../../analyze-meal/index.ts")
// Nothing on the plate: the pricing (its own tests) is not run.
const model = { status: 200, text: JSON.stringify({ dish_name: "Empty", items: [], confidence: 0.9, coverage: "full" }) }
const writes = (own: string[]) => own.filter((c) => c.startsWith("PATCH"))

Deno.test("no login, or a token that is nobody's: 401 and no provider call", async () => {
  for (const world of [null, member({ user: null, model })]) {
    for (const body of [{ description: "eggs" }, { imageBase64: "AAAA" }, { mealLogId: "m1", reanalyze: true }]) {
      const r = await ask(body, world)
      assertEquals([r.status, r.paid.length], [401, 0])
    }
  }
})

Deno.test("a member, as the old app asks (no mealLogId): the same answer, no meal row touched", async () => {
  // The member's own words go to the Swiss model; a photo alone or a list of foods may go to OpenAI.
  const swiss = "api.infomaniak.com", openai = "api.openai.com"
  for (const [body, host] of [[{ description: "eggs" }, swiss], [{ imageBase64: "AAAA", description: "eggs" }, swiss], [{ imageBase64s: ["AAAA", "BBBB"] }, openai], [{ items: [{ name: "egg", grams: 50 }] }, openai]] as const) {
    const r = await ask(body, member({ model }))
    assertEquals([r.status, r.paid.map((p) => p.host), writes(r.own)], [200, [host], []])
    assertEquals(Object.keys(r.body).sort(), ["confidence", "coverage", "coverage_note", "dish_name", "duplicates_dropped", "items", "micros", "model", "scores", "totals"])
    assertEquals(r.own.filter((c) => c.includes("member_ai_take")), ["POST /rest/v1/rpc/member_ai_take meal"])
    assertEquals(r.paid[0].body[host === openai ? "max_completion_tokens" : "max_tokens"], 3000)
  }
})

Deno.test("a member with a meal row, as the Swift app asks: the row is claimed and written", async () => {
  const r = await ask({ mealLogId: "m1", description: "eggs", items: [{ name: "egg", grams: 50 }] }, member({ model }))
  assertEquals([r.status, r.paid.length, writes(r.own)[0]], [200, 1, "PATCH /rest/v1/nb_meal_logs identifying"])
})

Deno.test("a member with food on the plate: identified, priced from the database, the row driven to complete", async () => {
  // The Edge Runtime's own embedding model; the reference tables answer empty here, so the egg is priced as unknown.
  // deno-lint-ignore no-explicit-any
  ;(globalThis as any).Supabase = { ai: { Session: class { run() { return Promise.resolve(Array(384).fill(0)) } } } }
  const egg = { status: 200, text: JSON.stringify({ dish_name: "Egg", items: [{ name: "boiled egg", estimated_grams: 50, flags: ["protein"] }], confidence: 0.9, coverage: "full" }) }
  const r = await ask({ mealLogId: "m1", description: "an egg" }, member({ model: egg }))
  assertEquals([r.status, r.body.dish_name, r.body.items.length, r.body.items[0].name, r.paid.length], [200, "Egg", 1, "boiled egg", 1])
  assertEquals(writes(r.own).map((w) => w.split(" ").pop()), ["identifying", "pricing", "complete"])
})

Deno.test("too much in one request: 413, before the count and before the model", async () => {
  const big = "A".repeat(MEAL_LIMITS.imageChars + 1)
  for (const body of [{ description: "x".repeat(4001) }, { imageBase64: big }, { imageBase64s: ["AAAA", big] }, { imageBase64s: Array(9).fill("A".repeat(3_000_000)) }]) {
    const r = await ask(body, member({ model }))
    assertEquals([r.status, r.paid.length, r.own.some((c) => c.includes("member_ai_take"))], [413, 0, false])
  }
  // Four full-size photos of the old app still pass, and never more than four go on.
  const r = await ask({ imageBase64s: Array(6).fill("A".repeat(3_000_000)) }, member({ model }))
  // deno-lint-ignore no-explicit-any
  assertEquals([r.status, (r.paid[0].body.messages as any)[1].content.length], [200, 5])
})

Deno.test("names of stated foods are cut, and only strings are read", async () => {
  const r = await ask({ items: [{ name: "x".repeat(100_000), grams: 50, volume_measure: "y".repeat(100_000) }] }, member({ model }))
  assertEquals([r.status, JSON.stringify(r.paid[0].body).length < 12_000], [200, true])
  for (const body of [{ description: { a: 1 } }, { imageBase64s: "AAAA" }, { imageBase64s: [1] }, { mealLogId: 4 }, {}, "null", "not json"]) {
    const bad = await ask(body, member({ model }))
    assertEquals([bad.status, bad.paid.length], [400, 0])
  }
})

Deno.test("an address that is not in our storage: 400, and nobody fetches it", async () => {
  const path = "/storage/v1/object/sign/meal-images/u1/1.jpg?token=t", host = OWN.slice(8)
  for (const url of ["https://attacker.example/any.jpg", `http://${host}${path}`, `https://${host}.attacker.example${path}`, `https://${host}@attacker.example${path}`, `https://u:p@${host}${path}`,
    `${OWN}/functions/v1/x`, `${OWN}/storage/v1/object/../../../rest/v1/patients`, `${OWN}:8443${path}`, "https://169.254.169.254/latest", "data:image/png;base64,AAAA", "x"]) {
    const r = await ask({ imageUrl: url }, member({ model }))
    assertEquals([url, r.status, r.paid.length], [url, 400, 0])
  }
  const ours = await ask({ imageUrl: OWN + path }, member({ model }))
  assertEquals([ours.status, JSON.stringify(ours.paid[0].body).includes(OWN + path), ownStorageUrl(OWN + path)], [200, true, OWN + path])
})

Deno.test("the count: no = 429, and the row is settled so that the retry worker does not analyse it a minute later", async () => {
  const no = await ask({ mealLogId: "m1", description: "eggs" }, member({ model, take: false }))
  assertEquals([no.status, no.body, no.paid.length, writes(no.own)], [429, { error: "daily_limit" }, 0, ["PATCH /rest/v1/nb_meal_logs needs_input"]])
  const loose = await ask({ description: "eggs" }, member({ model, take: false }))
  assertEquals([loose.status, loose.paid.length, writes(loose.own)], [429, 0, []])
  const before = await ask({ description: "eggs" }, member({ model, take: NOT_COUNTED_YET }))
  assertEquals([before.status, before.paid.length], [200, 1])
  const down = await ask({ mealLogId: "m1", description: "eggs" }, member({ model, take: { status: 500, code: "XX000" } }))
  assertEquals([down.status, down.paid.length, writes(down.own)], [503, 0, []])
})

Deno.test("no word of the member, of the model or of the provider in the logs, nor in an error", async () => {
  for (const [body, model] of [
    ["SECRET words, not json", { status: 200, text: "{}" }],
    [{ description: "SECRET eggs" }, { status: 200, text: "SECRET words, not json" }],
    [{ description: "SECRET eggs" }, { status: 400, text: "the provider quotes SECRET eggs" }],
  ] as const) {
    const r = await ask(body, member({ model }))
    assert(r.status >= 400)
    assert(!r.logged.includes("SECRET") && !JSON.stringify(r.body).includes("SECRET"), r.logged)
  }
})
