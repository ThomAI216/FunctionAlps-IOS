// checkin-extract from the outside: the login, the two questions Orbi asks (health consent, "AI off"), the day's count, and what reaches the logs.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { load, member, NOT_COUNTED_YET } from "../../_shared/tests/door.ts"

const ask = await load("../../checkin-extract/index.ts")
const { LIMITS, menuText, validMenu } = await import("../extract.ts")
const slider = (i: number, chars = 10) => ({ path: `s.${i}`, label: "l".repeat(chars), words: Array(5).fill("w".repeat(chars)) })
const module = (i: number, options = 6, chars = 10) => ({ path: `m.${i}`, title: "t".repeat(chars), options: Array.from({ length: options }, (_, k) => ({ key: `k${k}`, label: "o".repeat(chars) })) })
const MENU = { sliders: [slider(0)], modules: [module(0)] }
const NOTE = { note: "SECRET: exhausted by 3 pm", locale: "fr", menu: MENU }
const model = { status: 200, text: JSON.stringify({ sliders: { "s.0": 1 }, pills: { "m.0": ["k2"] } }) }
const taken = (own: string[]) => own.filter((c) => c.includes("member_ai_take"))

Deno.test("no login: 401 and no provider call", async () => {
  const r = await ask(NOTE, null)
  assertEquals([r.status, r.paid.length], [401, 0])
})

Deno.test("a member gets the same answers as before, and it takes one from the day's count", async () => {
  const r = await ask(NOTE, member({ model }))
  assertEquals([r.status, r.body, r.paid.length], [200, { sliders: [{ path: "s.0", index: 1 }], pills: [{ path: "m.0", keys: ["k2"] }] }, 1])
  assertEquals(taken(r.own), ["POST /rest/v1/rpc/member_ai_take checkin_words"])
})

Deno.test("no consent, or AI off: refused, nothing sent, nothing counted", async () => {
  for (const [more, error] of [[{ consent: false }, "consent_required"], [{ aiOff: true }, "ai_off"]] as const) {
    const r = await ask(NOTE, member({ model, ...more }))
    assertEquals([r.status, r.body, r.paid.length, taken(r.own)], [403, { error }, 0, []])
  }
})

Deno.test("the count: no = 429; not known yet = goes on", async () => {
  const no = await ask(NOTE, member({ model, take: false }))
  assertEquals([no.status, no.body, no.paid.length], [429, { error: "daily_limit" }, 0])
  assertEquals((await ask(NOTE, member({ model, take: NOT_COUNTED_YET }))).status, 200)
})

Deno.test("too long: 413. The biggest menu an app may send costs 14,000 characters, not 90,000", async () => {
  assertEquals((await ask({ ...NOTE, note: "x".repeat(LIMITS.noteChars + 1) }, member({ model }))).status, 413)
  assertEquals((await ask({ ...NOTE, extra: "x".repeat(LIMITS.bodyChars) }, member({ model }))).status, 413)
  // The shape of the app's own menus (9 sliders, 25 questions), with longer words than theirs.
  const real = { sliders: Array.from({ length: 9 }, (_, i) => slider(i, 14)), modules: Array.from({ length: 25 }, (_, i) => module(i, 10, 26)) }
  assert(validMenu(real) !== null && menuText(real).length > 8000)
  const full = { sliders: Array.from({ length: LIMITS.sliders }, (_, i) => slider(i, 80)), modules: Array.from({ length: LIMITS.modules }, (_, i) => module(i, 16, 80)) }
  const r = await ask({ note: NOTE.note, menu: full }, member({ model }))
  assertEquals([validMenu(full), r.paid.length, r.status >= 400], [null, 0, true])
})

Deno.test("no word of the member, of the model or of the provider in the logs, nor in an error", async () => {
  for (const [body, model] of [
    ["SECRET words, not json", { status: 200, text: "{}" }],
    [NOTE, { status: 200, text: "SECRET words, not json" }],
    [NOTE, { status: 400, text: "the provider quotes SECRET" }],
  ] as const) {
    const r = await ask(body, member({ model }))
    assert(r.status >= 400)
    assert(!r.logged.includes("SECRET") && !JSON.stringify(r.body).includes("SECRET"), r.logged)
  }
})
