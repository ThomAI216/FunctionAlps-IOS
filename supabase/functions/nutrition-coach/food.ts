// What the coach knows about the member's food: the meal rows, today's totals, and the text the model reads.
// Numbers, meal slots and clock times only. No name, no dish text, nothing clinical, no exclusions.

export const LIMITS = { messages: 8, chars: 600, bodyChars: 24_000, answerChars: 900, suggestionChars: 80, mealsListed: 12, micros: 45, cards: 2 }

/** The app's nutrient keys and their `micronutrient_totals` names: the table of MicroCoverage.swift (a test compares them). */
export const NUTRIENT_FIELDS: Record<string, string> = {
  vitamin_d3: "vitamin_d_mcg", vitamin_c: "vitamin_c_mg", vitamin_b12: "b12_mcg", folate: "folate_mcg", vitamin_a: "vitamin_a_mcg",
  vitamin_k2: "vitamin_k2_mcg", vitamin_e: "vitamin_e_mg", biotin: "biotin_mcg", magnesium: "magnesium_mg", iron: "iron_mg", zinc: "zinc_mg",
  calcium: "calcium_mg", selenium: "selenium_mcg", iodine: "iodine_mcg", potassium: "potassium_mg", phosphorus: "phosphorus_mg",
  omega3: "omega3_g", ala: "ala_g", epa: "epa_mg", dha: "dha_mg", choline: "choline_mg",
}

export type MealRow = {
  logged_at: string
  meal_type: string | null
  analysis_status: string | null
  total_calories: number | null
  total_protein_g: number | null
  total_carbs_g: number | null
  total_fat_g: number | null
  total_fiber_g: number | null
  micronutrient_totals: Record<string, unknown> | null
}
export type Targets = { target_calories: number | null; target_protein_g: number | null; target_carbs_g: number | null; target_fat_g: number | null }

export type MacroKey = "kcal" | "protein" | "carbs" | "fat" | "fibre"
export const MACROS: { key: MacroKey; column: keyof MealRow; target: keyof Targets | null; label: string; unit: string }[] = [
  { key: "kcal", column: "total_calories", target: "target_calories", label: "energy", unit: "kcal" },
  { key: "protein", column: "total_protein_g", target: "target_protein_g", label: "protein", unit: "g" },
  { key: "carbs", column: "total_carbs_g", target: "target_carbs_g", label: "carbs", unit: "g" },
  { key: "fat", column: "total_fat_g", target: "target_fat_g", label: "fat", unit: "g" },
  { key: "fibre", column: "total_fiber_g", target: null, label: "fibre", unit: "g" },
]

export function dayOf(iso: string, timeZone: string): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit" }).format(new Date(iso))
}

/** "17:40" in the member's time zone. */
export function clockOf(now: Date, timeZone: string): string {
  return new Intl.DateTimeFormat("en-GB", { timeZone, hour: "2-digit", minute: "2-digit", hourCycle: "h23" }).format(now)
}

/** 1 = Monday … 7 = Sunday, of a "yyyy-MM-dd". */
export function weekdayOf(day: string): number {
  return ((new Date(`${day}T12:00:00Z`).getUTCDay() + 6) % 7) + 1
}

export const num = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) && v >= 0 ? v : null)
export const round = (v: number) => (v >= 10 ? Math.round(v) : Math.round(v * 10) / 10)

const analysed = (m: MealRow) => m.analysis_status === null || m.analysis_status === "complete"

export type DayMeals = { logged: MealRow[]; done: MealRow[] }

/** Today's meals: all that were logged, and the ones whose analysis is finished. */
export function todaysMeals(meals: MealRow[], timeZone: string, now: Date): DayMeals {
  const today = dayOf(now.toISOString(), timeZone)
  const logged = meals.filter((m) => dayOf(m.logged_at, timeZone) === today)
  return { logged, done: logged.filter(analysed) }
}

/** The finished meals of the seven days before today, and on how many days they fall. */
export function earlierMeals(meals: MealRow[], timeZone: string, now: Date): { done: MealRow[]; days: number } {
  const today = dayOf(now.toISOString(), timeZone)
  const oldest = dayOf(new Date(now.getTime() - 7 * 86_400_000).toISOString(), timeZone)
  const done = meals.filter((m) => {
    const d = dayOf(m.logged_at, timeZone)
    return d >= oldest && d < today && analysed(m)
  })
  return { done, days: new Set(done.map((m) => dayOf(m.logged_at, timeZone))).size }
}

/** The sum over the meals that carry a value; null when none does: unknown is never zero. */
export function sumOf(values: unknown[]): number | null {
  const known = values.map(num).filter((v): v is number => v !== null)
  return known.length > 0 ? known.reduce((a, b) => a + b, 0) : null
}

function macroLine(meals: MealRow[], divideBy: number): string {
  const parts: string[] = []
  for (const m of MACROS) {
    const total = sumOf(meals.map((meal) => meal[m.column]))
    if (total !== null) parts.push(`${m.label} ${round(total / divideBy)} ${m.unit}`)
  }
  return parts.length > 0 ? parts.join(", ") : "no values recorded"
}

function microLine(meals: MealRow[], divideBy: number): string {
  const sums = new Map<string, number>()
  for (const m of meals) {
    for (const [key, value] of Object.entries(m.micronutrient_totals ?? {})) {
      const v = num(value)
      // The jsonb was written by a model: only plain nutrient keys go into the prompt.
      if (v === null || !/^[a-z0-9_]{1,40}$/.test(key)) continue
      sums.set(key, (sums.get(key) ?? 0) + v)
    }
  }
  const parts = [...sums].slice(0, LIMITS.micros).map(([k, v]) => `${k} ${round(v / divideBy)}`)
  return parts.length > 0 ? parts.join(", ") : "not measured"
}

/** What the day around the food looks like; null = not known, and then nothing is said about it. */
export type DayFacts = { training: { kind: string; at: string; minutes: number }[] | null; hasPlan: boolean | null }

/** What the model learns about the member: numbers, meal slots and times. No name, no dish text, nothing clinical. */
export function contextText(meals: MealRow[], targets: Targets | null, timeZone: string, now: Date, facts: DayFacts = { training: null, hasPlan: null }): string {
  const today = todaysMeals(meals, timeZone, now)
  const earlier = earlierMeals(meals, timeZone, now)
  const waiting = today.logged.length - today.done.length

  const lines = [`Now: ${clockOf(now, timeZone)}`]
  if (facts.training) {
    const list = facts.training.map((t) => `${t.kind} at ${t.at} for ${t.minutes} min`).join(", ")
    lines.push(list ? `Training today: ${list}.` : "No training today.")
  }
  if (facts.hasPlan !== null) lines.push(facts.hasPlan ? "The member has a meal plan from their practitioner." : "The member has no meal plan.")

  lines.push("FOOD LOG (only what was logged; a missing value is unknown, not zero)")
  lines.push(`Today: ${today.done.length} meal(s) logged${waiting > 0 ? `, ${waiting} not analysed yet` : ""}.`)
  for (const m of today.done.slice(0, LIMITS.mealsListed)) {
    const slot = m.meal_type && /^[a-z_]{1,20}$/.test(m.meal_type) ? m.meal_type : "meal"
    lines.push(`- ${slot}: ${macroLine([m], 1)}`)
  }
  if (today.done.length > 0) {
    lines.push(`Today total: ${macroLine(today.done, 1)}`)
    lines.push(`Today micronutrients from food (the unit ends each name): ${microLine(today.done, 1)}`)
  }
  if (earlier.days > 0) {
    lines.push(`Previous 7 days: ${earlier.days} day(s) with meals. Average per logged day: ${macroLine(earlier.done, earlier.days)}`)
    lines.push(`Previous 7 days micronutrients, average per logged day: ${microLine(earlier.done, earlier.days)}`)
  } else lines.push("Previous 7 days: nothing logged.")

  const t: string[] = []
  for (const m of MACROS) {
    const target = m.target ? num(targets?.[m.target]) : null
    if (target) t.push(`${m.label} ${target} ${m.unit}`)
  }
  lines.push(t.length > 0 ? `The member's own daily targets: ${t.join(", ")}` : "No daily targets saved.")
  return lines.join("\n")
}
