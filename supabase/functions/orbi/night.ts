// orbi — the hours of a night (docs/orbi.md): when they went to bed and when they got up, only as they said it. The model writes the clock; this holds it against the words, in the four languages,
// so that an hour nobody spoke of is never stored. How long they slept follows from the two; it is kept apart only when they said it.
import { normalise } from "../nutrition-coach/guard.ts"
import type { Raw } from "./input.ts"

export type Night = { bed?: string; wake?: string; minutes?: number }
/** Shorter or longer is a misunderstanding: of two hours that cannot be one night, neither is kept. */
const LEAST = 60, MOST = 16 * 60

/** Number words up to twenty-four, by language as spoken; one word may stand for one number only. */
const HOURS: Record<string, number> = {
  minuit: 0, midnight: 0, mitternacht: 0, mezzanotte: 0, midi: 12, noon: 12, midday: 12, mezzogiorno: 12,
  une: 1, deux: 2, trois: 3, quatre: 4, cinq: 5, six: 6, sept: 7, huit: 8, neuf: 9, dix: 10, onze: 11, douze: 12, treize: 13, quatorze: 14, quinze: 15, seize: 16, vingt: 20,
  one: 1, two: 2, three: 3, four: 4, five: 5, seven: 7, eight: 8, nine: 9, ten: 10, eleven: 11, twelve: 12,
  eins: 1, ein: 1, zwei: 2, drei: 3, vier: 4, funf: 5, sechs: 6, sieben: 7, acht: 8, neun: 9, zehn: 10, elf: 11, zwolf: 12, dreizehn: 13, zwanzig: 20, einundzwanzig: 21, zweiundzwanzig: 22, dreiundzwanzig: 23,
  "l'una": 1, due: 2, tre: 3, quattro: 4, cinque: 5, sei: 6, sette: 7, otto: 8, nove: 9, dieci: 10, undici: 11, dodici: 12, venti: 20, ventuno: 21, ventidue: 22, ventitre: 23,
}
const MINUTES: Record<string, number> = { ...HOURS, fifteen: 15, quinze: 15, funfzehn: 15, quindici: 15, twenty: 20, thirty: 30, trente: 30, dreissig: 30, "dreißig": 30, trenta: 30, forty: 40, quarante: 40, vierzig: 40, quaranta: 40, fifty: 50, cinquante: 50, funfzig: 50, cinquanta: 50 }
/** Half, a quarter, and what is counted back from the next hour ("moins le quart", "halb zwölf"). */
const PARTS = /\b(?:half|quarter|demie?|quart|halb|viertel|dreiviertel|mezza|mezzo|quarto)\b/, BACK = /\b(?:to|before|moins|halb|vor|dreiviertel|meno)\b/
const NIGHT = /\b(?:sle(?:ep|pt)|asleep|bed|woke|wake|awake|got up|get up|been up|dormi\w*|couche\w*|endormi\w*|leve\w*|reveill\w*|debout|(?:au )?lit|geschlafen|eingeschlafen|bett|aufgewacht|aufgestanden|wach|schlaf\w*|dormito|addormentat\w*|letto|svegli\w*|alzat\w*)\b/

const clock = (v: unknown): number | null => { const m = typeof v === "string" ? v.trim().match(/^([01]?\d|2[0-3]):([0-5]\d)$/) : null; return m ? Number(m[1]) * 60 + Number(m[2]) : null }
const text = (minute: number) => `${String(Math.floor(minute / 60)).padStart(2, "0")}:${String(minute % 60).padStart(2, "0")}`

/** True when these words hold this hour, on a clock of twelve or of twenty-four. */
export function wasSaid(at: number, said: string): boolean {
  const t = normalise(said).replace(/([a-z])-(?=[a-z])/g, "$1 "), hour = Math.floor(at / 60), minute = at % 60, spoken = t.split(/[^a-z0-9'ß]+/), numbers = [...t.matchAll(/\d+/g)].map((m) => Number(m[0]))
  // "Vingt-trois", "vingt et une", "twenty two".
  const compound = [...t.matchAll(/\b(?:vingt|twenty)(?: et)? (une|deux|trois|one|two|three)\b/g)].map((m) => 20 + HOURS[m[1]])
  const hours = new Set([...numbers.filter((n) => n <= 24), ...spoken.flatMap((w) => HOURS[w] ?? []), ...compound].map((n) => n % 12)), next = minute >= 25 && BACK.test(t)
  if (!hours.has(hour % 12) && !(next && hours.has((hour + 1) % 12))) return false
  if (minute === 0 || numbers.includes(minute) || (minute % 15 === 0 && PARTS.test(t))) return true
  // "Vingt-cinq", "forty five", "cinque" before or after the hour.
  const all = [...numbers, ...spoken.flatMap((w) => MINUTES[w] ?? [])], held = (m: number) => all.includes(m) || all.some((a) => a >= 20 && all.includes(m - a))
  return held(minute) || (next && held(60 - minute))
}

/** Two hours of one night, or what is left of them. */
export function sound(n: Night): Night | null {
  const bed = clock(n.bed), wake = clock(n.wake), out: Night = {}
  if (bed !== null && wake !== null) { const long = (wake - bed + 1440) % 1440; if (long < LEAST || long > MOST) return null }
  if (bed !== null) out.bed = text(bed)
  if (wake !== null) out.wake = text(wake)
  if (typeof n.minutes === "number" && n.minutes >= LEAST && n.minutes <= MOST) out.minutes = Math.round(n.minutes)
  return Object.keys(out).length > 0 ? out : null
}
/** What the model wrote, held against what they said. An hour that was not said is left out, never guessed. */
export function readNight(raw: unknown, said: string): Night | null {
  if (typeof raw !== "object" || raw === null) return null
  const r = raw as Raw, bed = clock(r.bed), wake = clock(r.wake), t = normalise(said)
  // How long, only when they said how long: a figure with its hours or minutes.
  const minutes = typeof r.minutes === "number" && /\d ?(?:h|hours?|heures?|stunden|ore|min\w*)\b|\b(?:hours?|heures?|stunden|ore)\b/.test(t) && NIGHT.test(t) ? r.minutes : undefined
  return sound({ ...(bed !== null && wasSaid(bed, said) ? { bed: text(bed) } : {}), ...(wake !== null && wasSaid(wake, said) ? { wake: text(wake) } : {}), ...(minutes ? { minutes } : {}) })
}
/** A correction over what stood. When both hours change, the length that was said goes with the old ones. */
export function onNight(before: Night | undefined, now: Night | undefined): Night | undefined {
  if (!now) return before
  const { minutes, ...hours } = before ?? {}
  return sound({ ...hours, ...(minutes && !now.bed && !now.wake ? { minutes } : {}), ...now }) ?? now
}
