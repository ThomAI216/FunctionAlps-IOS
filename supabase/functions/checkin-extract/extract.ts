// checkin-extract — the member's own words about their day ("Tell us about your day", spoken or typed in the
// daily functional check-in) → the check-in answers those words already give. Owner, 2026-12-18: "the person
// can say way more, and we will extract from it."
//
// SOVEREIGN: the note goes to the Infomaniak AI product only (Qwen 3.8, the same model and key as
// preprocess-meal). Never OpenAI, never a third party: a day's note is patient data. The one exception is the
// owner's own account, see ../_shared/orbi-anthropic.ts.
//
// WHAT IT DOES NOT DO: it never scores, rates or interprets. It maps what the member SAID to the answers they
// would have picked themselves ("I was exhausted by 3 pm" → Energy: Drained, dip in the afternoon), and the
// phone only fills answers the member has not touched; they see them and can change them before Save.
//
// THE MENU comes from the phone (built from FunctionalSchema / GutSchema, the one source of the questions),
// so the questions are never copied here. It is bounded and every answer read back is checked against it:
// a key the menu does not offer is dropped, never passed on.
import { JSON_OBJECT_FORMAT } from "../_shared/json-format.ts"
import { askAnthropic } from "../_shared/orbi-anthropic.ts"
import type { Result } from "../food-day/day.ts"

const PRODUCT = Deno.env.get("INFOMANIAK_AI_PRODUCT_ID") ?? Deno.env.get("INFOMANIAK_PRODUCT_ID") ?? "108797"
const API_KEY = Deno.env.get("INFOMANIAK_AI_API_KEY")
export const TEXT_MODEL = Deno.env.get("SOVEREIGN_CHAT_MODEL") ?? "Qwen/Qwen3.8-27B-FP8"
const BASE = `https://api.infomaniak.com/2/ai/${PRODUCT}/openai/v1`

/** The app's two menus have 8 or 9 sliders and about 25 questions, at most 16 answers each: about 8,000 characters written out, in French. `menuChars` is
 *  what bounds the cost: without it every label at its longest made 90,000. NoteExtractionTests.swift checks the app's menus against these numbers. */
export const LIMITS = { noteChars: 8000, sliders: 16, modules: 32, options: 16, label: 80, key: 40, menuChars: 14_000, bodyChars: 60_000 }

export type MenuSlider = { path: string; label: string; words: string[] }
export type MenuModule = { path: string; title: string; single?: boolean; options: { key: string; label: string }[] }
export type Menu = { sliders: MenuSlider[]; modules: MenuModule[] }

export const SYSTEM_PROMPT = `You read what a member of a functional-nutrition practice said or wrote about their day, and you fill in their daily check-in FOR THEM, exactly as they would have answered it themselves. The words may be English or French.

RULES:
- Answer ONLY what the words clearly say. If something is not mentioned, leave it out. Never guess, never infer from one thing to another (tiredness says nothing about mood).
- Never judge, rate, diagnose or advise. You are copying the member's own account into their form.
- A slider answer is the INDEX (0 to 4) of the word, from the list given, that best matches what they said. 0 is the first word, 4 the last.
- A pill answer is a list of option KEYS, taken only from that question's options. A question marked "one answer" takes at most one key.
- Use only the paths and keys given in the menu. Anything else is discarded.

Respond with STRICT minified JSON only (no markdown, no prose), exactly this shape:
{"sliders":{"<path>":0},"pills":{"<path>":["<key>"]}}`

function stripFences(s: string): string {
  return s.replace(/^\s*```(?:json)?/i, "").replace(/```\s*$/i, "").trim()
}

const isStr = (v: unknown, max: number): v is string => typeof v === "string" && v.length > 0 && v.length <= max

/** The menu as the phone sent it, or null when it is missing, too big or malformed. */
export function validMenu(raw: unknown): Menu | null {
  if (!raw || typeof raw !== "object") return null
  const m = raw as { sliders?: unknown; modules?: unknown }
  if (!Array.isArray(m.sliders) || !Array.isArray(m.modules)) return null
  if (m.sliders.length > LIMITS.sliders || m.modules.length > LIMITS.modules) return null
  const sliders: MenuSlider[] = []
  for (const s of m.sliders as MenuSlider[]) {
    if (!isStr(s?.path, LIMITS.key) || !isStr(s?.label, LIMITS.label)) return null
    if (!Array.isArray(s.words) || s.words.length !== 5 || !s.words.every((w) => isStr(w, LIMITS.label))) return null
    sliders.push({ path: s.path, label: s.label, words: s.words })
  }
  const modules: MenuModule[] = []
  for (const mod of m.modules as MenuModule[]) {
    if (!isStr(mod?.path, LIMITS.key) || !isStr(mod?.title, LIMITS.label)) return null
    if (!Array.isArray(mod.options) || mod.options.length === 0 || mod.options.length > LIMITS.options) return null
    if (!mod.options.every((o) => isStr(o?.key, LIMITS.key) && isStr(o?.label, LIMITS.label))) return null
    modules.push({ path: mod.path, title: mod.title, single: mod.single === true, options: mod.options.map((o) => ({ key: o.key, label: o.label })) })
  }
  if (sliders.length === 0 && modules.length === 0) return null
  const menu = { sliders, modules }
  return menuText(menu).length > LIMITS.menuChars ? null : menu
}

/** The menu written out for the model: one line per question, paths and keys verbatim. */
export function menuText(menu: Menu): string {
  const lines = ["SLIDERS (answer with the word's index 0-4):"]
  for (const s of menu.sliders) lines.push(`- ${s.path} · ${s.label}: ${s.words.map((w, i) => `${i}=${w}`).join(", ")}`)
  lines.push("", "PILLS (answer with option keys):")
  for (const m of menu.modules) {
    lines.push(`- ${m.path} · ${m.title}${m.single ? " (one answer)" : ""}: ${m.options.map((o) => `${o.key}=${o.label}`).join(", ")}`)
  }
  return lines.join("\n")
}

/** What the model said, kept only where the menu offers it.
 *  Sent back as LISTS, paths as values: the Swift decoder converts snake_case KEYS, dictionary keys included,
 *  so a path like "energy.worst_dip" used as a key would arrive as "energy.worstDip". */
export type Answers = { sliders: { path: string; index: number }[]; pills: { path: string; keys: string[] }[] }
export function filterAnswers(raw: unknown, menu: Menu): Answers {
  const kept = filterToMenu(raw, menu)
  return {
    sliders: Object.entries(kept.sliders).map(([path, index]) => ({ path, index })),
    pills: Object.entries(kept.pills).map(([path, keys]) => ({ path, keys })),
  }
}

function filterToMenu(raw: unknown, menu: Menu): { sliders: Record<string, number>; pills: Record<string, string[]> } {
  const out = { sliders: {} as Record<string, number>, pills: {} as Record<string, string[]> }
  if (!raw || typeof raw !== "object") return out
  const r = raw as { sliders?: Record<string, unknown>; pills?: Record<string, unknown> }
  const sliderPaths = new Set(menu.sliders.map((s) => s.path))
  for (const [path, v] of Object.entries(r.sliders ?? {})) {
    if (!sliderPaths.has(path)) continue
    const n = typeof v === "number" ? v : typeof v === "string" ? Number(v) : NaN
    if (Number.isInteger(n) && n >= 0 && n <= 4) out.sliders[path] = n
  }
  for (const [path, v] of Object.entries(r.pills ?? {})) {
    const mod = menu.modules.find((m) => m.path === path)
    if (!mod || !Array.isArray(v)) continue
    const allowed = new Set(mod.options.map((o) => o.key))
    const keys = [...new Set(v.filter((k): k is string => typeof k === "string" && allowed.has(k)))]
    const kept = mod.single ? keys.slice(0, 1) : keys
    if (kept.length > 0) out.pills[path] = kept
  }
  return out
}

/**
 * `input`: `{ note, menu, locale? }`. `gate`: every question about the member that comes before the paid call (consent, "AI off", the day's count);
 * what it answers is the refusal. `claude`: claudeFor() of the signed-in member, asked after it.
 */
export async function extractFromNote(raw: unknown, ask: { gate?: () => Promise<Result | null>; claude?: () => Promise<boolean> } = {}): Promise<Result> {
  if (!API_KEY) return { status: 500, body: { error: "INFOMANIAK_AI_API_KEY not configured in Supabase secrets" } }
  const input = (raw && typeof raw === "object" ? raw : {}) as Record<string, unknown>
  const note = typeof input.note === "string" ? input.note.trim() : ""
  if (note.length < 3) return { status: 400, body: { error: "The note is too short or empty" } }
  if (note.length > LIMITS.noteChars) return { status: 413, body: { error: "The note is too long" } }
  const menu = validMenu(input.menu)
  if (!menu) return { status: 400, body: { error: "The menu is missing or malformed" } }

  const refusal = await ask.gate?.()
  if (refusal) return refusal

  const userMessage = `MENU\n${menuText(menu)}\n\nWHAT THE MEMBER SAID ABOUT THEIR DAY:\n"""\n${note}\n"""`
  const claude = await ask.claude?.()
  if (claude) {
    const text = await askAnthropic({ name: "checkin-extract", system: SYSTEM_PROMPT, messages: [{ role: "user", content: userMessage }] })
    try {
      if (text) return { status: 200, body: filterAnswers(JSON.parse(stripFences(text)), menu) }
    } catch {
      // No JSON: the usual model answers.
    }
  }
  const resp = await fetch(`${BASE}/chat/completions`, {
    method: "POST",
    // The app waits 30 s in all, and Claude may have used 14 of them.
    signal: AbortSignal.timeout(claude ? 14_000 : 25_000),
    headers: { Authorization: `Bearer ${API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: TEXT_MODEL,
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        { role: "user", content: userMessage },
      ],
      temperature: 0,
      max_tokens: 700,
      stream: false,
      // Qwen 3.8 thinks by default; off, the JSON lands in message.content.
      reasoning_effort: "none",
      response_format: JSON_OBJECT_FORMAT,
    }),
  })
  const text = await resp.text()
  if (!resp.ok) {
    // The status only: a provider's error body can quote the member's note.
    console.error("[checkin-extract] Infomaniak error", resp.status)
    return { status: 502, body: { error: "Extraction failed", status: resp.status } }
  }
  let parsed: unknown = null
  try {
    const msg = JSON.parse(text)?.choices?.[0]?.message ?? {}
    let content = stripFences(String(msg.content ?? ""))
    if (!content && typeof msg.reasoning === "string") {
      // Qwen sometimes emits into `reasoning` despite reasoning_effort none (as in meal-analysis.ts).
      const m = msg.reasoning.match(/\{[\s\S]*\}/)
      if (m) content = m[0]
    }
    parsed = JSON.parse(content)
  } catch {
    console.error("[checkin-extract] unreadable model output")
    return { status: 502, body: { error: "Extraction failed" } }
  }
  return { status: 200, body: filterAnswers(parsed, menu) }
}
