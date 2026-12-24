// orbi — recipes from what is there: the picking. Code, no model: every recipe, minute, price and gram comes from the app's own data
// (`member_recipes`, which already leaves out what the member must not eat). The model may only choose among what was picked and word it.
import { addDays, type Slot, SLOTS } from "../food-day/life.ts"
import { type Amounts, mayInform, type Role } from "../food-day/rhythm.ts"
import { recipe as readCard } from "../nutrition-coach/cards.ts"
import { num } from "../nutrition-coach/food.ts"
import { normalise } from "../nutrition-coach/guard.ts"
import { foodName } from "./acts.ts"
import { isObject, type Named, type Raw } from "./input.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"

const MOST = 3
/** The share of a day's food money a main meal may take, and a smaller meal. Prices are rough: "about" stands before each. */
const MONEY = { main: 0.4, small: 0.2 } as const

/** A food seen on a photo or named by the member: their word, and its English name to compare with the recipes'. */
export type Food = { name: string; en: string }
export type Ask = { slot: Slot; date: string; maxMinutes: number | null; query: string | null; people: number | null; have: Food[] }
/** Why a recipe suits them, most telling first. The phone may draw a sign for a code; `why` says it. */
export const REASONS = ["planned", "at_home", "budget", "after_training", "before_training", "protein", "light", "quick"] as const
export type Reason = typeof REASONS[number]
/** The planned meal this recipe can take the place of: the plan's own swap list allows it. */
export type PlanOffer = { slot_id: string; date: string; recipe_id: string; title: string }
export type Pick = Raw & { id: string; title: string; missing: string[]; uses: string[]; reasons: Reason[]; why: string; plan: PlanOffer | null }
export type Kitchen = { slot: Slot; date: string; portions: number | null; recipes: Pick[]; budget: { weekly_chf: number; estimate_chf: number | null; spent_chf: number } | null }

// ---- foods -----------------------------------------------------------------------------------------------------------

/** Words that make another food of the one they stand beside: coconut milk is no milk, tomato paste no tomato. */
const OTHER = /^(coconut|almond|oat|soy|soya|peanut|rice|sauce|powder|oil|flour|paste|stock|broth|juice|vinegar|butter|syrup|seed|jam)$/
const wordsOf = (text: string) => normalise(text).split(/[^a-z0-9]+/).filter((w) => w.length > 2).map((w) => w.replace(/(es|s|x)$/, ""))
/** The first name is in the second, and nothing in the second makes it another food. */
export function names(food: string, written: string): boolean {
  const a = wordsOf(food), b = wordsOf(written)
  return a.length > 0 && a.every((w) => b.includes(w)) && !b.some((w) => OTHER.test(w) && !a.includes(w))
}
const sameFood = (a: string, b: string) => names(a, b) || names(b, a)

/** What the phone sends of a kitchen photo, with the name our recipes use for each food it knows. */
export async function seenFoods(seen: Named[], reads: Reads): Promise<Food[]> {
  const known = seen.some((f) => f.id) ? await reads.foodNames() : null
  const byId = new Map(isObject(known) ? Object.entries(known).map(([name, id]) => [id, label(name, 80)]) : [])
  return seen.flatMap((f) => { const name = foodName(f.name); return name ? [{ name, en: byId.get(f.id) ?? name }] : [] })
}

/** A shopping list of the member's own things is kept as a recipe of theirs (docs/orbi.md): it is no dish. The phone writes the same names. */
export const isList = (title: unknown) => /^(Shopping list|Liste de courses) · /.test(String(title))

// ---- which ones ------------------------------------------------------------------------------------------------------

export type Facts = {
  meal: Amounts | null; role: Role | null; late: boolean
  /** What a portion may cost, or null: no amount set. */
  fair: number | null
  planned: PlanOffer | null; swaps: Set<string>
}

/** The cards in the order they suit this member, three at most unless told. `cheap`: the price first. Pure. */
export function choose(cards: Raw[], ask: Ask, facts: Facts, most = MOST, cheap = false): Pick[] {
  const weighed = cards.flatMap((raw, index) => {
    const card = readCard(raw)
    if (!card || isList(card.title)) return []
    const id = card.id as string, all = card.missing as string[]
    // What they showed or named counts as being at home.
    const missing = all.filter((m) => !ask.have.some((f) => sameFood(f.en || f.name, m) || sameFood(f.name, m)))
    const needed = num(card.needed) ?? 0, there = Math.min(needed, (num(card.at_home) ?? 0) + all.length - missing.length)
    const share = needed > 0 ? there / needed : 0
    const minutes = (num(card.prep_minutes) ?? 0) + (num(card.cook_minutes) ?? 0)
    if (ask.maxMinutes !== null && (minutes === 0 || minutes > ask.maxMinutes)) return []
    const chf = num(card.chf_per_portion), protein = num(card.protein_g), carbs = num(card.carbs_g), fat = num(card.fat_g), { meal } = facts
    const has: Record<Reason, boolean> = {
      planned: facts.planned?.recipe_id === id,
      at_home: needed > 0 && share >= 0.5,
      budget: facts.fair !== null && chf !== null && chf <= facts.fair,
      after_training: facts.role === "after" && !!meal && (protein ?? 0) >= 0.8 * meal.protein_g && (carbs ?? 0) >= 0.6 * meal.carbs_g,
      before_training: facts.role === "before" && !!meal && (carbs ?? 0) >= 0.8 * meal.carbs_g,
      protein: !!meal && (protein ?? 0) >= 0.8 * meal.protein_g,
      light: facts.late && fat !== null && fat <= (meal ? 0.8 * meal.fat_g : 18),
      quick: minutes > 0 && minutes <= 20,
    }
    const score = share * 50 + (has.planned ? 25 : 0) + (has.budget ? 12 : facts.fair !== null && chf !== null ? -15 : 0) + (has.after_training || has.before_training ? 8 : 0) +
      (has.protein ? 10 : meal && protein !== null && protein < 0.5 * meal.protein_g ? -8 : 0) + (has.light ? 6 : 0) + (has.quick ? 4 : 0) + (card.favourite === true ? 4 : 0) - (cheap ? (chf ?? 15) * 12 : 0)
    const reasons = REASONS.filter((r) => has[r]).filter((r) => r !== "protein" || !has.after_training).slice(0, 3)
    const pick: Pick = {
      ...card, id, title: card.title as string, missing, at_home: there, needed, uses: [], reasons, why: "",
      plan: facts.planned && !has.planned && facts.swaps.has(id) ? facts.planned : null,
    }
    return [{ pick, score, index }]
  })
  return weighed.sort((a, b) => b.score - a.score || a.index - b.index).slice(0, most).map((w) => w.pick)
}

const MEAL_NAMES: Record<Slot, [string, string]> = { breakfast: ["breakfast", "petit-déjeuner"], lunch: ["lunch", "déjeuner"], snack: ["snack", "collation"], dinner: ["dinner", "dîner"] }

/** In plain words, from the facts alone. Two sentences at most. */
export function whyText(pick: Pick, slot: Slot, french: boolean): string {
  const say = (en: string, fr: string) => (french ? fr : en)
  const chf = num(pick.chf_per_portion), there = num(pick.at_home) ?? 0, needed = num(pick.needed) ?? 0
  const minutes = (num(pick.prep_minutes) ?? 0) + (num(pick.cook_minutes) ?? 0)
  const words: Record<Reason, string> = {
    planned: say(`It is your planned ${MEAL_NAMES[slot][0]}.`, `C'est votre ${MEAL_NAMES[slot][1]} prévu.`).replace("collation prévu", "collation prévue"),
    at_home: there >= needed ? say("Everything is at home.", "Tout est déjà chez vous.") : say(`You have ${there} of the ${needed} ingredients.`, `Vous avez ${there} ingrédients sur ${needed}.`),
    budget: chf === null ? "" : say(`About ${chf.toFixed(2)} CHF a portion, within your budget.`, `Environ ${chf.toFixed(2)} CHF la portion, dans votre budget.`),
    after_training: say("Good after your session.", "Bien après votre séance."),
    before_training: say("Good before your session.", "Bien avant votre séance."),
    protein: say("Good protein for this meal.", "Une bonne part de protéines pour ce repas."),
    light: say("Light for the evening.", "Léger pour le soir."),
    quick: say(`Ready in ${minutes} minutes.`, `Prêt en ${minutes} minutes.`),
  }
  return pick.reasons.map((r) => words[r]).filter(Boolean).slice(0, 2).join(" ")
}

// ---- with the member's own data ----------------------------------------------------------------------------------------

export const mealOf = (meal: Raw): string => {
  const name = `${label(meal.meal_type, 40)} ${label(meal.moment, 40)}`.toLowerCase()
  return SLOTS.find((s) => name.includes(s)) ?? (name.includes("supper") ? "dinner" : "other")
}

/** The planned meal of that slot, when it is still to come and the plan lets them change it. */
async function plannedMeal(reads: Reads, ask: Ask): Promise<{ offer: PlanOffer | null; swaps: Set<string> }> {
  const none = { offer: null, swaps: new Set<string>() }
  const plan = await reads.plan()
  if (!isObject(plan)) return none
  const day = rows(plan.days).find((d) => d.date === ask.date)
  const meal = rows(day?.meals).find((m) => mealOf(m) === ask.slot && !m.logged_meal_id)
  const dish = isObject(meal?.recipe) ? meal.recipe : null
  const slotId = uuid(meal?.slot_id), recipeId = uuid(dish?.id), title = label(dish?.title, 120)
  if (!slotId || !recipeId || !title) return none
  const offer = { slot_id: slotId, date: ask.date, recipe_id: recipeId, title }
  const owner = rows(plan.plans).find((p) => p.id === day?.plan_id) ?? rows(plan.plans)[0]
  if (owner?.allow_swaps === false) return { offer, swaps: none.swaps }
  return { offer, swaps: new Set(rows(await reads.swaps(slotId, ask.date)).flatMap((c) => uuid(c.recipe_id) ?? [])) }
}

/** What a meal of that day is for: its own amounts, the training around it, the night, the money. */
export async function factsFor(slot: Slot, date: string, reads: Reads, planned: { offer: PlanOffer | null; swaps: Set<string> } = { offer: null, swaps: new Set() }): Promise<Facts> {
  const [week, all, life] = await Promise.all([reads.budget(), reads.days(), reads.life()])
  const weekly = isObject(week) ? num(week.weekly_chf) : null, main = slot === "lunch" || slot === "dinner"
  const day = all?.answer.days.find((d) => d.date === date), meal = day?.meals.find((m) => m.slot === slot), inform = mayInform(all?.answer.reason ?? null)
  return {
    meal: meal?.amounts ?? null, role: inform ? meal?.role ?? null : null, late: inform && slot === "dinner" && !!day?.notes.some((n) => n.code === "dinner_late_light"),
    // The week's money is the household's: for its usual portions, whoever comes tonight.
    fair: weekly ? weekly / 7 * (main ? MONEY.main : MONEY.small) / (life?.life?.household?.portions ?? 1) : null,
    planned: planned.offer, swaps: planned.swaps,
  }
}

/** Null = no recipe could be read or none fits. */
export async function pickRecipes(ask: Ask, reads: Reads): Promise<Kitchen | null> {
  const args = { p_query: ask.query, p_meal: ask.slot, p_tags: null, p_max_minutes: ask.maxMinutes, p_nutrient: null, p_pantry_first: true, p_limit: 60 }
  const [found, planned, week, life] = await Promise.all([reads.recipes(args), plannedMeal(reads, ask), reads.budget(), reads.life()])
  let cards = rows(found)
  if (cards.length === 0 && ask.query) cards = rows(await reads.recipes({ ...args, p_query: null }))
  if (cards.length === 0) return null

  const portions = ask.people ?? life?.life?.household?.portions ?? null
  const weekly = isObject(week) ? num(week.weekly_chf) : null
  const picks = choose(cards, ask, await factsFor(ask.slot, ask.date, reads, planned))
  if (picks.length === 0) return null

  const [lines, pantry] = await Promise.all([reads.ingredients(picks.map((p) => p.id)), reads.pantry()])
  const french = reads.locale === "fr"
  const home = [...ask.have, ...(isObject(pantry) ? rows(pantry.items) : []).map((i) => ({ en: label(i.name), name: (french && label(i.name_fr)) || label(i.name) }))]
  for (const pick of picks) {
    const written = (lines ?? []).filter((l) => l.recipe_id === pick.id).map((l) => String(l.raw_text ?? ""))
    pick.uses = [...new Set(home.filter((f) => f.en && written.some((l) => names(f.en, l) || names(f.name, l))).map((f) => f.name))].slice(0, 6)
    pick.why = whyText(pick, ask.slot, french)
  }
  return {
    slot: ask.slot, date: ask.date, portions, recipes: picks,
    budget: weekly && isObject(week) ? { weekly_chf: weekly, estimate_chf: num(week.estimate_chf), spent_chf: num(week.spent_chf) ?? 0 } : null,
  }
}

/** What the model reads of them. Without the kitchen: the title and the minutes, nothing of what is at home, planned or paid. */
export function recipesText(kitchen: Kitchen | null, shown: boolean): string {
  if (!kitchen) return "RECIPES THAT FIT: none found."
  const line = (p: Pick) => {
    const minutes = (num(p.prep_minutes) ?? 0) + (num(p.cook_minutes) ?? 0), chf = num(p.chf_per_portion)
    const more = shown ? [`${p.at_home} of ${p.needed} at home`, p.missing.length > 0 ? `missing ${p.missing.map((m) => label(m)).join(", ")}` : null, chf !== null ? `about ${chf.toFixed(2)} CHF a portion` : null, p.why || null] : []
    return `- ${p.id} = ${[label(p.title, 120), minutes > 0 ? `${minutes} min` : null, ...more].filter(Boolean).join(" · ")}`
  }
  return `RECIPES THAT FIT (${kitchen.slot}, ${kitchen.date}), picked by the app from what is at home, the plan, the money and the time:\n${kitchen.recipes.map(line).join("\n")}`
}

// ---- the ask, from the words alone -------------------------------------------------------------------------------------

const SLOT_WORDS: [Slot, RegExp][] = [
  ["breakfast", /\b(breakfast|petit[ -]dej\w*|fruhstuck|colazione)\b/], ["lunch", /\b(lunch|midi|(?<!petit[ -])dejeuner|mittagessen|mittag|pranzo)\b/],
  ["dinner", /\b(dinner|supper|tonight|this evening|diner|souper|ce soir|abendessen|heute abend|cena|stasera)\b/], ["snack", /\b(snacks?|collations?|gouter|en-cas|zwischenmahlzeit|spuntino|merenda)\b/],
]
/** The next main meal when nobody said which. */
export const nextSlot = (minute: number): Slot => (minute < 9 * 60 + 30 ? "breakfast" : minute < 14 * 60 ? "lunch" : "dinner")

export function askFrom(text: string, now: { date: string; minute: number }, have: Food[] = []): Ask {
  const t = normalise(text), tomorrow = /\b(tomorrow|demain|domani)\b|(?<!\b(?:heute|jeden|guten) )\bmorgen\b(?! (?:habe|war|bin))/.test(t)
  const minutes = Number(t.match(/\b(\d{1,3}) ?min/)?.[1] ?? 0), people = Number(t.match(/\b(?:for|pour|we are|on est|on sera|nous serons|fur|wir sind|per|siamo(?: in)?) (\d{1,2})\b(?! ?(?:min|chf|fr|day|jour|tag|giorn))/)?.[1] ?? 0)
  return {
    slot: SLOT_WORDS.find(([, rx]) => rx.test(t))?.[0] ?? (tomorrow ? "dinner" : nextSlot(now.minute)), date: tomorrow ? addDays(now.date, 1) : now.date,
    maxMinutes: minutes >= 5 && minutes <= 240 ? minutes : null, query: null, people: people >= 1 && people <= 20 ? people : null, have,
  }
}
