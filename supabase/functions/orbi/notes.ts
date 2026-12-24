// orbi — the notes he keeps of what they said (docs/orbi.md, "He knows the person"). The model proposes, this decides: a closed set of kinds, their own words and nothing more, dated by
// code, and a list of things that are never kept, whatever was said: illness, symptoms, medicines, somebody else's health, and what a person may not want written down anywhere.
import { normalise, postcheckHit, precheck } from "../nutrition-coach/guard.ts"
import { type Input, isObject, type Raw } from "./input.ts"
import { line } from "./say.ts"
import { four } from "./tongues.ts"

export const KINDS = ["goal", "taste", "schedule", "helps", "hinders", "family", "travel", "tone", "event"] as const
export const SCOPES = ["general", "month", "week", "day"] as const
export type Kind = typeof KINDS[number]
export type Scope = typeof SCOPES[number]
export type Note = { id: string; kind: Kind; text: string; on: string }
export type NewNote = { scope: Scope; note: Note; replaces: string | null }
/** How long a note is shown to the model, in days. The rows themselves go later (the migration). */
export const LASTS: Record<Scope, number> = { day: 2, week: 14, month: 62, general: 400 }
const MOST_AT_ONCE = 2, CHARS = 140

/** Never kept, in the four languages. The barriers' own lists (guard.ts) come on top. */
const NEVER = four(
  /\b(?:malad\w*|symptom\w*|douleurs?|mal (?:a|au|aux) |blessure\w*|operation|chirurg\w*|hopital|medecin|psy\w*|therap\w*|anxi\w*|angoiss\w*|panique|burn-?out|insomni\w*|addict\w*|alcool\w*|drogu\w*|cannabis|regles|menopaus\w*|libido|sexu\w*|gay|lesbien\w*|relig\w*|musulman\w*|juif|juive|chretien\w*|catholi\w*|politi\w*|syndicat|vote|race|origine|salaire|dettes?|divorce|separation|mort|deces|decede\w*|deuil|avocat|proces|police|prison|mot de passe|password|passwort|iban|adresse|telephone|poids|kilos? (?:a|en) |maigr\w*|regime)\b/,
  /\b(?:ill(?:ness)?|sick|pain\w*|hurt\w*|injur\w*|surger\w*|hospital|doctor|anxi\w*|panic|insomnia|alcohol\w*|drugs?|period|menopause|sex\w*|muslim|jew\w*|christian|catholic|union|debts?|salary|died|death|grief|lawyer|court|address|phone number|weigh\w*|weight|diet)\b/,
  /\b(?:krank\w*|schmerz\w*|verletz\w*|operiert|spital|krankenhaus|arzt|arztin|angst\w*|panik|schlaflos\w*|sucht|alkohol\w*|drogen|regelblutung|wechseljahre|sexu\w*|schwul|lesbisch|muslim\w*|judisch|christlich|katholisch|partei|gewerkschaft|gehalt|schulden|scheidung|gestorben|tod|trauer|anwalt|gericht|polizei|adresse|telefonnummer|gewicht|diat)\b/,
  /\b(?:malat\w*|dolor\w*|ferit\w*|operat[oa]|ospedale|medico|dottor\w*|ansia|panico|insonnia|dipendenz\w*|alcol\w*|droghe?|ciclo|menopausa|sessual\w*|mussulman\w*|musulman\w*|ebre\w*|cristian\w*|cattolic\w*|partito|sindacato|stipendio|debit\w*|divorzi\w*|mort[oa]|lutto|avvocato|tribunale|polizia|indirizzo|telefono|peso|dieta)\b/)
/** An address, a number to call, a full name with a title, a link. */
const TRACE = /https?:|www\.|\S+@\S+|\+?\d[\d ()/.-]{7,}\d|\b(?:mr|mrs|ms|m\.|mme|mlle|dr|herr|frau|signor|signora)\b\.? [a-z]/

const stems = (text: string) => normalise(text).split(/[^a-z0-9ß]+/).filter((x) => x.length > 3 || /\d/.test(x)).map((x) => x.slice(0, 5))

/** One note that may be kept, or null. */
export function noteText(raw: unknown): string | null {
  const text = line(raw, 400).replace(/["«»“”]/g, "").trim(), t = normalise(text)
  if (text.length < 4 || text.length > CHARS || /[.!?]\s+\S/.test(text)) return null
  return NEVER.test(t) || TRACE.test(t) || precheck(text) !== null || postcheckHit(text) ? null : text
}

/** What the model proposes, checked: known kind and scope, nothing of the list above, and built from what they just said. */
export function readNotes(raw: unknown, input: Input, today: string, kept: Note[], newId = () => `n-${crypto.randomUUID().slice(0, 12)}`): NewNote[] {
  const said = new Set(stems(input.text)), out: NewNote[] = []
  for (const r of (Array.isArray(raw) ? raw : []).filter(isObject) as Raw[]) {
    if (out.length === MOST_AT_ONCE) break
    const kind = KINDS.find((k) => k === r.kind), text = noteText(r.text)
    if (!kind || !text) continue
    // Their own words: at least half of what carries meaning was in the sentence. An invented detail has no place to come from.
    const words = stems(text), heard = words.filter((x) => said.has(x)).length
    if (words.length === 0 || heard === 0 || heard * 2 < words.length) continue
    if (kept.some((n) => normalise(n.text) === normalise(text))) continue
    const scope = SCOPES.find((s) => s === r.scope) ?? (kind === "event" || kind === "travel" ? "month" : "general")
    const old = typeof r.replaces === "number" ? kept[r.replaces - 1]?.id ?? null : null
    out.push({ scope, note: { id: newId(), kind, text, on: today }, replaces: old })
  }
  return out
}
