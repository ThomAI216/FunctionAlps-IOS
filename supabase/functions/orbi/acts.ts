// orbi — the acts the model asked for, each one read and checked. What the phone did not offer, or the code does not know, is gone here.
// `kitchen`, `workout_short` and what leaves the pantry are only asks at this point: fill.ts completes them from the member's own data.
import { filterAnswers } from "../checkin-extract/extract.ts"
import { addDays, bounded, EFFORTS, oneOf, SLOTS, validDate } from "../food-day/life.ts"
import { parseTime } from "../food-life-extract/words.ts"
import { precheck } from "../nutrition-coach/guard.ts"
import { type Act, AREAS, CHANGES, type Input, isObject, LIMITS, MOMENTS, type Named, PAGES, PHOTOS, PLACES, PLAYS, type Raw, SCOPES, SHOPPING, TIPS, WORKOUTS } from "./input.ts"
import type { Food } from "./kitchen.ts"
import { isYes } from "./list.ts"
import { readHistory, readWorkoutLog } from "./logbook.ts"
import { readNight } from "./night.ts"
import { readMemory } from "./recall.ts"
import { line } from "./say.ts"
import { readAsk } from "./shopping.ts"

const CHECKIN_DAYS = ["today", "yesterday"] as const
/** A change is told from yesterday to 60 days ahead (`member_day_change`), two weeks at once at most. */
const CHANGE_DAYS = { back: -1, ahead: 60, most: 14 } as const

const PARTS = ["morning", "midday", "afternoon", "evening"] as const
/** What only tells habits.ts where a gap is: it never leaves the server. */
const gaps = (a: Raw) => ({ part: oneOf(PARTS, a.part), usual: a.usual === true ? true : null, loose: a.loose === true ? true : null })
/** A few of their own words each. What a barrier stops is not ticked. */
const ticks = (raw: unknown) => { const out = (Array.isArray(raw) ? raw : []).map((t) => line(t, 48)).filter((t) => t.length > 2 && precheck(t) === null).slice(0, 4); return out.length > 0 ? out : null }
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

/** What they want about their shopping. A list that is proposed takes the change; one that is on the groceries already is a list of its own. */
function shopping(a: Raw, ref: string | undefined, input: Input, today: string, minute: number): Act | null {
  const open = input.proposal, what = oneOf(SHOPPING, a.do) ?? "make"
  const plain = (raw: unknown) => foods(raw, LIMITS.foods).map((f) => ({ name: f.name, en: f.en }))
  switch (what) {
    case "make": {
      const before = open && ref === open.ref ? open : null
      return { type: "shopping", do: what, ask: readAsk(a, today, minute, before ? readAsk(before.ask, today, minute) : null), ref: before?.ref }
    }
    // Only their own words say yes.
    case "yes": return open && isYes(input.text) ? { type: "shopping", do: what, ref: open.ref } : null
    case "read": return { type: "shopping", do: what }
    default: {
      const items = plain(a.items)
      // Nothing comes off a list, or back on it, without its name.
      return items.length > 0 || what === "tick" && a.all === true || what === "bought" ? { type: "shopping", do: what, items, except: plain(a.except) } : null
    }
  }
}

export function readActs(raw: unknown, input: Input, today = "2026-01-01", minute = 720): Act[] {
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
        if (words || a.usual === true || (ref && (slot || a.at))) act = { type, slot, at: parseTime(a.at, slot ?? "lunch"), words, ...gaps(a) }
        break
      }
      case "drink": {
        const id = known(input.drinks, a.id)[0]
        // Not in the catalogue: written down under its own name, as the drinks page does it.
        const name = id ? null : foodName(a.name)
        if (id || name || ref) act = { type, id, name, ml: whole(a.ml, [10, 3000]), count: whole(a.count, [1, 12]), at: parseTime(a.at, "training"), ...gaps(a) }
        break
      }
      case "meal_fix": if (words) act = { type, words, slot: oneOf(SLOTS, a.slot), name: foodName(a.name) }; break
      case "household": {
        const told = {
          adults: whole(a.adults, [1, 12]), children: whole(a.children, [0, 12]), cook_weekday: whole(a.cook_weekday, [5, 240]), cook_weekend: whole(a.cook_weekend, [5, 240]),
          budget_chf: whole(a.budget_chf, [10, 5000]),
        }
        // Kept by the week, as the budget page does: a month is 52 weeks in 12.
        if (told.budget_chf !== null && a.budget_per === "month") told.budget_chf = Math.max(10, Math.round(told.budget_chf * 12 / 52))
        if (Object.values(told).some((v) => v !== null)) act = { type, ...told }
        break
      }
      case "cook": act = { type, id: typeof a.id === "string" ? line(a.id, 60) : null, query: foodName(a.query), slot: oneOf(SLOTS, a.slot), people: whole(a.people, [1, 20]) }; break
      case "workout": {
        const kind = oneOf(WORKOUTS, a.kind)
        if (kind || ref) act = { type, kind, name: line(a.name, 60), minutes, at: parseTime(a.at, "training"), effort: oneOf(EFFORTS, a.effort), ...gaps(a) }
        break
      }
      case "workout_log": act = readWorkoutLog(a, ref, today); break
      case "exercise_history": act = readHistory(a); break
      case "memory": act = readMemory(a); break
      // Which cards: code knows (recall.ts).
      case "recap": act = { type }; break
      case "moment": {
        const kind = oneOf(MOMENTS, a.kind)
        if (kind || ref) act = { type, kind, minutes, at: parseTime(a.at, "training") }
        break
      }
      case "checkin": {
        if (!input.menu) break
        const answers = filterAnswers({ sliders: isObject(a.sliders) ? a.sliders : {}, pills: isObject(a.pills) ? a.pills : {} }, input.menu)
        // A figure out of ten, said as such, is kept beside the step it falls on. "Stress, eight" is little calm: the question is kept as calm, the figure as it was said.
        const scored = Object.entries(isObject(a.scores) ? a.scores : {}).flatMap(([path, v]) => { const score = whole(v, [1, 10]); return score !== null && input.menu!.sliders.some((s) => s.path === path) ? [{ path, index: Math.min(4, Math.round((path === "stress.calm" ? 11 - score : score) / 2.5)), score }] : [] })
        const sliders = [...answers.sliders.filter((s) => !scored.some((x) => x.path === s.path)), ...scored], ticked = input.waits ? ticks(a.ticks) : null
        // "Before eleven", "later": answers to tap, no hour of theirs.
        const night = input.nights && !["early", "midnight", "late"].includes(input.thread?.key ?? "") ? readNight(a.night, input.text) : null
        if (sliders.length + answers.pills.length > 0 || ticked || night) act = { type, day: oneOf(CHECKIN_DAYS, a.day) ?? "today", sliders, pills: answers.pills, ticks: ticked, night }
        break
      }
      case "supplement":
      case "action": {
        const ids = known(type === "action" ? input.actions : input.supplements, a.ids)
        if (ids.length > 0 || type === "supplement" && a.usual === true) act = { type, ids, ...gaps(a) }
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
      case "shopping": act = shopping(a, ref, input, today, minute); break
      case "groceries": {
        // A list is on the table: what they add goes on it, before the one yes.
        if (input.proposal && !ref && !acts.some((x) => x.do === "make")) {
          act = shopping({ do: "make", add: a.add }, input.proposal.ref, input, today, minute)
          break
        }
        const add = foods(a.add, LIMITS.foods).map((f) => ({ name: f.name, en: f.en, qty: f.qty ?? (f.grams ? `${f.grams} g` : null), grams: f.grams }))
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
      case "play": {
        const kind = oneOf(PLAYS, a.kind), id = typeof a.id === "string" ? line(a.id, 60) : ""
        const play = input.plays.find((p) => p.id === id), found = play ?? (kind === "workout" ? input.workouts : kind === "article" ? input.articles : []).find((r) => r.id === id)
        // The kind is the list's. A recipe is cooked step by step: `cook`.
        if (kind === "recipe") act = { type: "cook", id: id || null, query: foodName(a.query), slot: oneOf(SLOTS, a.slot), people: whole(a.people, [1, 20]) }
        else if (found) act = { type, kind: play?.kind ?? kind, id, title: found.name, minutes: play ? play.minutes : Number(found.name.match(/(\d{1,3}) min/)?.[1] ?? 0) || null }
        break
      }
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
    if (act && ["answer", "kitchen", "workout_short", "workout_log", "exercise_history", "memory", "recap"].includes(type) && acts.some((x) => x.type === type)) continue
    if (act?.do === "make" && acts.some((x) => x.do === "make")) continue
    if (act) acts.push(compact(act.type === "shopping" ? act : { ...act, ref }))
  }
  // The workout with its exercises is that workout: not a second time without them.
  const log = acts.find((a) => a.type === "workout_log")
  if (log) for (let i = acts.length - 1; i >= 0; i--) if (acts[i].type === "workout" && !acts[i].ref && (!acts[i].kind || acts[i].kind === (log.kind ?? "strength"))) acts.splice(i, 1)
  // An ache is the app's own script and nothing beside it: no exercise, no tip and no answer in the same breath.
  return acts.some((a) => a.type === "discomfort") ? acts.filter((a) => !BESIDE_AN_ACHE.includes(a.type)) : acts
}
const BESIDE_AN_ACHE = ["show_workouts", "show_exercises", "suggest_actions", "tips", "question", "answer", "workout_short", "play"]
/** Asked for what only a practitioner may answer: nothing that could stand for an answer, a list of dishes "for" an illness included. */
export const NOT_UNDER_A_REFERRAL = ["question", "answer", "tips", "show_exercises", "kitchen", "recipes", "shopping", "cook", "workout_short", "play"]

/** The act as this build knows it. What he knows, a history and a recap have a sentence of their own there (fill.ts). */
export const forBuild = (act: Act, input: Input): Act[] => (input.newer && (input.knows || act.type !== "workout_log") ? [act] : forOlder(act, input.text))
/** For a build that does not know the newer acts, the nearest one it does. An `answer` goes into its sentence (orbi.ts). */
function forOlder(act: Act, said: string): Act[] {
  switch (act.type) {
    case "kitchen": return [compact({ type: "recipes", slot: act.slot ?? "dinner", query: act.query, max_minutes: act.max_minutes })]
    case "workout_log": return act.ref ? [] : [compact({ type: "workout", kind: act.kind ?? "strength", name: act.title ?? (act.exercises as { name: string }[])[0]?.name, minutes: act.minutes, at: act.at, effort: act.effort })]
    case "answer": return (act.articles as string[]).length > 0 ? [{ type: "show_articles", ids: act.articles }] : []
    case "day_change": return [{ type: "plan", scope: "today", words: line(said, LIMITS.words) }]
    case "pantry": return [{ type: "open", page: "pantry" }]
    case "shopping":
    case "groceries": return [{ type: "open", page: "groceries" }]
    case "workout_short": return [{ type: "open", page: "workouts" }]
    case "spent": return []
    case "drink": return act.id || act.ref ? [act] : [{ type: "note", words: line(said, LIMITS.words) }]
    case "meal_fix": return [{ type: "open", page: "food" }]
    case "cook": return [{ type: "open", page: "recipes" }]
    case "household": return []
    case "photo": return act.of === "fridge" ? [{ type: "open", page: "pantry" }] : [act]
    default: return [act]
  }
}
