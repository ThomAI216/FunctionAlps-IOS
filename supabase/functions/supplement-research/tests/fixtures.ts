// The Anthropic API, a shop, the bank and the post for the research tests. The answers follow the SDK's types; nothing was
// fetched and nobody is real.
import type { SendEmailInput } from "../../_shared/email.ts"
import { nothingSpent } from "../ask.ts"
import type { Asked } from "../query.ts"
import { type Bank, research, type WorkDeps } from "../work.ts"

export const API = "https://api.anthropic.com/v1/messages"
export const PAGE = "https://www.burgerstein.ch/magnesiumvital"
export const ASKED: Asked = { name: "Magnesiumvital", brand: "Burgerstein", locale: "fr" }
export const ON = {
  SUPPLEMENT_RESEARCH_ENABLED: "true", ANTHROPIC_API_KEY: "ak", SUPPLEMENT_RESEARCH_MODEL: undefined, SUPPLEMENT_RESEARCH_DAILY_MAX: undefined,
  CLINICIAN_ALERT_TO: "practice@example.org", CLINICAL_URL: "https://dashboard.example.org/", ANTHROPIC_BASE_URL: undefined, ANTHROPIC_LOG: undefined,
}

export const PRODUCT = {
  found: true, name: "Magnesiumvital", brand: "Burgerstein", maker: "Antistress AG", form: "tablet", taken_as: "swallow", temperature: null, with_food: true, rhythm: "daily",
  amounts_count: 2, amounts_unit: "tablet",
  ingredients: [{ name: "Magnesium", form: "citrate", amount: 200, unit: "mg" }, { name: "Vitamin B6", form: null, amount: 2, unit: "mg" }],
  other_ingredients: "Cellulose, magnesium stearate",
  pages: [{ url: "https://shop.example.com/p/1", title: "Shop", kind: "shop" }, { url: PAGE, title: "Burgerstein Magnesiumvital", kind: "maker" }],
  pictures: [],
  moments: [{ moment: "evening", reason: "It is often taken in the evening because it can feel calming.", source_title: "A study", source_url: "https://pubmed.ncbi.nlm.nih.gov/1/" }],
}
export const usage = (input: number, output: number, searches = 0) => ({ input_tokens: input, output_tokens: output, cache_read_input_tokens: 5, cache_creation_input_tokens: 7, server_tool_use: { web_search_requests: searches, web_fetch_requests: 1 } })
const found = (...urls: string[]) => ({ type: "web_search_tool_result", tool_use_id: "s1", content: urls.map((url) => ({ type: "web_search_result", url, title: "t", encrypted_content: "x", page_age: null })) })
export const SEEN = found(PAGE, "https://shop.example.com/p/1", "https://pubmed.ncbi.nlm.nih.gov/1/")
type Loose = Record<string, unknown>
export const message = (content: unknown[], stop_reason = "end_turn", more: Loose = {}): Loose => ({ id: "m", type: "message", role: "assistant", model: "x", content, stop_reason, stop_sequence: null, usage: usage(100, 10, 1), ...more })
export const answer = (value: unknown, more: Loose = {}): Loose => message([SEEN, { type: "text", text: "Now the answer." }, { type: "text", text: JSON.stringify(value) }], "end_turn", more)

export const jpeg = (size = 4_000): Uint8Array<ArrayBuffer> => {
  const b = new Uint8Array(size)
  b.set([0xff, 0xd8, 0xff])
  return b
}
export const image = (bytes: Uint8Array<ArrayBuffer> = jpeg(), type = "image/jpeg") => new Response(bytes, { headers: { "content-type": type } })
export const html = (body: string) => new Response(body, { headers: { "content-type": "text/html; charset=utf-8" } })
export const SHOP_PAGE = `<html><head><title>Magnesiumvital | Burgerstein</title><meta property="og:image" content="/img/front.jpg?w=1200&amp;h=1"></head>
<body><img src="/img/logo.png" alt="Logo"><img data-src="//cdn.example.com/nahrwerte.jpg" alt="Nährwerte"></body></html>`

export const HANG = Symbol("hang")
type Reply = Response | Loose | number | Error | typeof HANG
/** The network: the API's replies in turn, and one answer per address. An address nobody expected is a 404. */
export function net(replies: Reply[], pages: Record<string, () => Response> = {}) {
  const asked: Loose[] = [], opened: string[] = [], headers: Headers[] = []
  const send = (input: string | URL | Request, init?: RequestInit): Promise<Response> => {
    const url = input instanceof Request ? input.url : String(input)
    if (!url.startsWith("https://api.anthropic.com/")) {
      opened.push(url)
      return Promise.resolve(pages[url]?.() ?? new Response("", { status: 404 }))
    }
    asked.push(JSON.parse(String(init?.body)))
    headers.push(new Headers(init?.headers))
    const reply = replies[Math.min(asked.length, replies.length) - 1]
    if (reply === HANG) return new Promise((_, no) => init!.signal!.addEventListener("abort", () => no(init!.signal!.reason)))
    if (reply instanceof Error) return Promise.reject(reply)
    if (typeof reply === "number") return Promise.resolve(new Response(JSON.stringify({ type: "error", error: { type: "x", message: "secret Magnesiumvital" } }), { status: reply, headers: { "retry-after-ms": "1" } }))
    return Promise.resolve(new Response(JSON.stringify(reply), { headers: { "content-type": "application/json" } }))
  }
  return { fetch: send as typeof fetch, asked, opened, headers }
}
export const PUBLIC = (_: string, type: string) => Promise.resolve(type === "A" ? ["93.184.216.34"] : [])

type Call = { name: string; args: Loose }
/** The bank: `finish` answers in turn; an Error is thrown, null is a refusal. */
export function bank(finish: (Loose | Error | null)[] = [{ entity_id: "e1", is_new: true, waiting: 1 }], stores = true) {
  const calls: Call[] = [], stored: { path: string; size: number; media: string }[] = []
  let n = 0
  const it: Bank = {
    rpc(name, args) {
      calls.push({ name, args: structuredClone(args) })
      if (name !== "supplement_lookup_finish") return Promise.resolve({ data: null, error: null })
      const reply = finish[Math.min(n++, finish.length - 1)]
      return reply instanceof Error ? Promise.reject(reply) : Promise.resolve(reply ? { data: reply, error: null } : { data: null, error: { message: "secret" } })
    },
    store(path, bytes, media) {
      stored.push({ path, size: bytes.length, media })
      return Promise.resolve(stores)
    },
  }
  return { it, calls, stored, finished: () => calls.filter((c) => c.name === "supplement_lookup_finish").map((c) => c.args) }
}

/** One whole piece of work with everything outside played. */
export async function run(replies: Reply[], pages: Record<string, () => Response> = {}, more: Partial<WorkDeps> & { asked?: Asked; store?: ReturnType<typeof bank> } = {}) {
  const n = net(replies, pages), b = more.store ?? bank(), mails: SendEmailInput[] = [], logged: string[] = []
  const { error, warn } = console
  console.error = console.warn = (...a: unknown[]) => void logged.push(a.join(" "))
  try {
    await research("L1", more.asked ?? ASKED, {
      bank: b.it, fetch: n.fetch, resolve: more.resolve ?? PUBLIC, budgetMs: more.budgetMs,
      mail: more.mail ?? ((m) => { mails.push(m); return Promise.resolve({ status: "sent" }) }),
    })
  } finally {
    Object.assign(console, { error, warn })
  }
  const [end] = b.finished()
  // deno-lint-ignore no-explicit-any
  return { ...n, bank: b, mails, logged: logged.join("\n"), end, product: end?.p_product as any, spent: end?.p_spent as ReturnType<typeof nothingSpent> }
}
