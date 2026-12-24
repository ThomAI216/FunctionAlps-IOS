// One question about pictures to OpenAI, the way _shared/meals/meal-analysis.ts asks it: the same key and model variables,
// JSON mode, no temperature, no reasoning. The pictures are read once: nothing of them or of the answer is stored or logged.
import { readJson, type Reply } from "../food-day/ai.ts"

/** One wall clock, inside the app's own 30 s. */
export const BUDGET_MS = 26_000
/** Less than this left: no second try. */
const RETRY_NEEDS_MS = 10_000

export type PhotoAsk = { system: string; user: string; images: string[]; maxTokens: number; list: boolean }
export type PhotoOptions = { fetch?: typeof fetch; budgetMs?: number }

export const model = () => Deno.env.get("OPENAI_KITCHEN_MODEL") ?? Deno.env.get("OPENAI_MEAL_MODEL") ?? "gpt-5.4-mini"

/** `again` = a busy or broken server, or no JSON: worth one more try. */
async function callOnce(ask: PhotoAsk, left: number, send: typeof fetch): Promise<Reply & { again: boolean }> {
  try {
    const resp = await send("https://api.openai.com/v1/chat/completions", {
      method: "POST",
      headers: { Authorization: `Bearer ${Deno.env.get("OPENAI_API_KEY")}`, "Content-Type": "application/json" },
      signal: AbortSignal.timeout(left),
      body: JSON.stringify({
        model: model(),
        messages: [
          { role: "system", content: ask.system },
          { role: "user", content: [{ type: "text", text: ask.user }, ...ask.images.map((i) => ({ type: "image_url", image_url: { url: `data:image/jpeg;base64,${i}` } }))] },
        ],
        max_completion_tokens: ask.maxTokens,
        response_format: { type: "json_object" },
        reasoning_effort: "none",
        store: false,
      }),
    })
    if (!resp.ok) {
      // The status only: a provider's error body can quote what it was sent.
      console.error("[kitchen-photo] OpenAI error", resp.status)
      await resp.body?.cancel()
      return { kind: "failed", again: resp.status === 429 || resp.status >= 500 }
    }
    const value = readJson((await resp.json())?.choices?.[0]?.message ?? {}, ask.list)
    return value === undefined ? { kind: "malformed", again: true } : { kind: "json", value, again: false }
  } catch (err) {
    console.error("[kitchen-photo] model call failed:", err instanceof Error ? err.name : "error")
    return { kind: "failed", again: true }
  }
}

/** At most two calls in one budget; together they count once against the member's day. */
export async function askPhotos(ask: PhotoAsk, options: PhotoOptions = {}): Promise<Reply> {
  const deadline = Date.now() + (options.budgetMs ?? BUDGET_MS)
  const first = await callOnce(ask, deadline - Date.now(), options.fetch ?? fetch)
  const left = deadline - Date.now()
  return first.again && left >= RETRY_NEEDS_MS ? await callOnce(ask, left, options.fetch ?? fetch) : first
}
