// meal-analysis — the two halves of a meal analysis, plus the retry schedule,
// shared by BOTH callers so they cannot drift apart:
//
//   analyze-meal          interactive, writes under the CALLER'S JWT
//   retry-meal-analysis   per-minute cron, writes with the service role
//
// The split this module encodes is the same one v56 made inside analyze-meal:
//
//   identifyMeal()  Infomaniak (Geneva) sovereign AI  ->  WHAT is on the plate
//   priceMeal()     _shared/food-resolver.ts          ->  every NUMBER
//
// WHY they are separated here and not just factored for tidiness: only
// identification is EXPOSED. It rides an external connection that hangs at the
// connection level on ~53% of attempts. Pricing reads our own Postgres and
// embeds via `Supabase.ai.Session('gte-small')` inside this runtime, touching
// no external network at all. That asymmetry is the whole retry design — the
// worker only ever re-rolls identification, because pricing has no dice.
//
// It is shared as a MODULE rather than reached over HTTP so that analyze-meal
// can stay behind JWT verification. A worker POSTing to analyze-meal would
// force that function to `--no-verify-jwt` and turn the app's most expensive AI
// call into an unauthenticated endpoint.
// The client type comes from `npm:` because that is what `_shared/supabase.ts`
// builds and what both callers therefore hold. `food-resolver.ts` types its own
// parameter from `https://esm.sh/…` — same library, same runtime object, two
// nominally distinct TS types. That mismatch is absorbed at ONE cast, at the
// resolveItems seam, rather than at every call site. Aligning the specifiers
// across the shared modules is a change to already-deployed code and belongs in
// its own commit.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2"
import type { SupabaseClient as ResolverClient } from "https://esm.sh/@supabase/supabase-js@2"
import { scoreMeal, type MealScores } from "./meal-scores.ts"
import { sanitizeFlags, type FoodFlagKey } from "./meal-flags.ts"
import { aliasKey, isPlaceholder, resolveItems, type EmbeddingSession, type ResolvedItem } from "./food-resolver.ts"
import { priceItemsWithOpenAI } from "./ai-pricing.ts"
import { computeMicroCoverage } from "./micro-keys.ts"
import { catalogueLines, mergeCatalogueNutrients, type CatalogueMerge } from "./catalogue-nutrients.ts"
import { priceSovereign, type Candidate, type ReferenceDb, type SovereignCounts, type SovereignTarget } from "./sovereign-pricing.ts"
import { matchProtocols, type ProtocolFlag } from "./protocol-foods.ts"
import { sanitiseCoverage, sanitiseCoverageNote, type Coverage } from "./meal-coverage.ts"
import { buildIdentifyUserParts, MAX_IDENTIFY_IMAGES } from "./identify-parts.ts"
import { MEAL_LIMITS } from "./meal-bounds.ts"
import { askAnthropic, orbiModel } from "../orbi-anthropic.ts"
import { applyStatedGrams, stripTrailingQuantity, type StatedItem } from "./stated-items.ts"

// The Edge Runtime injects `Supabase.ai`; `deno check` has no types for it. This
// declares exactly the slice we use and is erased at runtime — it is the reason
// `deno check` is clean on both functions instead of reporting a known TS2304.
declare const Supabase: { ai: { Session: new (model: string) => EmbeddingSession } }

// ---------------------------------------------------------------------------
// Retry schedule — ONE source of truth for both callers
// ---------------------------------------------------------------------------
//
// 5s · 15s · 45s · 2m · 5m · 15m · 30m · 1h. Front-loaded because the hangs are
// INDEPENDENT (p implied 0.523 on the 2-attempt config, 0.543 on the
// 3-attempt one — two configurations, one number), so a quick re-roll is a
// genuinely fresh chance rather than a repeat of the same bad outcome. The tail
// is long because by attempt 6 the plausible cause has changed from "bad
// connection" to "upstream is down", and hammering it does not help.
//
// ⚠ THE FIRST ENTRY IS EFFECTIVELY UNREACHABLE, and that is not a bug to
// "fix" by shifting the index. `attempts` is counted at CLAIM time, so by the
// time anything schedules a retry at least one has been spent and the lookup
// starts at 15s. Index 0 is only reached by a row nobody has attempted. The
// real observed schedule is therefore 15s · 45s · 2m · 5m · 15m · 30m · 1h —
// seven retries after the interactive attempt, which is exactly MAX_ATTEMPTS
// identifications in total, spread over about 111 minutes.
//
// 0.53^8 = 0.62%. Whatever survives that goes to `needs_input`, where the
// patient — who always knows what they ate — closes it.
export const RETRY_BACKOFF_S = [5, 15, 45, 120, 300, 900, 1800, 3600] as const
export const MAX_ATTEMPTS = 8

// A RATE-LIMITED upstream (HTTP 429) is the one failure the schedule above is wrong
// for. It is not a bad roll of the dice: the same answer comes back for every roll
// until the quota resets, and 2026-11-08/09 showed what that does — Infomaniak's
// vision model answered 429 to every photo for 36 hours, each meal spent its eight
// attempts in ~111 minutes and parked at needs_input, and nobody was told. So a
// rate-limited attempt is HANDED BACK (it bought no information), the next try
// waits at least RATE_LIMIT_RETRY_S (or the upstream's Retry-After, whichever is
// longer), and the wait is bounded by wall-clock time since the meal was logged,
// not by the attempt count: after RATE_LIMIT_MAX_WAIT_MS the member is asked.
export const RATE_LIMIT_RETRY_S = 900
export const RATE_LIMIT_MAX_WAIT_MS = 6 * 3600_000

/** Seconds until the next attempt, indexed by attempts already spent, clamped
 *  to the last entry. Never null — exhaustion is the CALLER'S decision
 *  (`attempts >= MAX_ATTEMPTS` -> needs_input), not this function's. */
export function backoffSeconds(attempts: number): number {
  const i = Math.max(0, Math.floor(attempts))
  return RETRY_BACKOFF_S[Math.min(i, RETRY_BACKOFF_S.length - 1)]
}

/** A STALE claim (identifying / pricing past CLAIM_STALE_MS) is a row whose
 *  isolate died mid-analysis — no failure patch was ever written, so the budget
 *  check in failurePatch never ran. The pick query reclaims stale rows WITHOUT an
 *  attempt bound (it must: nothing else unsticks them), so a meal that kills the
 *  isolate every time ("CPU Time exceeded" while pricing an 8-item stir-fry,
 *  2026-09-27) was reclaimed every three minutes forever, a paid identify call
 *  each time. This is the bound: once the budget is spent the worker asks the
 *  member instead of trying again. */
export function staleClaimExhausted(row: { analysis_status?: string | null; analysis_attempts?: number | null }): boolean {
  const stale = row.analysis_status === "identifying" || row.analysis_status === "pricing"
  return stale && (row.analysis_attempts ?? 0) >= MAX_ATTEMPTS
}

/** ISO timestamp for `analysis_next_retry_at`. */
export function nextRetryAt(attempts: number, now: Date = new Date()): string {
  return new Date(now.getTime() + backoffSeconds(attempts) * 1000).toISOString()
}

// A row claimed longer ago than this with no result is presumed abandoned: a
// browser tab that backgrounded or closed mid-request, or a killed isolate.
// Two minutes is comfortably longer than the 9s identification deadline plus
// pricing, and short enough that a patient on the confirm screen does not wait
// a whole retry cycle for a row nobody owns.
export const CLAIM_STALE_MS = 120_000

// ---------------------------------------------------------------------------
// PII guard for `analysis_last_error`
// ---------------------------------------------------------------------------
//
// 🚨 That column takes UPSTREAM/TECHNICAL text ONLY — status codes, timeout
// messages, model errors. NEVER the description, the transcript, any part of
// the photo, or model output. `nb_meal_logs` deliberately has exactly two prose
// columns (`patient_note` = the person typed it, `ai_coaching_response` = a
// model wrote it) and this is not a third one.
//
// The rule is enforced STRUCTURALLY, not by discipline: `IdentifyFailure` keeps
// the technical string separate from the `response` body, so the only text that
// can reach the column is text this module built from a status code or an Error
// message. sanitiseError is the second gate, not the only one.
const PII_SHAPED = /[A-Za-z0-9+/=_-]{64,}/g

/**
 * Reduce anything throwable to `CODE: short technical message`, <= 200 chars.
 * Route EVERY `analysis_last_error` write through this.
 */
export function sanitiseError(err: unknown, code = "UNKNOWN"): string {
  // AggregateError before Error — it IS an Error, and its own `message` is the
  // useless "All promises were rejected" while the three hedge failures we
  // actually want to read are in `.errors`.
  const raw = err instanceof AggregateError
    ? err.errors.map(String).join(" | ")
    : err instanceof Error
    ? `${err.name}: ${err.message}`
    : String(err ?? "")
  const msg = raw
    // A multi-line value is a response BODY, not an error. Keep the first line.
    .split("\n")[0]
    .replace(/\s+/g, " ")
    // Any long unbroken token is a base64 fragment, a data: URI or a JWT — none
    // of which belong in a durable column on a patient's meal.
    .replace(PII_SHAPED, "…")
    .trim()
  return `${code}: ${msg}`.slice(0, 200)
}

// ---------------------------------------------------------------------------
// IDENTIFICATION — image or words -> [{ name, estimated_grams, flags }]
// ---------------------------------------------------------------------------
//
// Moved VERBATIM out of analyze-meal v60. The lean prompt is the result of the
// whole v54-v59 arc: a throwaway probe measured it at 692ms / 75 output tokens
// against the old full prompt at 5163ms / 514, and OUTPUT TOKENS were the cause
// of the 150s hangs. Changing it invalidates every measurement quoted here and
// in the Infomaniak escalation package.
//
// 2026-08-04: the coverage keys were added here. Their measured output-token cost
// against the 75-token baseline is recorded in the spike result,
// docs/prd/2026-08-04-multi-photo-meal-coverage-design.md §11 — 66-81 tokens, i.e.
// no material change, which is why this edit was allowed at all. §12 then showed
// the model reports partial correctly on cropped plates and never on a whole one.
// Any further change to this prompt needs the same treatment — measure, then edit.

// WHICH UPSTREAM IDENTIFIES THE MEAL. Infomaniak unless the operator sets the secret
// MEAL_AI_PROVIDER=openai. It is an explicit switch, never inferred from OPENAI_API_KEY
// merely existing: a key set for something else must not move member meals to another
// provider. LIVE SETTING: openai, since 2026-09-26 (resolution_meta.model on the rows).
// Thomas's decision, 2026-11-09: the meal photo and the food names may go to OpenAI,
// never anything identifying — no name, no patient id, no member note. Keep it that way:
// the request below carries the image and the words about food, nothing else.
// Both speak the same Chat Completions contract; the prompt and the parse are shared.
export type IdentifyProvider = "infomaniak" | "openai"
export const IDENTIFY_PROVIDER: IdentifyProvider =
  (Deno.env.get("MEAL_AI_PROVIDER") ?? "").trim().toLowerCase() === "openai" ? "openai" : "infomaniak"

const PRODUCT = Deno.env.get("INFOMANIAK_AI_PRODUCT_ID") ?? Deno.env.get("INFOMANIAK_PRODUCT_ID") ?? "108797"
type Upstream = { base: string; key: string | undefined; keyName: string; textModel: string; visionModel: string; openai: boolean }
const OPENAI_UPSTREAM: Upstream = {
  base: "https://api.openai.com/v1",
  key: Deno.env.get("OPENAI_API_KEY"),
  keyName: "OPENAI_API_KEY",
  // One model for photos and words: gpt-5.4-mini reads images, and its default
  // reasoning effort is `none`, which keeps a photo answer to a few seconds.
  textModel: Deno.env.get("OPENAI_MEAL_MODEL") ?? "gpt-5.4-mini",
  visionModel: Deno.env.get("OPENAI_MEAL_MODEL") ?? "gpt-5.4-mini",
  openai: true,
}
const SOVEREIGN_UPSTREAM: Upstream = {
  base: `https://api.infomaniak.com/2/ai/${PRODUCT}/openai/v1`,
  key: Deno.env.get("INFOMANIAK_AI_API_KEY"),
  keyName: "INFOMANIAK_AI_API_KEY",
  // Full id, never the `qwen3` alias: that pointed at Qwen3.5-122B, retired by Infomaniak
  // on 2026-11-23. Qwen3.8 thinks by default, hence reasoning_effort "none" below.
  textModel: Deno.env.get("SOVEREIGN_CHAT_MODEL") ?? "Qwen/Qwen3.8-27B-FP8",
  visionModel: Deno.env.get("SOVEREIGN_VISION_MODEL") ?? "google/gemma-4-31B-it",
  openai: false,
}
const UPSTREAM: Upstream = IDENTIFY_PROVIDER === "openai" ? OPENAI_UPSTREAM : SOVEREIGN_UPSTREAM
const API_KEY = UPSTREAM.key

// WHICH SOURCE PRICES THE IDENTIFIED FOODS.
//   sovereign — THE DEFAULT (Thomas, 2026-11-10: "put everything in a sovereign environment"). The numbers come from
//               our reference plane (USDA SR Legacy + CIQUAL, nb_food_items); Infomaniak models only say what each
//               food is (sovereign-pricing.ts). No food name leaves Switzerland.
//   openai    — OpenAI's per-100 g estimates (ai-pricing.ts). Only on an explicit MEAL_PRICING=openai, with its key.
//   database  — the reference database ladder alone (food-resolver.ts). MEAL_PRICING=database, or no Infomaniak key.
// It no longer follows MEAL_AI_PROVIDER: identification may use OpenAI (Thomas, 2026-11-09), pricing stays sovereign.
export type PricingSource = "sovereign" | "openai" | "database"
const PRICING_CHOICE = (Deno.env.get("MEAL_PRICING") ?? "").trim().toLowerCase()
const PRICING_KEY = Deno.env.get("OPENAI_API_KEY")
export const PRICING_SOURCE: PricingSource = PRICING_CHOICE === "openai" && PRICING_KEY
  ? "openai"
  : PRICING_CHOICE === "database" || !Deno.env.get("INFOMANIAK_AI_API_KEY")
  ? "database"
  : "sovereign"
const PRICING_MODEL = Deno.env.get("OPENAI_PRICING_MODEL") ?? Deno.env.get("OPENAI_MEAL_MODEL") ?? "gpt-5.4-mini"

// THE FALLBACK IS ALWAYS SOVEREIGN. When the primary answers 429 or 5xx, the SAME
// request goes once more to a model on the Infomaniak product:
//   - primary Infomaniak → the OTHER Infomaniak model (Qwen3.8 reads images too, per
//     CLINICAL lib/sovereign/models.ts; gemma reads text). A second model, same provider.
//   - primary OpenAI (MEAL_AI_PROVIDER=openai) → Infomaniak's own model for that input.
//     That is the direction the published consents allow; the reverse — a sovereign
//     primary spilling to OpenAI when Geneva is busy — never happens here.
// 2026-11-08: OpenAI answered 429 to every photo for 36 hours and there was no second
// door. SOVEREIGN_VISION_FALLBACK_MODEL / SOVEREIGN_TEXT_FALLBACK_MODEL override the
// model; an empty value switches the fallback off; a value equal to a sovereign primary
// is ignored (same dice). No Infomaniak key, no fallback.
type Target = { upstream: Upstream; model: string }
function fallbackTarget(kind: "vision" | "text", primary: Upstream): Target | null {
  const sovereignPrimary = kind === "vision" ? SOVEREIGN_UPSTREAM.visionModel : SOVEREIGN_UPSTREAM.textModel
  const secondSovereign = kind === "vision" ? "Qwen/Qwen3.8-27B-FP8" : "google/gemma-4-31B-it"
  const raw = Deno.env.get(kind === "vision" ? "SOVEREIGN_VISION_FALLBACK_MODEL" : "SOVEREIGN_TEXT_FALLBACK_MODEL")
  const model = raw === undefined ? (primary.openai ? sovereignPrimary : secondSovereign) : raw.trim()
  if (!model || !SOVEREIGN_UPSTREAM.key) return null
  if (!primary.openai && model === sovereignPrimary) return null
  return { upstream: SOVEREIGN_UPSTREAM, model }
}

// The two Infomaniak models the sovereign pricing asks, in order: Qwen 3.8 (text), then gemma as the second door.
// SOVEREIGN_PRICING_MODEL overrides the first.
const SOVEREIGN_PRICING_TARGETS: SovereignTarget[] = SOVEREIGN_UPSTREAM.key
  ? [...new Set([Deno.env.get("SOVEREIGN_PRICING_MODEL")?.trim() || SOVEREIGN_UPSTREAM.textModel, SOVEREIGN_UPSTREAM.visionModel])]
    .filter(Boolean)
    .map((model) => ({ base: SOVEREIGN_UPSTREAM.base, key: SOVEREIGN_UPSTREAM.key as string, model }))
  : []

// The longest answer paid for. A plate is 66-81 tokens in the measurements above; 20 stated foods with their flags stay under 1,500.
const MAX_ANSWER_TOKENS = 3000

export const IDENTIFY_CONFIGURED = Boolean(API_KEY)
/** The refusal both entry points return when the selected provider has no key. */
export const IDENTIFY_NOT_CONFIGURED = `${UPSTREAM.keyName} not configured in Supabase secrets (MEAL_AI_PROVIDER=${IDENTIFY_PROVIDER})`

const SYSTEM = `You are a nutrition vision assistant for a functional-health app.
Your ONLY job is to IDENTIFY what is on the plate and estimate each portion in grams. Do NOT estimate calories, macros or micronutrients — a reference nutrition database prices every item afterwards, so a number from you would only be overwritten.
Goal: a good ESTIMATE of what is on the plate so we can understand how the body reacts to food — NOT clinical precision.
Decompose composite dishes and sauces into base ingredients (e.g. pesto -> basil, pine nuts, parmesan, olive oil, garlic).
Name each item AS EATEN, stating cooked/raw when it changes the food: "cooked brown rice" not "brown rice", "boiled lentils" not "lentils", "cooked pasta" not "pasta". Rice, pasta, legumes and grains roughly TRIPLE in weight when cooked, so the state changes the numbers about threefold.
NEVER output an aggregate placeholder such as "dinner items", "lunch items", "breakfast items", "Total Meal" or "snacks". List the actual foods. If ONE food among several is unclear, give your best guess for that single food — but if the input as a whole shows you nothing identifiable (no image, and a description naming no actual food), return "items":[] rather than inventing a plausible meal. An empty list is correct and useful; an invented meal is not.
Portion hints: dinner plate 400-600g; palm of protein 100-130g; fist of starch 150-200g; thumb of fat 15-20g; handful of nuts 30g.
Respond with STRICT minified JSON only (no markdown, no prose), exactly this shape:
{"dish_name":string,"items":[{"name":string,"estimated_grams":number,"flags":[string]}],"confidence":number,"coverage":"full"|"partial","coverage_note":string}
Also judge whether you can see the whole meal. Use "coverage":"partial" when a plate is cut off by the frame, a container's contents are hidden, or food is clearly out of shot; "full" otherwise. When partial, add "coverage_note": one short phrase naming what you cannot see. Never add items for food you cannot see — report it as missing, do not guess it.
"flags" per item: zero or more of EXACTLY these keys (use [] when none clearly apply; judge the food as prepared, not its category):
- "antiInflammatory": actively calms inflammation (oily fish, olive oil, berries, leafy greens, turmeric, ginger)
- "fiber": meaningful fiber, >=3g for the portion
- "protein": solid protein contribution, >=12g for the portion
- "omega3": rich in omega-3 (oily fish, walnuts, chia, flax)
- "probiotic": live cultures (yogurt, kefir, kimchi, sauerkraut, miso, kombucha)
- "micronutrientDense": exceptional micronutrient density (organ meats, shellfish, eggs, sardines)
- "antioxidant": antioxidant-rich (berries, cacao, green tea, colorful plants)
- "healthyFats": predominantly unsaturated fats (olive oil, avocado, nuts, seeds)
- "boneSupport": notable calcium (dairy, sardines with bones, tofu, kale)
- "hydrating": very high water content (cucumber, melon, soups, broths)
- "inflammatory": pro-inflammatory as prepared (deep-fried, cured/processed meat, refined + sugary)
- "fastSugars": fast glucose hit (sweets, syrups, juices, white bread/rice)
- "sodium": salt-heavy (cured, brined, canned, heavily sauced)
- "ultraProcessed": industrial formulation (nuggets, sodas, instant/packaged snacks)
- "allergen": one of the big allergens is the main ingredient (peanut, shellfish, gluten, sesame)`

function stripFences(s: string): string {
  return s.replace(/^\s*```(?:json)?/i, "").replace(/```\s*$/i, "").trim()
}

export type IdentifyInput = {
  imageBase64?: string
  /** Multi-photo meals — several plates, or one plate framed in pieces. The
   *  single-image field above is the one-element form and still takes priority
   *  for every shipped caller. */
  imageBase64s?: string[]
  imageUrl?: string
  description?: string
  /**
   * Foods and portions the MEMBER stated, structured. When present they go into
   * the prompt AS FACTS and are then ENFORCED on the way out (applyStatedGrams),
   * because a prompt is not a guarantee. Empty/absent on every photo capture and
   * on every shipped client, which is what makes the whole field additive.
   * See `_shared/stated-items.ts` for why this exists.
   */
  statedItems?: StatedItem[]
}
/** `from_habit` is set only by the habits step (habits.ts) on an item a member's habit added or changed — never by
 *  the model. Absent means the photo said it. */
export type IdentifiedItem = { name: string; estimated_grams: number; flags: FoodFlagKey[]; from_habit?: boolean }

export type IdentifySuccess = {
  ok: true
  dish_name: string
  items: IdentifiedItem[]
  duplicates_dropped: number
  confidence: number | null
  /** Did the model believe it saw the whole meal? Never null — sanitiseCoverage
   *  fails open to "full", so an older model or a malformed response is silent
   *  rather than nagging. */
  coverage: Coverage
  /** One short phrase naming what it could not see. Null when there is nothing
   *  usable; the nudge card carries its own sentence. */
  coverage_note: string | null
  model: string
  elapsed_ms: number
  /** Set by the habits step (habits.ts withMealHabits) on a PHOTO meal: the model's own list, before any habit
   *  touched `items`. completionPatch records THIS as `resolution_meta.identified`, never the post-habit list, or
   *  the learner would read its own habits back as the member's corrections. Absent on text/voice meals. */
  model_items?: IdentifiedItem[]
  /** The habit rule keys applied to `items` (`[]` when none). Recorded as `resolution_meta.habits_applied` — it is how
   *  the learner tells "the member kept the habit" from "the member undid it", and its presence is what lets a meal
   *  into the learner at all. Absent on text/voice meals. */
  habits_applied?: string[]
}

export type IdentifyFailure = {
  ok: false
  /** The body + status analyze-meal returns for this failure (`error`, `code`,
   *  `retryable`, `status` as since v58), carried out of here rather than rebuilt
   *  at the call site so the response contract cannot drift. Never the provider's
   *  error text nor the model's output (`details` and `raw` until 2026-12-28; no
   *  client read them for anything but an error line). */
  response: { body: Record<string, unknown>; status: number }
  /** Already sanitised, safe for `analysis_last_error`. Built only from status
   *  codes and Error messages — never from `raw`. */
  technical: string
  /** `true` => do not retry: the request itself is wrong and eight more rolls
   *  just burn the budget. A hang, a 5xx or a 429 is transient by definition. */
  permanent: boolean
  /** The upstream said 429 (primary or fallback). The schedule treats this as
   *  "wait", not "try again": see RATE_LIMIT_RETRY_S. */
  rateLimited: boolean
  /** Seconds the upstream asked us to wait (`Retry-After`), when it said. */
  retryAfterS: number | null
  elapsed_ms: number
}

export type IdentifyResult = IdentifySuccess | IdentifyFailure

/**
 * `mayAnthropic`: whether this meal's owner is an account of ORBI_ANTHROPIC_USER_IDS (../orbi-anthropic.ts), asked only once
 * OpenAI has refused. For that account Claude reads the photo then (owner, 2026-12-23: "au cas où on n'a plus de OpenAI"); for every
 * other member the fallback stays Infomaniak alone, as the published consents say.
 */
export async function identifyMeal(input: IdentifyInput, mayAnthropic?: () => Promise<boolean>): Promise<IdentifyResult> {
  const { imageBase64, imageBase64s, imageUrl, statedItems } = input
  // analyze-meal refuses longer words at the door. The retry worker reads them off a row the member can write themselves: cut here.
  const description = input.description?.slice(0, MEAL_LIMITS.wordsChars)
  const stated = statedItems ?? []

  // One image or four, the payload is built in exactly one place. At N=1 it is
  // byte-identical to what has shipped since v56 — locked by identify-parts.test.ts,
  // which matters because every latency and hang figure quoted above was measured
  // against those exact strings.
  const base64s = imageBase64s?.length ? imageBase64s : imageBase64 ? [imageBase64] : []
  const imageUrls = imageUrl
    ? [imageUrl]
    : base64s.slice(0, MAX_IDENTIFY_IMAGES).map((b) => `data:image/jpeg;base64,${b}`)
  const userParts = buildIdentifyUserParts({ description, imageUrls, statedItems: stated })

  // The meal exception lets OpenAI see the photo and food names, never the member's own words.
  // A typed description without a structured list is therefore identified on the sovereign
  // upstream, whatever MEAL_AI_PROVIDER says (buildIdentifyUserParts drops it when a list exists).
  const freeText = !stated.length && Boolean(description?.trim())
  const primary: Upstream = freeText && UPSTREAM.openai ? SOVEREIGN_UPSTREAM : UPSTREAM
  if (!primary.key) {
    return {
      ok: false,
      response: { status: 500, body: { error: `${primary.keyName} not configured in Supabase secrets` } },
      technical: sanitiseError(`${primary.keyName} not configured`, "NOT_CONFIGURED"),
      permanent: false,
      rateLimited: false,
      retryAfterS: null,
      elapsed_ms: 0,
    }
  }
  let model = imageUrls.length ? primary.visionModel : primary.textModel
  const fallback = fallbackTarget(imageUrls.length ? "vision" : "text", primary)

  // RELIABILITY IS PRIORITISED OVER LATENCY here, by explicit decision.
  //
  // The upstream hangs at the connection level on roughly HALF of all attempts.
  // A hang never recovers, but a fresh connection succeeds immediately and a
  // success is fast (~1.2s model). So attempts are HEDGED — fired while the
  // previous is still in flight, first answer wins — rather than sequential,
  // which would add each timeout to the worst case.
  //
  // MEASURED, not assumed. Solving for the per-attempt hang rate p across two
  // different attempt counts is what shows the hangs are INDEPENDENT:
  //
  //   v58, 2 attempts   27.3% fail (16/22)   p = 0.523
  //   v59, 3 attempts   16.0% fail ( 4/25)   p = 0.543
  //
  // p is stable across configurations, and v58's p predicts v59 at 85.7% against
  // 84.0% observed. Correlated hangs would have made the third attempt buy far
  // less than that. So the real curve is ~47/72/85 for 1/2/3 attempts.
  //
  // The cost is real and worth stating: up to 3 concurrent upstream calls, so
  // AI spend rises on the slow fraction. The common case is untouched — when the
  // first attempt answers in ~1.2s the hedges never fire.
  //
  // The 9000ms deadline is deliberately ABOVE the old 6-7s target. A rare 10s
  // wait beats a 16% failure rate for someone photographing a meal.
  //
  // Hedging inside ONE request cannot beat ~85%. The remaining 15% is what the
  // retry worker exists for — see docs/plans/2026-07-29-async-meal-pipeline.md.
  //
  // OpenAI does not hang at the connection level, so it gets the opposite trade:
  // ONE attempt with a longer deadline (a vision answer takes seconds, not ~1.2s),
  // and a single late hedge as insurance instead of three calls on every slow
  // photo. 20s keeps the whole request inside the app's 30s request timeout.
  const openai = primary.openai
  const MODEL_DEADLINE_MS = Number(Deno.env.get("ANALYZE_MEAL_TIMEOUT_MS") ?? (openai ? "20000" : "9000"))
  const HEDGE_AFTER_MS = Number(Deno.env.get("ANALYZE_MEAL_HEDGE_MS") ?? (openai ? "10000" : "1800"))
  const HEDGE_2_AFTER_MS = Number(Deno.env.get("ANALYZE_MEAL_HEDGE_2_MS") ?? (openai ? "Infinity" : "3600"))

  const payloadFor = (m: string, toOpenAI: boolean) =>
    toOpenAI
      ? {
        model: m,
        messages: [
          { role: "system", content: SYSTEM },
          { role: "user", content: userParts },
        ],
        // No temperature: the GPT-5 family rejects anything but the default.
        // json_object guarantees one JSON object, which the parse below expects.
        response_format: { type: "json_object" },
        reasoning_effort: "none",
        // Not `max_tokens`: the GPT-5 family refuses that name.
        max_completion_tokens: MAX_ANSWER_TOKENS,
      }
      : {
        model: m,
        messages: [
          { role: "system", content: SYSTEM },
          { role: "user", content: userParts },
        ],
        temperature: 0.2,
        max_tokens: MAX_ANSWER_TOKENS,
        stream: false,
        // Qwen quirk (mirrors chatbot-message / generate-periodic-report):
        // disable thinking-mode so the JSON lands in message.content.
        reasoning_effort: "none",
      }

  const startedAt = Date.now()
  // ONE shared wall-clock deadline for both attempts. The hedge does not get its
  // own budget on top — it inherits whatever is left, so the ceiling is
  // MODEL_DEADLINE_MS no matter how many attempts are in flight.
  const deadline = startedAt + MODEL_DEADLINE_MS

  // One hedged race against ONE target (upstream + model). `won` is per race, so the
  // fallback race below starts with its own hedges rather than inheriting a settled flag.
  const raceModel = (t: Target, delays: number[]): Promise<Response> => {
    let won = false
    const payload = payloadFor(t.model, t.upstream.openai)
    const attempt = async (delayMs: number): Promise<Response> => {
      if (delayMs > 0) await new Promise((r) => setTimeout(r, delayMs))
      // The primary already came back — do not add a pointless second call to an
      // upstream that is struggling. (Promise.any has resolved; this rejection is
      // absorbed by the race.)
      if (won) throw new Error(`hedge not needed (+${delayMs}ms)`)
      const remaining = deadline - Date.now()
      if (remaining <= 0) throw new Error(`no budget left for attempt (+${delayMs}ms)`)
      const ac = new AbortController()
      const timer = setTimeout(() => ac.abort(), remaining)
      try {
        const r = await fetch(`${t.upstream.base}/chat/completions`, {
          method: "POST",
          headers: { Authorization: `Bearer ${t.upstream.key}`, "Content-Type": "application/json" },
          body: JSON.stringify(payload),
          signal: ac.signal,
        })
        // Read the body inside the deadline, so a slow stream cannot outlive it —
        // and so whichever attempt wins the race is FULLY materialised, never a
        // header-only response whose stream is still tied to a dying connection.
        const text = await r.text()
        won = true
        // Only Retry-After survives the copy: it is the one header the schedule reads.
        const retryAfter = r.headers.get("retry-after")
        return new Response(text, { status: r.status, headers: retryAfter ? { "retry-after": retryAfter } : undefined })
      } finally {
        clearTimeout(timer)
      }
    }
    return Promise.any(delays.map((d) => attempt(d)))
  }

  // A hedge scheduled at or past the deadline could never run — leave it out
  // rather than park a timer that outlives the request.
  const delays = [0, HEDGE_AFTER_MS, HEDGE_2_AFTER_MS].filter((d, i) => i === 0 || d < MODEL_DEADLINE_MS)

  let resp: Response
  // The primary's refusal, kept for the error text when the fallback fails too.
  let primaryRefusal: { model: string; status: number } | null = null
  try {
    resp = await raceModel({ upstream: primary, model }, delays)
    // 429 or 5xx from the primary: the same request, once, to the sovereign
    // fallback — while there is budget for it. A 4xx that is not 429 means the
    // REQUEST is wrong and would be just as wrong there.
    // No credit left is a 429; a key that is gone is a 401 or 403.
    if (!resp.ok && UPSTREAM.openai && [401, 402, 403, 429].concat(resp.status >= 500 ? [resp.status] : []).includes(resp.status) && mayAnthropic && (await mayAnthropic().catch(() => false))) {
      const refused = resp.status
      const text = await askAnthropic({
        name: "identify",
        system: SYSTEM,
        messages: [{ role: "user", content: userParts.map((p) => (p.type === "text" ? p.text : "")).filter(Boolean).join("\n") }],
        images: imageUrl ? [imageUrl] : base64s.slice(0, MAX_IDENTIFY_IMAGES),
        // A part of the time is kept for Infomaniak.
        budgetMs: Math.max(2_000, (deadline - Date.now()) * 0.7),
      })
      if (text !== null) {
        primaryRefusal = { model, status: refused }
        model = orbiModel()
        resp = new Response(JSON.stringify({ choices: [{ message: { content: text } }] }), { status: 200 })
      }
    }
    const worthFallback = !resp.ok && (resp.status === 429 || resp.status >= 500)
    if (worthFallback && fallback && deadline - Date.now() > 1000) {
      primaryRefusal = { model, status: resp.status }
      try {
        const second = await raceModel(fallback, [0])
        // Carry the longer Retry-After forward when both refuse.
        const ra1 = resp.headers.get("retry-after"), ra2 = second.headers.get("retry-after")
        resp = second
        if (!second.ok && ra1 && (!ra2 || Number(ra1) > Number(ra2))) {
          resp = new Response(await second.text(), { status: second.status, headers: { "retry-after": ra1 } })
        }
        model = fallback.model
      } catch (e) {
        // The fallback hung or had no budget: the primary's answer stands.
        console.log(`[identify] fallback ${fallback.model} did not answer: ${e instanceof Error ? e.name : "error"}`)
      }
    }
  } catch (e) {
    const elapsed = Date.now() - startedAt
    // An honest, fast, RETRYABLE failure — not a gateway 504 the app cannot
    // interpret. The client can offer "try again" instead of hanging.
    const details = e instanceof AggregateError
      ? e.errors.map((x) => String(x)).join(" | ")
      : String(e)
    return {
      ok: false,
      response: {
        status: 503,
        body: {
          error: "The nutrition model did not respond in time",
          code: "UPSTREAM_TIMEOUT",
          retryable: true,
          elapsed_ms: elapsed,
        },
      },
      technical: sanitiseError(details, "UPSTREAM_TIMEOUT"),
      permanent: false,
      rateLimited: false,
      retryAfterS: null,
      elapsed_ms: elapsed,
    }
  }

  const raw = await resp.text()
  if (!resp.ok) {
    // A 4xx that is not 429 means the request itself is wrong. A 5xx or a 429 is
    // transient and worth another dice roll.
    const permanent = resp.status >= 400 && resp.status < 500 && resp.status !== 429
    const rateLimited = resp.status === 429 || primaryRefusal?.status === 429
    const retryAfterRaw = Number(resp.headers.get("retry-after") ?? "")
    const retryAfterS = Number.isFinite(retryAfterRaw) && retryAfterRaw > 0 ? Math.round(retryAfterRaw) : null
    // Status codes and model ids only — never `raw` — so this stays safe for the
    // row. When the second model refused too, the text names it: an operator
    // reading analysis_last_error must see that BOTH sovereign models said no.
    const where = primaryRefusal
      ? `vision model returned HTTP ${primaryRefusal.status}; fallback ${model} HTTP ${resp.status}`
      : `vision model returned HTTP ${resp.status}`
    return {
      ok: false,
      response: { status: 502, body: { error: "Vision model error", status: resp.status } },
      // Note what is NOT here: `raw`, neither for the caller nor for the database.
      technical: sanitiseError(where, "UPSTREAM_HTTP"),
      permanent,
      rateLimited,
      retryAfterS,
      elapsed_ms: Date.now() - startedAt,
    }
  }

  // ⚠ The coverage keys are read off THIS parse and no other. The crop spike
  // (spec §12) found the model fences its JSON on the PARTIAL response while the
  // full-frame control returned bare JSON — so a second parser written for
  // coverage would break partial meals ONLY, leaving full meals green and the
  // nudge silently dead. One stripFences, one JSON.parse, everything downstream.
  let parsed: { dish_name?: string; items?: unknown[]; confidence?: number; coverage?: unknown; coverage_note?: unknown }
  try {
    const msg = JSON.parse(raw)?.choices?.[0]?.message ?? {}
    let content = stripFences(String(msg.content ?? ""))
    if (!content && typeof msg.reasoning === "string") {
      // Qwen sometimes emits into `reasoning` despite reasoning_effort none.
      const m = msg.reasoning.match(/\{[\s\S]*\}/)
      if (m) content = m[0]
    }
    const decoded: unknown = JSON.parse(content)
    // gemma occasionally returns an ARRAY of dish objects instead of the single
    // object the prompt demands — observed on 1 of 8 real photos in the Phase 5
    // benchmark. Without this branch that meal 502s as PARSE_ERROR, is marked
    // retryable, and re-enters the worker against the SAME model and image at
    // temperature 0.2 — a retry loop whose dice are loaded toward the same
    // wrong shape. Folding the array is strictly better than rejecting it: the
    // items are real, only the envelope is wrong. First dish names the meal;
    // all items are kept (a plate photographed as two dishes is still one meal).
    if (Array.isArray(decoded)) {
      const dishes = decoded as { dish_name?: string; items?: unknown[]; confidence?: number; coverage?: unknown; coverage_note?: unknown }[]
      parsed = {
        dish_name: dishes.map((d) => d?.dish_name).find((n) => typeof n === "string" && n),
        items: dishes.flatMap((d) => (Array.isArray(d?.items) ? d.items : [])),
        confidence: dishes[0]?.confidence,
        // ANY dish reporting partial makes the MEAL partial. A model that split
        // its answer per plate and flagged only the cut-off one is right, and
        // taking dishes[0] would throw that away.
        coverage: dishes.some((d) => sanitiseCoverage(d?.coverage) === "partial") ? "partial" : "full",
        coverage_note: dishes.map((d) => d?.coverage_note).find((n) => typeof n === "string" && n),
      }
    } else {
      parsed = decoded as { dish_name?: string; items?: unknown[]; confidence?: number; coverage?: unknown; coverage_note?: unknown }
    }
  } catch (e) {
    return {
      ok: false,
      response: { status: 502, body: { error: "Could not parse model output" } },
      // Unparseable output is a bad roll of the same dice, not a bad request —
      // the identical input parses fine on the next attempt. Retryable.
      // The kind of error only: the parser's message quotes the text it could not read.
      technical: sanitiseError(e instanceof Error ? e.name : "error", "PARSE_ERROR"),
      permanent: false,
      rateLimited: false,
      retryAfterS: null,
      elapsed_ms: Date.now() - startedAt,
    }
  }

  // Zero-gram zero-kcal entries are model artifacts, not food: they render as an
  // empty row in the meal-items UI and would reach the food resolver. Dropped
  // deterministically here, server-side — never relying on the prompt.
  const numeric = (v: unknown): number => {
    const x = typeof v === "string" ? Number(v) : v
    return typeof x === "number" && isFinite(x) ? x : 0
  }
  const hasSubstance = (it: { estimated_grams?: unknown; kcal?: unknown }): boolean =>
    numeric(it?.estimated_grams) > 0 || numeric(it?.kcal) > 0

  // Model flags are untrusted — keep only canonical keys (good-first order),
  // drop the field entirely when none survive (the app falls back to its
  // keyword heuristics for flag-less items).
  const identifiedRaw: IdentifiedItem[] = applyStatedGrams(
    (Array.isArray(parsed.items) ? parsed.items : [])
      .map((it) => it as { name?: unknown; estimated_grams?: unknown; kcal?: unknown; flags?: unknown })
      .filter((it) => it && typeof it.name === "string" && it.name.trim() !== "" && hasSubstance(it))
      .map((it) => ({
        // A portion glued onto the NAME is the exact defect this whole path
        // exists to close, and the model is not the only way it can arrive —
        // so it is stripped deterministically here, for every caller, photo
        // included. "16% fat beef" and "87% Dark Chocolate" are untouched: the
        // pattern needs a number AND a unit AND the end of the string.
        name: stripTrailingQuantity(String(it.name).trim()),
        estimated_grams: numeric(it.estimated_grams),
        flags: sanitizeFlags(it.flags),
      })),
    // BEFORE the duplicate collapse below, never after: that collapse is keyed
    // on (name, grams), so re-writing the grams afterwards could leave two rows
    // that are now identical and were let through as distinct.
    stated,
  )

  // The model nondeterministically repeats an item. Measured on v57: 4 of 11
  // responses listed "olive oil" 20 g twice, and the resolver dutifully priced
  // both — 639 kcal became 816. Same input, same deploy.
  //
  // Only an EXACT (name, grams) repeat is collapsed. Two rows of the same food
  // with DIFFERENT grams are kept, because that is how a real second helping
  // looks and merging them would invent a portion the patient did not eat.
  // Summing the grams of an exact duplicate would be equally wrong: two
  // identical 20 g olive-oil rows are one 20 g pour reported twice, not 40 g.
  const seenIdentity = new Set<string>()
  const items: IdentifiedItem[] = []
  for (const it of identifiedRaw) {
    const key = `${it.name.toLowerCase().replace(/\s+/g, " ").trim()}|${it.estimated_grams}`
    if (seenIdentity.has(key)) continue
    seenIdentity.add(key)
    items.push(it)
  }

  return {
    ok: true,
    dish_name: typeof parsed.dish_name === "string" ? parsed.dish_name : "Meal",
    items,
    duplicates_dropped: identifiedRaw.length - items.length,
    confidence: typeof parsed.confidence === "number" ? parsed.confidence : null,
    coverage: sanitiseCoverage(parsed.coverage),
    coverage_note: sanitiseCoverageNote(parsed.coverage_note),
    model,
    elapsed_ms: Date.now() - startedAt,
  }
}

// ---------------------------------------------------------------------------
// PRICING — identified names -> reference-row numbers
// ---------------------------------------------------------------------------
//
// Every number below this line comes from a reference row, never from the
// model. No external network is involved: the resolver reads our own Postgres
// and the query embedding is produced by `Supabase.ai` INSIDE the Edge Runtime.
// That is why the worker never retries this half — a throw here is a bug, not
// a dice roll.
export type MergedItem = ResolvedItem & { flags?: FoodFlagKey[]; from_habit?: boolean }
export type MealTotals = { kcal: number; protein_g: number; carbs_g: number; fat_g: number; fiber_g: number }
export type PricedMeal = {
  items: MergedItem[]
  resolved: ResolvedItem[]
  totals: MealTotals
  micros: Record<string, number | null>
  scores: MealScores
  /** Where the numbers came from (`resolution_meta.pricing`): the source, its model, how long, how many foods fell
   *  back to the database. Absent on an empty meal. */
  pricing?: {
    source: PricingSource
    model: string | null
    ms: number
    /** Foods that went down the resolver's ladder because this source could not price them. */
    fallback: number
    pinned: number
    /** Sovereign only: how each food was priced. */
    counts?: SovereignCounts
  }
  /** The full-catalogue merge (catalogue-nutrients.ts): micro_coverage additions, metrics, version, error. Absent on
   *  an empty meal. `micros` above is already its `micronutrient_totals`. */
  catalogue?: CatalogueMerge<MergedItem>
}

/** A fresh object every call — the result is handed straight to JSON.stringify
 *  and to a DB write, and a shared frozen singleton is a footgun waiting for
 *  the first caller that decorates it. */
export function emptyPriced(): PricedMeal {
  return {
    items: [],
    resolved: [],
    totals: { kcal: 0, protein_g: 0, carbs_g: 0, fat_g: 0, fiber_g: 0 },
    micros: {},
    scores: scoreMeal([]),
  }
}

/** Indexes priced by the resolver whatever the source: placeholders, and the names this member corrected (tier 0a).
 *  One query finds the corrections among this meal's names; an error just means none are pinned. */
async function pinnedIndexes(
  db: SupabaseClient,
  asked: Array<{ name: string; grams: number }>,
  patientId: string | null,
): Promise<Set<number>> {
  const pinned = new Set<number>()
  asked.forEach((it, i) => {
    if (isPlaceholder(it.name)) pinned.add(i)
  })
  if (!patientId) return pinned
  const keys = [...new Set(asked.map((it) => aliasKey(it.name)).filter(Boolean))]
  if (!keys.length) return pinned
  try {
    const { data } = await db.from("nb_patient_food_aliases").select("alias_norm")
      .eq("patient_id", patientId).in("alias_norm", keys)
    const corrected = new Set(((data ?? []) as Array<{ alias_norm: string }>).map((r) => r.alias_norm))
    asked.forEach((it, i) => {
      if (corrected.has(aliasKey(it.name))) pinned.add(i)
    })
  } catch {
    // The ladder still reads tier 0a for anything that falls back; a lost lookup is never a lost meal.
  }
  return pinned
}

/** The reference plane as the sovereign pricing reads it: candidates in one RPC, then the chosen rows. PostgREST
 *  errors are values here — a failed read throws, and priceSovereign treats it as "the table had nothing". */
function referenceDb(db: SupabaseClient): ReferenceDb {
  return {
    async candidates(terms) {
      const { data, error } = await db.rpc("match_food_reference", { q_terms: terms, per_term: 6 })
      if (error) throw new Error(error.message)
      return ((data ?? []) as Array<Candidate & { sim: number | string }>).map((c) => ({ ...c, sim: Number(c.sim) }))
    },
    async rows(ids) {
      const { data, error } = await db.from("nb_food_items").select("*").in("id", ids)
      if (error) throw new Error(error.message)
      return (data ?? []) as Array<Record<string, unknown>>
    },
  }
}

/**
 * `db` must be able to read the reference plane (`nb_food_items`,
 * `nb_food_aliases`, `match_food_items`, `match_food_products`). Both callers
 * pass a SERVICE-ROLE client for this and this only — reference data is not
 * patient data, and the interactive path has always done it this way. The
 * patient's own row is written with a different, user-scoped client.
 *
 * `patientId` turns on the resolver's TIER 0A — the read half of the correction
 * loop, which prices a name from the row this patient themselves pinned to it.
 *
 * 🚨 IT MUST COME FROM THE MEAL ROW (`nb_meal_logs.patient_id`), NOT A REQUEST.
 * Because `db` is service-role, RLS is not the boundary on that read: this
 * argument is. The interactive caller reads the id under the patient's own JWT,
 * so RLS has already proved they own the row; the worker selects its own work and
 * takes no id from anyone. Omit it and tier 0a never issues a query.
 */
export async function priceMeal(
  db: SupabaseClient,
  identified: IdentifiedItem[],
  patientId: string | null = null,
): Promise<PricedMeal> {
  if (!identified.length) return emptyPriced()

  const startedAt = Date.now()
  const asked = identified.map((it) => ({ name: it.name, grams: it.estimated_grams }))
  const fromDatabase = (subset: typeof asked) =>
    resolveItems(
      // The one specifier cast — see the import header.
      db as unknown as ResolverClient,
      new Supabase.ai.Session("gte-small"),
      subset,
      patientId,
    )
  let resolved: ResolvedItem[]
  let fallback = 0
  let pinnedCount = 0
  let pricingModel: string | null = null
  let counts: SovereignCounts | undefined
  if ((PRICING_SOURCE === "openai" && PRICING_KEY) || (PRICING_SOURCE === "sovereign" && SOVEREIGN_PRICING_TARGETS.length)) {
    // PINNED FIRST, by the resolver, never by a model: a placeholder ("dinner items") is not a food, and a food this
    // member corrected is priced from the row THEY chose (tier 0a — a hit costs one indexed read, no embedding).
    const pinned = await pinnedIndexes(db, asked, patientId)
    pinnedCount = pinned.size
    const open = asked.flatMap((_, i) => (pinned.has(i) ? [] : [i]))
    let ai: Array<ResolvedItem | null>
    if (PRICING_SOURCE === "sovereign") {
      const s = await priceSovereign(open.map((i) => asked[i]), SOVEREIGN_PRICING_TARGETS, referenceDb(db))
      ai = s.resolved
      pricingModel = s.model
      counts = s.counts
    } else {
      ai = await priceItemsWithOpenAI(open.map((i) => asked[i]), { apiKey: PRICING_KEY as string, model: PRICING_MODEL })
      pricingModel = PRICING_MODEL
    }
    const out: Array<ResolvedItem | null> = asked.map(() => null)
    open.forEach((i, k) => {
      out[i] = ai[k]
    })
    // The pinned foods, and any food the model path could not price (timeout, bad answer, "not a food"), go to the
    // database ladder together: a few items stay well inside the CPU budget that eight in a row exhaust.
    const missing = out.flatMap((r, i) => (r ? [] : [i]))
    fallback = missing.length - pinnedCount
    if (missing.length) {
      const fromDb = await fromDatabase(missing.map((i) => asked[i]))
      missing.forEach((i, k) => {
        out[i] = fromDb[k]
      })
    }
    resolved = out as ResolvedItem[]
  } else {
    resolved = await fromDatabase(asked)
  }
  const pricing = {
    source: PRICING_SOURCE,
    model: pricingModel,
    ms: Date.now() - startedAt,
    fallback,
    pinned: pinnedCount,
    ...(counts ? { counts } : {}),
  }

  // MERGE, by index. The resolver returns items in the order it was given them.
  //   from the RESOLVER: macros, micros, basis, food_item_id, needs_review,
  //                      components — everything numeric, plus its provenance
  //   from the MODEL:    the name the patient's plate was identified as, and the
  //                      per-item flags, which are judgements not measurements
  // `estimated_grams` comes from the resolver too, because it is the portion the
  // macros were actually computed at (roundGrams, the declared precision floor);
  // showing the model's raw grams beside a price computed from a rounded one
  // would put two different portions on the same row.
  const mergedItems: MergedItem[] = resolved.map((r, i) => {
    const flags = identified[i]?.flags ?? []
    return {
      ...r,
      name: identified[i]?.name ?? r.name,
      ...(flags.length ? { flags } : {}),
      // The habits mark rides from identification to the row the app reads, like the flags: only when true, so an
      // ordinary item never carries a `from_habit: false` the app would have to interpret.
      ...(identified[i]?.from_habit ? { from_habit: true } : {}),
    }
  })

  // Totals EXCLUDE `basis: 'unknown'`. That basis means "this name is not a
  // food" (an aggregate placeholder such as "dinner items"), and a placeholder
  // is not a zero-calorie ingredient — it is not an ingredient. Letting one into
  // the sum would license the caller to treat it as one.
  const priced = mergedItems.filter((it) => it.basis !== "unknown")
  const sum = (k: "kcal" | "protein_g" | "carbs_g" | "fat_g" | "fiber_g") =>
    priced.reduce((a, it) => a + (typeof it[k] === "number" ? it[k] : 0), 0)
  const totals: MealTotals = {
    kcal: Math.round(sum("kcal")),
    protein_g: Math.round(sum("protein_g")),
    carbs_g: Math.round(sum("carbs_g")),
    fat_g: Math.round(sum("fat_g")),
    fiber_g: Math.round(sum("fiber_g")),
  }

  // MICROS FROM THE FULL CATALOGUE (food_lines_nutrition_cat), ONE call for every catalogue line of the meal. The items
  // matched to an nb_food_items row (and decomposed recipes made of them) take that row's whole nutrient set — amino
  // acids, fatty acids, carotenoids — instead of its 34 cached columns; macros are not touched. `ai` and `estimated`
  // items are not sent and keep exactly what they had. Only food ids and grams go to our own Postgres.
  //
  // A failed call is never a failed meal: the items keep the micros they were priced with (today's behaviour) and
  // `resolution_meta.catalogue_error` says why. PostgREST errors are values — destructured and checked.
  //
  // Totals: a key is summed over the items that carry a number for it; a key no item carries is ABSENT, never 0 and
  // no longer null. "Nobody measured iodine here" and "there is no iodine" are different claims.
  const lines = catalogueLines(mergedItems)
  let catalogueResult: unknown = null
  let catalogueError: string | undefined
  if (lines.length) {
    try {
      const { data, error } = await db.rpc("food_lines_nutrition_cat", { p_lines: lines, p_servings: 1 })
      if (error) catalogueError = sanitiseError(error.message, "CATALOGUE")
      else catalogueResult = data
    } catch (e) {
      catalogueError = sanitiseError(e, "CATALOGUE")
    }
    if (catalogueError) console.warn(`[priceMeal] catalogue micros unavailable, keeping priced micros: ${catalogueError}`)
  }
  const catalogue = mergeCatalogueNutrients(mergedItems, catalogueResult)
  if (catalogueError) catalogue.catalogue_error = catalogueError
  const items = catalogue.items
  // resolved_foods carries the same per-item micros as the items, so a reader of either sees one set of numbers.
  const resolvedOut = resolved.map((r, i) => (items[i] === mergedItems[i] ? r : { ...r, micros: items[i].micros }))
  const micros = catalogue.micronutrient_totals

  // The rules engine sees the PRICED macros — the reference database's (directly, or
  // chosen by the sovereign path), an Infomaniak or OpenAI per-100 g estimate where
  // no row fits — never the identification model's guesses (it is told not to give any).
  return { items, resolved: resolvedOut, totals, micros, scores: scoreMeal(items), pricing, catalogue }
}

// ---------------------------------------------------------------------------
// The row writes — one definition, both callers
// ---------------------------------------------------------------------------
//
// The patches live here, not at the call sites, for the same reason the
// resolver was extracted: three copies of "which columns is a finished meal"
// drift, and the way you find out is a clinician looking at a meal whose totals
// and whose scores disagree.
//
// TWO WRITES, NOT N. Names land at `identificationPatch`, prices at
// `completionPatch`. N per-item writes would mean N realtime events, N
// re-renders and N times the write load, for an effect visually identical to a
// client-side stagger over data that has already arrived.

export type MealPatch = Record<string, unknown>

/** WRITE 1 of 2 — what the model saw. Unpriced, status `pricing`.
 *  `analysis_started_at` is refreshed so the 2-minute stale-claim clock covers
 *  the pricing phase rather than counting from before identification. */
export function identificationPatch(ident: IdentifySuccess, now: Date = new Date()): MealPatch {
  return {
    name: ident.dish_name,
    ai_identified_foods: ident.items,
    // WRITE 1, not WRITE 2, and that is the point: coverage is an identification
    // fact, and this write is what the confirm screen's realtime subscription
    // already fires on — so the nudge lands in the same frame as the foods.
    analysis_coverage: ident.coverage,
    coverage_note: ident.coverage_note,
    analysis_status: "pricing",
    analysis_started_at: now.toISOString(),
  }
}

/** WRITE 2 of 2 — every number, then `complete`.
 *  `protocolFlags === null` means no active protocol, and the column is then
 *  left untouched: SQL null = "not computed", `[]` = "computed, meal clean".
 *  That distinction is load-bearing in lib/report/protocol-block.ts. */
export function completionPatch(
  ident: IdentifySuccess,
  priced: PricedMeal,
  attempts: number,
  protocolFlags: ProtocolFlag[] | null,
  now: Date = new Date(),
): MealPatch {
  const basis: Record<string, number> = {}
  for (const r of priced.resolved) basis[r.basis] = (basis[r.basis] ?? 0) + 1
  return {
    ai_identified_foods: priced.items,
    // NOT a duplicate of ai_identified_foods. That column carries the name the
    // patient's plate was identified AS; this one carries the reference row it
    // was priced FROM, with basis / food_item_id / needs_review / components.
    // Keeping both is what lets a clinician see that "Low fat Quark" was priced
    // as peanut flour without having to ask the patient anything.
    resolved_foods: priced.resolved,
    resolution_meta: {
      model: ident.model,
      // WHAT THE MODEL SAW, kept apart from ai_identified_foods: that column is rewritten here (priced items) and again
      // by the app when the member edits the meal. This is the only record of the model's own list — what the meal
      // model review judges, and what learning the member's habits compares their edits against.
      // On a photo meal the habits step has already rewritten ident.items; model_items is the list the model returned.
      identified: (ident.model_items ?? ident.items).map((it) => ({ name: it.name, grams: it.estimated_grams })),
      ...(ident.habits_applied ? { habits_applied: ident.habits_applied } : {}),
      confidence: ident.confidence,
      duplicates_dropped: ident.duplicates_dropped,
      identify_ms: ident.elapsed_ms,
      attempts,
      basis,
      needs_review: priced.resolved.filter((r) => r.needs_review).length,
      // How much of the nutrient list this meal really measured. Additive: totals above are summed as before.
      // + by_key / below_limit / catalogue_tracked / catalogue_measured from the full-catalogue merge.
      micro_coverage: { ...computeMicroCoverage(priced.items), ...(priced.catalogue?.micro_coverage ?? {}) },
      ...(priced.catalogue?.catalogue_version ? { catalogue_version: priced.catalogue.catalogue_version } : {}),
      ...(priced.catalogue?.nutrient_metrics ? { nutrient_metrics: priced.catalogue.nutrient_metrics } : {}),
      ...(priced.catalogue?.catalogue_error ? { catalogue_error: priced.catalogue.catalogue_error } : {}),
      ...(priced.pricing ? { pricing: priced.pricing } : {}),
      resolved_at: now.toISOString(),
    },
    total_calories: priced.totals.kcal,
    total_protein_g: priced.totals.protein_g,
    total_carbs_g: priced.totals.carbs_g,
    total_fat_g: priced.totals.fat_g,
    total_fiber_g: priced.totals.fiber_g,
    micronutrient_totals: priced.micros,
    inflammation_score: priced.scores.inflammation,
    glycemic_score: priced.scores.glycemic,
    gut_score: priced.scores.digestion,
    ...(protocolFlags !== null ? { protocol_flags: protocolFlags } : {}),
    analysis_status: "complete",
    analysis_last_error: null,
    analysis_next_retry_at: null,
    analysis_started_at: null,
  }
}

/** Something went wrong: back to `queued` with a backoff, or `needs_input` once
 *  the budget is spent. A ninth roll of the same dice is not a plan; asking the
 *  patient is. `opts.permanent` short-circuits straight to the terminal state —
 *  a failure no retry can fix.
 *
 *  ⚠ NOTE WHICH TERMINAL STATE, BECAUSE IT IS A DECISION AND NOT AN OVERSIGHT:
 *  a permanent failure resolves to `needs_input`, NOT to `failed`. This whole
 *  pipeline therefore never writes `failed` at all — five of the six statuses
 *  in the CHECK constraint are reachable from here.
 *
 *  `failed` means "nothing more can happen to this row". That is almost never
 *  true of a meal: the model may be permanently unable to read this photo, but
 *  the PATIENT can still say what they ate, and `needs_input` is the state that
 *  asks. Routing a 400 from the vision model to `failed` would close a door that
 *  is demonstrably still open, and would show the patient an error instead of a
 *  question. `failed` is left for a genuine dead end — a row whose photo is
 *  gone and whose patient cannot be reached — which nothing in this pipeline
 *  can currently detect. */
export function retryLaterPatch(
  reason: unknown,
  attempts: number,
  code: string,
  opts: { permanent?: boolean; now?: Date; rateLimited?: boolean; retryAfterS?: number | null; loggedAt?: string | null } = {},
): MealPatch {
  const now = opts.now ?? new Date()

  // RATE-LIMITED: the attempt bought nothing, so it is handed back, and the wait is
  // long and bounded by the clock, not the counter. `loggedAt` unknown (an older
  // caller) falls through to the attempt budget — never an unbounded wait.
  const sinceLogged = opts.loggedAt ? now.getTime() - Date.parse(opts.loggedAt) : NaN
  if (opts.rateLimited && opts.permanent !== true && Number.isFinite(sinceLogged)) {
    if (sinceLogged < RATE_LIMIT_MAX_WAIT_MS) {
      const waitS = Math.max(RATE_LIMIT_RETRY_S, opts.retryAfterS ?? 0)
      return {
        analysis_status: "queued",
        analysis_last_error: sanitiseError(reason, code),
        analysis_next_retry_at: new Date(now.getTime() + waitS * 1000).toISOString(),
        analysis_started_at: null,
        analysis_attempts: Math.max(0, attempts - 1),
      }
    }
    return needsInputPatch(reason instanceof Error ? reason.message : String(reason), code)
  }

  const exhausted = opts.permanent === true || attempts >= MAX_ATTEMPTS
  return {
    analysis_status: exhausted ? "needs_input" : "queued",
    analysis_last_error: sanitiseError(reason, code),
    analysis_next_retry_at: exhausted ? null : nextRetryAt(attempts, now),
    analysis_started_at: null,
  }
}

/** Identification failed. `ident.technical` is already scrubbed and
 *  sanitiseError inside retryLaterPatch is the second gate —
 *  `ident.response.body` may quote model output and is the one thing that must
 *  never reach this column. */
export function failurePatch(ident: IdentifyFailure, attempts: number, now: Date = new Date(), loggedAt: string | null = null): MealPatch {
  return retryLaterPatch(ident.technical, attempts, "IDENTIFY_FAILED", {
    permanent: ident.permanent,
    now,
    rateLimited: ident.rateLimited,
    retryAfterS: ident.retryAfterS,
    loggedAt,
  })
}

/** Terminal, and deliberately not an error state: this is the point where the
 *  patient — who always knows what they ate — is asked. */
export function needsInputPatch(reason: string, code = "NEEDS_INPUT"): MealPatch {
  return {
    analysis_status: "needs_input",
    analysis_last_error: sanitiseError(reason, code),
    analysis_next_retry_at: null,
    analysis_started_at: null,
  }
}

// `resolved_foods` and `resolution_meta` predate this work — they arrived from
// the CLINICAL repo against the same shared Postgres and nothing in APP has
// ever written them. They are PROVENANCE, not results.
const PROVENANCE_KEYS = ["resolved_foods", "resolution_meta"] as const

// Coverage is the SECOND pair of columns this function may legitimately not find.
// The migration and the deploy are separate events, and one unknown column makes
// PostgREST reject the WHOLE update — which would strand every meal in `pricing`
// rather than merely losing a verdict. Degrading is right; failing is not.
const COVERAGE_KEYS = ["analysis_coverage", "coverage_note"] as const

const DROPPABLE_KEYS = [...PROVENANCE_KEYS, ...COVERAGE_KEYS] as const

// PostgREST reports an unknown column as PGRST204 (schema cache) or 42703
// (Postgres undefined_column).
const UNDEFINED_COLUMN = new Set(["PGRST204", "42703"])

// The non-terminal statuses. `complete`, `needs_input` and `failed` are answers;
// these three are a row still being worked on. Must stay the exact complement of
// `TERMINAL_ANALYSIS_STATUSES` in lib/meal-log/analysis-status.ts.
//
// ⚠ KEEP THIS DECLARATION ON ONE LINE, WITH THE STATUSES AS PLAIN QUOTED
// LITERALS. lib/meal-log/__tests__/analysis-status-mirror.test.ts cannot import
// this module — Node chokes on the `npm:` and `https://esm.sh/` specifiers at
// the top of this file — so it enforces the complement by reading THIS FILE AS
// TEXT, matching /IN_FLIGHT_STATUSES\s*=\s*\[([^\]]*)\]/. Reformatting across
// lines, or building the array from a variable, does not silently weaken that
// guard (it fails rather than passing over an empty set) but it does break the
// build until someone updates the regex. Move it deliberately, not incidentally.
export const IN_FLIGHT_STATUSES = ["queued", "identifying", "pricing"] as const

/**
 * Apply a patch to one meal row. `.eq('id', …)` plus RLS is the protection on
 * the interactive path: a caller cannot reach another patient's row, because an
 * id belonging to someone else simply matches zero rows.
 *
 * Both provenance columns DO exist (jsonb, nullable — verified against
 * information_schema on 2026-07-30). The retry is kept anyway because the
 * CLINICAL repo runs its own migration sequence against this same Postgres and
 * the two sequences already collide, so these columns can move under us without
 * anything in this repo changing. One unknown column makes PostgREST reject the
 * WHOLE update, which would silently cost the meal its totals and strand the row
 * in `pricing`. Losing the provenance is a degradation; losing the numbers is
 * the bug this pipeline was built to stop. Never swallow it quietly: the log
 * line is the whole point.
 *
 * `onlyIfInFlight` guards the DOWNGRADES — the failure and needs_input patches.
 * The interactive call and the worker can legitimately be on the same row at
 * once (that is what the compare-and-set claim is for), and without this a
 * worker whose identification hung would flip a meal the patient already has on
 * screen from `complete` back to `queued`, re-analysing a finished meal and
 * rewriting its numbers. Result writes are deliberately NOT guarded: a result is
 * a result, and both writers converge on the same `complete`.
 *
 * Returns true when the row was written.
 */
export async function writeMealPatch(
  db: SupabaseClient,
  mealLogId: string,
  patch: MealPatch,
  label: string,
  opts: { onlyIfInFlight?: boolean } = {},
): Promise<boolean> {
  const run = (p: MealPatch) => {
    const q = db.from("nb_meal_logs").update(p).eq("id", mealLogId)
    return opts.onlyIfInFlight ? q.in("analysis_status", [...IN_FLIGHT_STATUSES]) : q
  }

  const { error } = await run(patch)
  if (!error) return true

  const hasDroppable = DROPPABLE_KEYS.some((k) => k in patch)
  if (hasDroppable && UNDEFINED_COLUMN.has(error.code ?? "")) {
    console.error(
      `[${label}] an optional column (resolved_foods/resolution_meta/analysis_coverage/coverage_note) does not exist on nb_meal_logs — writing results without it. Fix the schema:`,
      error.message,
    )
    const trimmed: MealPatch = { ...patch }
    for (const k of DROPPABLE_KEYS) delete trimmed[k]
    const { error: retryErr } = await run(trimmed)
    if (!retryErr) return true
    console.error(`[${label}] write failed after dropping optional columns:`, retryErr.message)
    return false
  }

  console.error(`[${label}] write failed:`, error.message)
  return false
}

// ---------------------------------------------------------------------------
// Protocol Lens flags
// ---------------------------------------------------------------------------
//
// Used to be computed client-side in `saveMeal`. Once the row is created at
// capture and filled in by the server, the client no longer holds the item list
// at the moment of the write, so this has to happen here or it silently stops
// happening at all — for a feature whose entire job is to warn a patient on an
// elimination protocol.
//
// null means "no active protocol" -> the caller must NOT write the column
// (SQL null = "not computed"). [] means "protocols active, meal clean". That
// distinction is load-bearing in `lib/report/protocol-block.ts`.
//
// Best-effort by design: a protocol read must NEVER cost a patient their meal
// analysis, so every failure returns null and the analysis proceeds.
export async function computeProtocolFlags(
  db: SupabaseClient,
  patientId: string | null,
  items: { name: string }[],
): Promise<ProtocolFlag[] | null> {
  if (!patientId || !items.length) return null
  try {
    const [p, o] = await Promise.all([
      db.from("nb_patient_protocols")
        .select("protocol_key, strictness, patient_visibility")
        .eq("patient_id", patientId)
        .eq("active", true),
      db.from("nb_protocol_overrides")
        .select("protocol_key, food_term, action, severity")
        .eq("patient_id", patientId),
    ])
    if (p.error) return null
    const protocols = p.data ?? []
    if (!protocols.length) return null
    return matchProtocols(items, protocols, o.error ? [] : (o.data ?? []))
  } catch {
    return null
  }
}
