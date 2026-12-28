// checkin-note-summarize — the care team's read of ONE daily note (docs/checkin-note-summary-plan.md).
//
// SOVEREIGN: only the note goes to Infomaniak (Qwen 3.8). No name, no patient id, no date in the prompt.
// FOR THE CARE TEAM ONLY: stored in checkin_note_summaries (no member policy), shown in CLINICAL as
// "AI-derived from the member's note · unverified". Never patient-visible.
// NO INTERPRETATION: what the member said, sorted by topic. No diagnosis, no advice, no scoring.
// PROVENANCE: every item must quote the note verbatim; an item whose quote is not in the note is dropped in code,
// so nothing the model invents reaches a clinician.
import { JSON_OBJECT_FORMAT } from "../_shared/json-format.ts"
const PRODUCT = Deno.env.get("INFOMANIAK_AI_PRODUCT_ID") ?? Deno.env.get("INFOMANIAK_PRODUCT_ID") ?? "108797"
const API_KEY = Deno.env.get("INFOMANIAK_AI_API_KEY")
export const TEXT_MODEL = Deno.env.get("SOVEREIGN_CHAT_MODEL") ?? "Qwen/Qwen3.8-27B-FP8"
const BASE = `https://api.infomaniak.com/2/ai/${PRODUCT}/openai/v1`

export const TOPICS = ["meal", "symptom", "stress_mood", "movement", "sleep", "supplement_medicine", "event", "question"] as const
export type Topic = typeof TOPICS[number]
export type Item = { topic: Topic; text: string; when: string | null; quote: string }
export type Summary = { items: Item[]; language: string | null }
export const MAX_ITEMS = 12

export const SYSTEM_PROMPT = `You sort what a member of a functional-nutrition practice wrote or said about their day, for their care team. The note may be English or French.

RULES:
- Report ONLY what the member said. Never interpret, diagnose, judge, advise, score or guess a cause. Do not link two things unless the member linked them.
- One item per distinct thing they mentioned, at most ${MAX_ITEMS}. Skip small talk.
- "topic" is one of: ${TOPICS.join(", ")}.
- "text" is a short, neutral ENGLISH sentence of what they said (e.g. "Bloated about an hour after lunch (pasta).").
- "when" is the time they gave ("after lunch", "3 pm", "all day"), or null.
- "quote" is copied CHARACTER FOR CHARACTER from the note, in its own language, 3 to 25 words: the words the item comes from.
- "language" is the note's language: "en" or "fr".
- Nothing worth reporting: {"items":[],"language":"en"}.

Respond with STRICT minified JSON only (no markdown, no prose), exactly this shape:
{"items":[{"topic":"symptom","text":"...","when":null,"quote":"..."}],"language":"en"}`

const squash = (s: string) => s.normalize("NFC").toLowerCase().replace(/[’‘]/g, "'").replace(/\s+/g, " ").trim()

/** True when the quote really is in the note (case, spacing and curly apostrophes aside). */
export function quoteIsInNote(quote: string, note: string): boolean {
  const q = squash(quote)
  return q.length >= 3 && squash(note).includes(q)
}

/** The model's answer, kept to the allowed shape and to quotes found in the note. */
export function keepVerified(raw: unknown, note: string): Summary {
  const r = (raw && typeof raw === "object" ? raw : {}) as { items?: unknown; language?: unknown }
  const items: Item[] = []
  for (const it of Array.isArray(r.items) ? r.items : []) {
    const i = it as Partial<Item>
    if (!TOPICS.includes(i.topic as Topic)) continue
    if (typeof i.text !== "string" || !i.text.trim() || i.text.length > 300) continue
    if (typeof i.quote !== "string" || i.quote.length > 400 || !quoteIsInNote(i.quote, note)) continue
    const when = typeof i.when === "string" && i.when.trim() ? i.when.trim().slice(0, 60) : null
    items.push({ topic: i.topic as Topic, text: i.text.trim(), when, quote: i.quote.trim() })
    if (items.length === MAX_ITEMS) break
  }
  const language = r.language === "en" || r.language === "fr" ? r.language : null
  return { items, language }
}

function stripFences(s: string): string {
  return s.replace(/^\s*```(?:json)?/i, "").replace(/```\s*$/i, "").trim()
}

/** One note → its verified summary. Throws on a provider error or unreadable output (the sweep retries next run). */
export async function summarizeNote(note: string): Promise<Summary> {
  if (!API_KEY) throw new Error("INFOMANIAK_AI_API_KEY not configured")
  const resp = await fetch(`${BASE}/chat/completions`, {
    method: "POST",
    signal: AbortSignal.timeout(25_000),
    headers: { Authorization: `Bearer ${API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      model: TEXT_MODEL,
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        { role: "user", content: `THE MEMBER'S NOTE:\n"""\n${note.slice(0, 8000)}\n"""` },
      ],
      temperature: 0,
      max_tokens: 1200,
      stream: false,
      reasoning_effort: "none",
      response_format: JSON_OBJECT_FORMAT,
    }),
  })
  const raw = await resp.text()
  // Never log the note or the model's text: it quotes the note.
  if (!resp.ok) throw new Error(`Infomaniak ${resp.status}`)
  const msg = JSON.parse(raw)?.choices?.[0]?.message ?? {}
  let content = stripFences(String(msg.content ?? ""))
  if (!content && typeof msg.reasoning === "string") {
    const m = msg.reasoning.match(/\{[\s\S]*\}/)
    if (m) content = m[0]
  }
  let parsed: unknown
  try {
    parsed = JSON.parse(content)
  } catch {
    throw new Error("unreadable model output")
  }
  return keepVerified(parsed, note)
}
