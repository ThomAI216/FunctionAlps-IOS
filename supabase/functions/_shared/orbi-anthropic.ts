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
/** While they still talk (docs/orbi.md, `mode: "live"`): the same one, unless the owner names a quicker one in ORBI_LIVE_MODEL. */
export const liveModel = () => Deno.env.get("ORBI_LIVE_MODEL") || orbiModel()
/** A live card that comes later than this is of no use: the next breath asks again. */
export const ANTHROPIC_LIVE_BUDGET_MS = 7_000
const MAX_TOKENS_LIVE = 2_000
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

/**
 * Orbi as a coach who speaks first (orbi/coach.ts). The owner's list has him; for every other member it takes the secret ORBI_COACH=true, and ORBI_COACH_SIGNALS=true as well before he may
 * open with how they said they felt (docs/orbi-coach.md, "Before a member gets it"). ORBI_COACH=off takes him away from everybody at once, the owner's list included.
 */
export function orbiCoach(userId: string | null | undefined): { coach: boolean; signals: boolean } {
  const set = Deno.env.get("ORBI_COACH"), own = onAnthropic(userId), coach = set !== "off" && (own || set === "true")
  return { coach, signals: coach && (own || Deno.env.get("ORBI_COACH_SIGNALS") === "true") }
}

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

/**
 * May the model also see THIS member's kitchen: what is at home, the food money, the plan's dishes, the household, and a photo of a fridge or a
 * supplement? The text v1 names what they say, check-in answers, meals, drinks, supplements, actions, the day, and photos of menus or meals, nothing
 * else. The secret ORBI_KITCHEN_CONSENT lists the versions that name the kitchen (none today); the member must have accepted one of them. Anything
 * unclear is a no: the cards still work, filled by code, and an unnamed photo is looked at by Infomaniak.
 */
export const mayShowKitchen = (db: unknown, userId: string | null | undefined): Promise<boolean> => namedInTheirText(db, userId, "ORBI_KITCHEN_CONSENT")
/**
 * May Orbi keep what he learns of THIS member (orbi_contexts)? The accepted text v1 does not speak of a lasting memory. The secret ORBI_MEMORY_CONSENT lists the versions
 * that do (none today; v2 is a draft). Anything unclear is a no: nothing is counted, kept or shown to the model.
 */
export const mayRemember = (db: unknown, userId: string | null | undefined): Promise<boolean> => namedInTheirText(db, userId, "ORBI_MEMORY_CONSENT")

/** The owner's list, or a text they accepted whose version stands in this secret. */
async function namedInTheirText(db: unknown, userId: string | null | undefined, secret: string): Promise<boolean> {
  if (onAnthropic(userId)) return true
  const versions = (Deno.env.get(secret) ?? "").split(",").map((v) => v.trim()).filter(Boolean)
  if (!userId || versions.length === 0) return false
  try {
    const { data, error } = await (db as Rpc).rpc("member_orbi_consent")
    const row = (Array.isArray(data) ? data[0] : null) as { version?: unknown; accepted?: unknown } | null
    return !error && row?.accepted === true && versions.includes(String(row.version))
  } catch {
    return false
  }
}

export type Turn = { role: "user" | "assistant"; content: string }
export type OrbiAsk = { name: string; system: string; messages: Turn[]; /** Read with the last message: a JPEG in base64, or an https address. */ images?: string[]; fetch?: typeof fetch; budgetMs?: number
  /** What stays the same from one request to the next, the most lasting first: each piece is kept in the cache with everything before it (five minutes). It goes before the last message. */
  stable?: string[]; live?: boolean }

/** The text of the answer, or null: the caller then asks the usual model. Never throws. */
export async function askAnthropic(ask: OrbiAsk): Promise<string | null> {
  // The API wants the member first: a history cut in the middle can begin with an answer.
  const first = ask.messages.findIndex((m) => m.role === "user")
  if (first < 0) return null
  const messages: Anthropic.Beta.Messages.BetaMessageParam[] = ask.messages.slice(first)
  const images = ask.images ?? [], stable = (ask.stable ?? []).filter(Boolean), kept = { cache_control: { type: "ephemeral" as const } }
  if (images.length + stable.length > 0) {
    const last = ask.messages[ask.messages.length - 1]
    messages[messages.length - 1] = {
      role: "user",
      content: [
        ...stable.map((text) => ({ type: "text" as const, text, ...kept })),
        ...images.map((image) => ({ type: "image" as const, source: image.startsWith("https://") ? { type: "url" as const, url: image } : { type: "base64" as const, media_type: "image/jpeg" as const, data: image } })),
        { type: "text", text: last.content },
      ],
    }
  }
  try {
    // The SDK refuses a timeout that is not a whole number, hence the rounding below.
    const client = new Anthropic({ apiKey: Deno.env.get("ANTHROPIC_API_KEY"), maxRetries: 0, ...(ask.fetch ? { fetch: ask.fetch } : {}) })
    const message = await client.beta.messages.create({
      model: ask.live ? liveModel() : orbiModel(),
      max_tokens: ask.live ? MAX_TOKENS_LIVE : images.length > 0 ? MAX_TOKENS_PHOTO : MAX_TOKENS,
      system: ask.stable ? [{ type: "text", text: ask.system, ...kept }] : ask.system,
      messages,
      output_config: { effort: "low" },
      // A refusal is tried again by the API on the model it recommends for that case. Not while they talk: the end asks again.
      ...(ask.live ? {} : { betas: ["server-side-fallback-2026-07-01" as const], fallbacks: "default" as const }),
    }, { timeout: Math.round(ask.budgetMs ?? (ask.live ? ANTHROPIC_LIVE_BUDGET_MS : images.length > 0 ? ANTHROPIC_PHOTO_BUDGET_MS : ANTHROPIC_BUDGET_MS)) })
    if (message.stop_reason !== "end_turn") {
      console.warn(`[${ask.name}] Anthropic stopped:`, message.stop_reason)
      return null
    }
    const text = message.content.findLast((b) => b.type === "text")?.text.trim()
    if (!text) return null
    // How much of it came out of the cache: counts, never a word.
    const { input_tokens, output_tokens, cache_read_input_tokens, cache_creation_input_tokens } = message.usage ?? {}
    console.log(`[${ask.name}] answered by Anthropic`, JSON.stringify({ new: input_tokens, written: cache_creation_input_tokens, cached: cache_read_input_tokens, out: output_tokens }))
    return text
  } catch (err) {
    // The status or the kind only: an error text can quote the member.
    console.error(`[${ask.name}] Anthropic:`, err instanceof Anthropic.APIError ? err.status ?? err.name : "error")
    return null
  }
}
