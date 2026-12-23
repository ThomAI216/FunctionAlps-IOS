// The member's ordinary week and one day's change, as they travel: snake_case of Sources/Models/FoodLife.swift.
// Everything that comes from a phone or a model passes through here; what is not known is dropped.
// Shared by food-day, food-life-extract and menu-scan.

export const SLOTS = ["breakfast", "lunch", "snack", "dinner"] as const
export const PLACES = ["home", "lunchbox", "canteen", "restaurant"] as const
export const WORK_KINDS = ["office", "home", "off"] as const
export const TRAINING_KINDS = ["strength", "endurance", "intervals", "match", "yoga", "walk"] as const
export const EFFORTS = ["easy", "medium", "hard"] as const
/** Small moments of a day: movement breaks, breathing, a quiet moment, writing. They never change an amount of food. */
export const MOMENT_KINDS = ["move", "breath", "mindful", "journal"] as const
export const TRAINING_FOODS = ["before", "after", "both"] as const
export const CHANGE_KINDS = ["slept_badly", "late_meeting", "eating_out", "no_time", "travelling", "guests", "custom"] as const

export type Slot = typeof SLOTS[number]
export type Place = typeof PLACES[number]
export type TrainingFood = typeof TRAINING_FOODS[number]
export type LifeMeal = { slot: Slot; at: string; place?: Place | null }
export type LifeWork = { kind: typeof WORK_KINDS[number]; start?: string | null; end?: string | null }
export type LifeTraining = { kind: typeof TRAINING_KINDS[number]; at: string; minutes: number; effort: typeof EFFORTS[number] }
export type LifeMoment = { kind: typeof MOMENT_KINDS[number]; at: string; minutes: number }
/** `moments` is there only when the member said something about them. */
export type LifeDay = { weekday: number; wake: string; sleep: string; meals: LifeMeal[]; work?: LifeWork | null; training: LifeTraining[]; moments?: LifeMoment[] }
export type Household = { adults: number; children: number; portions: number }
export type Kitchen = { fridge: boolean; microwave: boolean; canteen: boolean; restaurants: boolean }
export type Cooking = { weekday_minutes: number; weekend_minutes: number; prep_weekday?: number | null; prep_minutes?: number | null }
export type Life = {
  household?: Household | null
  days: LifeDay[]
  kitchen?: Kitchen | null
  cooking?: Cooking | null
  training_food?: TrainingFood | null
  budget?: { weekly_chf: number } | null
  last_coffee?: string | null
  follow_rhythm: boolean
  safety?: "ok" | "practitioner" | null
}
export type DayChange = { kind: typeof CHANGE_KINDS[number]; at?: string | null; people?: number | null; day?: LifeDay | null }

/** Never wider than member_food_life_save() accepts, or what is said here could not be saved. */
export const BOUNDS = {
  meals: 8, training: 4, minutes: [5, 600], moments: 12, momentMinutes: [1, 120], adults: [1, 12], children: [0, 12], portions: [0.5, 20],
  cooking: [0, 240], prep: [0, 480], budget: [10, 5000], people: [1, 50],
} as const

// ---- the clock -------------------------------------------------------------------------------------------------

export const DAY = 1440

/** "HH:mm" → minutes after midnight, or null. */
export function minutes(at: unknown): number | null {
  const m = typeof at === "string" ? at.match(/^([01]\d|2[0-3]):([0-5]\d)$/) : null
  return m ? Number(m[1]) * 60 + Number(m[2]) : null
}

/** Minutes on the day's own axis (they may pass midnight) → "HH:mm". */
export function clock(t: number): string {
  const m = ((Math.round(t) % DAY) + DAY) % DAY
  return `${String(Math.floor(m / 60)).padStart(2, "0")}:${String(m % 60).padStart(2, "0")}`
}

/** "yyyy-MM-dd" of a real day, or null. */
export function validDate(raw: unknown): string | null {
  if (typeof raw !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(raw)) return null
  const d = new Date(`${raw}T00:00:00Z`)
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === raw ? raw : null
}

export function addDays(date: string, n: number): string {
  return new Date(Date.parse(`${date}T00:00:00Z`) + n * 86_400_000).toISOString().slice(0, 10)
}

/** 1 = Monday … 7 = Sunday. */
export function weekdayOf(date: string): number {
  return new Date(`${date}T00:00:00Z`).getUTCDay() || 7
}

export function safeTimeZone(raw: unknown): string {
  if (typeof raw !== "string" || raw.length > 64) return "Europe/Zurich"
  try {
    new Intl.DateTimeFormat("en-CA", { timeZone: raw })
    return raw
  } catch {
    return "Europe/Zurich"
  }
}

/** The member's own date and minute of the day. */
export function localNow(now: Date, timeZone: string): { date: string; minute: number } {
  const parts = new Intl.DateTimeFormat("en-CA", {
    timeZone, year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23",
  }).formatToParts(now)
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? "00"
  return { date: `${get("year")}-${get("month")}-${get("day")}`, minute: Number(get("hour")) * 60 + Number(get("minute")) }
}

// ---- validation ------------------------------------------------------------------------------------------------

type Raw = Record<string, unknown>
const isObject = (v: unknown): v is Raw => typeof v === "object" && v !== null && !Array.isArray(v)
export const oneOf = <T extends string>(list: readonly T[], v: unknown): T | null => (list.includes(v as T) ? (v as T) : null)
/** A number brought inside its bounds, or null when it is not a number. */
export function bounded(v: unknown, [min, max]: readonly [number, number], whole = true): number | null {
  if (typeof v !== "number" || !Number.isFinite(v)) return null
  const n = Math.min(max, Math.max(min, v))
  return whole ? Math.round(n) : Math.round(n * 2) / 2
}

export function standardDay(weekday: number): LifeDay {
  return {
    weekday, wake: "07:00", sleep: "23:00", work: null, training: [],
    meals: [{ slot: "breakfast", at: "08:00", place: null }, { slot: "lunch", at: "12:30", place: null }, { slot: "dinner", at: "19:30", place: null }],
  }
}

/** One day, or null when a time or a kind in it is not one we know. */
export function validDay(raw: unknown, weekday?: number): LifeDay | null {
  if (!isObject(raw)) return null
  const n = weekday ?? raw.weekday
  if (typeof n !== "number" || !Number.isInteger(n) || n < 1 || n > 7) return null
  if (minutes(raw.wake) === null || minutes(raw.sleep) === null) return null
  if (!Array.isArray(raw.meals) || raw.meals.length > BOUNDS.meals) return null
  const trainingRows = raw.training ?? []
  if (!Array.isArray(trainingRows) || trainingRows.length > BOUNDS.training) return null

  const meals: LifeMeal[] = []
  for (const m of raw.meals as unknown[]) {
    if (!isObject(m)) return null
    const slot = oneOf(SLOTS, m.slot)
    if (!slot || minutes(m.at) === null) return null
    const place = oneOf(PLACES, m.place)
    if (m.place != null && !place) return null
    meals.push({ slot, at: m.at as string, place })
  }
  const training: LifeTraining[] = []
  for (const t of trainingRows as unknown[]) {
    if (!isObject(t)) return null
    const kind = oneOf(TRAINING_KINDS, t.kind), effort = oneOf(EFFORTS, t.effort), length = bounded(t.minutes, BOUNDS.minutes)
    if (!kind || !effort || length === null || minutes(t.at) === null) return null
    training.push({ kind, at: t.at as string, minutes: length, effort })
  }
  let work: LifeWork | null = null
  if (raw.work != null) {
    if (!isObject(raw.work)) return null
    const kind = oneOf(WORK_KINDS, raw.work.kind)
    if (!kind) return null
    for (const time of [raw.work.start, raw.work.end]) if (time != null && minutes(time) === null) return null
    work = { kind, start: (raw.work.start as string | null) ?? null, end: (raw.work.end as string | null) ?? null }
  }
  const day: LifeDay = { weekday: n, wake: raw.wake as string, sleep: raw.sleep as string, meals, work, training }
  if (raw.moments != null) {
    if (!Array.isArray(raw.moments) || raw.moments.length > BOUNDS.moments) return null
    day.moments = []
    for (const m of raw.moments as unknown[]) {
      if (!isObject(m)) return null
      const kind = oneOf(MOMENT_KINDS, m.kind), length = bounded(m.minutes, BOUNDS.momentMinutes)
      if (!kind || length === null || minutes(m.at) === null) return null
      day.moments.push({ kind, at: m.at as string, minutes: length })
    }
  }
  return day
}

/** The whole life with only the fields we know, seven days, Monday first; or null. Numbers are brought inside their bounds. */
export function validLife(raw: unknown): Life | null {
  if (!isObject(raw) || !Array.isArray(raw.days) || raw.days.length > 7) return null
  const byDay = new Map<number, LifeDay>()
  for (const d of raw.days as unknown[]) {
    const day = validDay(d)
    if (!day || byDay.has(day.weekday)) return null
    byDay.set(day.weekday, day)
  }
  const life: Life = {
    household: null, days: [1, 2, 3, 4, 5, 6, 7].map((n) => byDay.get(n) ?? standardDay(n)),
    kitchen: null, cooking: null, training_food: null, budget: null, last_coffee: null, follow_rhythm: raw.follow_rhythm === true, safety: null,
  }
  if (raw.household != null) {
    if (!isObject(raw.household)) return null
    const adults = bounded(raw.household.adults, BOUNDS.adults), children = bounded(raw.household.children, BOUNDS.children)
    if (adults === null || children === null) return null
    life.household = { adults, children, portions: bounded(raw.household.portions, BOUNDS.portions, false) ?? adults + children / 2 }
  }
  if (raw.kitchen != null) {
    if (!isObject(raw.kitchen)) return null
    const k = raw.kitchen
    life.kitchen = { fridge: k.fridge === true, microwave: k.microwave === true, canteen: k.canteen === true, restaurants: k.restaurants === true }
  }
  if (raw.cooking != null) {
    if (!isObject(raw.cooking)) return null
    const weekday = bounded(raw.cooking.weekday_minutes, BOUNDS.cooking), weekend = bounded(raw.cooking.weekend_minutes, BOUNDS.cooking)
    if (weekday === null || weekend === null) return null
    life.cooking = {
      weekday_minutes: weekday, weekend_minutes: weekend,
      prep_weekday: bounded(raw.cooking.prep_weekday, [1, 7]), prep_minutes: bounded(raw.cooking.prep_minutes, BOUNDS.prep),
    }
  }
  if (raw.training_food != null) {
    life.training_food = oneOf(TRAINING_FOODS, raw.training_food)
    if (!life.training_food) return null
  }
  if (raw.budget != null) {
    const chf = isObject(raw.budget) ? bounded(raw.budget.weekly_chf, BOUNDS.budget) : null
    if (chf === null) return null
    life.budget = { weekly_chf: chf }
  }
  if (raw.last_coffee != null) {
    if (minutes(raw.last_coffee) === null) return null
    life.last_coffee = raw.last_coffee as string
  }
  if (raw.safety != null) {
    life.safety = oneOf(["ok", "practitioner"] as const, raw.safety)
    if (!life.safety) return null
  }
  return life
}

export function validChange(raw: unknown, weekday: number): DayChange | null {
  if (!isObject(raw)) return null
  const kind = oneOf(CHANGE_KINDS, raw.kind)
  if (!kind || (raw.at != null && minutes(raw.at) === null)) return null
  // The day on the dial takes the weekday of its date, whatever it carried.
  const day = raw.day == null ? null : validDay(raw.day, weekday)
  if ((raw.day != null && !day) || (kind === "custom" && !day)) return null
  return { kind, at: (raw.at as string | null) ?? null, people: bounded(raw.people, BOUNDS.people), day }
}
