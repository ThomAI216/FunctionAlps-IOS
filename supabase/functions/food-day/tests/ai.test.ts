// The model call shared by the talk and the menu: at most two calls, one budget, the first usable answer wins.
import assert from "node:assert/strict"
import { askModel, HEDGE_AFTER_MS, MODEL_BUDGET_MS, type Reply } from "../ai.ts"
import { AI_ON, fakeModel, HANGS, withEnv } from "./fixtures.ts"

const OK = '{"a":1}', JSON_REPLY: Reply = { kind: "json", value: { a: 1 } }

async function ask(replies: Parameters<typeof fakeModel>[0], times: { hedgeAfterMs?: number; budgetMs?: number } = {}) {
  const model = fakeModel(replies), lines: string[] = [], real = console.error
  let reply: Reply = { kind: "failed" }
  console.error = (...args: unknown[]) => void lines.push(args.join(" "))
  try {
    await withEnv(AI_ON, async () => { reply = await askModel({ name: "t", system: "s", user: "u", maxTokens: 10 }, { fetch: model.fetch, ...times }) })
  } finally {
    console.error = real
  }
  return { reply, calls: model.sent.length, aborted: model.aborted(), lines }
}

Deno.test("the clock: a second call after 9 s, everything inside 25 s", () => {
  assert.deepEqual([HEDGE_AFTER_MS, MODEL_BUDGET_MS], [9_000, 25_000])
})

Deno.test("an answer in time: one call", async () => {
  const { reply, calls } = await ask([OK])
  assert.deepEqual([reply, calls], [JSON_REPLY, 1])
})

Deno.test("silence: a second call beside the first; the loser is dropped without a word in the log", async () => {
  const { reply, calls, aborted, lines } = await ask([HANGS, OK], { hedgeAfterMs: 20 })
  assert.deepEqual([reply, calls, aborted, lines], [JSON_REPLY, 2, 1, []])
})

Deno.test("the slow first call may still win over a second that fails or is no JSON", async () => {
  for (const second of [500, "not json", "hang"]) {
    let calls = 0
    const send = ((_: unknown, init?: RequestInit) => {
      const n = ++calls, signal = init!.signal!
      return new Promise<Response>((resolve, reject) => {
        const answer = (body: string, status = 200) => resolve(new Response(status === 200 ? JSON.stringify({ choices: [{ message: { content: body } }] }) : "", { status }))
        const timer = n === 1 ? setTimeout(() => answer(OK), 60) : undefined
        signal.addEventListener("abort", () => { clearTimeout(timer); reject(signal.reason) })
        if (n === 2 && second !== "hang") typeof second === "number" ? answer("", second) : answer(second)
      })
    }) as typeof fetch
    const real = console.error
    console.error = () => {}
    try {
      await withEnv(AI_ON, async () => assert.deepEqual(await askModel({ name: "t", system: "s", user: "u", maxTokens: 10 }, { fetch: send, hedgeAfterMs: 15 }), JSON_REPLY))
    } finally {
      console.error = real
    }
    assert.equal(calls, 2)
  }
})

Deno.test("never a third call: both silent ends with the budget; a retry for JSON uses up the second", async () => {
  const silent = await ask([HANGS], { hedgeAfterMs: 15, budgetMs: 80 })
  assert.deepEqual([silent.reply.kind, silent.calls, silent.aborted], ["failed", 2, 2])
  const retried = await ask(["not json", HANGS, OK], { hedgeAfterMs: 15, budgetMs: 6_100 })
  assert.deepEqual([retried.reply.kind, retried.calls], ["failed", 2])
})

Deno.test("an error that comes back quickly is not asked again", async () => {
  const { reply, calls } = await ask([503, OK], { hedgeAfterMs: 15 })
  assert.deepEqual([reply.kind, calls], ["failed", 1])
})
