import { assertEquals } from "jsr:@std/assert@1"
import { askAnthropic, claudeFor, onAnthropic } from "../orbi-anthropic.ts"
import { askModel } from "../../food-day/ai.ts"

const ME = "11111111-1111-4111-8111-111111111111", OTHER = "22222222-2222-4222-8222-222222222222"
const NAMES = ["ANTHROPIC_API_KEY", "ORBI_ANTHROPIC_USER_IDS", "INFOMANIAK_AI_API_KEY", "ORBI_OPEN"]
async function withEnv(values: (string | undefined)[], run: () => Promise<void> | void) {
  const before = NAMES.map((n) => Deno.env.get(n))
  const put = (list: (string | undefined)[]) => NAMES.forEach((n, i) => list[i] === undefined ? Deno.env.delete(n) : Deno.env.set(n, list[i]!))
  put(values)
  try { await run() } finally { put(before) }
}
/** Answers as each provider does, and keeps where it was asked. */
function provider(sent: string[], anthropicStatus = 200, stop = "end_turn"): typeof fetch {
  return ((url: string | URL | Request) => {
    const to = String(url instanceof Request ? url.url : url)
    sent.push(new URL(to).hostname)
    const headers = { "content-type": "application/json" }
    if (to.includes("anthropic")) {
      const body = { id: "m", type: "message", role: "assistant", model: "x", content: [{ type: "text", text: '```json\n{"from":"anthropic"}\n```' }], stop_reason: stop, usage: { input_tokens: 1, output_tokens: 1 } }
      return Promise.resolve(new Response(JSON.stringify(anthropicStatus === 200 ? body : { type: "error", error: { type: "api_error", message: "no" } }), { status: anthropicStatus, headers }))
    }
    return Promise.resolve(new Response(JSON.stringify({ choices: [{ message: { content: '{"from":"infomaniak"}' } }] }), { status: 200, headers }))
  }) as typeof fetch
}
const ask = { name: "t", system: "s", user: "u", maxTokens: 10 }

Deno.test("only a listed account, and only with a key; an empty list is nobody", async () => {
  await withEnv(["k", ` ${ME.toUpperCase()} , `, "i"], () => assertEquals([onAnthropic(ME), onAnthropic(OTHER), onAnthropic(undefined), onAnthropic("")], [true, false, false, false]))
  await withEnv(["k", undefined, "i"], () => assertEquals(onAnthropic(ME), false))
  await withEnv(["k", "", "i"], () => assertEquals(onAnthropic(ME), false))
  await withEnv([undefined, ME, "i"], () => assertEquals(onAnthropic(ME), false))
})

Deno.test("a yes goes to Anthropic; a no, or nothing said, never does", async () => {
  await withEnv(["k", ME, "i"], async () => {
    const mine: string[] = [], theirs: string[] = [], unnamed: string[] = []
    assertEquals(await askModel(ask, { claude: true, fetch: provider(mine) }), { kind: "json", value: { from: "anthropic" } })
    assertEquals(await askModel(ask, { claude: false, fetch: provider(theirs) }), { kind: "json", value: { from: "infomaniak" } })
    await askModel(ask, { fetch: provider(unnamed) })
    assertEquals([mine, theirs, unnamed], [["api.anthropic.com"], ["api.infomaniak.com"], ["api.infomaniak.com"]])
  })
})

Deno.test("an error or a cut answer: the usual model answers", async () => {
  await withEnv(["k", ME, "i"], async () => {
    for (const [status, stop] of [[500, "end_turn"], [200, "max_tokens"], [200, "refusal"]] as const) {
      const sent: string[] = []
      assertEquals(await askModel(ask, { claude: true, fetch: provider(sent, status, stop) }), { kind: "json", value: { from: "infomaniak" } })
      assertEquals(sent, ["api.anthropic.com", "api.infomaniak.com"])
    }
  })
})

Deno.test("a history that begins with an answer is cut to the member's first words", async () => {
  await withEnv(["k", ME, "i"], async () => {
    let body = ""
    const send = ((url: string, init: RequestInit) => { body = String(init.body); return provider([])(url) }) as typeof fetch
    await askAnthropic({ name: "t", system: "s", messages: [{ role: "assistant", content: "a" }, { role: "user", content: "b" }], fetch: send })
    assertEquals(JSON.parse(body).messages, [{ role: "user", content: "b" }])
  })
})

Deno.test("a photo goes with the question, only with a yes", async () => {
  await withEnv(["k", ME, "i"], async () => {
    const bodies: string[] = [], hosts: string[] = []
    const send = ((url: string, init: RequestInit) => { bodies.push(String(init.body)); return provider(hosts)(url) }) as typeof fetch
    await askModel({ ...ask, image: "/9j/AAAA" }, { claude: true, fetch: send })
    await askModel({ ...ask, image: "/9j/AAAA" }, { claude: false, fetch: send })
    assertEquals(hosts, ["api.anthropic.com", "api.infomaniak.com"])
    assertEquals(JSON.parse(bodies[0]).messages[0].content, [{ type: "image", source: { type: "base64", media_type: "image/jpeg", data: "/9j/AAAA" } }, { type: "text", text: "u" }])
  })
})

Deno.test("claude: the owner's list, or the member's own yes once Orbi is open; anything unclear is a no", async () => {
  const asked: string[] = []
  const db = (data: unknown, error: unknown = null) => ({ rpc: (fn: string) => { asked.push(fn); return Promise.resolve({ data, error }) } })
  await withEnv(["k", ME, "i", "true"], async () => {
    assertEquals(await claudeFor(db(false), ME), true)
    assertEquals(asked, [])
    assertEquals(await claudeFor(db(true), OTHER), true)
    for (const no of [db(false), db(null), db("true"), db(true, { message: "x" }), { rpc: () => Promise.reject(new Error("down")) }, null]) assertEquals(await claudeFor(no, OTHER), false)
    assertEquals(await claudeFor(db(true), undefined), false)
    assertEquals(new Set(asked), new Set(["member_has_orbi_claude_consent"]))
  })
  await withEnv(["k", ME, "i", undefined], async () => assertEquals(await claudeFor(db(true), OTHER), false))
  await withEnv([undefined, ME, "i", "true"], async () => assertEquals(await claudeFor(db(true), OTHER), false))
})
