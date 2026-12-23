// Orbi on Anthropic, for the accounts named in ORBI_ANTHROPIC_USER_IDS and nobody else (owner, 2026-12-23: a demo on his OWN
// account, to judge Orbi's quality). Every other member stays on Infomaniak: the consent text they accepted says their health
// data is not sent to Anthropic. Do not add a member's id without a consent text that says otherwise.
//
// The id is always the one auth.getUser() verified, never one from the request. No list, or no key: nobody.
// The words sent and the answer are never stored or logged, not even in an error.
import Anthropic from "npm:@anthropic-ai/sdk@1"

/** Thinking counts too, and cannot be switched off on this model. A photographed menu is a long list. */
const MAX_TOKENS = 4_000, MAX_TOKENS_PHOTO = 8_000
export const orbiModel = () => Deno.env.get("ORBI_ANTHROPIC_MODEL") || "claude-opus-5-6"
/** The app waits 30 s in all: past this the usual model still has its turn. */
export const ANTHROPIC_BUDGET_MS = 14_000
/** Reading a photo takes longer. */
export const ANTHROPIC_PHOTO_BUDGET_MS = 18_000

export function onAnthropic(userId: string | null | undefined): boolean {
  if (!userId || !Deno.env.get("ANTHROPIC_API_KEY")) return false
  return (Deno.env.get("ORBI_ANTHROPIC_USER_IDS") ?? "").split(",").map((id) => id.trim().toLowerCase()).filter(Boolean).includes(userId.toLowerCase())
}

/** Orbi is offered to every member (secret ORBI_OPEN=true). He runs on Claude (owner, 2026-12-23), so a member has him once they said yes. */
export const orbiOpen = (): boolean => Deno.env.get("ORBI_OPEN") === "true"

type Rpc = { rpc(fn: string): PromiseLike<{ data: unknown; error: unknown }> }
/**
 * May THIS member's words go to Anthropic? The owner's list, or their own yes to the current approved text of the consent `orbi_claude`,
 * read under their session on every request: a withdrawal counts at once. Anything unclear is a no.
 */
export async function claudeFor(db: unknown, userId: string | null | undefined): Promise<boolean> {
  if (!userId || !Deno.env.get("ANTHROPIC_API_KEY")) return false
  if (onAnthropic(userId)) return true
  if (!orbiOpen()) return false
  try {
    const { data, error } = await (db as Rpc).rpc("member_has_orbi_claude_consent")
    return !error && data === true
  } catch {
    return false
  }
}

export type Turn = { role: "user" | "assistant"; content: string }
export type OrbiAsk = { name: string; system: string; messages: Turn[]; /** Read with the last message: a JPEG in base64, or an https address. */ images?: string[]; fetch?: typeof fetch; budgetMs?: number }

/** The text of the answer, or null: the caller then asks the usual model. Never throws. */
export async function askAnthropic(ask: OrbiAsk): Promise<string | null> {
  // The API wants the member first: a history cut in the middle can begin with an answer.
  const first = ask.messages.findIndex((m) => m.role === "user")
  if (first < 0) return null
  const messages: Anthropic.Beta.Messages.BetaMessageParam[] = ask.messages.slice(first)
  const images = ask.images ?? []
  if (images.length > 0) {
    const last = ask.messages[ask.messages.length - 1]
    messages[messages.length - 1] = {
      role: "user",
      content: [
        ...images.map((image) => ({ type: "image" as const, source: image.startsWith("https://") ? { type: "url" as const, url: image } : { type: "base64" as const, media_type: "image/jpeg" as const, data: image } })),
        { type: "text", text: last.content },
      ],
    }
  }
  try {
    // The SDK refuses a timeout that is not a whole number, hence the rounding below.
    const client = new Anthropic({ apiKey: Deno.env.get("ANTHROPIC_API_KEY"), maxRetries: 0, ...(ask.fetch ? { fetch: ask.fetch } : {}) })
    const message = await client.beta.messages.create({
      model: orbiModel(),
      max_tokens: images.length > 0 ? MAX_TOKENS_PHOTO : MAX_TOKENS,
      system: ask.system,
      messages,
      output_config: { effort: "low" },
      // A refusal is tried again by the API on the model it recommends for that case.
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
    }, { timeout: Math.round(ask.budgetMs ?? (images.length > 0 ? ANTHROPIC_PHOTO_BUDGET_MS : ANTHROPIC_BUDGET_MS)) })
    if (message.stop_reason !== "end_turn") {
      console.warn(`[${ask.name}] Anthropic stopped:`, message.stop_reason)
      return null
    }
    const text = message.content.findLast((b) => b.type === "text")?.text.trim()
    if (!text) return null
    console.log(`[${ask.name}] answered by Anthropic`)
    return text
  } catch (err) {
    // The status or the kind only: an error text can quote the member.
    console.error(`[${ask.name}] Anthropic:`, err instanceof Anthropic.APIError ? err.status ?? err.name : "error")
    return null
  }
}
