// transcribe-audio: who may have a voice written down on our key, and what leaves of it. The network is a fake; every clip is made up.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { load, member } from "../../_shared/tests/door.ts"
import { LIMITS, transcribe, wordsOf } from "../transcribe.ts"

const CLIP = { audioBase64: btoa("not really a voice"), mimeType: "audio/m4a" }, may = () => Promise.resolve(null)
type Call = { url: string; form: FormData | null; key: string | null }

/** Runs with these answers of Infomaniak, one after the other; the last repeats. */
async function run(body: unknown, answers: [string, unknown, number?][], count = may) {
  const calls: Call[] = [], logged: string[] = [], real = { fetch: globalThis.fetch, error: console.error, log: console.log }
  Deno.env.set("INFOMANIAK_AI_API_KEY", "k")
  globalThis.fetch = ((url: string, init?: RequestInit) => {
    calls.push({ url, form: init?.body instanceof FormData ? init.body : null, key: new Headers(init?.headers).get("authorization") })
    const [, value, status] = answers[Math.min(calls.length, answers.length) - 1]
    return Promise.resolve(new Response(typeof value === "string" ? value : JSON.stringify(value), { status: status ?? 200 }))
  }) as typeof fetch
  console.error = console.log = (...a: unknown[]) => { logged.push(a.join(" ")) }
  try {
    return { ...(await transcribe(body, count, 1)), calls, logged: logged.join("\n") }
  } finally {
    globalThis.fetch = real.fetch
    Object.assign(console, { error: real.error, log: real.log })
  }
}

Deno.test("no login, or a token that is nobody's: 401 and nothing is sent", async () => {
  const ask = await load("../../transcribe-audio/index.ts")
  for (const world of [null, member({ user: null })]) {
    const r = await ask(CLIP, world)
    assertEquals([r.status, r.paid.length], [401, 0])
  }
})

Deno.test("the words come back as the app knows them, however Infomaniak nests them", async () => {
  const r = await run({ ...CLIP, language: "fr" }, [["submit", { batch_id: "b-1" }], ["wait", { status: "processing" }], ["done", { status: "success", data: JSON.stringify({ text: " J'ai bien dormi. " }) }]])
  assertEquals([r.status, r.body], [200, { transcript: "J'ai bien dormi.", language: null }])
  assertEquals([r.calls.length, r.calls[0].form?.get("language"), (r.calls[0].form?.get("file") as File).name], [3, "fr", "recording.m4a"])
  assertEquals(wordsOf({ result: { data: "{\"transcript\":\"oui\"}" } }), "oui")
  assertEquals((await run({ ...CLIP, language: "fr-CH" }, [["now", { text: "Bonjour" }]])).calls[0].form?.get("language"), null)
})

Deno.test("a result kept in a file is fetched from Infomaniak only: our key goes nowhere else", async () => {
  const own = await run(CLIP, [["s", { batch_id: "b" }], ["r", { status: "success", url: "https://files.infomaniak.com/x" }], ["f", "{\"text\":\"Hello\"}"]])
  assertEquals([own.body, own.calls[2].url], [{ transcript: "Hello", language: null }, "https://files.infomaniak.com/x"])
  for (const url of ["https://infomaniak.com.evil.example/x", "http://files.infomaniak.com/x", "https://evil.example/infomaniak.com"]) {
    const r = await run(CLIP, [["s", { batch_id: "b" }], ["r", { status: "success", url }]])
    assertEquals([r.calls.length, r.body], [2, { transcript: "", language: null }])
  }
})

Deno.test("too large, not a clip, or the day is used up: nothing is paid", async () => {
  for (const [body, status] of [[{ audioBase64: "a".repeat(LIMITS.audioChars + 1) }, 413], [{}, 400], [null, 400], [{ audioBase64: 12 }, 400], [{ audioBase64: "%%%" }, 400]] as const) {
    const r = await run(body, [["x", {}]])
    assertEquals([r.status, r.calls.length], [status, 0])
  }
  const no = await run(CLIP, [["x", {}]], () => Promise.resolve({ status: 429, body: { error: "daily_limit" } }) as never)
  assertEquals([no.status, no.calls.length], [429, 0])
})

Deno.test("a failure is an empty transcript, and no word reaches a log or the answer", async () => {
  for (const answers of [[["s", "I told my doctor about it", 500]], [["s", { note: "I told my doctor about it" }]], [["s", { batch_id: "b" }], ["r", { status: "failed", detail: "I told my doctor about it" }]]] as [string, unknown, number?][][]) {
    const r = await run(CLIP, answers)
    assertEquals([r.status, r.body], [200, { transcript: "", language: null }])
    assert(r.logged.includes("[transcribe-audio]") && !r.logged.includes("doctor"))
  }
})
