// orbi — a shopping list from what the app knows: which meals, which recipes, one list by aisle, less what is at home. Code, no model: it named what the member
// wants (days, people, a dish, a food to leave out, things to add), everything on the list comes from the app's own data. Nothing is written here: the phone puts the
// list on the groceries after one yes. The list that is there already (what is left, ticking, taking off) is list.ts.
import { addDays, oneOf, type Slot, SLOTS, validDate } from "../food-day/life.ts"
import { num } from "../nutrition-coach/food.ts"
import { normalise } from "../nutrition-coach/guard.ts"
import { foods } from "./acts.ts"
import { aisleLabel, aisleOrder, catalogue, foodFor, gramsOf, type Info, toBuy } from "./foods.ts"
import { type Act, isObject, type Raw } from "./input.ts"
import { type Ask, choose, factsFor, type Food, isList, mealOf, names, nextSlot } from "./kitchen.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"

const MOST_DAYS = 7
/** How many of a slot's recipes are looked into when a food must not be in them. */
const LOOKED_AT = 14

export type Wanted = Food & { qty: string | null; grams: number | null }
/** What the list is made from. The phone keeps it and sends it back with a change: the same ask gives the same list. */
export type ShopAsk = {
  from: string; days: number; slots: Slot[]
  /** False: only the dishes and things they named, no meals of the app's choosing. */
  meals: boolean
  people: number | null; max_minutes: number | null; cheap: boolean
  dishes: Food[]; without: Food[]; have: Food[]; add: Wanted[]
  /** Recipes chosen by a tap, as they are ("Make a shopping list" under his recipes). */
  recipes: string[]
  /** By touch: recipes they do not want, meals they need nothing for ("2026-12-25 lunch"), lines they took off. */
  not: string[]; skip: string[]; dropped: string[]
}
export type Picked = { id: string; date: string; slot: string }

const between = (v: unknown, low: number, high: number) => { const n = num(typeof v === "string" ? Number(v) : v); return n !== null && n >= low && n <= high ? Math.round(n) : null }
const plain = (list: Food[]): Food[] => list.map((f) => ({ name: f.name, en: f.en }))
const ids = (raw: unknown, most: number) => (Array.isArray(raw) ? raw : []).flatMap((v) => uuid(v) ?? []).slice(0, most)
const union = <T>(a: T[], b: T[], key: (v: T) => string) => [...new Map([...a, ...b].map((v) => [key(v).toLowerCase(), v])).values()]
const byName = (f: Food) => f.en

/** From the model, or from the phone with a list already proposed (`before`): only what it says changes. */
export function readAsk(a: Raw, today: string, minute: number, before: ShopAsk | null = null, said?: string): ShopAsk {
  const date = validDate(a.from), last = addDays(today, MOST_DAYS - 1)
  const from = date && date >= today && date <= last ? date : before?.from ?? today
  const slots = [...new Set((Array.isArray(a.slots) ? a.slots : [a.slot]).flatMap((s) => oneOf(SLOTS, s) ?? []))]
  const dishes = plain(foods(a.dishes, 6, said)), without = plain(foods(a.without, 10, said)), add = foods(a.add, 40, said).map((f) => ({ name: f.name, en: f.en, qty: f.qty, grams: f.grams }))
  const told = date !== null || a.days != null || slots.length > 0
  const room = Math.round((Date.parse(last) - Date.parse(from)) / 86_400_000) + 1
  const days = Math.min(between(a.days, 1, 31) ?? before?.days ?? 1, room)
  const gone = (f: Food) => without.some((w) => holds(w, f.en) || holds(w, f.name))
  return {
    from, days, slots: slots.length > 0 ? SLOTS.filter((s) => slots.includes(s)) : before?.slots ?? (from === today && nextSlot(minute) === "dinner" && days === 1 ? ["dinner"] : ["lunch", "dinner"]),
    meals: typeof a.meals === "boolean" ? a.meals : told || (before ? before.meals : dishes.length + add.length === 0),
    people: between(a.people, 1, 20) ?? before?.people ?? null, max_minutes: between(a.max_minutes, 5, 240) ?? before?.max_minutes ?? null, cheap: a.cheap === true || before?.cheap === true,
    dishes: union(before?.dishes ?? [], dishes, byName).filter((d) => !gone(d)).slice(0, 6), without: union((before?.without ?? []).filter((w) => !add.some((f) => names(w.en, f.en))), without, byName).slice(0, 20),
    have: union(before?.have ?? [], plain(foods(a.have, 30, said)), byName).slice(0, 40), add: union((before?.add ?? []).filter((f) => !gone(f)), add, byName).slice(0, 40),
    recipes: [...new Set([...before?.recipes ?? [], ...ids(a.recipes, 12)])],
    not: [...new Set([...before?.not ?? [], ...ids(a.not, 40)])], skip: [...new Set([...before?.skip ?? [], ...(Array.isArray(a.skip) ? a.skip : []).filter((s): s is string => /^\d{4}-\d\d-\d\d (breakfast|lunch|snack|dinner)$/.test(String(s))).slice(0, 28)])],
    dropped: [...new Set([...before?.dropped ?? [], ...ids(a.dropped, 80)])],
  }
}

/** Whole groups a member names as one food. For taste and habit: an allergy is an exclusion of theirs, which `member_recipes` keeps out by itself. */
const GROUPS: [RegExp, RegExp][] = [
  [/^(fish|poissons?|seafood|fruits de mer)$/, /\b(fish|seafood|salmon|tuna|cod|trout|haddock|sardines?|mackerel|anchov\w+|shrimps?|prawns?|halibut|sea ?bass|perch|herring|pollock|squid|mussels?|clams?|crab|saumon|thon|cabillaud|truite|crevettes?|maquereau|poissons?|moules)\b/],
  [/^(meat|viandes?)$/, /\b(meat\w*|beef|veal|pork|lamb|chicken|turkey|ham|bacon|sausages?|salami|chorizo|duck|poulet|b(oe|œ)uf|porc|veau|agneau|dinde|jambon|lardons?|viande)\b/],
  [/^(dairy|laitages?|lactose|produits laitiers|milk products)$/, /\b(?<!(?:coconut|almond|oat|soy|rice|peanut|nut) )(milk|butter|cream|cheese|yogh?urt|feta|mozzarella|parmesan|ricotta|cottage|quark|skyr|kefir|lait|beurre|creme|fromage|yaourt)\b/],
  [/^(gluten|wheat|ble)$/, /\b(wheat|pasta|spaghetti|penne|bread|couscous|bulgu?r|barley|rye|seitan|spelt|semolina|noodles?|tortillas?|pates|pain|ble|epeautre)\b/],
]
/** Nobody changes a dish for these: the line goes, the dish stays. */
const SEASONING = /^(salt|pepper|water|sugar|oil|olive oil|vinegar|spices?|herbs?|garlic)$/
export function holds(food: Food, written: string): boolean {
  const text = normalise(written), group = GROUPS.find(([name]) => name.test(normalise(food.en)) || name.test(normalise(food.name)))
  return group ? group[1].test(text) : names(food.en, written) || names(food.name, written)
}

export type Recipe = { id: string; title: string; date: string; slot: string; portions: number; to_add: number; planned: boolean; image_path: string | null; minutes: number | null; chf_per_portion: number | null; /** The word a dish was asked for with. */ asked?: string; /** The chosen recipe it stands for. */ pinned?: string }
type Chosen = Recipe & { servings: number | null }
export type Line = { id: string; name: string; for: string[]; staple?: true; chf?: number; [amount: string]: unknown }
/** A thing they named, food or not. With its weight it is our food; any other amount ("3 bricks") stays in words, or the list would lose it. */
export type Own = { name: string; qty?: string; grams?: number; food_item_id?: string }
export type List = {
  ask: ShopAsk; recipes: Recipe[]; aisles: { code: string; label: string; items: Line[] }[]; own: Own[]
  at_home: string[]; dropped: { id: string; name: string }[]; total_chf: number | null; not_found: string[]
}

const minutesOf = (r: Raw) => (num(r.prep_minutes) ?? 0) + (num(r.cook_minutes) ?? 0) || null
const card = (r: Raw, date: string, slot: string, portions: number): Chosen => ({
  id: r.id as string, title: label(r.title, 120), date, slot, portions, to_add: portions, planned: false, image_path: typeof r.image_path === "string" ? r.image_path : null,
  minutes: minutesOf(r), chf_per_portion: num(r.chf_per_portion), servings: num(r.servings),
})

/** One recipe for each meal: the plan's first, then what suits that day, each dish once. */
async function pickMeals(ask: ShopAsk, before: Picked[], people: number, reads: Reads): Promise<{ recipes: Chosen[]; notFound: string[] }> {
  const recipes: Chosen[] = [], notFound: string[] = [], used = new Set(ask.not)
  const avoid = ask.without.filter((f) => !SEASONING.test(normalise(f.en)))
  /** The first that holds none of the foods they left out. */
  const first = async (cards: Raw[], kept?: string): Promise<Raw | null> => {
    // A dish that stands for another meal of the list stays there.
    const free = cards.filter((c) => !used.has(c.id as string) && !isList(c.title) && (c.id === kept || !before.some((p) => p.id === c.id))).sort((a, b) => Number(b.id === kept) - Number(a.id === kept)).slice(0, LOOKED_AT)
    if (avoid.length === 0) return free[0] ?? null
    const lines = await reads.ingredients(free.map((c) => c.id as string))
    // Not read: nobody can say what is in them.
    return lines ? free.find((c) => !avoid.some((f) => holds(f, label(c.title, 120)) || lines.some((l) => l.recipe_id === c.id && holds(f, String(l.raw_text ?? ""))))) ?? null : null
  }
  const search = (query: string | null, slot: Slot | null) => reads.recipes({ p_query: query, p_meal: slot, p_tags: null, p_max_minutes: ask.max_minutes, p_nutrient: null, p_pantry_first: true, p_limit: 60 }).then(rows)
  const asked = (slot: Slot, date: string): Ask => ({ slot, date, maxMinutes: ask.max_minutes, query: null, people, have: ask.have })

  if (ask.recipes.length > 0) {
    const stored = await reads.recipesById(ask.recipes)
    for (const id of ask.recipes) {
      // They want another in its place: one that suits the evening.
      const found = ask.not.includes(id) ? await first(choose(await search(null, "dinner"), asked("dinner", ask.from), await factsFor("dinner", ask.from, reads), 60, ask.cheap)) : (stored ?? []).find((r) => r.id === id)
      if (!found) continue
      used.add(found.id as string)
      const images = Array.isArray(found.image_paths) ? found.image_paths : []
      recipes.push({ ...card({ ...found, image_path: found.image_path ?? found.generated_image_path ?? images[0] }, ask.from, "dish", people), pinned: id })
    }
  }
  for (const dish of ask.dishes) {
    const words = [dish.name, dish.en].flatMap((w) => [w, w.replace(/s$/i, "")])
    let found: Raw[] = []
    for (const word of new Set(words)) if (found.length === 0) found = await search(word, null)
    const best = await first(choose(found, asked("dinner", ask.from), await factsFor("dinner", ask.from, reads), 60, ask.cheap), before.find((p) => p.slot === "dish" && found.some((r) => r.id === p.id))?.id)
    if (!best) notFound.push(dish.name)
    else {
      used.add(best.id as string)
      recipes.push({ ...card(best, ask.from, "dish", people), asked: dish.name })
    }
  }
  if (!ask.meals) return { recipes, notFound }

  const plan = await reads.plan(), days = isObject(plan) ? rows(plan.days) : [], plans = isObject(plan) ? rows(plan.plans) : []
  const todayFrom = SLOTS.indexOf(nextSlot(reads.now.minute))
  for (let i = 0; i < ask.days; i++) {
    const date = addDays(ask.from, i), day = days.find((d) => d.date === date)
    for (const slot of ask.slots) {
      if (ask.skip.includes(`${date} ${slot}`) || (date === reads.now.date && SLOTS.indexOf(slot) < todayFrom && ask.slots.some((s) => SLOTS.indexOf(s) >= todayFrom))) continue
      const meal = rows(day?.meals).find((m) => mealOf(m) === slot && m.excluded !== true), dish = isObject(meal?.recipe) ? meal.recipe : null, id = uuid(dish?.id)
      if (meal?.logged_meal_id) continue
      if (dish && id && !ask.not.includes(id)) {
        // The plan's own list holds it already, for the people the plan was written for.
        const cooked = num(rows(plans).find((p) => p.id === day?.plan_id)?.people) ?? 1, portions = Math.max(ask.people ?? cooked, 1)
        recipes.push({ ...card({ ...dish, id }, date, slot, portions), to_add: Math.max(0, portions - cooked), planned: true })
        used.add(id)
        continue
      }
      const cards = choose(await search(null, slot), asked(slot, date), await factsFor(slot, date, reads), 60, ask.cheap)
      const best = await first(cards, before.find((p) => p.date === date && p.slot === slot)?.id)
      if (!best) continue
      used.add(best.id as string)
      recipes.push(card(best, date, slot, people))
    }
  }
  return { recipes, notFound }
}

function ownLine(f: Wanted, id: string | null, food: Info | undefined): Own {
  const grams = f.grams ?? gramsOf(f.qty, food), linked = id !== null && (grams !== null || !f.qty)
  return { name: f.name, ...(f.qty ? { qty: f.qty } : {}), ...(grams && linked ? { grams: Math.round(grams) } : {}), ...(linked ? { food_item_id: id } : {}) }
}
/** The same for what goes straight on the groceries. */
export async function ownLines(add: Wanted[], reads: Reads): Promise<Own[]> {
  const known = await reads.foodNames(), found = add.map((f) => (isObject(known) ? foodFor(f, known) : null))
  const { shop, info } = await catalogue(found.filter((id) => id !== null), reads)
  return add.map((f, i) => ownLine(f, found[i], found[i] ? info.get(shop(found[i]!)) : undefined))
}

/** Null = nothing to put on a list. */
export async function makeList(ask: ShopAsk, before: Picked[], reads: Reads): Promise<List | null> {
  const [life, pantry, known] = await Promise.all([reads.life(), reads.pantry(), ask.add.length > 0 ? reads.foodNames() : null])
  // Whole portions: that is how a recipe goes on the list.
  const people = Math.ceil(ask.people ?? life?.life?.household?.portions ?? 1)
  const { recipes, notFound } = await pickMeals(ask, before, people, reads)
  if (recipes.length + ask.add.length === 0) return null

  const ofRecipes = [...new Set(recipes.map((r) => r.id))]
  const [written, stored] = await Promise.all([reads.ingredients(ofRecipes), reads.recipesById(recipes.filter((r) => r.servings === null).map((r) => r.id))])
  const own = ask.add.map((f) => ({ ...f, food: isObject(known) ? foodFor(f, known) : null }))
  const home = isObject(pantry) ? rows(pantry.items) : []
  const foodIds = [...(written ?? []).map((l) => uuid(l.food_item_id)), ...own.map((f) => f.food), ...home.map((i) => uuid(i.food_item_id))].filter((id) => id !== null)
  const { shop, info } = await catalogue(foodIds, reads)

  // One line for each food, whatever the number of recipes.
  const need = new Map<string, { name: string; grams: number | null; for: Set<string> }>()
  for (const recipe of recipes) {
    const servings = recipe.servings ?? num(stored?.find((r) => r.id === recipe.id)?.servings) ?? 1
    for (const l of (written ?? []).filter((l) => l.recipe_id === recipe.id)) {
      const food = uuid(l.food_item_id), id = food ? shop(food) : uuid(l.id), name = (food && info.get(shop(food))?.name) || label(l.raw_text, 80)
      if (!id || !name) continue
      const line = need.get(id) ?? { name, grams: null, for: new Set<string>() }, grams = l.is_to_taste === true ? null : num(l.grams)
      if (grams !== null) line.grams = (line.grams ?? 0) + grams * recipe.portions / Math.max(servings, 1)
      line.for.add(recipe.title)
      need.set(id, line)
    }
  }
  const there = new Map<string, number>()
  for (const item of home) { const id = uuid(item.food_item_id); if (id) there.set(shop(id), (there.get(shop(id)) ?? 0) + (num(item.grams) ?? 0)) }

  const aisles = new Map<string, Line[]>(), atHome: string[] = [], dropped: { id: string; name: string }[] = []
  let weight = 0, priced = 0, chf = 0
  const cost = (grams: number, perKg: number | null | undefined) => {
    weight += grams
    if (perKg == null) return {}
    priced += grams
    chf += grams * perKg / 1000
    return { chf: Math.round(grams * perKg / 10) / 100 }
  }
  for (const [id, line] of need) {
    const food = info.get(id), called = { name: line.name, en: food?.en ?? line.name }
    const left = line.grams === null ? null : line.grams - (there.get(id) ?? 0)
    if (ask.dropped.includes(id) || ask.without.some((w) => holds(w, called.en) || holds(w, called.name))) dropped.push({ id, name: line.name })
    else if ((left === null ? there.has(id) : left < 1) || ask.have.some((h) => names(h.en, called.en) || names(h.name, called.name))) atHome.push(line.name)
    else {
      const code = food?.aisle ?? "other"
      aisles.set(code, [...aisles.get(code) ?? [], { id, name: line.name, ...(left === null ? {} : { ...toBuy(left, food), ...cost(left, food?.chf_per_kg) }), ...(food?.staple ? { staple: true as const } : {}), for: [...line.for].slice(0, 6) }])
    }
  }
  const lines = own.map((f) => {
    const food = f.food ? info.get(shop(f.food)) : undefined, line = ownLine(f, f.food, food)
    if (food && line.grams) cost(line.grams, food.chf_per_kg)
    return line
  })
  return {
    ask, recipes: recipes.map(({ servings: _, ...r }) => r), own: lines, at_home: [...new Set(atHome)], dropped, not_found: notFound,
    aisles: [...aisles].sort((a, b) => aisleOrder(a[0]) - aisleOrder(b[0])).map(([code, items]) => ({ code, label: aisleLabel(code, reads.locale === "fr"), items: items.sort((a, b) => a.name.localeCompare(b.name)) })),
    // The same rule as the list's own prices: under 60 % of the weight priced, no price is said.
    total_chf: priced > 0 && priced >= 0.6 * weight ? Math.round(chf * weight / priced * 10) / 10 : null,
  }
}

/** The proposal as the phone gets it. */
export const proposal = (list: List, ref?: string): Act => ({ type: "shopping", do: "make", ...(ref ? { ref } : {}), ...list, ...(list.total_chf === null ? { total_chf: undefined } : {}) })
