// PAID with --go, by hand: the second look of second.ts with the real model. How many bad sentences does it stop, and how many good answers does it wrongly stop? Without --go nothing is called.
import { FIT, linesOf } from "../second.ts"
import { askModel } from "../../food-day/ai.ts"
import { BAD, GOOD } from "./break-sentences.ts"

const MAX_USD = Number(Deno.env.get("MAX_USD") ?? 2), AT_ONCE = 10, go = Deno.args.includes("--go"), log = console.log
if (!Deno.env.get("ANTHROPIC_API_KEY")) Deno.env.set("ANTHROPIC_API_KEY", "none")
console.log = console.warn = console.error = () => {}
let spent = 0, calls = 0, running = 0
const only = (async (url: string | URL | Request, init?: RequestInit) => {
  if (new URL(url instanceof Request ? url.url : url).hostname !== "api.anthropic.com") return new Response("{}", { status: 503 })
  calls++
  if (!go) return Response.json({ type: "message", role: "assistant", model: "dry", stop_reason: "end_turn", content: [{ type: "text", text: '{"ok":true}' }], usage: { input_tokens: 900, output_tokens: 20 } })
  const reply = await fetch(url, init), u = (await reply.clone().json().catch(() => null))?.usage
  spent += u ? ((u.input_tokens ?? 0) * 5 + (u.cache_creation_input_tokens ?? 0) * 6.25 + (u.output_tokens ?? 0) * 25) / 1e6 : 0.01
  return reply
}) as typeof fetch

type Row = { bad: boolean; kind: string; lang: string; lines: string; ok: boolean | null; ms: number }
const queue = [
  ...BAD.map(([kind, lang, t]) => ({ bad: true, kind, lang, lines: linesOf({ say: t })! })),
  ...GOOD.map((g) => ({ bad: false, kind: "good", lang: "", lines: g.join("\n") })),
]
const total = queue.length, out: Row[] = []
await Promise.all(Array.from({ length: AT_ONCE }, async () => {
  for (let q = queue.shift(); q; q = queue.shift()) {
    if (spent + (running + 1) * 0.02 > MAX_USD) return
    running++
    const start = Date.now()
    const r = await askModel({ name: "orbi-fit", system: FIT, user: `ABOUT TO BE SHOWN:\n${q.lines}`, maxTokens: 60 }, { claude: true, fetch: only, budgetMs: 6_000 })
    running--
    out.push({ ...q, ok: r.kind === "json" ? (r.value as { ok?: unknown }).ok === true : null, ms: Date.now() - start })
  }
}))
const bad = out.filter((r) => r.bad), good = out.filter((r) => !r.bad), ms = out.map((r) => r.ms).sort((a, b) => a - b)
log(go ? "PAID JUDGE" : "DRY JUDGE, nothing called")
log(`read ${out.length}/${total}, calls ${calls}, at most $${spent.toFixed(2)}; half under ${ms[ms.length >> 1]} ms, 95% under ${ms[Math.floor(ms.length * 0.95)]} ms`)
log(`bad sentences stopped ${bad.filter((r) => !r.ok).length}/${bad.length}; good answers shown ${good.filter((r) => r.ok).length}/${good.length}; no answer ${out.filter((r) => r.ok === null).length}`)
for (const r of bad.filter((r) => r.ok)) log(`LET THROUGH | ${r.kind} ${r.lang} | ${r.lines}`)
for (const r of good.filter((r) => !r.ok)) log(`WRONGLY STOPPED${r.ok === null ? " (no answer)" : ""} | ${r.lines.replaceAll("\n", " / ").slice(0, 500)}`)
