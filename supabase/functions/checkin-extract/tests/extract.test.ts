// checkin-extract: what is sent to Infomaniak, and that only what the menu offers comes back.
// The module reads its env at load, so each case imports a fresh instance (distinct query string).
import { JSON_OBJECT_FORMAT } from "../../_shared/json-format.ts"
import { assert, assertEquals } from "jsr:@std/assert@1"

type Captured = { url: string; body: Record<string, unknown> }

const MENU = {
  sliders: [
    { path: "energy.body", label: "Energy", words: ["Drained", "Low", "Steady", "Good", "Buzzing"] },
    { path: "mood.mood", label: "Mood", words: ["Low", "Down", "Okay", "Good", "Bright"] },
  ],
  modules: [
    { path: "energy.worst_dip", title: "When was the dip?", options: [{ key: "afternoon", label: "Afternoon" }, { key: "evening", label: "Evening" }] },
    { path: "gut.comfort.timing", title: "When?", single: true, options: [{ key: "after_meals", label: "After meals" }, { key: "evening", label: "Evening" }] },
  ],
}

async function run(tag: string, message: Record<string, unknown>, input: Record<string, unknown> = {}) {
  Deno.env.set("INFOMANIAK_AI_API_KEY", "ik")
  Deno.env.delete("SOVEREIGN_CHAT_MODEL")
  const mod = await import(`../extract.ts?case=${tag}`)
  const calls: Captured[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(input), body: JSON.parse(String(init?.body)) })
    return new Response(JSON.stringify({ choices: [{ message }] }), { status: 200 })
  }) as typeof fetch
  try {
    const result = await mod.extractFromNote({ note: "Exhausted by 3 pm, bloated after lunch.", locale: "en", menu: MENU, ...input })
    return { calls, result }
  } finally {
    globalThis.fetch = realFetch
  }
}

Deno.test("sovereign: Qwen 3.8 on Infomaniak, thinking off, one JSON object, the menu and the note in the message", async () => {
  const { calls, result } = await run("send", { content: JSON.stringify({ sliders: { "energy.body": 0 }, pills: {} }) })
  assertEquals(calls.length, 1)
  assert(calls[0].url.startsWith("https://api.infomaniak.com/2/ai/108797/openai/v1/"))
  assertEquals(calls[0].body.model, "Qwen/Qwen3.8-27B-FP8")
  assertEquals(calls[0].body.reasoning_effort, "none")
  assertEquals(calls[0].body.response_format, JSON_OBJECT_FORMAT)
  const user = String((calls[0].body.messages as { content: string }[])[1].content)
  assert(user.includes("energy.body · Energy: 0=Drained"))
  assert(user.includes("gut.comfort.timing · When? (one answer)"))
  assert(user.includes("Exhausted by 3 pm"))
  assertEquals(result.status, 200)
  assertEquals(result.body, { sliders: [{ path: "energy.body", index: 0 }], pills: [] })
})

Deno.test("drops paths and keys the menu does not offer, out-of-range indexes, and extra answers on a one-answer question", async () => {
  const { result } = await run("filter", {
    content: JSON.stringify({
      sliders: { "energy.body": 0, "mood.mood": 7, "sleep.refreshed": 2 },
      pills: { "energy.worst_dip": ["afternoon", "night"], "gut.comfort.timing": ["after_meals", "evening"], "made.up": ["x"] },
    }),
  })
  assertEquals(result.body, {
    sliders: [{ path: "energy.body", index: 0 }],
    pills: [{ path: "energy.worst_dip", keys: ["afternoon"] }, { path: "gut.comfort.timing", keys: ["after_meals"] }],
  })
})

Deno.test("reads the JSON out of `reasoning` when Qwen puts it there", async () => {
  const { result } = await run("reasoning", { content: "", reasoning: 'ok {"sliders":{"mood.mood":3},"pills":{}}' })
  assertEquals(result.body, { sliders: [{ path: "mood.mood", index: 3 }], pills: [] })
})

Deno.test("refuses an empty note and a malformed menu without calling the model", async () => {
  const empty = await run("empty", { content: "{}" }, { note: "  " })
  assertEquals(empty.result.status, 400)
  assertEquals(empty.calls.length, 0)
  const badMenu = await run("badmenu", { content: "{}" }, { menu: { sliders: [{ path: "a", label: "A", words: ["1", "2"] }], modules: [] } })
  assertEquals(badMenu.result.status, 400)
  assertEquals(badMenu.calls.length, 0)
})

Deno.test("unreadable model output is a 502, never a crash", async () => {
  const { result } = await run("garbage", { content: "not json" })
  assertEquals(result.status, 502)
})
