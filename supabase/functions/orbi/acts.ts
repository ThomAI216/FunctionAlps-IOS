// orbi — the acts the model asked for, each one read and checked. What the phone did not offer, or the code does not know, is gone here.
// `kitchen`, `workout_short` and what leaves the pantry are only asks at this point: fill.ts completes them from the member's own data.
import { filterAnswers } from "../checkin-extract/extract.ts"
import { addDays, bounded, EFFORTS, oneOf, SLOTS, validDate } from "../food-day/life.ts"
import { parseTime } from "../food-life-extract/words.ts"
import { precheck } from "../nutrition-coach/guard.ts"
import { type Act, AREAS, CHANGES, type Input, isObject, LIMITS, MOMENTS, type Named, PAGES, PHOTOS, PLACES, type Raw, SCOPES, TIPS, WORKOUTS } from "./input.ts"
import type { Food } from "./kitchen.ts"
import { line } from "./say.ts"

const CHECKIN_DAYS = ["today", "yesterday"] as const
/** A change is told from yesterday to 60 days ahead (`member_day_change`), two weeks at once at most. */
const CHANGE_DAYS = { back: -1, ahead: 60, most: 14 } as const

const whole = (v: unknown, range: readonly [number, number]): number | null => {
  const n = typeof v === "string" && /^\d{1,5}$/.test(v.trim()) ? Number(v) : v
  return typeof n === "number" && n >= range[0] && n <= range[1] ? bounded(n, range) : null
}
/** Only what holds a value: a missing one is missing, never null. */
export const compact = (act: Act): Act => Object.fromEntries(Object.entries(act).filter(([, v]) => v !== null && v !== undefined && v !== "")) as Act

/** The name of a food and nothing else: letters, no sentence, no address, no word a barrier stops. */
export function foodName(raw: unknown): string | null {
  const text = line(raw, 80)
  return /^[\p{L}\p{M}][\p{L}\p{M}0-9 '’,()%.-]{1,59}$/u.test(text) && text.split(" ").length <= 7 && precheck(text) === null && !/https?|www\./i.test(text) ? text : null
}
/** Words → foods, each once. */
export function foods(raw: unknown, most: number): (Food & { place: string | null; grams: number | null; qty: string | null })[] {
  const out = new Map<string, Food & { place: string | null; grams: number | null; qty: string | null }>()
  for (const item of Array.isArray(raw) ? raw : []) {
    if (out.size === most) break
    const r = (isObject(item) ? item : { name: item }) as Raw
    const name = foodName(r.name ?? r.n)
    if (!name || out.has(name.toLowerCase())) continue
    const qty = line(r.qty, 30)
    out.set(name.toLowerCase(), { name, en: foodName(r.en) ?? name, place: oneOf(PLACES, r.place), grams: whole(r.grams, [1, 20_000]), qty: /^[\p{L}\p{M}0-9 .,/½¼¾-]+$/u.test(qty) ? qty : null })
  }
  return [...out.values()]
}

function dayChange(a: Raw, today: string): Act | null {
  const kind = oneOf(CHANGES, a.kind)
  if (!kind) return null
  const from = a.from == null || a.from === "" ? today : validDate(a.from), to = a.to == null || a.to === "" ? from : validDate(a.to)
  if (!from || !to || from < addDays(today, CHANGE_DAYS.back) || to < from || to > addDays(today, CHANGE_DAYS.ahead)) return null
  const last = addDays(from, CHANGE_DAYS.most - 1)
  return { type: "day_change", kind, from, to: to > last ? last : to, at: parseTime(a.at, "dinner"), people: kind === "guests" ? whole(a.people, [1, 50]) : null }
}

export function readActs(raw: unknown, input: Input, today = "2026-01-01"): Act[] {
  const refs = new Map(input.recent.map((r) => [r.ref, r.type]))
  const known = (rows: Named[], ids: unknown) => [...new Set((Array.isArray(ids) ? ids : [ids]).filter((id): id is string => rows.some((r) => r.id === id)))]
  const acts: Act[] = []
  for (const a of (Array.isArray(raw) ? raw : []).filter(isObject)) {
    if (acts.length === LIMITS.acts) break
    const type = String(a.type), words = line(a.words, LIMITS.words)
    const ref = typeof a.ref === "string" && refs.get(a.ref) === type ? a.ref : undefined
    // Points at something the phone does not know: doing it as new would write it twice.
    if (a.ref != null && a.ref !== "" && !ref) continue
    const minutes = whole(a.minutes, [1, 600])
    let act: Act | null = null
    switch (type) {
      case "meal": {
        const slot = oneOf(SLOTS, a.slot)
        if (words || (ref && (slot || a.at))) act = { type, slot, at: parseTime(a.at, slot ?? "lunch"), words }
        break
      }
      case "drink": {
        const id = known(input.drinks, a.id)[0]
        if (id || ref) act = { type, id, ml: whole(a.ml, [10, 3000]), count: whole(a.count, [1, 12]), at: parseTime(a.at, "training") }
        break
      }
      case "workout": {
        const kind = oneOf(WORKOUTS, a.kind)
        if (kind || ref) act = { type, kind, name: line(a.name, 60), minutes, at: parseTime(a.at, "training"), effort: oneOf(EFFORTS, a.effort) }
        break
      }
      case "moment": {
        const kind = oneOf(MOMENTS, a.kind)
        if (kind || ref) act = { type, kind, minutes, at: parseTime(a.at, "training") }
        break
      }
      case "checkin": {
        if (!input.menu) break
        const answers = filterAnswers({ sliders: isObject(a.sliders) ? a.sliders : {}, pills: isObject(a.pills) ? a.pills : {} }, input.menu)
        if (answers.sliders.length + answers.pills.length > 0) act = { type, day: oneOf(CHECKIN_DAYS, a.day) ?? "today", ...answers }
        break
      }
      case "supplement":
      case "action": {
        const ids = known(type === "action" ? input.actions : input.supplements, a.ids)
        if (ids.length > 0) act = { type, ids }
        break
      }
      case "show_workouts":
      case "show_exercises":
      case "show_articles":
      case "suggest_actions": {
        const from = { show_workouts: input.workouts, show_exercises: input.exercises, show_articles: input.articles, suggest_actions: input.bank }[type]
        const ids = known(from, a.ids).slice(0, LIMITS.picks)
        if (ids.length > 0) act = { type, ids }
        break
      }
      case "tips": {
        const ids = [...new Set((Array.isArray(a.ids) ? a.ids : []).map((id) => oneOf(TIPS, id)).filter((id) => id !== null))].slice(0, 3)
        if (ids.length > 0) act = { type, ids }
        break
      }
      case "recipes": {
        const query = line(a.query, 80), slot = oneOf(SLOTS, a.slot)
        if (query || slot) act = { type, query, slot, max_minutes: whole(a.max_minutes, [5, 240]), prep: a.prep === true ? true : undefined }
        break
      }
      case "kitchen": {
        const date = validDate(a.date)
        act = {
          type, slot: oneOf(SLOTS, a.slot), date: date && date >= today && date <= addDays(today, 6) ? date : null, max_minutes: whole(a.max_minutes, [5, 240]),
          people: whole(a.people, [1, 20]), query: foodName(a.query), have: foods(a.have, LIMITS.foods),
          ids: (Array.isArray(a.ids) ? a.ids : []).filter((id): id is string => typeof id === "string").slice(0, 3), why: isObject(a.why) ? a.why : {},
        }
        break
      }
      case "pantry": {
        const add = foods(a.add, LIMITS.foods), remove = foods(a.remove, LIMITS.foods).map((f) => ({ name: f.name, en: f.en }))
        if (add.length + remove.length > 0) act = { type, add, remove }
        break
      }
      case "groceries": {
        const add = foods(a.add, LIMITS.foods).map((f) => ({ name: f.name, qty: f.qty ?? (f.grams ? `${f.grams} g` : null) })).map((f) => compact(f as unknown as Act))
        if (add.length > 0) act = { type, add }
        break
      }
      case "spent": {
        const chf = typeof a.chf === "number" ? a.chf : typeof a.chf === "string" ? Number(a.chf.replace(",", ".")) : NaN
        if (chf >= 0.05 && chf <= 5000) act = { type, chf: Math.round(chf * 100) / 100, label: line(a.label, 60) }
        break
      }
      case "day_change": act = dayChange(a, today); break
      case "workout_short": if (minutes && minutes >= 3 && minutes <= 180) act = { type, minutes }; break
      case "answer": {
        const ids = known(input.articles, a.articles).slice(0, 2)
        // Its words are read in orbi.ts, against what was read about the day.
        act = { type, words: typeof a.words === "string" ? a.words.slice(0, 1500) : "", articles: ids, show_day: a.show_day === true ? true : undefined }
        break
      }
      case "photo": { const of = oneOf(PHOTOS, a.of); if (of) act = { type, of }; break }
      case "discomfort": act = { type, area: oneOf(AREAS, a.area) ?? "other", words }; break
      case "plan": if (words) act = { type, scope: oneOf(SCOPES, a.scope) ?? "today", words }; break
      case "open": { const page = oneOf(PAGES, a.page); if (page) act = { type, page }; break }
      case "message": {
        // A letter keeps its lines.
        const letter = typeof a.words === "string" ? a.words.split(/\n+/).map((l) => line(l, LIMITS.message)).filter(Boolean).join("\n").slice(0, LIMITS.message).trim() : ""
        if (letter) act = { type, words: letter }
        break
      }
      case "question":
      case "note": if (words) act = { type, words }; break
    }
    // One of each: a second answer or a second list of dishes only hides the first.
    if (act && ["answer", "kitchen", "workout_short"].includes(type) && acts.some((x) => x.type === type)) continue
    if (act) acts.push(compact({ ...act, ref }))
  }
  // An ache is the app's own script and nothing beside it: no exercise, no tip and no answer in the same breath.
  return acts.some((a) => a.type === "discomfort") ? acts.filter((a) => !BESIDE_AN_ACHE.includes(a.type)) : acts
}
const BESIDE_AN_ACHE = ["show_workouts", "show_exercises", "suggest_actions", "tips", "question", "answer", "workout_short"]
/** Asked for what only a practitioner may answer: nothing that could stand for an answer, a list of dishes "for" an illness included. */
export const NOT_UNDER_A_REFERRAL = ["question", "answer", "tips", "show_exercises", "kitchen", "recipes", "workout_short"]

/** For a build that does not know the newer acts, the nearest one it does. An `answer` goes into its sentence (orbi.ts). */
export function forOlder(act: Act, said: string): Act[] {
  switch (act.type) {
    case "kitchen": return [compact({ type: "recipes", slot: act.slot ?? "dinner", query: act.query, max_minutes: act.max_minutes })]
    case "answer": return (act.articles as string[]).length > 0 ? [{ type: "show_articles", ids: act.articles }] : []
    case "day_change": return [{ type: "plan", scope: "today", words: line(said, LIMITS.words) }]
    case "pantry": return [{ type: "open", page: "pantry" }]
    case "groceries": return [{ type: "open", page: "groceries" }]
    case "workout_short": return [{ type: "open", page: "workouts" }]
    case "spent": return []
    case "photo": return act.of === "fridge" ? [{ type: "open", page: "pantry" }] : [act]
    default: return [act]
  }
}
