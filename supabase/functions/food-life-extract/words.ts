// Clock times and weekdays as people say them, in English and French → "HH:mm" and 1 … 7. The model copies what was
// said; the reading is done here, so that "Mondays", "en semaine" or "7 pm" always mean the same thing.
import { clock, DAY } from "../food-day/life.ts"

/** What a time is for: it decides "dinner at 7" and "bed at 11" when nobody says am or pm. */
export type TimeOf = "wake" | "sleep" | "breakfast" | "lunch" | "snack" | "dinner" | "work_start" | "work_end" | "training" | "coffee"

/** Lower case, no accents, straight apostrophes, single spaces. */
export function plain(text: string): string {
  return text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[’‘`´]/g, "'").replace(/\s+/g, " ").trim()
}

const AM = /(a\.?m\.?|du matin|in the morning|le matin)$/
const PM = /(p\.?m\.?|du soir|de l'apres-midi|in the (evening|afternoon)|at night|le soir)$/

/** Hours that mean the afternoon or evening for this kind of time when nothing else is said: [from, to]. */
const LATER: Partial<Record<TimeOf, [number, number]>> = { lunch: [1, 4], snack: [1, 7], dinner: [4, 11], training: [1, 4], coffee: [1, 7] }

export function parseTime(raw: unknown, of: TimeOf): string | null {
  let text = typeof raw === "number" ? String(raw) : typeof raw === "string" && raw.length <= 40 ? plain(raw) : ""
  if (/^(minuit|midnight)$/.test(text)) return "00:00"
  if (/^(midi|noon|midday)$/.test(text)) return "12:00"
  const am = AM.test(text), pm = PM.test(text)
  text = text.replace(am ? AM : PM, "").trim()
  const m = text.match(/^(\d{1,2})(?:\s*(?:h|:|\.|heures?)\s*(\d{2})?)?$/)
  if (!m) return null
  let hour = Number(m[1])
  const minute = Number(m[2] ?? 0)
  if (hour > 24 || minute > 59 || (hour === 24 && minute > 0)) return null
  if (pm && hour < 12) hour += 12
  else if (am && hour === 12) hour = 0
  else if (!am && !pm) {
    const later = LATER[of]
    if (later && hour >= later[0] && hour <= later[1]) hour += 12
    if (of === "sleep" && hour === 12) hour = 0
  }
  return clock((hour * 60 + minute) % DAY)
}

const NAMES: [RegExp, number][] = [
  [/^(mon|mondays?|lun|lundis?)$/, 1], [/^(tues?|tuesdays?|mar|mardis?)$/, 2], [/^(wed|wednesdays?|mer|mercredis?)$/, 3],
  [/^(thu|thurs?|thursdays?|jeu|jeudis?)$/, 4], [/^(fri|fridays?|ven|vendredis?)$/, 5], [/^(sat|saturdays?|sam|samedis?)$/, 6],
  [/^(sun|sundays?|dim|dimanches?)$/, 7],
]
const ALL = [1, 2, 3, 4, 5, 6, 7]
const WEEK = /\b(week ?days?|week-days?|en semaine|(la|chaque) semaine|jours? de (la )?semaine|jours? ouvr\w+)\b/
const WEEKEND = /\b(week-?ends?|week ends?|fins? de semaine)\b/
const WORK = /\b(work(ing)? ?days?|workdays?|office days?|days? at the office|jours? de (travail|bureau)|jours? travailles?)\b/
const EVERY = /\b(every ?day|daily|each day|all days?|all week|the whole week|tous les jours(?! (de (la )?semaine|ouvr))|chaque jour|toute la semaine|quotidien\w*)\b/

function readPhrase(phrase: string, workdays: number[]): number[] {
  const found = new Set<number>()
  let text = phrase
  const take = (pattern: RegExp, days: number[]) => {
    if (pattern.test(text)) { days.forEach((d) => found.add(d)); text = text.replace(pattern, " ") }
  }
  take(EVERY, ALL)
  take(WORK, workdays)
  take(WEEKEND, [6, 7])
  take(WEEK, [1, 2, 3, 4, 5])
  let from: number | null = null, range = false
  for (const word of text.replace(/-/g, " to ").split(/[^a-z0-9]+/).filter(Boolean)) {
    const day = NAMES.find(([name]) => name.test(word))?.[1] ?? (/^[1-7]$/.test(word) ? Number(word) : null)
    if (day === null) {
      // "Monday to Friday", "du lundi au vendredi".
      if (/^(to|through|until|till|au|a|jusqu)$/.test(word)) range = from !== null
      else if (word !== "le" && word !== "the") range = false
      continue
    }
    if (range && from !== null) for (let d: number = from; d !== day; d = (d % 7) + 1) found.add(d)
    found.add(day)
    from = day
    range = false
  }
  return [...found]
}

/** Weekdays from the model's list (numbers, names, "weekdays", "tous les jours", "every day except Friday"), or null. */
export function parseDays(raw: unknown, workdays: number[] = [1, 2, 3, 4, 5]): number[] | null {
  const items = Array.isArray(raw) ? raw.slice(0, 14) : [raw]
  const days = new Set<number>(), out = new Set<number>()
  for (const item of items) {
    if (typeof item === "number" && Number.isInteger(item) && item >= 1 && item <= 7) days.add(item)
    if (typeof item !== "string" || item.length > 80) continue
    const [kept, left] = plain(item).split(/\b(?:except|but not|apart from|sauf|hors)\b/)
    readPhrase(kept, workdays).forEach((d) => days.add(d))
    if (left) readPhrase(left, workdays).forEach((d) => out.add(d))
  }
  const list = [...days].filter((d) => !out.has(d)).sort((a, b) => a - b)
  return list.length > 0 ? list : null
}
