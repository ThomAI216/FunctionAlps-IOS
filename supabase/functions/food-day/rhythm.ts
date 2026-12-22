// The rules of "food that fits your life": one ordinary week, the member's saved amounts → each day's meals, times,
// amounts, limits and notes. Pure: no clock, no network, no database, no AI. The approved mockup's `rhythmDay`, made
// general (any meals, any trainings, nights that end after midnight). Rules and their order: docs/FOOD_LIFE.md.
import { type DayTraining, overlay, type Scheduled } from "./calendar.ts"
import {
  clock, DAY, type DayChange, type Life, type LifeDay, type LifeMoment, type LifeTraining, type LifeWork, minutes, type Place, type Slot, type TrainingFood, weekdayOf,
} from "./life.ts"

export type Amounts = { kcal: number; protein_g: number; carbs_g: number; fat_g: number }
export type Reason = "rhythm_off" | "practitioner" | "no_targets" | "under_18"
export type Role = "before" | "after"
export type DayMeal = { slot: Slot; at: string; place: Place | null; role: Role | null; moved_from: string | null; amounts: Amounts | null }
export type DayNote = { code: NoteCode; value: number | null; at: string | null }
export type FoodDay = {
  date: string
  weekday: number
  wake: string
  sleep: string
  work: LifeWork | null
  /** The practice's workouts of that date included: they carry `by_practice` and a `title`, typed ones carry neither. */
  training: DayTraining[]
  moments?: LifeMoment[]
  meals: DayMeal[]
  target: Amounts | null
  base: Amounts | null
  limits: { last_coffee: string; dinner_by: string; lights_low: string }
  notes: DayNote[]
  change: DayChange | null
}
/** `calendar_unread` is there only when the practice's calendar could not be read: the days then show the usual week alone. */
export type FoodDays = { days: FoodDay[]; amounts_move: boolean; reason: Reason | null; calendar_unread?: true }

/**
 * The closed list of note codes, most useful first: when a day has more than five, the first five stay.
 * The words live in the app. `value` and `at` when the code has them:
 */
export const NOTE_CODES = [
  "slept_badly", //      the day keeps its usual amounts, the last coffee is earlier
  "late_meeting", //     at = when it ends
  "eating_out", //       at = when
  "travelling", //       no places planned
  "guests", //           value = people, at = dinner
  "no_time", //          the quickest dishes
  "long_day_more", //    value = extra carbs in g, at = the session
  "dinner_late_light", // training or work ends too close to bed; at = dinner
  "dinner_moved", //     at = dinner's new time
  "fuel_during", //      value = up to g of carbs per hour, at = the session (76 minutes and more). Information, never an order
  "carbs_before", //     value = that meal's carbs in g, at = the meal
  "protein_after", //    value = that meal's protein in g, at = the meal
  "coffee_early", //     the usual last coffee is too late for this night; at = the new last one
  "lunch_no_fridge", //  at = lunch
  "lunch_canteen", //    at = lunch
  "lunch_box", //        at = lunch
  "water_only", //       value = the session's minutes, at = the session (75 minutes and less)
] as const
export type NoteCode = typeof NOTE_CODES[number]

export const RULES = {
  notes: 5,
  coffeeBeforeBed: 540, dinnerBeforeBed: 150, lightsBeforeBed: 60, sleptBadlyCoffee: 60,
  /** A rest day never has less than this share of the usual carbs. */
  restFloor: 0.8,
  longSession: 90, longExtra: [60, 90],
  waterOnly: 75,
  /** The mockup's distances around a session, in minutes. */
  mealClearBefore: 60, mealClearAfter: 15, eatenBefore: 90, fedBefore: 180, fedAfter: 120, roleBefore: 240, roleAfter: 180,
  /** A meal pushed later than this by a long session is eaten before it instead. */
  longWait: 120,
  mealGap: 60,
} as const

type Session = { start: number; end: number; training: LifeTraining }
type Laid = { slot: Slot; t: number; usual: number; place: Place | null; added: boolean; moved: boolean; early: boolean; role: Role | null }

const up15 = (t: number) => Math.ceil(t / 15) * 15
const down15 = (t: number) => Math.floor(t / 15) * 15
const EFFORT = { easy: 1, medium: 1.5, hard: 2 } as const
const isMain = (m: { slot: Slot }) => m.slot !== "snack"
/** Yoga and walks change nothing. */
const counts = (t: LifeTraining) => t.kind !== "yoga" && t.kind !== "walk"
const load = (t: LifeTraining) => t.minutes * EFFORT[t.effort]
const isLong = (t: LifeTraining) => t.minutes >= RULES.longSession && (t.kind === "endurance" || t.kind === "match")

/** Splits a whole number by weights: whole parts that add up to it exactly (largest remainder). */
export function split(total: number, weights: number[]): number[] {
  const sum = weights.reduce((a, b) => a + b, 0)
  if (weights.length === 0) return []
  const shares = weights.map((w) => (sum > 0 ? w / sum : 1 / weights.length) * total)
  const parts = shares.map(Math.floor)
  const left = total - parts.reduce((a, b) => a + b, 0)
  shares.map((x, i) => [x - parts[i], i] as const).sort((a, b) => b[0] - a[0] || a[1] - b[1]).slice(0, left).forEach(([, i]) => parts[i]++)
  return parts
}

// ---- the week --------------------------------------------------------------------------------------------------

/** How much a training day rises: a short easy session a little, a hard or long one more. */
function rise(day: LifeDay): number {
  const total = day.training.filter(counts).reduce((sum, t) => sum + load(t), 0)
  return total === 0 ? 0 : total < 45 ? 0.08 : total <= 120 ? 0.14 : 0.18
}

/**
 * Carbs per weekday (Monday first) of the ordinary week: training days higher, rest days lower, seven days adding up
 * to 7 × the usual amount to the gram. All seven the same when every day trains, or none does.
 */
export function weekCarbs(days: LifeDay[], base: number): number[] {
  const rises = days.map((d) => Math.round(rise(d) * base))
  const rest = days.map((d) => rise(d) === 0)
  const restDays = rest.filter(Boolean).length
  if (restDays === 0 || restDays === days.length) return days.map(() => base)
  const room = restDays * (base - Math.ceil(base * RULES.restFloor))
  const total = Math.min(rises.reduce((a, b) => a + b, 0), room)
  const more = split(total, rises), less = split(total, rest.map((r) => (r ? 1 : 0)))
  return days.map((_, i) => base + more[i] - less[i])
}

/** Extra carbs for a long endurance or match day, on top of the week: 60 g at 90 minutes, 90 g from three hours. */
export function longDayExtra(training: LifeTraining[]): number {
  const longest = Math.max(0, ...training.filter(isLong).map((t) => t.minutes))
  if (longest === 0) return 0
  const [min, max] = RULES.longExtra
  return Math.min(max, Math.round(min + (longest - RULES.longSession) / 3))
}

// ---- one day: where the meals land ------------------------------------------------------------------------------

type Axis = { wake: number; bed: number; on: (at: string) => number }

/** The day on one line of minutes: a time before waking that still fits before bed belongs after midnight. */
function axisOf(day: LifeDay): Axis {
  const wake = minutes(day.wake)!, sleep = minutes(day.sleep)!
  const bed = sleep <= wake ? sleep + DAY : sleep
  return { wake, bed, on: (at) => { const t = minutes(at)!; return t < wake && t + DAY <= bed ? t + DAY : t } }
}

function sessionsOf(day: LifeDay, axis: Axis): Session[] {
  return day.training.filter(counts)
    .map((t) => { const start = axis.on(t.at); return { start, end: start + t.minutes, training: t } })
    .sort((a, b) => a.start - b.start || a.end - b.end)
}

/** The hardest and longest session decides the food around it. */
function keyOf(sessions: Session[]): Session | null {
  return sessions.reduce<Session | null>((best, s) => (!best || load(s.training) > load(best.training) ? s : best), null)
}

const inside = (t: number, sessions: Session[]) => sessions.find((s) => t >= s.start && t < s.end)
/** The first quarter of an hour from `t` on that is in no session. */
function freeFrom(t: number, sessions: Session[]): number {
  let at = t
  for (let s = inside(at, sessions); s; s = inside(at, sessions)) at = up15(s.end + RULES.mealClearAfter)
  return at
}

/** Where a meal goes when its usual time meets a session: after it, or before it when the wait would be too long. */
function settle(meal: Laid, sessions: Session[], axis: Axis): number {
  const usual = meal.t
  let t = usual
  for (let guard = 0; guard <= sessions.length * 2; guard++) {
    const hit = sessions.find((s) => t >= s.start && t < s.end + (isMain(meal) ? RULES.mealClearAfter : 0))
    if (hit) {
      const after = up15(hit.end + RULES.mealClearAfter)
      if (after > axis.bed - 30) {
        // Nothing after it but bed: eaten before the session instead.
        let before = down15(hit.start - RULES.eatenBefore)
        for (let s = inside(before, sessions); s; s = inside(before, sessions)) before = down15(s.start - 15)
        if (before >= axis.wake) return before
      }
      t = after
      continue
    }
    const near = isMain(meal) ? sessions.find((s) => t < s.start && t > s.start - RULES.mealClearBefore) : undefined
    if (!near) return t
    const after = up15(near.end + RULES.mealClearAfter)
    if (after - usual > RULES.longWait || after > axis.bed - 30) {
      const before = Math.max(up15(axis.wake), down15(near.start - RULES.mealClearBefore))
      return before < t && !inside(before, sessions) ? before : t
    }
    t = after
  }
  return freeFrom(t, sessions)
}

/** The day's meals in order, none inside a session; `t` counts from midnight and may pass it. */
function layMeals(day: LifeDay, axis: Axis, sessions: Session[], meeting: number | null): Laid[] {
  const meals: Laid[] = day.meals
    .map((m) => { const t = axis.on(m.at); return { slot: m.slot, t, usual: t, place: m.place ?? null, added: false, moved: false, early: false, role: null } })
    .sort((a, b) => a.t - b.t)
  if (meeting !== null) {
    const dinner = meals.findLast((m) => m.slot === "dinner")
    const after = up15(meeting + 15)
    if (dinner && dinner.t < meeting + 15 && after <= axis.bed - 30) dinner.t = after
    meals.sort((a, b) => a.t - b.t)
  }
  let last: Laid | null = null
  for (const meal of meals) {
    meal.t = settle(meal, sessions, axis)
    if (last && (meal.t !== meal.usual || last.moved) && meal.t < last.t + RULES.mealGap) {
      const roomy = freeFrom(last.t + RULES.mealGap, sessions)
      meal.t = roomy <= axis.bed - 30 ? roomy : freeFrom(last.t + 15, sessions)
    }
    meal.moved = meal.t !== meal.usual
    last = meal
  }
  return meals
}

/** A snack before or after the main session when nothing else was eaten around it: the member's own, moved, or a small one added. */
function feedSession(meals: Laid[], key: Session, wants: TrainingFood, sessions: Session[], axis: Axis, mayAdd: boolean): void {
  const used = new Set<Laid>()
  const put = (t: number, early: boolean) => {
    const own = meals.filter((m) => m.slot === "snack" && !used.has(m)).sort((a, b) => Math.abs(a.t - t) - Math.abs(b.t - t))[0]
    if (!own && !mayAdd) return
    const snack: Laid = own ?? { slot: "snack", t, usual: t, place: null, added: true, moved: false, early, role: null }
    snack.t = t
    snack.early = early
    snack.moved = snack.t !== snack.usual
    if (!own) meals.push(snack)
    used.add(snack)
    meals.sort((a, b) => a.t - b.t)
  }
  const before = meals.findLast((m) => m.t < key.start && m.t >= key.start - RULES.fedBefore)
  if (before) used.add(before)
  else if (wants !== "after") {
    // Early in the morning there is only time for something small, half an hour before.
    const early = key.start - RULES.eatenBefore < axis.wake + 30
    const at = (early ? [30, 15] : [90, 75, 60, 45, 30]).map((m) => up15(key.start - m))
      .find((t) => t >= axis.wake && t < Math.min(key.start, axis.bed) && !inside(t, sessions))
    if (at !== undefined) put(at, early)
  }
  if (wants !== "before" && !meals.some((m) => m.t >= key.end && m.t <= key.end + RULES.fedAfter)) {
    const at = [30, 45, 60, 75, 90, 105, 120].map((m) => up15(key.end + m)).find((t) => t <= axis.bed - RULES.lightsBeforeBed && !inside(t, sessions))
    if (at !== undefined) put(at, false)
  }
}

function giveRoles(meals: Laid[], key: Session, wants: TrainingFood): void {
  const before = meals.findLast((m) => m.t < key.start && m.t >= key.start - RULES.roleBefore)
  const after = meals.find((m) => m.t >= key.end && m.t <= key.end + RULES.roleAfter)
  if (before && wants !== "after") before.role = "before"
  if (after && wants !== "before") after.role = "after"
}

// ---- one day: how much ------------------------------------------------------------------------------------------

/**
 * Protein, carbs and fat by weight: every meal of the day the same, a snack half a meal (less fat). No meal carries what
 * another could. The app's `NutritionMath.repartitionPlan` splits the saved targets the same way.
 */
export const SHARE = { meal: [1, 1, 1], snack: [0.5, 0.5, 0.4] } as const
/** What a session changes in those weights. */
const AROUND = {
  /** Half an hour before an early session there is only time for a bite. */
  bite: [0.08, 0.4, 0.08],
  beforeCarbs: 0.25, beforeFat: { meal: 0.7, snack: 0.4 },
  afterProtein: 0.06, afterCarbs: { fed: 0.12, unfed: 0.25 }, afterFat: 0.85,
  late: [0.75, 0.7, 0.5],
} as const

/** Grams and kcal per meal; every column adds up to the day's target exactly. `lightAt` = the meal that shrinks for sleep. */
function amountsFor(meals: Laid[], target: Amounts, moves: boolean, lightAt: Laid | null): Amounts[] {
  const fedBefore = meals.some((m) => m.role === "before")
  const weights = meals.map((m) => {
    const size = isMain(m) ? "meal" : "snack"
    let [p, c, f]: readonly number[] = SHARE[size]
    if (!moves) return [p, c, f]
    if (m.role === "before") {
      if (m.early) [p, c, f] = AROUND.bite
      else { c += AROUND.beforeCarbs; f *= AROUND.beforeFat[size] }
    }
    if (m.role === "after") { p += AROUND.afterProtein; c += fedBefore ? AROUND.afterCarbs.fed : AROUND.afterCarbs.unfed; f *= AROUND.afterFat }
    if (m === lightAt && meals.length > 1) { p *= AROUND.late[0]; c *= AROUND.late[1]; f *= AROUND.late[2] }
    return [p, c, f]
  })
  const [protein, carbs, fat] = [target.protein_g, target.carbs_g, target.fat_g].map((total, i) => split(total, weights.map((w) => w[i])))
  const kcal = split(target.kcal, meals.map((_, i) => protein[i] * 4 + carbs[i] * 4 + fat[i] * 9))
  return meals.map((_, i) => ({ kcal: kcal[i], protein_g: protein[i], carbs_g: carbs[i], fat_g: fat[i] }))
}

// ---- one day ----------------------------------------------------------------------------------------------------

export type Plan = { life: Life; base: Amounts | null; reason: Reason | null }

/** The meals follow the training: a snack may be added, carbs before, protein after. */
const shapes = (plan: Plan) => plan.reason === null || plan.reason === "no_targets"
/** Food around a session or a late night may be talked about: not when a practitioner looks first, and not under 18 (times only). */
export const mayInform = (reason: Reason | null) => reason !== "practitioner" && reason !== "under_18"

function targetOf(plan: Plan, usual: LifeDay, day: LifeDay, week: number[], custom: boolean): { target: Amounts | null; extra: number } {
  if (!plan.base) return { target: null, extra: 0 }
  if (plan.reason) return { target: plan.base, extra: 0 }
  let carbs = week[usual.weekday - 1]
  // A training put on a rest day: never less than the usual amount.
  if (day !== usual && day.training.some(counts)) carbs = Math.max(carbs, plan.base.carbs_g)
  // Nor does the practice's calendar ever take food away: a usual long day keeps its extra. Only the member's own day may drop it.
  const extra = Math.max(longDayExtra(day.training), custom ? 0 : longDayExtra(usual.training))
  carbs += extra
  return { target: { ...plan.base, carbs_g: carbs, kcal: plan.base.kcal + 4 * (carbs - plan.base.carbs_g) }, extra }
}

function buildDay(plan: Plan, date: string, change: DayChange | null, scheduled: Scheduled[], week: number[]): FoodDay {
  const { life } = plan
  const usual = life.days[weekdayOf(date) - 1]
  // A day the member set themselves wins over the practice's calendar.
  const custom = change?.kind === "custom" ? change.day ?? null : null
  const day = custom ?? overlay(usual, scheduled)
  const axis = axisOf(day), sessions = sessionsOf(day, axis), key = keyOf(sessions)
  const meeting = change?.kind === "late_meeting" && change.at ? axis.on(change.at) : null
  const meals = layMeals(day, axis, sessions, meeting)
  if (key) {
    if (life.training_food) feedSession(meals, key, life.training_food, sessions, axis, shapes(plan))
    giveRoles(meals, key, life.training_food ?? "both")
  }

  // Dinner and the night.
  const dinnerBy = axis.bed - RULES.dinnerBeforeBed
  const dinner = meals.findLast((m) => m.slot === "dinner") ?? null
  const workEnd = day.work && day.work.kind !== "off" && day.work.end ? axis.on(day.work.end) : null
  const squeezed = dinner !== null && dinner.t > dinnerBy &&
    (dinner.moved || sessions.some((s) => s.end > dinnerBy - 30) || (workEnd !== null && workEnd > dinnerBy - 30))
  // Eating out keeps every meal's amounts, however late the table is.
  const light = squeezed && change?.kind !== "eating_out" ? dinner : null

  const { target, extra } = targetOf(plan, usual, day, week, custom !== null)
  const amounts = target ? amountsFor(meals, target, plan.reason === null, light) : null

  if (change?.kind === "eating_out") eatOut(meals, change.at ? axis.on(change.at) : null, sessions)
  if (change?.kind === "travelling") for (const m of meals) m.place = null

  const limit = axis.bed - RULES.coffeeBeforeBed - (change?.kind === "slept_badly" ? RULES.sleptBadlyCoffee : 0)
  const own = life.last_coffee ? axis.on(life.last_coffee) : null
  const coffee = Math.max(axis.wake, own === null ? limit : Math.min(limit, own))

  // ---- notes
  const found = new Map<NoteCode, DayNote[]>()
  const note = (code: NoteCode, at: number | null = null, value: number | null = null) =>
    found.set(code, [...(found.get(code) ?? []), { code, value, at: at === null ? null : clock(at) }])
  switch (change?.kind) {
    case "slept_badly": note("slept_badly"); break
    case "late_meeting": note("late_meeting", meeting); break
    case "eating_out": note("eating_out", change.at ? axis.on(change.at) : null); break
    case "travelling": note("travelling"); break
    case "guests": note("guests", dinner?.t ?? null, change.people ?? null); break
    case "no_time": note("no_time"); break
  }
  const long = sessions.filter((s) => isLong(s.training)).sort((a, b) => b.training.minutes - a.training.minutes)[0]
  if (extra > 0 && long) note("long_day_more", long.start, extra)
  if (light && mayInform(plan.reason)) note("dinner_late_light", light.t)
  if (dinner?.moved) note("dinner_moved", dinner.t)
  if (mayInform(plan.reason)) {
    for (const s of key ? [key, ...sessions.filter((x) => x !== key)] : []) {
      const { kind, minutes: length, effort } = s.training
      if (length <= RULES.waterOnly) note("water_only", s.start, length)
      else if (kind !== "strength") note("fuel_during", s.start, effort === "easy" && length <= 150 ? 30 : 60)
    }
  }
  if (shapes(plan)) {
    meals.forEach((m, i) => {
      if (m.role === "before") note("carbs_before", m.t, amounts?.[i].carbs_g ?? null)
      if (m.role === "after") note("protein_after", m.t, amounts?.[i].protein_g ?? null)
    })
  }
  if (change?.kind === "slept_badly" || (own !== null && coffee < own)) note("coffee_early", coffee)
  const lunch = change?.kind === "travelling" ? null : lunchNote(day, meals, life, axis)
  if (lunch) note(lunch.code, lunch.at)

  return {
    date, weekday: usual.weekday, wake: day.wake, sleep: day.sleep, work: day.work ?? null, training: day.training,
    ...(day.moments ? { moments: day.moments } : {}),
    meals: meals.map((m, i) => ({
      slot: m.slot, at: clock(m.t), place: m.place, role: m.role, moved_from: !m.added && m.t !== m.usual ? clock(m.usual) : null, amounts: amounts?.[i] ?? null,
    })),
    target, base: plan.base,
    limits: { last_coffee: clock(coffee), dinner_by: clock(dinnerBy), lights_low: clock(axis.bed - RULES.lightsBeforeBed) },
    notes: NOTE_CODES.flatMap((code) => found.get(code) ?? []).slice(0, RULES.notes),
    change,
  }
}

/** The meal at the restaurant: the main meal nearest to that time. It takes the time when that keeps the day in order. */
function eatOut(meals: Laid[], at: number | null, sessions: Session[]): void {
  const pool = meals.some(isMain) ? meals.filter(isMain) : meals
  const meal = at === null ? pool.findLast((m) => m.slot === "dinner") ?? pool.at(-1) : [...pool].sort((a, b) => Math.abs(a.t - at) - Math.abs(b.t - at))[0]
  if (!meal) return
  meal.place = "restaurant"
  if (at === null || inside(at, sessions)) return
  const i = meals.indexOf(meal)
  if (at > (meals[i - 1]?.t ?? -1) && at < (meals[i + 1]?.t ?? Infinity)) meal.t = at
}

/** Lunch on a day at the office: the canteen, a box, or a lunch that needs no fridge. */
function lunchNote(day: LifeDay, meals: Laid[], life: Life, axis: Axis): { code: NoteCode; at: number } | null {
  const kitchen = life.kitchen, work = day.work
  if (work?.kind !== "office") return null
  const start = work.start ? axis.on(work.start) : null
  let end = work.end ? axis.on(work.end) : null
  if (start !== null && end !== null && end <= start) end += DAY
  const lunch = meals.find((m) => m.slot === "lunch" && (start === null || m.t >= start) && (end === null || m.t < end))
  if (!lunch || lunch.place === "home" || lunch.place === "restaurant") return null
  if (lunch.place === "canteen") return { code: "lunch_canteen", at: lunch.t }
  if (!kitchen) return null
  if (lunch.place !== "lunchbox") {
    if (kitchen.canteen) return { code: "lunch_canteen", at: lunch.t }
    if (kitchen.restaurants) return null
  }
  return { code: kitchen.fridge ? "lunch_box" : "lunch_no_fridge", at: lunch.t }
}

// ---- the days asked for -----------------------------------------------------------------------------------------

/** Why the amounts stay where they are, or null when they may move. */
export function reasonFor(life: Life, base: Amounts | null, adult: boolean): Reason | null {
  if (!adult) return "under_18"
  if (life.safety === "practitioner") return "practitioner"
  // Not on, or the safety question is still open.
  if (!life.follow_rhythm || life.safety !== "ok") return "rhythm_off"
  return base ? null : "no_targets"
}

export function buildDays(input: {
  life: Life; base: Amounts | null; adult: boolean; dates: string[]; changes: Map<string, DayChange>; calendar?: Map<string, Scheduled[]> | null
}): FoodDays {
  const { life, base, adult } = input
  const plan: Plan = { life, base, reason: reasonFor(life, base, adult) }
  // The balance between days is the usual week's: a workout put on one date moves nothing on the others.
  const week = base ? weekCarbs(life.days, base.carbs_g) : []
  return {
    days: input.dates.map((date) => buildDay(plan, date, input.changes.get(date) ?? null, input.calendar?.get(date) ?? [], week)),
    amounts_move: plan.reason === null, reason: plan.reason,
  }
}

// ---- this moment (menu-scan) ------------------------------------------------------------------------------------

export type Moment = { late: boolean; training: Role | null }

/** What the next meal is for: close to bed, before a session, or after one. `shape` = carbs may follow training. */
export function momentOf(life: Life, day: FoodDay, minute: number, shape: boolean): Moment {
  const axis = axisOf(day)
  const now = minute < axis.wake && minute + DAY <= axis.bed + 120 ? minute + DAY : minute
  // Half an hour from the menu to the plate.
  const late = now + 30 > axis.bed - RULES.dinnerBeforeBed
  const key = keyOf(sessionsOf(day, axis)), wants = life.training_food ?? "both"
  if (!key || !shape) return { late, training: null }
  if (now < key.start && key.start - now <= RULES.roleBefore) return { late, training: wants === "after" ? null : "before" }
  if (now >= key.start && now - key.end <= RULES.roleAfter) return { late, training: wants === "before" ? null : "after" }
  return { late, training: null }
}
