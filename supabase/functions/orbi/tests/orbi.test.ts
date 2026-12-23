// orbi: who may use it, what is stopped before the model, and that no act passes with a value the phone did not offer.
import assert from "node:assert/strict"
import { AI_ON, fakeDb, withEnv, type World, world } from "../../food-day/tests/fixtures.ts"
import { readActs, readSay, runOrbi, validInput } from "../orbi.ts"

const ME = "11111111-1111-4111-8111-111111111111"
const menu = { sliders: [{ path: "feeling.energy", label: "Energy", words: ["Very low", "Low", "Okay", "Good", "High"] }], modules: [{ path: "sleep.wakes", title: "Woke up", single: true, options: [{ key: "once", label: "Once" }, { key: "often", label: "Often" }] }] }
const body = (more: Record<string, unknown> = {}) => ({
  text: "I had eggs and a coffee, then a small workout", locale: "en", time_zone: "Europe/Zurich", page: "home", menu, history: [],
  drinks: [{ id: "espresso", name: "Espresso" }], actions: [{ id: "a1", name: "Walk after lunch" }], supplements: [{ id: "s1", name: "Magnesium" }],
  recent: [{ ref: "w1", type: "workout", about: "Strength, 30 min" }], ...more,
})
const acts = (raw: unknown) => readActs(raw, validInput(body())!)

async function run(input: Record<string, unknown>, answer: unknown, userId = ME, more: Partial<World> = {}) {
  const { db } = fakeDb(world(more)), sent: string[] = []
  const send = ((_url: string, init: RequestInit) => {
    sent.push(String(init.body))
    return Promise.resolve(new Response(JSON.stringify({ id: "m", type: "message", role: "assistant", model: "x", content: [{ type: "text", text: JSON.stringify(answer) }], stop_reason: "end_turn", usage: { input_tokens: 1, output_tokens: 1 } }), { status: 200, headers: { "content-type": "application/json" } }))
  }) as typeof fetch
  let result = { status: 0, body: {} as unknown }
  await withEnv({ ...AI_ON, ANTHROPIC_API_KEY: "k", ORBI_ANTHROPIC_USER_IDS: ME }, async () => { result = await runOrbi(body(input), db, { userId, fetch: send }) })
  // deno-lint-ignore no-explicit-any
  return { status: result.status, body: result.body as any, sent }
}

Deno.test("several things in one breath become several acts", async () => {
  const { status, body, sent } = await run({}, { say: "Noted.", ask: "How hard was it?", acts: [
    { type: "meal", slot: "breakfast", words: "eggs" }, { type: "drink", id: "espresso", count: 1 }, { type: "workout", kind: "strength", minutes: 20 },
  ] })
  assert.equal(status, 200)
  assert.deepEqual(body.acts, [{ type: "meal", slot: "breakfast", words: "eggs" }, { type: "drink", id: "espresso", count: 1 }, { type: "workout", kind: "strength", minutes: 20 }])
  assert.deepEqual([body.say, body.ask, body.fixed, sent.length], ["Noted.", "How hard was it?", null, 1])
})

Deno.test("only the listed account; consent and AI off still count for it", async () => {
  const other = await run({}, {}, "22222222-2222-4222-8222-222222222222")
  assert.deepEqual([other.status, other.sent.length], [503, 0])
})

Deno.test("words that need a person never reach the model", async () => {
  for (const text of ["I have chest pain", "j'ai une douleur dans la poitrine", "I want to kill myself"]) {
    const { body, sent } = await run({ text }, { acts: [{ type: "note", words: "x" }] })
    assert.deepEqual([body.acts, sent.length], [[], 0], text)
    assert.ok(body.fixed.answer.length > 20)
  }
})

Deno.test("an act with something the phone did not offer is dropped", () => {
  assert.deepEqual(acts([
    { type: "drink", id: "vodka" }, { type: "supplement", ids: ["s9"] }, { type: "action", ids: ["nope"] }, { type: "delete", id: "a1" }, { type: "open", page: "admin" },
    { type: "checkin", sliders: { "feeling.energy": 9, "labs.iron": 2 }, pills: { "sleep.wakes": ["never"] } }, { type: "meal", slot: "lunch" }, null, "meal",
  ]), [])
  assert.deepEqual(acts("nothing"), [])
})

Deno.test("values are read, not trusted; a list in the check-in keeps its paths as values", () => {
  assert.deepEqual(acts([
    { type: "workout", kind: "strength", minutes: 9000, effort: "brutal", at: "7 pm" },
    { type: "checkin", sliders: { "feeling.energy": 3 }, pills: { "sleep.wakes": ["once", "often"] } },
    { type: "supplement", ids: ["s1", "s1"] }, { type: "action", ids: ["a1"] },
  ]), [
    { type: "workout", kind: "strength", at: "19:00" },
    { type: "checkin", day: "today", sliders: [{ path: "feeling.energy", index: 3 }], pills: [{ path: "sleep.wakes", keys: ["once"] }] },
    { type: "supplement", ids: ["s1"] }, { type: "action", ids: ["a1"] },
  ])
})

Deno.test("an answer to Orbi's question completes the act it was about, and never writes a second one", () => {
  assert.deepEqual(acts([{ type: "workout", ref: "w1", effort: "hard" }]), [{ type: "workout", ref: "w1", effort: "hard" }])
  assert.deepEqual(acts([{ type: "workout", ref: "zz", kind: "yoga" }, { type: "meal", ref: "w1", words: "eggs" }]), [])
})

Deno.test("Orbi's sentence: cut at a full stop", () => {
  assert.equal(readSay("Well done.", 50), "Well done.")
  assert.equal(readSay("Your strength session is noted. " + "And ".repeat(40), 60), "Your strength session is noted.")
  assert.equal(readSay(null, 50), null)
})
