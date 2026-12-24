// The cards under an answer. The model (or intents.ts) only ASKS for a card, from a closed list; this file checks each
// request and fills it from the member's own data, read under their own session. The app draws it (Core/Coach/CoachCards.swift).
// A card that is not understood, fails, takes too long or has nothing to show is dropped: the answer always stands alone.
import {
  clockOf, type DayFacts, type DayMeals, dayOf, earlierMeals, LIMITS, type MacroKey, MACROS, type MealRow, num, NUTRIENT_FIELDS, round, sumOf, type Targets,
  todaysMeals, weekdayOf,
} from "./food.ts"
import { postcheckHit, precheck } from "./guard.ts"

export type Meal = "breakfast" | "lunch" | "dinner" | "snack"
const MEALS = new Set<string>(["breakfast", "lunch", "dinner", "snack"])
/** The recipe tags the coach may filter by. Anything else ("halal", "for diabetics") drops the card: never a wrong promise. */
export const RECIPE_TAGS = new Set(["vegetarian", "vegan", "gluten-free", "quick", "lunchbox", "oily-fish", "batch-friendly", "freezes-well"])
const SIMPLE = ["today", "next_meal", "swap_dinner", "pantry", "groceries", "day", "around_training", "budget", "prep", "log_meal", "menu_scan"] as const
type Simple = typeof SIMPLE[number]

export type RecipeRequest = { type: "recipes"; query: string | null; meal: Meal | null; tags: string[]; max_minutes: number | null; nutrient: string | null; pantry_first: boolean }
export type CardRequest = RecipeRequest | { type: "nutrient"; key: string } | { type: "macro"; key: MacroKey } | { type: Simple }
export type Card = { type: string } & Record<string, unknown>

// ---- what may be asked -------------------------------------------------------------------------------------------

const MACRO_ALIASES: Record<string, MacroKey> = {
  kcal: "kcal", calories: "kcal", energy: "kcal", protein: "protein", protein_g: "protein", carbs: "carbs", carbs_g: "carbs", fat: "fat", fat_g: "fat",
  fibre: "fibre", fiber: "fibre", fiber_g: "fibre", fibre_g: "fibre",
}
const own = <T>(table: Record<string, T>, key: string): T | undefined => (Object.hasOwn(table, key) ? table[key] : undefined)
const microKey = (key: string): string | undefined =>
  own(NUTRIENT_FIELDS, key) ? key : Object.keys(NUTRIENT_FIELDS).find((k) => NUTRIENT_FIELDS[k] === key)

/** null = not given; undefined = given, and not something we accept. */
function recipeNutrient(raw: unknown): string | null | undefined {
  if (raw === undefined || raw === null || raw === "") return null
  if (typeof raw !== "string") return undefined
  const macro = own(MACRO_ALIASES, raw)
  if (macro) return macro === "protein" ? "protein_g" : macro === "fibre" ? "fiber_g" : undefined
  const key = microKey(raw)
  return key && NUTRIENT_FIELDS[key]
}

/** A food or dish word: letters only, and never a word the barriers stop. */
function recipeQuery(raw: unknown): string | null | undefined {
  if (raw === undefined || raw === null) return null
  if (typeof raw !== "string") return undefined
  const text = raw.trim()
  if (text === "") return null
  return /^[\p{L}\p{M} '’-]{2,40}$/u.test(text) && !precheck(text) && !postcheckHit(text) ? text : undefined
}

function validRequest(raw: unknown): CardRequest | null {
  const r = (typeof raw === "string" ? { type: raw } : raw) as Record<string, unknown> | null
  if (!r || typeof r !== "object" || Array.isArray(r) || typeof r.type !== "string") return null
  if ((SIMPLE as readonly string[]).includes(r.type)) return { type: r.type as Simple }
  if (r.type === "nutrient" || r.type === "macro") {
    if (typeof r.key !== "string") return null
    const macro = own(MACRO_ALIASES, r.key)
    if (macro) return { type: "macro", key: macro }
    const micro = microKey(r.key)
    return micro ? { type: "nutrient", key: micro } : null
  }
  if (r.type !== "recipes") return null
  const query = recipeQuery(r.query), nutrient = recipeNutrient(r.nutrient)
  if (query === undefined || nutrient === undefined) return null
  const tags = r.tags === undefined || r.tags === null ? [] : r.tags
  if (!Array.isArray(tags) || tags.some((t) => typeof t !== "string" || !RECIPE_TAGS.has(t))) return null
  const minutes = typeof r.max_minutes === "number" && Number.isFinite(r.max_minutes) && r.max_minutes > 0 ? r.max_minutes : null
  return {
    type: "recipes", query, nutrient, tags: [...new Set(tags as string[])].slice(0, 3),
    meal: typeof r.meal === "string" && MEALS.has(r.meal) ? r.meal as Meal : null,
    max_minutes: minutes === null ? null : Math.min(180, Math.max(5, Math.round(minutes))),
    pantry_first: r.pantry_first === true,
  }
}

/** The requests that may be filled: known, well formed, each once, two at most. */
export function validRequests(raw: unknown): CardRequest[] {
  if (!Array.isArray(raw)) return []
  const out = new Map<string, CardRequest>()
  for (const item of raw.slice(0, 6)) {
    const request = validRequest(item)
    if (request) out.set(JSON.stringify(request), request)
  }
  return [...out.values()].slice(0, LIMITS.cards)
}

// ---- where the data comes from -----------------------------------------------------------------------------------

/** The member's own data behind the cards, all under their session. Every method throws when its read fails. */
export interface CardSource {
  recipes(request: RecipeRequest, limit: number): Promise<unknown>
  pantry(): Promise<unknown>
  plan(): Promise<unknown>
  swapCandidates(slotId: string, date: string): Promise<unknown>
  groceries(): Promise<unknown>
  foodLife(): Promise<unknown>
  /** The days as the `food-day` function works them out, from today. */
  foodDays(timeZone: string): Promise<unknown>
  /** What the supplements ticked that day brought, per nutrient. For the nutrient card only, never for the prompt. */
  supplements(day: string): Promise<unknown>
  budget(): Promise<unknown>
  prep(): Promise<unknown>
}

/** One read per turn, shared by the context and the cards. */
export function readOnce(source: CardSource): CardSource {
  const kept = new Map<string, Promise<unknown>>()
  const once = (key: string, load: () => Promise<unknown>) => {
    const running = kept.get(key) ?? load()
    kept.set(key, running)
    return running
  }
  return {
    recipes: (request, limit) => source.recipes(request, limit),
    swapCandidates: (slotId, date) => source.swapCandidates(slotId, date),
    pantry: () => once("pantry", () => source.pantry()),
    plan: () => once("plan", () => source.plan()),
    groceries: () => once("groceries", () => source.groceries()),
    foodLife: () => once("life", () => source.foodLife()),
    foodDays: (timeZone) => once("days", () => source.foodDays(timeZone)),
    supplements: (day) => once(`supplements ${day}`, () => source.supplements(day)),
    budget: () => once("budget", () => source.budget()),
    prep: () => once("prep", () => source.prep()),
  }
}

export type CardContext = { source: CardSource; meals: MealRow[]; targets: Targets | null; timeZone: string; now: Date }

export async function within<T>(ms: number, work: Promise<T>): Promise<T> {
  let timer: ReturnType<typeof setTimeout> | undefined
  const late = new Promise<never>((_, reject) => { timer = setTimeout(() => reject(new Error("too slow")), ms) })
  try {
    return await Promise.race([work, late])
  } finally {
    clearTimeout(timer)
  }
}

// ---- reading what comes back: known fields, bounded -----------------------------------------------------------------

type Row = Record<string, unknown>
const CARD_TIMEOUT_MS = 4000
/** Shorter, so the member's usual day can still take its place. */
const FOOD_DAY_TIMEOUT_MS = 2500
const SUPPLEMENTS_TIMEOUT_MS = 2000
const row = (v: unknown): Row | null => (v && typeof v === "object" && !Array.isArray(v) ? v as Row : null)
const rows = (v: unknown): Row[] => (Array.isArray(v) ? v.map(row).filter((r): r is Row => r !== null) : [])
const text = (v: unknown, max = 160): string | null => (typeof v === "string" && v.trim() ? v.trim().slice(0, max) : null)
const id = (v: unknown): string | null => (typeof v === "string" && /^[\w-]{1,80}$/.test(v) ? v : null)
const clock = (v: unknown): string | null => (typeof v === "string" && /^([01]\d|2[0-3]):[0-5]\d$/.test(v) ? v : null)
const day = (v: unknown): string | null => (typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) ? v : null)
const whole = (v: unknown): number | null => { const n = num(v); return n === null ? null : Math.round(n) }
const minutesOf = (r: Row): number | null => ((whole(r.prep_minutes) ?? 0) + (whole(r.cook_minutes) ?? 0)) || null

/** A `RecipeSuggestion` as the app decodes it, or null when it has no name or no id. */
export function recipe(r: Row): Row | null {
  const key = id(r.id), title = text(r.title)
  if (!key || !title) return null
  return {
    id: key, title, image_path: text(r.image_path, 600), prep_minutes: whole(r.prep_minutes), cook_minutes: whole(r.cook_minutes), servings: num(r.servings),
    tags: (Array.isArray(r.tags) ? r.tags : []).map((t) => text(t, 40)).filter((t) => t !== null).slice(0, 12),
    kcal: num(r.kcal), protein_g: num(r.protein_g), carbs_g: num(r.carbs_g), fat_g: num(r.fat_g), fiber_g: num(r.fiber_g), nutrient_amount: num(r.nutrient_amount),
    at_home: whole(r.at_home), needed: whole(r.needed), missing: (Array.isArray(r.missing) ? r.missing : []).map((m) => text(m, 60)).filter((m) => m !== null).slice(0, 8),
    chf_per_portion: num(r.chf_per_portion), favourite: r.favourite === true,
  }
}

/** The app's rule for a clinician's own moment names (PlanLogic.mealType). */
function mealType(meal: Row): string {
  const raw = `${text(meal.meal_type) ?? text(meal.moment) ?? ""}`.toLowerCase()
  for (const name of ["breakfast", "lunch", "dinner", "snack"]) if (raw.includes(name)) return name
  return raw.includes("supper") ? "dinner" : "other"
}

/** Today in the plan: its date, its meals, and whether swaps are allowed. */
async function plannedToday(ctx: CardContext): Promise<{ date: string; meals: Row[]; canSwap: boolean } | null> {
  const plan = row(await ctx.source.plan())
  const today = rows(plan?.days).find((d) => day(d.date) !== null && d.date === (plan?.from ?? dayOf(ctx.now.toISOString(), ctx.timeZone)))
  if (!plan || !today) return null
  const plans = rows(plan.plans)
  const owner = plans.find((p) => p.id === today.plan_id) ?? plans[0]
  return { date: today.date as string, meals: rows(today.meals), canSwap: owner?.allow_swaps !== false }
}

type Training = { kind: string; at: string; minutes: number; effort: string }
const TRAININGS = new Set(["strength", "endurance", "intervals", "match", "yoga", "walk"])
const EFFORTS = new Set(["easy", "medium", "hard"])

function trainings(v: unknown): Training[] {
  return rows(v).flatMap((t) => {
    const at = clock(t.at), minutes = whole(t.minutes)
    if (!at || !minutes || typeof t.kind !== "string" || !TRAININGS.has(t.kind)) return []
    return [{ kind: t.kind, at, minutes, effort: typeof t.effort === "string" && EFFORTS.has(t.effort) ? t.effort : "medium" }]
  }).sort((a, b) => a.at.localeCompare(b.at))
}

function endOf(t: Training): string {
  const total = Math.min(23 * 60 + 59, Number(t.at.slice(0, 2)) * 60 + Number(t.at.slice(3)) + t.minutes)
  return `${String(Math.floor(total / 60)).padStart(2, "0")}:${String(total % 60).padStart(2, "0")}`
}

/** Today's trainings as `food-day` works them out, or null when they are not known for sure: then nothing is said. */
function trainingToday(answer: Row | null, saved: boolean, today: string): DayFacts["training"] {
  const found = rows(answer?.days).find((d) => d.date === today)
  // Without the practice's calendar "no training" could be wrong, and so could the usual hour.
  if (!found || !Array.isArray(found.training) || answer?.calendar_unread === true) return null
  // A usual week nobody confirmed is not a fact; what the practice scheduled and a day the member set are.
  const sure = saved || row(found.change)?.kind === "custom"
  const told = rows(found.training).filter((t) => sure || t.by_practice === true)
  const known = trainings(told)
  if (known.length !== told.length || (known.length === 0 && !sure)) return null
  // Kind, time and minutes, nothing else: no title, no "by the practice", nothing about the night or why the day differs.
  return known.map(({ kind, at, minutes }) => ({ kind, at, minutes }))
}

/** What the prompt may say about the day around the food. A read that fails is simply not mentioned. */
export async function dayFacts(source: CardSource, timeZone: string, now: Date): Promise<DayFacts> {
  const [days, life, plan] = await Promise.allSettled([
    within(FOOD_DAY_TIMEOUT_MS, source.foodDays(timeZone)), within(2000, source.foodLife()), within(2000, source.plan()),
  ])
  const saved = life.status === "fulfilled" && row(life.value)?.saved === true
  return {
    training: days.status === "fulfilled" ? trainingToday(row(days.value), saved, dayOf(now.toISOString(), timeZone)) : null,
    hasPlan: plan.status === "fulfilled" ? rows(row(plan.value)?.days).length > 0 : null,
  }
}

// ---- filling -----------------------------------------------------------------------------------------------------

async function recipesCard(request: RecipeRequest, ctx: CardContext): Promise<Card | null> {
  const found = rows(await ctx.source.recipes(request, 5)).map(recipe).filter((r): r is Row => r !== null).slice(0, 5)
  if (found.length === 0) return null
  const { meal, max_minutes, nutrient, pantry_first } = request
  return { type: "recipes", meal, max_minutes, nutrient, pantry_first, recipes: found }
}

/** Nothing logged yet today: the useful card is the one to log a meal. Logged but not analysed: nothing to show. */
function numbersCard(today: DayMeals, build: (done: MealRow[]) => Card | null): Card | null {
  if (today.logged.length === 0) return { type: "log_meal" }
  return today.done.length === 0 ? null : build(today.done)
}

function macroOf(key: MacroKey, done: MealRow[], targets: Targets | null) {
  const m = MACROS.find((m) => m.key === key)!
  const amount = sumOf(done.map((meal) => meal[m.column]))
  return { key, amount: amount === null ? null : round(amount), target: (m.target ? num(targets?.[m.target]) : null) || null }
}

/** Beside the food, never added to it. Only the very same nutrient in the very same unit; a failed read says nothing. */
async function fromSupplements(field: string, ctx: CardContext): Promise<{ amount: number; unit: string; from: string[] } | null> {
  const today = dayOf(ctx.now.toISOString(), ctx.timeZone), unit = field.slice(field.lastIndexOf("_") + 1)
  try {
    const days = rows(await within(SUPPLEMENTS_TIMEOUT_MS, ctx.source.supplements(today)))
    const line = rows(days.find((d) => d.day === today)?.nutrients).find((n) => n.key === field && n.unit === unit)
    const amount = num(line?.amount)
    if (!line || !amount) return null
    return { amount, unit, from: (Array.isArray(line.from) ? line.from : []).map((n) => text(n, 80)).filter((n) => n !== null).slice(0, 8) }
  } catch {
    console.error("[nutrition-coach] supplements not read")
    return null
  }
}

async function nutrientCard(key: string, ctx: CardContext, today: DayMeals): Promise<Card> {
  const field = NUTRIENT_FIELDS[key]
  const values = today.done.map((m) => num(m.micronutrient_totals?.[field]))
  const amount = sumOf(values)
  const earlier = earlierMeals(ctx.meals, ctx.timeZone, ctx.now)
  const daysWith = new Set(earlier.done.filter((m) => num(m.micronutrient_totals?.[field]) !== null).map((m) => dayOf(m.logged_at, ctx.timeZone))).size
  const week = sumOf(earlier.done.map((m) => m.micronutrient_totals?.[field]))
  const supplements = await fromSupplements(field, ctx)
  return {
    type: "nutrient", key, amount: amount === null ? null : Math.round(amount * 100) / 100, meals_with: values.filter((v) => v !== null).length, meals_total: today.done.length,
    week_average: week === null || daysWith === 0 ? null : round(week / daysWith), week_days: daysWith,
    ...(supplements ? { from_supplements: supplements } : {}),
  }
}

async function nextMealCard(ctx: CardContext): Promise<Card | null> {
  const today = await plannedToday(ctx)
  const meal = today?.meals.find((m) => !m.logged_meal_id && m.excluded !== true)
  const dish = row(meal?.recipe)
  const slot = id(meal?.slot_id), recipeId = id(dish?.id), title = text(dish?.title)
  if (!today || !meal || !dish || !slot || !recipeId || !title) return null
  return { type: "next_meal", date: today.date, slot_id: slot, meal_type: mealType(meal), recipe_id: recipeId, title, image_path: text(dish.image_path, 600), minutes: minutesOf(dish), can_swap: today.canSwap }
}

async function swapCard(ctx: CardContext): Promise<Card | null> {
  const today = await plannedToday(ctx)
  const dinner = today?.meals.find((m) => mealType(m) === "dinner")
  // No planned dinner to swap: ideas for tonight are what is left to offer.
  if (!today || !dinner) return recipesCard({ type: "recipes", query: null, meal: "dinner", tags: [], max_minutes: null, nutrient: null, pantry_first: false }, ctx)
  const slot = id(dinner.slot_id), title = text(row(dinner.recipe)?.title)
  if (!today.canSwap || dinner.logged_meal_id || !slot || !title) return null
  const options = rows(await ctx.source.swapCandidates(slot, today.date)).filter((c) => c.is_current !== true).flatMap((c) => {
    const recipeId = id(c.recipe_id), name = text(c.title)
    return recipeId && name ? [{ recipe_id: recipeId, title: name, image_path: text(c.image_path, 600), minutes: minutesOf(c) }] : []
  }).slice(0, 3)
  return options.length === 0 ? null : { type: "swap", date: today.date, slot_id: slot, title, options }
}

async function pantryCard(ctx: CardContext): Promise<Card | null> {
  const pantry = row(await ctx.source.pantry())
  if (!pantry || !Array.isArray(pantry.items)) return null
  const items = rows(pantry.items).flatMap((i) => {
    const key = id(i.id), name = text(i.name, 80)
    if (!key || !name) return []
    const left = typeof i.days_left === "number" && Number.isFinite(i.days_left) ? Math.round(i.days_left) : null
    return [{ id: key, name, name_fr: text(i.name_fr, 80), days_left: left }]
  })
  const soonest = [...items].sort((a, b) => (a.days_left ?? 9999) - (b.days_left ?? 9999))
  return { type: "pantry", count: items.length, items: soonest.slice(0, 4) }
}

async function groceriesCard(ctx: CardContext): Promise<Card | null> {
  const list = row(await ctx.source.groceries())
  const lines = rows(list?.aisles).flatMap((a) => rows(a.items).map((i) => ({ name: text(i.name, 80), done: i.checked === true || i.have === true })))
    .concat(rows(list?.custom).map((c) => ({ name: text(c.label, 80), done: c.checked === true })))
  if (!list || lines.length === 0) return null
  const left = lines.filter((l) => !l.done)
  return {
    type: "groceries", period_start: day(list.period_start), period_end: day(list.period_end), total: lines.length, got: lines.length - left.length,
    next: left.map((l) => l.name).filter((n) => n !== null).slice(0, 4),
  }
}

/** Today as `food-day` works it out ("today is different" included), else the member's usual day. */
async function dayCard(ctx: CardContext): Promise<Card | null> {
  const today = dayOf(ctx.now.toISOString(), ctx.timeZone)
  const worked = await foodDays(ctx)
  const foodDay = worked.find((d) => d.date === today)
  if (foodDay) return { type: "day", date: today, day: foodDay, usual: null }
  const usual = (await lifeDays(ctx)).find((d) => d.weekday === weekdayOf(today))
  return usual ? { type: "day", date: today, day: null, usual } : null
}

const foodDays = async (ctx: CardContext): Promise<Row[]> => {
  try {
    return rows(row(await within(FOOD_DAY_TIMEOUT_MS, ctx.source.foodDays(ctx.timeZone)))?.days).filter((d) => day(d.date) && Array.isArray(d.meals) && Array.isArray(d.training))
  } catch {
    return []
  }
}

async function lifeDays(ctx: CardContext): Promise<Row[]> {
  return rows(row(row(await ctx.source.foodLife())?.life)?.days).filter((d) => clock(d.wake) && clock(d.sleep) && Array.isArray(d.meals) && Array.isArray(d.training))
}

async function trainingCard(ctx: CardContext): Promise<Card | null> {
  const today = dayOf(ctx.now.toISOString(), ctx.timeZone), time = clockOf(ctx.now, ctx.timeZone)
  let days = await foodDays(ctx)
  if (days.length === 0) {
    const week = await lifeDays(ctx)
    if (week.length === 0) return null
    days = Array.from({ length: 7 }, (_, i) => new Date(Date.parse(`${today}T12:00:00Z`) + i * 86_400_000).toISOString().slice(0, 10))
      .flatMap((date) => week.filter((d) => d.weekday === weekdayOf(date)).map((d) => ({ ...d, date })))
  }
  for (const d of days) {
    const training = trainings(d.training).find((t) => d.date !== today || endOf(t) > time)
    if (!training) continue
    const meals = rows(d.meals).flatMap((m) => {
      const at = clock(m.at), slot = typeof m.slot === "string" && MEALS.has(m.slot) ? m.slot : null
      return at && slot ? [{ slot, at, role: m.role }] : []
    }).sort((a, b) => a.at.localeCompare(b.at))
    const plain = (m: { slot: string; at: string } | undefined) => (m ? { slot: m.slot, at: m.at } : null)
    return {
      type: "training", date: d.date, today: d.date === today, training,
      before: plain(meals.find((m) => m.role === "before") ?? meals.filter((m) => m.at <= training.at).at(-1)),
      after: plain(meals.find((m) => m.role === "after") ?? meals.find((m) => m.at >= endOf(training))),
    }
  }
  // They asked about training and told us of none: the card offers to say when.
  return { type: "training", date: null, today: false, training: null, before: null, after: null }
}

async function budgetCard(ctx: CardContext): Promise<Card | null> {
  const week = row(await ctx.source.budget())
  if (!week) return null
  const swap = rows(week.swaps).map((s) => ({ title: text(s.title), from_title: text(s.from_title), saves_chf: num(s.saves_chf) })).find((s) => s.title && s.from_title && s.saves_chf)
  return { type: "budget", weekly_chf: whole(week.weekly_chf), estimate_chf: num(week.estimate_chf), spent_chf: num(week.spent_chf), swap: swap ?? null }
}

async function prepCard(ctx: CardContext): Promise<Card | null> {
  const prep = row(await ctx.source.prep())
  const dishes = rows(prep?.dishes).flatMap((d) => {
    const recipeId = id(d.recipe_id), title = text(d.title)
    return recipeId && title ? [{ recipe_id: recipeId, title, image_path: text(d.image_path, 600), portions: num(d.portions) }] : []
  }).slice(0, 3)
  return prep && dishes.length > 0 ? { type: "prep", day: day(prep.day), minutes: whole(prep.minutes), dishes } : null
}

async function fill(request: CardRequest, ctx: CardContext): Promise<Card | null> {
  const today = todaysMeals(ctx.meals, ctx.timeZone, ctx.now)
  switch (request.type) {
    case "recipes": return await recipesCard(request, ctx)
    case "nutrient": return await nutrientCard(request.key, ctx, today)
    case "macro": return numbersCard(today, (done) => {
      const macro = macroOf(request.key, done, ctx.targets)
      return macro.amount === null ? null : { type: "macro", ...macro }
    })
    case "today": return numbersCard(today, (done) => ({ type: "today", meals: done.length, macros: MACROS.map((m) => macroOf(m.key, done, ctx.targets)) }))
    case "next_meal": return await nextMealCard(ctx)
    case "swap_dinner": return await swapCard(ctx)
    case "pantry": return await pantryCard(ctx)
    case "groceries": return await groceriesCard(ctx)
    case "day": return await dayCard(ctx)
    case "around_training": return await trainingCard(ctx)
    case "budget": return await budgetCard(ctx)
    case "prep": return await prepCard(ctx)
    case "log_meal":
    case "menu_scan": return { type: request.type }
  }
}

export async function fillCards(requests: CardRequest[], ctx: CardContext): Promise<Card[]> {
  const filled = await Promise.all(requests.slice(0, LIMITS.cards).map(async (request) => {
    try {
      return await within(CARD_TIMEOUT_MS, fill(request, ctx))
    } catch {
      // The kind of card only: never what was asked or found.
      console.error("[nutrition-coach] card dropped", request.type)
      return null
    }
  }))
  // Two requests can end as the same card (nothing logged yet).
  const seen = new Set<string>()
  return filled.filter((c): c is Card => c !== null && !seen.has(c.type + String(c.key ?? "")) && !!seen.add(c.type + String(c.key ?? "")))
}
