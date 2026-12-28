// orbi — a workout told becomes a workout with its exercises (the owner, 2026-12-24: "I want to be able to track the exercises"). The model writes down what was said; code checks every figure,
// finds the exercise in the library when it is surely the same, and works out "as last time, five kilos more" from their own history. What was not said stays empty. Nothing is written here.
import { addDays, EFFORTS, oneOf, validDate } from "../food-day/life.ts"
import { parseTime } from "../food-life-extract/words.ts"
import { num } from "../nutrition-coach/food.ts"
import { normalise, precheck, type Speech } from "../nutrition-coach/guard.ts"
import { type Act, type Ask, type Input, isObject, type Raw, WORKOUTS } from "./input.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"
import { nameOf } from "./acts.ts"
import { heardIn, theirWords } from "./own.ts"
import { line, readSay } from "./say.ts"

const SIDES = ["left", "right", "each"] as const
const MOST = 40, SETS = 20
type Figures = { sets?: number; reps?: number; weight_kg?: number; seconds?: number; distance_m?: number }
type Told = Figures & { name: string; en: string | null; exercise_id?: string; variation_id?: string; side?: string; detail?: Figures[]; same?: true; more_kg?: number; more_reps?: number }

/** A number in its range, or absent. "60", 62.5, "22,5". */
function figure(v: unknown, from: number, to: number, whole = true): number | undefined {
  const n = typeof v === "number" ? v : typeof v === "string" && /^-?\d{1,6}(?:[.,]\d{1,2})?$/.test(v.trim()) ? Number(v.replace(",", ".")) : NaN
  return n >= from && n <= to ? whole ? Math.round(n) : Math.round(n * 100) / 100 : undefined
}
const filled = <T extends object>(o: T): T => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined && v !== null)) as T
const figures = (r: Raw): Figures => filled({ sets: figure(r.sets, 1, 50), reps: figure(r.reps, 1, 1000), weight_kg: figure(r.weight_kg, 0, 1000, false), seconds: figure(r.seconds, 1, 86_400), distance_m: figure(r.distance_m, 1, 500_000, false) })

/** The name of an exercise and nothing else. */
function exerciseName(raw: unknown, said?: string): string | null {
  const text = line(raw, 90)
  // Their words, or a short name that passes as a sentence of his: "Stop your tablets tonight" is no exercise.
  if (nameOf(text, said, said === undefined ? 9 : 3) === null) return null
  return /^[\p{L}\p{M}0-9][\p{L}\p{M}0-9 '’°&,()+/.-]{1,79}$/u.test(text) && /\p{L}/u.test(text) && text.split(" ").length <= 9 && precheck(text) === null && !/https?|www\./i.test(text) ? text : null
}
function readExercise(r: Raw, said?: string): Told | null {
  const name = exerciseName(r.name, said)
  if (!name) return null
  const detail = (Array.isArray(r.detail) ? r.detail : []).filter(isObject).slice(0, SETS).map((d) => { const { reps, weight_kg, seconds } = figures(d); return filled({ reps, weight_kg, seconds }) }).filter((d) => Object.keys(d).length > 0)
  const all = figures(r)
  return filled({
    name, en: exerciseName(r.en), ...all, ...(detail.length > 1 ? { sets: detail.length, detail } : {}), side: oneOf(SIDES, r.side) ?? undefined,
    exercise_id: uuid(r.exercise_id) ?? undefined, variation_id: uuid(r.variation_id) ?? undefined, same: r.same === true ? true as const : undefined, more_kg: figure(r.more_kg, -200, 200, false), more_reps: figure(r.more_reps, -100, 100),
  }) as Told
}
export const readExercises = (raw: unknown, said?: string) => (Array.isArray(raw) ? raw : []).filter(isObject).map((r) => readExercise(r, said)).filter((e): e is Told => e !== null).slice(0, MOST)

const titleOf = (raw: unknown, said?: string) => { const text = readSay(raw, 60); return text && nameOf(text, said, said === undefined ? 12 : 3) }
/** What the model wrote down, bounded. Days: the last two weeks, today when none was said. */
export function readWorkoutLog(a: Raw, ref: string | undefined, today: string, said?: string): Act | null {
  const exercises = readExercises(a.exercises, said).map((e) => { const { exercise_id: _e, variation_id: _v, ...own } = e; return own }), date = validDate(a.date), kind = oneOf(WORKOUTS, a.kind)
  const remove = (Array.isArray(a.remove) ? a.remove : []).map((n) => exerciseName(isObject(n) ? n.name : n)).filter((n) => n !== null)
  const act = {
    type: "workout_log", title: titleOf(a.title, said), kind, date: date && date <= today && date >= addDays(today, -14) ? date : null, at: parseTime(a.at, "training"), minutes: figure(a.minutes, 1, 600), effort: oneOf(EFFORTS, a.effort), exercises, remove,
  }
  return exercises.length > 0 || ref && (remove.length > 0 || act.title || kind || act.date || act.at || act.minutes || act.effort) ? act : null
}

const SMALL = new Set("the a an of with de du des la le les l d a au aux en avec mit am an der die das den con di del della al alla il lo i gli un una e et and und".split(" "))
/** "Squats" and "the squat" are the same words; "front squat" is another exercise. */
const key = (name: string) => normalise(name).split(/[^a-z0-9ß]+/).filter((w) => w && !SMALL.has(w)).map((w) => (w.length > 3 ? w.replace(/(?<!s)s$/, "") : w)).sort().join(" ")
const sameName = (a: string | null | undefined, b: string | null | undefined) => !!a && !!b && key(a) !== "" && key(a) === key(b)

type Found = { exercise_id: string; variation_id?: string; name: string }
/** The one exercise of the library that these words name. Two, or almost: none. */
async function inLibrary(name: string, en: string | null, reads: Reads): Promise<Found | null> {
  const [all, more] = await Promise.all([reads.table("exercises", "id,name,name_fr,status"), reads.table("exercise_variations", "id,exercise_id,name,name_fr")])
  const own = (r: Raw) => (reads.locale === "fr" && label(r.name_fr, 120)) || label(r.name, 120), fits = (r: Raw) => [r.name, r.name_fr].some((n) => typeof n === "string" && (sameName(n, name) || sameName(n, en)))
  const live = (all ?? []).filter((e) => e.status === "published" && uuid(e.id)), whole = live.filter(fits)
  if (whole.length === 1) return { exercise_id: whole[0].id as string, name: own(whole[0]) }
  const parts = whole.length > 1 ? [] : (more ?? []).filter((v) => uuid(v.id) && live.some((e) => e.id === v.exercise_id) && fits(v))
  return parts.length === 1 ? { exercise_id: parts[0].exercise_id as string, variation_id: parts[0].id as string, name: own(parts[0]) } : null
}

/** One time of an exercise, as the card shows it. Sets that differ: how many, and the heaviest. */
function time(r: Raw): Raw {
  const detail = rows(r.detail), top = detail.map((d) => num(d.weight_kg)).filter((n): n is number => n !== null)
  const { sets, reps, weight_kg, seconds, distance_m } = figures(r)
  return filled({ on: String(r.on).slice(0, 10), sets: sets ?? (detail.length || undefined), reps, weight_kg: weight_kg ?? (top.length > 0 ? Math.max(...top) : undefined), seconds, distance_m })
}
type History = { count: number; name: string; times: Raw[]; best: Raw | null }
async function historyOf(names: (string | null)[], id: string | null, reads: Reads): Promise<History | null> {
  for (const name of new Set(names.filter((n): n is string => n !== null))) {
    const read = await reads.exercise(id, name)
    if (!isObject(read)) return null
    const times = rows(read.times).filter((t) => typeof t.on === "string").map(time)
    if (times.length > 0) return { count: num(read.count) ?? times.length, name: label(read.name, 120) || name, times, best: isObject(read.best) ? time(read.best) : null }
  }
  return { count: 0, name: names[0] ?? "", times: [], best: null }
}

/** The card as it stands, with what they said now on top of it. */
function onto(before: Told[], now: Told[], remove: string[]): Told[] {
  const out = before.filter((e) => !remove.some((n) => sameName(n, e.name) || sameName(n, e.en)))
  for (const e of now) {
    const at = out.findIndex((o) => sameName(o.name, e.name) || sameName(o.name, e.en) || sameName(o.en, e.name) || sameName(o.en, e.en))
    if (at < 0) { out.push(e); continue }
    const { name: _n, en: _e, ...said } = e, sets = said.sets !== undefined || said.reps !== undefined || said.weight_kg !== undefined || said.detail !== undefined
    const { detail, ...old } = out[at]
    // A new figure for all sets takes the place of the sets one by one.
    out[at] = { ...old, ...(detail && !sets ? { detail } : {}), ...said }
  }
  return out.slice(0, MOST)
}

const TITLES: Record<typeof WORKOUTS[number], Record<Speech, string>> = {
  strength: { en: "Strength", fr: "Renforcement", de: "Krafttraining", it: "Forza" }, endurance: { en: "Endurance", fr: "Endurance", de: "Ausdauer", it: "Resistenza" }, intervals: { en: "Intervals", fr: "Fractionné", de: "Intervalle", it: "Intervalli" },
  match: { en: "Match", fr: "Match", de: "Spiel", it: "Partita" }, yoga: { en: "Yoga", fr: "Yoga", de: "Yoga", it: "Yoga" }, mobility: { en: "Mobility", fr: "Mobilité", de: "Beweglichkeit", it: "Mobilità" },
  walk: { en: "Walk", fr: "Marche", de: "Spaziergang", it: "Camminata" }, snack: { en: "A few minutes", fr: "Quelques minutes", de: "Ein paar Minuten", it: "Qualche minuto" },
}
const lacks = (e: Told) => e.seconds === undefined && e.distance_m === undefined && !e.detail

export async function workoutLogAct(act: Act, input: Input, reads: Reads): Promise<Act | null> {
  const open = act.ref !== undefined && input.workout?.ref === act.ref ? input.workout.draft : null
  // It speaks of a card the phone did not send along: nothing to change.
  if (act.ref !== undefined && !open) return null
  const now = act.exercises as Told[] ?? [], all = open ? onto(readExercises(open.exercises), now, act.remove as string[] ?? []) : now
  if (all.length === 0) return null
  const day = (act.date as string | undefined) ?? validDate(open?.date) ?? reads.now.date
  const exercises = await Promise.all(all.map(async (e) => {
    const { en, same, more_kg, more_reps, ...told } = e, found = told.exercise_id ? null : await inLibrary(told.name, en, reads)
    const past = await historyOf([told.name, en, found?.name ?? null], told.exercise_id ?? found?.exercise_id ?? null, reads)
    const last = past?.times.find((t) => (t.on as string) <= day) as (Figures & { on: string }) | undefined
    const own: Raw = { ...told, ...(found ?? {}) }
    // "As last time": only what is written down; nothing written, nothing filled.
    if ((same || more_kg !== undefined || more_reps !== undefined) && last) {
      for (const k of ["sets", "reps", "weight_kg", "seconds", "distance_m"] as const) own[k] ??= last[k]
      if (more_kg !== undefined && told.weight_kg === undefined && last.weight_kg !== undefined) own.weight_kg = Math.max(0, Math.round((last.weight_kg + more_kg) * 100) / 100)
      if (more_reps !== undefined && told.reps === undefined && last.reps !== undefined) own.reps = Math.max(1, last.reps + more_reps)
    }
    return { card: filled({ ...own, ...(last ? { last } : {}) }), weight: last?.weight_kg !== undefined && own.weight_kg === undefined && !told.detail }
  }))
  const cards = exercises.map((e) => e.card as unknown as Told), bare = cards.filter(lacks)
  const missing = [bare.some((e) => e.sets === undefined) && "sets", bare.some((e) => e.reps === undefined) && "reps", exercises.some((e) => e.weight) && "weight"].filter(Boolean)
  const kind = oneOf(WORKOUTS, act.kind) ?? oneOf(WORKOUTS, open?.kind) ?? "strength"
  const value = (k: string, read: (v: unknown) => unknown) => act[k] ?? read(open?.[k]) ?? undefined
  return filled({
    type: "workout_log", title: act.title ?? (readSay(open?.title, 160) || TITLES[kind][input.lang]), kind, date: day, at: value("at", (v) => parseTime(v, "training")), minutes: value("minutes", (v) => figure(v, 1, 600)), effort: value("effort", (v) => oneOf(EFFORTS, v)),
    exercises: cards, ...(missing.length > 0 ? { missing } : {}), ref: act.ref,
  }) as Act
}

/** A workout told while they talked, once the paragraph is over: now the library and the last times are looked up. The card keeps its place. */
export async function toldLog(act: Act, input: Input, reads: Reads): Promise<Act | null> {
  const { ref, ...own } = act, card = await workoutLogAct({ ...own, exercises: readExercises(own.exercises) } as Act, input, reads)
  return card && { ...card, ref }
}

/** The figures that are missing, asked once and never for a card that was corrected. */
export function missingAsk(act: Act, input: Input): Ask | null {
  const missing = act.missing as string[] | undefined
  if (!missing || act.ref !== undefined || !(missing.includes("sets") || missing.includes("reps"))) return null
  const bare = (act.exercises as Told[]).filter((e) => lacks(e) && (e.sets === undefined || e.reps === undefined)), name = bare.length === 1 ? bare[0].name : null
  const text = {
    en: `How many sets and reps${name ? ` for ${name}` : ""}?`, fr: `Combien de séries et de répétitions${name ? ` pour ${name}` : ""} ?`,
    de: `Wie viele Sätze und Wiederholungen${name ? ` bei ${name}` : ""}?`, it: `Quante serie e ripetizioni${name ? ` per ${name}` : ""}?`,
  }[input.lang]
  return { text, choices: [], step: 1, of: 1 }
}

/** "3 × 8, 60 kg", in figures every language reads. */
export function figuresText(t: Raw): string {
  const { sets, reps, weight_kg, seconds, distance_m } = t as Figures
  const n = sets && reps ? `${sets} × ${reps}` : reps ? `${reps}` : sets && seconds ? `${sets} × ${seconds < 120 ? `${seconds} s` : `${Math.round(seconds / 60)} min`}` : sets ? `${sets} ×` : null
  const long = seconds && !(sets && !reps) ? (seconds < 120 ? `${seconds} s` : `${Math.round(seconds / 60)} min`) : null
  return [n, weight_kg !== undefined ? `${weight_kg} kg` : null, long, distance_m ? (distance_m >= 1000 ? `${Math.round(distance_m / 100) / 10} km` : `${distance_m} m`) : null].filter(Boolean).join(", ")
}
export function readHistory(a: Raw, said?: string): Act | null {
  const name = exerciseName(a.name, said)
  return name ? { type: "exercise_history", name, en: exerciseName(a.en) } : null
}
/** The last times and the best, and one sentence of code's: the model has not seen the figures. */
export async function historyAct(act: Act, input: Input, reads: Reads): Promise<{ act: Act | null; say: string | null }> {
  const name = act.name as string, en = (act.en as string | undefined) ?? null, found = await inLibrary(name, en, reads), past = await historyOf([name, en, found?.name ?? null], found?.exercise_id ?? null, reads)
  if (!past) return { act: null, say: null }
  const shown = found?.name ?? past.name
  // A name goes into his sentence only when it is theirs.
  if (past.count === 0 && !heardIn(name, theirWords(input))) return { act: null, say: { en: "I have nothing written down for that yet.", fr: "Je n'ai encore rien noté pour cela.", de: "Dazu habe ich noch nichts notiert.", it: "Non ho ancora annotato nulla per questo." }[input.lang] }
  if (past.count === 0) return { act: null, say: { en: `I have nothing written down for ${name} yet.`, fr: `Je n'ai encore rien noté pour ${name}.`, de: `Zu ${name} habe ich noch nichts notiert.`, it: `Non ho ancora annotato nulla per ${name}.` }[input.lang] }
  const last = past.times[0], what = figuresText(last), on = new Intl.DateTimeFormat({ en: "en-GB", fr: "fr-CH", de: "de-CH", it: "it-CH" }[input.lang], { day: "numeric", month: "long", timeZone: "UTC" }).format(new Date(`${last.on}T12:00:00Z`))
  const say = { en: `${shown}, last time on ${on}${what ? `: ${what}` : ""}.`, fr: `${shown}, la dernière fois le ${on}${what ? ` : ${what}` : ""}.`, de: `${shown}, zuletzt am ${on}${what ? `: ${what}` : ""}.`, it: `${shown}, l'ultima volta il ${on}${what ? `: ${what}` : ""}.` }[input.lang]
  return { act: filled({ type: "exercise_history", name: shown, exercise_id: found?.exercise_id, count: past.count, times: past.times, best: past.best ?? undefined }) as Act, say }
}
