// The two AI helpers of the food pages (food-life-extract, menu-scan): the gates before the model, and the call itself.
// kitchen-photo takes the gates with its own switch, and has its own call.
//
// SOVEREIGN: Infomaniak only (same product, key and model variables as checkin-extract and analyze-meal). Never OpenAI. The one exception
// is the owner's own account, and any member who said yes to Claude, only where a caller passes `claude`: see ../_shared/orbi-anthropic.ts.
// The member's words and photo are read once: never stored, never logged, not even in an error.
import { JSON_OBJECT_FORMAT } from "../_shared/json-format.ts"
import { ANTHROPIC_BUDGET_MS, ANTHROPIC_PHOTO_BUDGET_MS, askAnthropic } from "../_shared/orbi-anthropic.ts"
import type { Result } from "./day.ts"
import { type Db, must, patientId, type Profile, readProfile } from "./member.ts"

/** One wall clock for everything the model does, inside the app's own 30 s. */
export const MODEL_BUDGET_MS = 25_000
/** Less than this left: no second try. */
const RETRY_NEEDS_MS = 6_000
/** No answer by then: a second call goes out beside the first. */
export const HEDGE_AFTER_MS = 9_000
/** For one request, whatever the reasons. It counts once against the member's day. */
const MAX_CALLS = 2

/** The two times are for tests. `claude`: what claudeFor() answered for the signed-in member. */
export type AiOptions = { claude?: boolean; fetch?: typeof fetch; now?: Date; hedgeAfterMs?: number; budgetMs?: number }
export type Gate = { refusal: Result } | { refusal: null }

const refuse = (status: number, error: string): { refusal: Result } => ({ refusal: { status, body: { error } } })

/** Our switch for the food pages, and the key they need. */
const foodOpen = (): boolean => Deno.env.get("FOOD_LIFE_AI_ENABLED") === "true" && !!Deno.env.get("INFOMANIAK_AI_API_KEY")

/** Signed-in member → consent → "AI off". */
async function member(db: Db, locale: string): Promise<{ patient: string; profile: Profile | null } | { refusal: Result }> {
  const patient = await patientId(db)
  if (!patient) return refuse(403, "no_member")
  const consents = (await must(db.rpc("member_pending_consents", { p_locale: locale, p_include_drafts: false }))) as
    | { consent_key: string; accepted: boolean }[]
    | null
  if (!(consents ?? []).some((c) => c.consent_key === "health_data_processing" && c.accepted === true)) return refuse(403, "consent_required")
  const profile = await readProfile(db, patient)
  if (profile?.ai_processing_opted_out_at) return refuse(403, "ai_off")
  return { patient, profile }
}

/** The same three questions, for a feature with its own list of accounts and no daily count. Null = they may. */
export async function memberMayUseAi(db: Db, locale: string): Promise<Result | null> {
  const who = await member(db, locale)
  return "refusal" in who ? who.refusal : null
}

/**
 * Signed-in member → consent → "AI off" → our own switch → `last` (whatever else the function must know before it may
 * answer; it may refuse) → the day's limit. The limit comes last, so that a refused member never loses a turn.
 * `open`: another feature's own switch.
 */
export async function passGates(
  db: Db, feature: "talk" | "menu" | "kitchen" | "recipe" | "supplement_web" | "orbi" | "orbi_look", locale: string, last: (patient: string, profile: Profile | null) => Result | null | Promise<Result | null>,
  open: () => boolean = foodOpen,
): Promise<Gate> {
  const who = await member(db, locale)
  if ("refusal" in who) return who
  const { patient, profile } = who
  if (!open()) return refuse(503, "unavailable")
  const refusal = await last(patient, profile)
  if (refusal) return { refusal }
  if ((await must(db.rpc("member_ai_take", { p_feature: feature }))) !== true) return refuse(429, "daily_limit")
  return { refusal: null }
}

export const lang = (locale: unknown): "en" | "fr" => (typeof locale === "string" && locale.toLowerCase().startsWith("fr") ? "fr" : "en")

/** `list` = the reply is one list: cut short, it still counts up to its last whole item. */
/** `stable` = what comes before `user` and lasts from one request to the next (the cache of ../_shared/orbi-anthropic.ts); elsewhere it is simply the beginning of `user`. */
export type Ask = { name: string; system: string; stable?: string[]; user: string; image?: string; maxTokens: number; list?: boolean }
/** `malformed` = the last answer was no JSON. `failed` = it did not answer. */
export type Reply = { kind: "json"; value: unknown } | { kind: "malformed" } | { kind: "failed" }

/** The JSON in a reply: fences off, `reasoning` when `content` is empty. */
export function readJson(message: { content?: unknown; reasoning?: unknown }, list = false): unknown {
  let text = typeof message.content === "string" ? message.content.replace(/^\s*```(?:json)?/i, "").replace(/```\s*$/i, "").trim() : ""
  if (!text && typeof message.reasoning === "string") text = message.reasoning.match(/\{[\s\S]*\}/)?.[0] ?? ""
  for (const candidate of list ? [text, `${text.slice(0, text.lastIndexOf("}") + 1)}]}`] : [text]) {
    try {
      const value = JSON.parse(candidate)
      if (value && typeof value === "object") return value
    } catch {
      // the next reading, or none
    }
  }
  return undefined
}

type Outcome = Reply | { kind: "no_json_mode" }

/** One call, read to its end. Never throws. `stop` = the other call has answered: this one no longer matters. */
async function callOnce(ask: Ask, jsonMode: boolean, left: number, stop: AbortSignal, send: typeof fetch): Promise<Outcome> {
  const product = Deno.env.get("INFOMANIAK_AI_PRODUCT_ID") ?? Deno.env.get("INFOMANIAK_PRODUCT_ID") ?? "108797"
  const model = ask.image
    ? Deno.env.get("SOVEREIGN_VISION_MODEL") ?? "google/gemma-4-31B-it"
    : Deno.env.get("SOVEREIGN_CHAT_MODEL") ?? "Qwen/Qwen3.8-27B-FP8"
  try {
    const resp = await send(`https://api.infomaniak.com/2/ai/${product}/openai/v1/chat/completions`, {
      method: "POST",
      headers: { Authorization: `Bearer ${Deno.env.get("INFOMANIAK_AI_API_KEY")}`, "Content-Type": "application/json" },
      signal: AbortSignal.any([AbortSignal.timeout(left), stop]),
      body: JSON.stringify({
        model,
        messages: [
          { role: "system", content: ask.system },
          {
            role: "user",
            content: ask.image
              ? [{ type: "text", text: ask.user }, { type: "image_url", image_url: { url: `data:image/jpeg;base64,${ask.image}` } }]
              : ask.user,
          },
        ],
        temperature: 0,
        max_tokens: ask.maxTokens,
        stream: false,
        // Qwen 3.8 thinks by default; off, the JSON lands in message.content.
        reasoning_effort: "none",
        ...(jsonMode ? { response_format: JSON_OBJECT_FORMAT } : {}),
      }),
    })
    if (!resp.ok) {
      // The status only: a provider's error body can quote the member back.
      console.error(`[${ask.name}] Infomaniak error`, resp.status)
      const why = resp.status === 400 || resp.status === 422 ? await resp.text() : (await resp.body?.cancel(), "")
      return { kind: jsonMode && /response_format|json_object/i.test(why) ? "no_json_mode" : "failed" }
    }
    const value = readJson((await resp.json())?.choices?.[0]?.message ?? {}, ask.list)
    return value === undefined ? { kind: "malformed" } : { kind: "json", value }
  } catch (err) {
    if (!stop.aborted) console.error(`[${ask.name}] model call failed:`, err instanceof Error ? err.name : "error")
    return { kind: "failed" }
  }
}

/**
 * At most two calls inside one budget. The second goes out for ONE of three reasons, whichever comes first: the first
 * is still silent after HEDGE_AFTER_MS (Infomaniak calls can hang and never recover; a fresh one answers, see
 * _shared/meals/meal-analysis.ts), it came back as no JSON, or the model does not take JSON mode. The first usable
 * answer wins and the other call is dropped. An HTTP error is not tried again.
 */
export async function askModel(ask: Ask, options: AiOptions = {}): Promise<Reply> {
  const deadline = Date.now() + (options.budgetMs ?? MODEL_BUDGET_MS)
  if (options.claude) {
    const text = await askAnthropic({ name: ask.name, system: ask.system, messages: [{ role: "user", content: ask.user }], images: ask.image ? [ask.image] : [], stable: ask.stable, fetch: options.fetch,
      // A caller with less time keeps a part of it for the usual model.
      ...(options.budgetMs ? { budgetMs: Math.min(ask.image ? ANTHROPIC_PHOTO_BUDGET_MS : ANTHROPIC_BUDGET_MS, options.budgetMs * 0.65) } : {}) })
    const value = text === null ? undefined : readJson({ content: text }, ask.list)
    if (value !== undefined) return { kind: "json", value }
  }
  if (ask.stable) ask = { ...ask, user: [...ask.stable, ask.user].filter(Boolean).join("\n\n"), stable: undefined }
  const stop = new AbortController()
  const waiting = new Map<number, Promise<{ id: number; outcome: Outcome }>>()
  let calls = 0
  const start = (jsonMode: boolean) => {
    const id = calls++
    waiting.set(id, callOnce(ask, jsonMode, Math.max(0, deadline - Date.now()), stop.signal, options.fetch ?? fetch).then((outcome) => ({ id, outcome })))
  }
  let timer: ReturnType<typeof setTimeout> | undefined
  const silence = new Promise<null>((resolve) => { timer = setTimeout(() => resolve(null), options.hedgeAfterMs ?? HEDGE_AFTER_MS) })
  try {
    start(true)
    while (true) {
      const done = await Promise.race<{ id: number; outcome: Outcome } | null>([...waiting.values(), ...(calls < MAX_CALLS ? [silence] : [])])
      if (!done) {
        start(true)
        continue
      }
      waiting.delete(done.id)
      const { outcome } = done
      if (outcome.kind === "json") return outcome
      // The other call may still bring it.
      if (waiting.size > 0) continue
      if (outcome.kind !== "failed" && calls < MAX_CALLS && deadline - Date.now() >= RETRY_NEEDS_MS) {
        start(outcome.kind !== "no_json_mode")
        continue
      }
      return outcome.kind === "malformed" ? outcome : { kind: "failed" }
    }
  } finally {
    clearTimeout(timer)
    stop.abort()
  }
}
