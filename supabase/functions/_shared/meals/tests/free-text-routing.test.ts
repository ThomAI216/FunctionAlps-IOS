// With MEAL_AI_PROVIDER=openai, OpenAI may receive the meal photo and structured food names only.
// The member's own typed words go to the sovereign provider, on every path (interactive and retry).
import { assert, assertEquals } from "jsr:@std/assert@1"

Deno.env.set("MEAL_AI_PROVIDER", "openai")
Deno.env.set("OPENAI_API_KEY", "sk")
Deno.env.set("INFOMANIAK_AI_API_KEY", "ik")
const mod = await import("../meal-analysis.ts?free-text")

const CONTENT = JSON.stringify({ dish_name: "Porridge", items: [{ name: "oat porridge", estimated_grams: 250, flags: [] }], confidence: 0.8, coverage: "full" })

async function identify(input: Record<string, unknown>, status = 200) {
  const calls: { url: string; body: string }[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (url: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(url), body: String(init?.body) })
    const s = String(url).includes("openai.com") ? status : 200
    return new Response(JSON.stringify({ choices: [{ message: { content: CONTENT } }] }), { status: s })
  }) as typeof fetch
  try {
    return { result: await mod.identifyMeal(input), calls }
  } finally {
    globalThis.fetch = realFetch
  }
}

const WORDS = "my usual breakfast before the school run"

Deno.test("a typed description without stated items never goes to OpenAI", async () => {
  const { result, calls } = await identify({ description: WORDS })
  assert(calls.length >= 1)
  for (const c of calls) assert(!c.url.includes("openai.com"), `sent to ${c.url}`)
  assert(calls[0].url.startsWith("https://api.infomaniak.com/"))
  assert(calls[0].body.includes(WORDS))
  assertEquals(result.ok, true)
})

Deno.test("a photo with a typed description goes to the sovereign vision model", async () => {
  const { calls } = await identify({ imageBase64: "AAAA", description: WORDS })
  for (const c of calls) assert(!c.url.includes("openai.com"))
  assertEquals(JSON.parse(calls[0].body).model, "google/gemma-4-31B-it")
})

Deno.test("a photo alone still goes to OpenAI", async () => {
  const { calls } = await identify({ imageBase64: "AAAA" })
  assertEquals(calls[0].url, "https://api.openai.com/v1/chat/completions")
})

Deno.test("structured food names go to OpenAI, without the member's description", async () => {
  const { calls } = await identify({ description: WORDS, statedItems: [{ name: "oat porridge", grams: 250 }] })
  assertEquals(calls[0].url, "https://api.openai.com/v1/chat/completions")
  assert(calls[0].body.includes("oat porridge"))
  for (const c of calls.filter((c) => c.url.includes("openai.com"))) assert(!c.body.includes(WORDS))
})

Deno.test("an OpenAI 429 on a photo still falls back to Infomaniak, never the reverse", async () => {
  const { calls } = await identify({ imageBase64: "AAAA" }, 429)
  assert(calls[0].url.includes("openai.com"))
  assert(calls.some((c) => c.url.startsWith("https://api.infomaniak.com/")))
})
