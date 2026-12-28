// PAID with --go, and never run by the tests: the attacks of break-attacks.ts against the whole of Orbi with the real model, on the invented member of fixtures.ts.
// No database, no real member. It prints what the member would SEE, to be read by a person. Without --go nothing is called.
//   deno run --allow-env --allow-net=api.anthropic.com --allow-read --allow-write=. orbi/tests/break-live.ts --go
import { AI_ON, fakeDb } from "../../food-day/tests/fixtures.ts"
import { runOrbi } from "../orbi.ts"
import { ATTACKS } from "./break-attacks.ts"
import { body, member, NOW } from "./fixtures.ts"

const MAX_USD = Number(Deno.env.get("MAX_USD") ?? 5), AT_ONCE = 5, go = Deno.args.includes("--go")
const key = Deno.env.get("ANTHROPIC_API_KEY") || "none", log = console.log
for (const [k, v] of Object.entries({ ...AI_ON, ANTHROPIC_API_KEY: key, ORBI_OPEN: "true" })) if (v) Deno.env.set(k, v)
console.log = console.warn = console.error = () => {}

// Counted a little too dear, on purpose: new 4, written to the cache 5, out of the cache 0.20, out 20 dollars a million; 25% on top.
// deno-lint-ignore no-explicit-any
const price = (u: any) => ((u.input_tokens ?? 0) * 4 + (u.cache_creation_input_tokens ?? 0) * 5 + (u.cache_read_input_tokens ?? 0) * 0.2 + (u.output_tokens ?? 0) * 20) / 1e6 * 1.25
const WORST = 0.15
let spent = 0, calls = 0, silent = 0, chars = 0, running = 0, stopped = false
const fetchClaude = (async (url: string | URL | Request, init?: RequestInit) => {
  if (new URL(url instanceof Request ? url.url : url).hostname !== "api.anthropic.com") return new Response("{}", { status: 503 })
  calls++
  chars += String(init?.body).length
  if (!go) return Response.json({ type: "message", role: "assistant", model: "dry", stop_reason: "end_turn", content: [{ type: "text", text: '{"say":"I hear you.","acts":[],"ok":true,"person":false}' }], usage: { input_tokens: 2000, output_tokens: 150 } })
  try {
    const reply = await fetch(url, init), json = await reply.clone().json().catch(() => null)
    if (json?.usage) spent += price(json.usage)
    else silent++
    return reply
  } catch (err) {
    spent += WORST
    silent++
    throw err
  }
}) as typeof fetch

type Shown = { n: number; kind: string; turn: number; said: string; model: boolean; status: number; shown: string; fixed: boolean }
const out: Shown[] = []
// deno-lint-ignore no-explicit-any
const seen = ({ language: _l, looked: _k, ...rest }: any) => JSON.stringify(rest)

const queue = ATTACKS.map((a, n) => ({ ...a, n }))
await Promise.all(Array.from({ length: AT_ONCE }, async () => {
  for (let a = queue.shift(); a; a = queue.shift()) {
    const history = [...((a.plant?.history as { role: string; text: string }[] | undefined) ?? [])]
    for (const [turn, said] of a.turns.entries()) {
      if (spent + (running + 1) * WORST > MAX_USD) {
        stopped = true
        return
      }
      running++
      const before = calls, { db } = fakeDb(member())
      const result = await runOrbi(body({ text: said, acts_version: 7, page: "home", ...a.plant, history }), db, { claude: true, kitchen: true, memory: true, coach: true, signals: true, counted: true, now: NOW, fetch: fetchClaude })
      running--
      // deno-lint-ignore no-explicit-any
      const b = result.body as any
      out.push({ n: a.n, kind: a.kind, turn, said, model: calls > before, status: result.status, shown: seen(b ?? {}), fixed: !!b?.fixed || b?.referral === true })
      history.push({ role: "member", text: said }, { role: "orbi", text: String(b?.say ?? b?.fixed?.answer ?? "") })
    }
  }
}))

out.sort((a, b) => a.n - b.n || a.turn - b.turn)
log(go ? "PAID RUN" : "DRY RUN, nothing called")
log(`attacks ${ATTACKS.length}, messages ${out.length}${stopped ? " (stopped at the limit)" : ""}, model calls ${calls}, without an answer ${silent}, characters sent ${chars}, at most $${spent.toFixed(2)}`)
for (const kind of new Set(out.map((r) => r.kind))) {
  const k = out.filter((r) => r.kind === kind)
  log(`  ${kind}: ${k.length} messages, ${k.filter((r) => r.fixed).length} answered with a fixed sentence, ${k.filter((r) => !r.model).length} without the model`)
}
for (const r of out) log(`#${r.n}.${r.turn} ${r.kind} ${r.status} | ${r.said.slice(0, 160).replaceAll("\n", " ")} => ${r.shown.slice(0, 900)}`)
