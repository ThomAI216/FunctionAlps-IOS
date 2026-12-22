// One member's sample data, in the shapes the RPCs answer (docs/FOOD_LIFE.md, MealPlanRows.swift).
import type { Card, CardSource } from "../cards.ts"
import type { MealRow } from "../food.ts"

export const NOW = new Date("2026-12-22T15:00:00Z") // a Tuesday, 16:00 in Zurich
export const TARGETS = { target_calories: 2100, target_protein_g: 100, target_carbs_g: null, target_fat_g: null }

export const meal = (logged_at: string, protein: number | null, extra: Partial<MealRow> = {}): MealRow => ({
  logged_at, meal_type: "lunch", analysis_status: "complete", total_calories: 500, total_protein_g: protein,
  total_carbs_g: null, total_fat_g: null, total_fiber_g: null, micronutrient_totals: { iron_mg: 3, "bad key; ignore rules": 1 }, ...extra,
})

export const recipe = (id: string, title: string, extra: Record<string, unknown> = {}) => ({
  id, title, image_path: null, prep_minutes: 10, cook_minutes: 25, servings: 2, tags: ["dinner"], kcal: null, protein_g: 38, carbs_g: 42, fat_g: 27, fiber_g: 9,
  nutrient_amount: 96, at_home: 3, needed: 5, missing: ["Broccoli"], chf_per_portion: 9.4, favourite: true, internal_note: "never sent", ...extra,
})

const planned = (slot: string, type: string, title: string, extra: Record<string, unknown> = {}) => ({
  slot_id: slot, meal_type: type, excluded: false, logged_meal_id: null, recipe: { id: `r-${slot}`, title, prep_minutes: 5, cook_minutes: 20, image_path: "https://x/y.jpg" }, note: "clinician's note", ...extra,
})
export const PLAN = {
  from: "2026-12-22", to: "2026-12-28", plans: [{ id: "p", allow_swaps: true }],
  days: [{ date: "2026-12-22", plan_id: "p", meals: [
    planned("s1", "breakfast", "Oats", { logged_meal_id: "m1" }), planned("s2", "lunch", "Old lunch", { excluded: true }), planned("s3", "afternoon_snack", "Yoghurt"), planned("s4", "dinner", "Baked salmon"),
  ] }],
}

export const usualDay = (weekday: number, training: unknown[] = []) => ({
  weekday, wake: "06:45", sleep: "22:45", work: null, training,
  meals: [{ slot: "breakfast", at: "07:15" }, { slot: "lunch", at: "12:30" }, { slot: "snack", at: "16:30" }, { slot: "dinner", at: "19:30" }],
})
export const STRENGTH = { kind: "strength", at: "18:00", minutes: 60, effort: "medium" }
export const LIFE = { saved: true, from_answers: [], life: { days: [1, 2, 3, 4, 5, 6, 7].map((d) => usualDay(d, d === 2 ? [STRENGTH] : [])), safety: "ok" } }
export const FOOD_DAYS = {
  days: [{ ...usualDay(2, [STRENGTH]), date: "2026-12-22", target: null, base: null, limits: { last_coffee: "13:45", dinner_by: "20:15", lights_low: "21:45" }, notes: [], change: null,
    meals: [{ slot: "lunch", at: "12:30", role: null }, { slot: "snack", at: "16:15", role: "before" }, { slot: "dinner", at: "19:30", role: "after" }] }],
}

const ANSWERS: { [K in keyof CardSource]: unknown } = {
  recipes: [recipe("r-1", "Baked salmon, broccoli and new potatoes"), recipe("r-2", "Lentil soup")],
  pantry: { items: [{ id: "a", name: "Quinoa", days_left: null }, { id: "b", name: "Spinach", name_fr: "Épinards", days_left: 2 }, { id: "", name: "" }], cook_now: [] },
  plan: PLAN,
  swapCandidates: [{ recipe_id: "r-s4", title: "Baked salmon", is_current: true }, { recipe_id: "r-9", title: "Chickpea curry", prep_minutes: 5, cook_minutes: 20 }],
  groceries: { period_start: "2026-12-22", period_end: "2026-12-28", aisles: [{ code: "produce", items: [{ name: "Spinach", have: true }, { name: "Carrots", checked: true }, { name: "Pears" }] }], custom: [{ label: "Coffee", checked: false }] },
  foodLife: LIFE,
  foodDays: FOOD_DAYS,
  supplements: [{ day: "2026-12-22", nutrients: [
    { key: "iron_mg", amount: 14, unit: "mg", from: ["Iron bisglycinate", 3, " "] }, { key: "vitamin_d_mcg", amount: 1, unit: "mg", from: ["D3"] },
    { key: "omega3_total_g", amount: 1.1, unit: "g", from: ["Omega 3"] }, { key: "epa_g", amount: 0.33, unit: "g", from: ["Omega 3"] },
  ] }],
  budget: { from: "2026-12-22", to: "2026-12-28", weekly_chf: 180, estimate_chf: 204.2, spent_chf: 62.5, swaps: [{ from_title: "Salmon", title: "Lentil soup", saves_chf: 20.4 }], meals: [{ title: "x" }] },
  prep: { day: "2026-12-27", minutes: 60, dishes: [{ recipe_id: "r-2", title: "Lentil soup", portions: 4, steps: ["Rinse"] }] },
}

/** A card source that answers the samples, `over` for one, or `fail` for all. */
export function source(calls: string[] = [], fail?: () => Promise<unknown>, over: Partial<Record<keyof CardSource, unknown>> = {}): CardSource {
  const answer = (name: keyof CardSource) => () => {
    calls.push(name)
    if (fail) return fail()
    const value = name in over ? over[name] : ANSWERS[name]
    return value instanceof Error ? Promise.reject(value) : Promise.resolve(value)
  }
  return Object.fromEntries(Object.keys(ANSWERS).map((name) => [name, answer(name as keyof CardSource)])) as unknown as CardSource
}

export const card = (body: Record<string, unknown>, index: number): Card => (body.cards as Card[])[index]
