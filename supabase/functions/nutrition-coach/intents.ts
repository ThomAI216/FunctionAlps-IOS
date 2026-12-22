// The obvious questions, recognised in code: they get the right card even when the model asks for none.
// English and French, on the same accent-free text as the barriers. One question, at most two cards.
import type { CardRequest, Meal } from "./cards.ts"
import { type MacroKey, NUTRIENT_FIELDS } from "./food.ts"
import { normalise } from "./guard.ts"

const MEAL = String.raw`(meals?|breakfast|lunch|dinner|snack|repas|petit[ -]dejeuner|dejeuner|diner|souper|collation|gouter)`
const RX = {
  menu: /\b(restaurants?|resto|eat(ing)? out|manger dehors)\b|\b(scan|read|lire|scanner)\b.{0,20}\b(menu|carte)\b/,
  log: new RegExp(String.raw`\b(log|enregistrer|noter)\b.{0,12}\b(a|an|my|this|the|un|une|mon|ma|ce|cette|le) ${MEAL}\b`),
  swap: /\b(swap|change|replace|instead of|echanger|changer|remplacer|a la place d)\b.*\b(dinner|supper|tonight|diner|souper|ce soir)\b/,
  training: /\b(before|after|around|avant|apres|autour)\b.{0,30}\b(train(ing)?|work ?outs?|gym|run(ning)?|ride|match|game|exercis\w*|sports?|entrainements?|seance|courir|muscu\w*|velo)\b/,
  prep: /\b(meal[ -]?prep|batch|cook(ing)? ahead|cook once|a l'avance|en avance)\b/,
  groceries: /\b(grocer(y|ies)|shopping|(liste|mes|les|faire des) (de |des )?courses|liste d'achats)\b|\b(what|quoi|que)\b.{0,20}\b(buy|acheter)\b/,
  budget: /\b(cheap(er)?|budgets?|less expensive|save money|expensive|costs?|moins cher|economi\w+|depens\w+|coute\w*)\b/,
  home: /\b(what i( already)? have|already have|at home|leftovers?|use up|ce que j'ai|a la maison|mes restes)\b|\b(in|from|dans) (my|the|mon|ma|mes|le|les) (fridge|freezer|kitchen|pantry|cupboards?|frigo|congelateur|placards?|cuisine|reserves?)\b/,
  cook: /\b(cook|make|eat|use up|recipes?|ideas?|cuisin\w+|faire|manger|prepar\w+|recettes?|idees?)\b/,
  status: /\b(how (much|many|close|far)|am i|did i|have i|enough|missing|today|target|combien|assez|manque|aujourd'hui|objectif|ou j'en suis)\b/,
  foods: /\b(foods?|where (do|can) i (find|get)|sources?|rich in|more|aliments?|ou trouver|riches? en|plus de|plus d')\b/,
  next: /\b(next meal|prochain repas)\b|\bwhat('s| is) (for|planned for) (breakfast|lunch|dinner|tonight|today)\b|\bprevu\b.{0,20}\b(ce soir|midi|aujourd'hui|diner|dejeuner)\b/,
  today: /\b(missing|manque)\b|\bhow (does|is|was) my day\b|\bmy day (look|so far)\b|\bma journee\b/,
  day: /\b24 ?(hours?|heures?|h)\b|\bwhen (should|do|can|could) i (eat|have)\b|\bquand (dois-je |devrais-je |est-ce que je (dois|devrais) )?manger\b|\b(my|mon) (rhythm|rythme)\b|\b(last coffee|dernier cafe)\b/,
  recipe: /\b(recipes?|recettes?|ideas?|idees?|cook|cuisiner|simple|quick|easy|fast|rapides?|facile)\b|\bwhat (can|could|should|to|do) (i |we )?(eat|have|cook|make)\b|\b(que|quoi) (manger|cuisiner|preparer)\b|\b(je peux|pourrais-je|puis-je|on peut) (manger|cuisiner|faire|preparer)\b/,
  family: /\b(family|famille|everyone|tout le monde)\b/,
  quick: /\b(quick|fast|rapides?|vite)\b/,
  minutes: /\b(\d{1,3}) ?min(s|utes?)?\b/,
  amountIn: /\b(?:how (?:much|many) .+? (?:is|are)(?: there)? in|combien d.+? dans) (?:(?:a|an|the|some|un|une|le|la|les|des|du) |l')?([a-z' -]{2,40}?)[ ?.!]*$/,
}

const MEALS: [Meal, RegExp][] = [
  ["breakfast", /\b(breakfast|petit[ -]dejeuner|petit[ -]dej)\b/],
  ["lunch", /\b(lunch|(?<!petit[ -])dejeuner|midi)\b/],
  ["dinner", /\b(dinner|supper|tonight|this evening|diner|souper|ce soir)\b/],
  ["snack", /\b(snacks?|collations?|gouter|en-cas)\b/],
]

const TAGS: [string, RegExp][] = [
  ["vegan", /\b(vegan\w*|vegetalien\w*)\b/],
  ["vegetarian", /\b(vegetarian|veggie|meat[ -]?(free|less)|vegetarien\w*|sans viande)\b/],
  ["gluten-free", /\b(gluten[ -]free|sans gluten)\b/],
  ["lunchbox", /\b(lunch ?box|packed lunch|gamelle)\b|\b(to|at|for|au|pour le) (work|the office|travail|bureau)\b/],
]

const MACRO_WORDS: [MacroKey, RegExp][] = [
  ["protein", /\b(proteins?|proteines?)\b/],
  ["carbs", /\b(carbs?|carbohydrates?|glucides?)\b/],
  ["fat", /\b(fats?|lipides?|graisses?)\b/],
  ["fibre", /\b(fib(re|er)s?)\b/],
  ["kcal", /\b(kcal|calories?|energy|energie)\b/],
]
const MICRO_WORDS: [string, RegExp][] = [
  ["magnesium", /\bmagnesium\b/], ["iron", /\b(iron|fer)\b/], ["zinc", /\bzinc\b/], ["calcium", /\bcalcium\b/],
  ["selenium", /\bselenium\b/], ["iodine", /\b(iodine|iode)\b/], ["potassium", /\bpotassium\b/], ["phosphorus", /\b(phosphorus|phosphore)\b/],
  ["omega3", /\bomega[ -]?3\b/], ["epa", /\bepa\b/], ["dha", /\bdha\b/], ["choline", /\bcholine\b/],
  ["vitamin_c", /\bvitamine? c\b/], ["vitamin_d3", /\bvitamine? d3?\b/], ["vitamin_a", /\bvitamine? a\b/], ["vitamin_e", /\bvitamine? e\b/],
  ["vitamin_k2", /\bvitamine? k2?\b/], ["vitamin_b12", /\b(vitamine? )?b ?12\b/], ["folate", /\b(folates?|b9)\b/], ["biotin", /\bbiotine?\b/],
]

type Found = { macro: MacroKey } | { micro: string }

/** The nutrient the question is about: the one after "more", else the first named. */
function nutrientIn(t: string): Found | null {
  const more = t.search(/\b(more|plus de|plus d')/)
  const hits: { at: number; found: Found }[] = []
  for (const [key, rx] of MACRO_WORDS) { const at = t.search(rx); if (at >= 0) hits.push({ at, found: { macro: key } }) }
  for (const [key, rx] of MICRO_WORDS) { const at = t.search(rx); if (at >= 0) hits.push({ at, found: { micro: key } }) }
  hits.sort((a, b) => a.at - b.at)
  return ((more >= 0 ? hits.find((h) => h.at > more) : undefined) ?? hits[0])?.found ?? null
}

const statusCard = (f: Found): CardRequest => ("macro" in f ? { type: "macro", key: f.macro } : { type: "nutrient", key: f.micro })

/** The name `member_recipes` ranks by: a micronutrient, protein or fibre. */
function recipeNutrient(f: Found | null): string | null {
  if (!f) return null
  if ("micro" in f) return NUTRIENT_FIELDS[f.micro]
  return f.macro === "protein" ? "protein_g" : f.macro === "fibre" ? "fiber_g" : null
}

export function intentRequests(question: string): CardRequest[] {
  const t = normalise(question)
  if (RX.menu.test(t)) return [{ type: "menu_scan" }]
  if (RX.log.test(t)) return [{ type: "log_meal" }]
  if (RX.swap.test(t)) return [{ type: "swap_dinner" }]
  if (RX.training.test(t)) return [{ type: "around_training" }]
  if (RX.prep.test(t)) return [{ type: "prep" }]
  if (RX.groceries.test(t)) return [{ type: "groceries" }]
  if (RX.budget.test(t)) return [{ type: "budget" }]

  const found = nutrientIn(t)
  const meal = MEALS.find(([, rx]) => rx.test(t))?.[0] ?? null
  const minutes = Number(t.match(RX.minutes)?.[1] ?? 0)
  const tags = TAGS.filter(([, rx]) => rx.test(t)).map(([tag]) => tag)
  const recipes = (over: Partial<Extract<CardRequest, { type: "recipes" }>> = {}): CardRequest => ({
    type: "recipes", query: null, meal, tags, nutrient: recipeNutrient(found), pantry_first: false,
    max_minutes: minutes >= 5 && minutes <= 180 ? minutes : RX.quick.test(t) ? 25 : null, ...over,
  })

  // "How much protein is in lentils?": the words answer, the card shows dishes with lentils.
  const food = found ? t.match(RX.amountIn)?.[1]?.trim() : undefined
  if (food && food.split(" ").length <= 3 && !new RegExp(String.raw`\b(my|mon|ma|mes|${MEAL})\b`).test(food)) return [recipes({ query: food })]

  if (RX.home.test(t)) return RX.cook.test(t) || meal ? [recipes({ pantry_first: true })] : [{ type: "pantry" }]
  if (RX.next.test(t)) return [{ type: "next_meal" }]
  if (found && RX.status.test(t)) return [statusCard(found)]
  if (RX.day.test(t)) return [{ type: "day" }]
  if (RX.recipe.test(t) && (meal || found) || tags.length > 0 || minutes > 0 || RX.family.test(t) || /\b(recipes?|recettes?|cook|cuisiner)\b/.test(t)) {
    const list = recipes()
    return found && "micro" in found ? [list, statusCard(found)] : [list]
  }
  if (found && RX.foods.test(t)) {
    const nutrient = recipeNutrient(found)
    return nutrient ? [statusCard(found), recipes()] : []
  }
  if (RX.today.test(t)) return [{ type: "today" }]
  return []
}
