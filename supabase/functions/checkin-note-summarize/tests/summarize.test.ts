// checkin-note-summarize: sovereign request, and only items quoting the note survive.
import { assert, assertEquals, assertRejects } from "jsr:@std/assert@1"

const NOTE = "Exhausted by 3 pm. J'étais ballonnée une heure après les pâtes. Walked 40 minutes after dinner, felt better."

async function load(tag: string) {
  Deno.env.set("INFOMANIAK_AI_API_KEY", "ik")
  Deno.env.delete("SOVEREIGN_CHAT_MODEL")
  return await import(`../summarize.ts?case=${tag}`)
}

async function withModel(message: Record<string, unknown>, fn: (calls: Record<string, unknown>[]) => Promise<void>, status = 200) {
  const calls: Record<string, unknown>[] = []
  const realFetch = globalThis.fetch
  globalThis.fetch = (async (input: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(input), ...JSON.parse(String(init?.body)) })
    return new Response(JSON.stringify({ choices: [{ message }] }), { status })
  }) as typeof fetch
  try {
    await fn(calls)
  } finally {
    globalThis.fetch = realFetch
  }
}

Deno.test("sovereign: Qwen 3.8 on Infomaniak, thinking off, JSON; only the note is sent", async () => {
  const mod = await load("send")
  await withModel({ content: '{"items":[],"language":"en"}' }, async (calls) => {
    const out = await mod.summarizeNote(NOTE)
    assertEquals(out, { items: [], language: "en" })
    assert(String(calls[0].url).startsWith("https://api.infomaniak.com/2/ai/108797/openai/v1/"))
    assertEquals(calls[0].model, "Qwen/Qwen3.8-27B-FP8")
    assertEquals(calls[0].reasoning_effort, "none")
    const user = String((calls[0].messages as { content: string }[])[1].content)
    assert(user.includes("Exhausted by 3 pm"))
  })
})

Deno.test("an item whose quote is not in the note is dropped (nothing invented reaches the care team)", async () => {
  const mod = await load("verify")
  const answer = {
    items: [
      { topic: "symptom", text: "Bloated an hour after pasta.", when: "after lunch", quote: "j’étais ballonnée une heure  après les pâtes" },
      { topic: "symptom", text: "Headache.", when: null, quote: "had a terrible headache" },
      { topic: "diagnosis", text: "IBS likely.", when: null, quote: "Exhausted by 3 pm" },
      { topic: "movement", text: "Walked 40 minutes after dinner.", when: "after dinner", quote: "Walked 40 minutes after dinner" },
    ],
    language: "fr",
  }
  await withModel({ content: JSON.stringify(answer) }, async () => {
    const out = await mod.summarizeNote(NOTE)
    assertEquals(out.items.map((i: { topic: string }) => i.topic), ["symptom", "movement"])
    assertEquals(out.items[0].when, "after lunch")
    assertEquals(out.language, "fr")
  })
})

Deno.test("quote matching ignores case, spacing and curly apostrophes, nothing more", async () => {
  const mod = await load("quote")
  assert(mod.quoteIsInNote("J’ÉTAIS ballonnée", NOTE))
  assert(!mod.quoteIsInNote("ballonnée deux heures", NOTE))
  assert(!mod.quoteIsInNote("ab", NOTE))
})

Deno.test("a provider error or unreadable output throws, so the sweep tries again next run", async () => {
  const mod = await load("errors")
  await withModel({ content: "not json" }, async () => {
    await assertRejects(() => mod.summarizeNote(NOTE))
  })
  await withModel({ content: "{}" }, async () => {
    await assertRejects(() => mod.summarizeNote(NOTE))
  }, 503)
})
