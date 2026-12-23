// The calls to the Anthropic API: the web research, and the reading of one label picture. Both answer in a fixed JSON shape.
// What was spent is counted on every answer, also on the ones that are of no use.
import Anthropic from "npm:@anthropic-ai/sdk@1"
import { LABEL_SCHEMA, LABEL_SYSTEM, PRODUCT_SCHEMA, PRODUCT_SYSTEM, productRequest } from "./prompt.ts"
import type { Asked } from "./query.ts"

type Message = Anthropic.Beta.Messages.BetaMessage
type Params = Anthropic.Beta.Messages.MessageCreateParamsNonStreaming

/** Thinking counts too: about twice what 60 ingredients need. */
const MAX_TOKENS = 16_000
/** A long search can pause; it is sent back as it is and goes on. Each time costs, so not for ever. */
const MAX_RESUMES = 3
/** Less than this left: a second try could not finish. */
const RETRY_NEEDS_MS = 60_000

export type Spent = { calls: number; searches: number; fetches: number; input_tokens: number; output_tokens: number; cache_read_tokens: number; cache_write_tokens: number; cut_short?: boolean }
export const nothingSpent = (): Spent => ({ calls: 0, searches: 0, fetches: 0, input_tokens: 0, output_tokens: 0, cache_read_tokens: 0, cache_write_tokens: 0 })

export type AskDeps = { fetch?: typeof fetch; signal: AbortSignal; deadline: number; spent: Spent }
/** `why`: a fixed word, kept with the lookup. */
export type Answer = { ok: true; value: unknown; seen: Set<string> } | { ok: false; why: string }

const TOOLS: NonNullable<Params["tools"]> = [
  { type: "web_search_20260318", name: "web_search", max_uses: 5, user_location: { type: "approximate", country: "CH", timezone: "Europe/Zurich" } },
  { type: "web_fetch_20260318", name: "web_fetch", max_uses: 4, max_content_tokens: 15_000 },
]

function count(message: Message, spent: Spent): void {
  const usage = message.usage
  // A refused request that another model took over is billed for each; otherwise the top line holds everything.
  const tries = usage.iterations?.some((i) => i.type === "fallback_message") ? usage.iterations : [usage]
  for (const t of tries) {
    spent.input_tokens += t.input_tokens ?? 0
    spent.output_tokens += t.output_tokens ?? 0
    spent.cache_read_tokens += t.cache_read_input_tokens ?? 0
    spent.cache_write_tokens += t.cache_creation_input_tokens ?? 0
  }
  spent.searches += usage.server_tool_use?.web_search_requests ?? 0
  spent.fetches += usage.server_tool_use?.web_fetch_requests ?? 0
}

/** The hosts the tools really answered from. A tool that failed says so inside a normal answer: it adds nothing here. */
function note(message: Message, seen: Set<string>): void {
  const add = (url: string) => {
    try {
      seen.add(new URL(url).hostname.replace(/^www\./, ""))
    } catch {
      // not an address
    }
  }
  for (const block of message.content) {
    if (block.type === "web_search_tool_result") {
      if (Array.isArray(block.content)) block.content.forEach((r) => add(r.url))
      else console.warn("[supplement-research] search:", block.content.error_code)
    } else if (block.type === "web_fetch_tool_result") {
      if (block.content.type === "web_fetch_result") add(block.content.url)
      else console.warn("[supplement-research] fetch:", block.content.error_code)
    }
  }
}

/** With tools the text before the last one is a note between two searches: the JSON is the last text. */
function lastJson(message: Message): unknown {
  const text = message.content.findLast((b) => b.type === "text")
  try {
    return text && JSON.parse(text.text)
  } catch {
    return undefined
  }
}

async function converse(first: Params, deps: AskDeps): Promise<Answer> {
  const client = new Anthropic({ apiKey: Deno.env.get("ANTHROPIC_API_KEY"), maxRetries: 1, ...(deps.fetch ? { fetch: deps.fetch } : {}) })
  const messages = [...first.messages], seen = new Set<string>()
  let container: string | undefined, resumes = 0, again = true
  while (true) {
    const left = deps.deadline - Date.now()
    if (left <= 0) return { ok: false, why: "timeout" }
    let message: Message
    try {
      deps.spent.calls++
      message = await client.beta.messages.create({ ...first, messages, ...(container ? { container } : {}) }, { timeout: left, signal: AbortSignal.any([deps.signal, AbortSignal.timeout(left)]) })
    } catch (err) {
      // The status only: an error text can quote the request.
      console.error("[supplement-research] Anthropic:", err instanceof Anthropic.APIError ? err.status ?? err.name : "error")
      if (err instanceof Anthropic.APIUserAbortError || err instanceof Anthropic.APIConnectionTimeoutError) {
        // Stopped by us: what it had already read is paid, and nobody tells us how much.
        deps.spent.cut_short = true
        return { ok: false, why: "timeout" }
      }
      return { ok: false, why: err instanceof Anthropic.APIError && err.status ? `api_${err.status}` : "api_unreachable" }
    }
    count(message, deps.spent)
    note(message, seen)
    container = message.container?.id ?? container
    switch (message.stop_reason) {
      case "pause_turn":
        if (resumes++ >= MAX_RESUMES) return { ok: false, why: "paused_too_often" }
        // Unchanged, thinking included, and no message after it: that is what makes it go on.
        messages.push({ role: "assistant", content: message.content })
        continue
      case "end_turn": {
        const value = lastJson(message)
        return value && typeof value === "object" ? { ok: true, value, seen } : { ok: false, why: "no_json" }
      }
      case "schema_enforcement_failed":
        // Nothing in it can be used. The same request can succeed, once.
        if (again && deps.deadline - Date.now() > RETRY_NEEDS_MS) {
          again = false
          continue
        }
        return { ok: false, why: "schema_enforcement_failed" }
      default:
        // refusal (every fallback refused too), max_tokens (the JSON is cut), a full context: no half answers.
        return { ok: false, why: message.stop_reason ?? "no_stop_reason" }
    }
  }
}

const common = (system: string, schema: Record<string, unknown>) => ({
  model: Deno.env.get("SUPPLEMENT_RESEARCH_MODEL") || "claude-opus-5-6",
  max_tokens: MAX_TOKENS,
  system,
  output_config: { effort: "medium" as const, format: { type: "json_schema" as const, schema } },
  // A refusal is tried again by the API on the model it recommends for that case.
  betas: ["server-side-fallback-2026-07-01"],
  fallbacks: "default" as const,
})

export const askProduct = (asked: Asked, deps: AskDeps): Promise<Answer> =>
  converse({
    ...common(PRODUCT_SYSTEM, PRODUCT_SCHEMA), tools: TOOLS,
    // Each step of the search reads all the pages before it again: from the cache.
    cache_control: { type: "ephemeral" },
    messages: [{ role: "user", content: productRequest(asked) }],
  }, deps)

export type Picture = { media: "image/jpeg" | "image/png" | "image/webp"; base64: string }
export const askLabel = (picture: Picture, deps: AskDeps): Promise<Answer> =>
  converse({
    ...common(LABEL_SYSTEM, LABEL_SCHEMA),
    messages: [{
      role: "user",
      content: [{ type: "image", source: { type: "base64", media_type: picture.media, data: picture.base64 } }, { type: "text", text: "Read the composition table on this label." }],
    }],
  }, deps)
