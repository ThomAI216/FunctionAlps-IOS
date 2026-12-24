// orbi — the shopping list that is there: what is left, what is in the basket, what comes off. The words are matched to its real lines here; the phone does the
// rest through the groceries' own service. Also here: what a member's words about shopping mean when the model did not see it.
import { addDays, SLOTS } from "../food-day/life.ts"
import { num } from "../nutrition-coach/food.ts"
import { normalise } from "../nutrition-coach/guard.ts"
import { catalogue } from "./foods.ts"
import { type Act, isObject, type Raw } from "./input.ts"
import { askFrom, type Food, isList, names } from "./kitchen.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"
import { holds } from "./shopping.ts"
import { four } from "./tongues.ts"

/** `target`: how the list's own service calls the line (GroceryTarget). */
type Entry = { target: "food" | "custom" | "loose"; id: string; name: string; en: string; checked: boolean; have: boolean; recipes: string[]; qty: string | null }
type Extra = { recipe_id: string; title: string; portions: number }
export type Live = { entries: Entry[]; extras: Extra[] }

/** Null = the list could not be read, which is not an empty one. */
export async function readList(reads: Reads): Promise<Live | null> {
  const list = await reads.groceries()
  if (!isObject(list)) return null
  const items = rows(list.aisles).flatMap((a) => rows(a.items)), { info } = await catalogue(items.flatMap((i) => uuid(i.food_item_id) ?? []), reads)
  const entry = (target: Entry["target"], id: unknown, written: unknown, r: Raw, recipes: string[]): Entry[] => {
    const key = uuid(id), en = label(written, 80)
    return key && en ? [{ target, id: key, name: (target === "food" && info.get(key)?.name) || en, en, checked: r.checked === true, have: r.have === true, recipes, qty: label(r.qty_text, 40) || null }] : []
  }
  return {
    entries: [
      ...items.flatMap((i) => entry("food", i.food_item_id, i.name, i, rows(i.for).map((f) => label(f.recipe, 200)).filter(Boolean))),
      ...rows(list.custom).flatMap((c) => entry("custom", c.id, c.label, c, [])), ...rows(list.loose).flatMap((l) => entry("loose", l.id, l.label, l, [label(l.recipe, 200)])),
    ],
    extras: rows(list.extras).flatMap((x) => { const id = uuid(x.recipe_id); return id ? [{ recipe_id: id, title: label(x.title, 200), portions: num(x.portions) ?? 1 }] : [] }),
  }
}
const left = (e: Entry) => !e.checked && !e.have
const line = (e: Entry) => ({ target: e.target, id: e.id, name: e.name })

/** The line a word means: the one whose name says the least beside it. */
function find(food: Food, entries: Entry[]): Entry | null {
  const fits = entries.filter((e) => names(food.en, e.en) || names(food.name, e.name) || normalise(food.name) === normalise(e.name))
  return fits.sort((a, b) => a.en.length - b.en.length)[0] ?? null
}

/** One line of a list of their own: its rows can go for good, and come back with an Undo. */
async function ownRows(found: Entry, live: Live, reads: Reads): Promise<Raw[]> {
  const lists = live.extras.filter((x) => isList(x.title))
  if (found.target === "custom" || found.recipes.length === 0 || !found.recipes.every((r) => isList(r)) || lists.length === 0) return []
  const written = await reads.ingredients(lists.map((l) => l.recipe_id)), { shop } = await catalogue((written ?? []).flatMap((w) => uuid(w.food_item_id) ?? []), reads)
  return (written ?? []).filter((w) => (found.target === "loose" ? w.id === found.id : uuid(w.food_item_id) !== null && shop(String(w.food_item_id)) === found.id)).flatMap((w) => {
    const id = uuid(w.id), recipe = uuid(w.recipe_id), name = label(w.raw_text, 80), food = uuid(w.food_item_id), grams = num(w.grams)
    return id && recipe && name ? [{ how: "line", id, recipe_id: recipe, name, ...(food ? { food_item_id: food } : {}), ...(grams ? { grams } : {}) }] : []
  })
}

export type Done = { act: Act | null; nothing: "empty" | "unread" | "not_there" | null; left: number; pantry: Food[] }

/** read · tick · untick · remove · bought, on the lines that are really there. */
export async function liveList(act: Act, reads: Reads): Promise<Done> {
  const live = await readList(reads), none = (nothing: Done["nothing"], pantry: Food[] = []): Done => ({ act: null, nothing, left: 0, pantry })
  if (!live) return none("unread")
  const wanted = act.items as Food[] ?? [], entries = live.entries, open = entries.filter(left)
  if (entries.length === 0) return none("empty", act.do === "bought" ? wanted : [])
  const missing: Food[] = []
  const pick = (from: Entry[]): Entry[] => {
    const all = wanted.length === 0 ? from.filter((e) => !(act.except as Food[] ?? []).some((f) => holds(f, e.en) || holds(f, e.name))) : wanted.flatMap((f) => { const e = find(f, from); if (!e) missing.push(f); return e ?? [] })
    return [...new Set(all)]
  }
  const reply = (more: Raw, count = open.length): Done => ({ act: { type: "shopping", do: act.do as string, ...more, ...(missing.length > 0 ? { not_found: missing.map((f) => f.name) } : {}) }, nothing: null, left: count, pantry: [] })
  switch (act.do) {
    // The phone draws its own live list: the names in their language, and how much is left.
    case "read": return reply({ left: open.length, done: entries.length - open.length, names: Object.fromEntries(entries.filter((e) => e.target === "food" && e.name !== e.en).map((e) => [e.id, e.name])) })
    case "tick": {
      const items = pick(wanted.length > 0 ? entries.filter((e) => !e.checked) : open)
      return items.length > 0 ? reply({ items: items.map(line) }, open.filter((e) => !items.includes(e)).length) : none(wanted.length > 0 ? "not_there" : "empty")
    }
    case "untick": {
      const items = pick(entries.filter((e) => e.checked))
      return items.length > 0 ? reply({ items: items.map(line) }) : none("not_there")
    }
    case "bought": {
      const items = pick(wanted.length > 0 ? entries.filter((e) => !e.checked) : open), ticked = entries.some((e) => e.checked)
      // Bought, and never on the list: it goes home all the same.
      return items.length > 0 || (ticked && wanted.length === 0) ? { ...reply({ items: items.map(line) }, open.filter((e) => !items.includes(e)).length), pantry: missing } : none("not_there", missing)
    }
    case "remove": {
      const items: Raw[] = []
      for (const food of wanted) {
        const found = find(food, entries), dish = live.extras.find((x) => !isList(x.title) && (names(food.name, x.title) || names(food.en, x.title)))
        if (found?.target === "custom") items.push({ how: "custom", id: found.id, name: found.name, ...(found.qty ? { qty: found.qty } : {}) })
        else if (found) {
          const mine = await ownRows(found, live, reads)
          // A food of a dish or of the plan cannot leave the dish: it is ticked off, and the phone says so.
          items.push(...(mine.length > 0 ? mine : [{ how: "tick", ...line(found) }]))
        } else if (dish) items.push({ how: "recipe", id: dish.recipe_id, name: dish.title, portions: dish.portions })
        else missing.push(food)
      }
      return items.length > 0 ? reply({ items }) : none("not_there")
    }
    default: return none("not_there")
  }
}

// ---- what the words mean -----------------------------------------------------------------------------------------------

const SHOP = four(/\b(courses(?! a pied)|shopping|shop for|groceries|grocery|acheter|to buy)\b/,
  /\b(einkauf\w*|einzukaufen|einkaufsliste|(?:etwas |noch )kaufen|la spesa|lista della spesa|comprare)\b/)
const LEFT = four(/\b(reste\w*|left|still|encore|manque\w*|missing)\b.{0,40}\b(acheter|courses|buy|get|liste|list)\b|\b(acheter|buy|liste|list)\b.{0,30}\b(reste\w*|left|encore)\b|\b(lis|lire|relis|read|montre\w*|show|voir|see|affiche\w*|what'?s on|qu'y a-t-il)\b.{0,20}\b(liste|list|courses|groceries)\b/,
  /\b(was (?:fehlt|brauche ich) noch|noch (?:zu )?(?:kaufen|einkaufen)|(?:zeig\w*|lies|liste) .{0,20}(?:einkaufsliste|liste)|was steht (?:noch )?auf (?:der|meiner) liste|cosa (?:mi )?(?:manca|resta|rimane)|ancora da comprare|(?:mostra\w*|leggi\w*) .{0,20}lista)\b/)
const NUMBER: Record<string, number> = { un: 1, une: 1, one: 1, deux: 2, two: 2, trois: 3, three: 3, quatre: 4, four: 4, cinq: 5, five: 5, six: 6, sept: 7, seven: 7, huit: 8, eight: 8, dix: 10, ten: 10,
  ein: 1, eine: 1, zwei: 2, drei: 3, vier: 4, funf: 5, sechs: 6, sieben: 7, acht: 8, zehn: 10, uno: 1, una: 1, due: 2, tre: 3, quattro: 4, cinque: 5, sei: 6, sette: 7, otto: 8, dieci: 10 }
const COUNT = "(\\d{1,2}|un|une|one|deux|two|trois|three|quatre|four|cinq|five|six|sept|seven|huit|eight|dix|ten|eine?|zwei|drei|vier|funf|sechs|sieben|acht|zehn|uno|una|due|tre|quattro|cinque|sei|sette|otto|dieci)"
const count = (word: string | undefined) => (word === undefined ? null : NUMBER[word] ?? Number(word))
export const speaksOfShopping = (text: string) => SHOP.test(normalise(text))
export const isYes = (text: string) => /^(oui|ouais|ok|okay|d'accord|c'est bon|parfait|vas-y|allez-y|go|yes|yep|sure|perfect|great|do it|mets|mettez|ajoute|ajoutez|add|put|valide\w*|confirme\w*|confirm|ja|jawohl|genau|passt|mach das|machen sie|gerne|super|si|va bene|certo|perfetto|fallo|lo faccia|d'accordo|aggiungi\w*)\b/.test(normalise(text).trim())

/** Shopping asked for in plain words: how long, how many, or what is left. `null` = they do not ask for a list. */
export function guessShopping(text: string, now: { date: string; minute: number }): Act | null {
  const t = normalise(text)
  if (LEFT.test(t)) return { type: "shopping", do: "read" }
  // Done already, paid, or running races: something else.
  if (!SHOP.test(t) || /\b(j'ai (paye|depense|achete|fait|pris)|i (paid|spent|bought|did|got)|i've (bought|done|got)|(?:habe|hab) .{0,40}(?:gekauft|eingekauft|bezahlt|ausgegeben)|ho (?:comprato|pagato|speso|fatto))\b/.test(t)) return null
  const days = t.match(new RegExp(`\\b${COUNT} (?:prochains? |next |nachsten |prossimi )?(?:jours?|days?|tage?|giorni|giorno)\\b`))?.[1], people = t.match(new RegExp(`\\b(?:pour|for|on est|on sera|we are|fur|wir sind|per|siamo(?: in)?) ${COUNT}\\b(?! ?(?:jour|day|tag|giorn|prochain|next|nachst|prossim|min|chf|fr))`))?.[1]
  const ask = askFrom(text, now), slots = SLOTS.filter((s) => ({ breakfast: /\b(breakfast|petit[ -]dej\w*|fruhstuck|colazione)/, lunch: /\b(lunch|midi|(?<!petit[ -])dejeuner|mittagessen|mittag|pranzo)\b/, snack: /\b(snacks?|collation|gouter|zwischenmahlzeit|spuntino|merenda)\b/, dinner: /\b(dinner|diner|souper|ce soir|tonight|demain soir|abendessen|heute abend|cena|stasera)\b/ })[s].test(t))
  const week = /\b(semaine|week|woche|settimana)\b(?!-?end)/.test(t), tomorrow = /\b(demain|tomorrow|domani)\b|(?<!\b(?:heute|jeden|guten) )\bmorgen\b(?! (?:habe|war|bin))/.test(t)
  return {
    type: "shopping", do: "make", ...(tomorrow ? { from: addDays(now.date, 1) } : {}), ...(days || week || tomorrow ? { days: count(days) ?? (week ? 7 : 1) } : {}), ...(slots.length > 0 ? { slots } : {}),
    ...((count(people) ?? ask.people) ? { people: count(people) ?? ask.people } : {}), ...(ask.maxMinutes ? { max_minutes: ask.maxMinutes } : {}), ...(/\b(moins cher|pas cher|cheap\w*|economi\w+|gunstig\w*|billig\w*|econom\w+)\b/.test(t) ? { cheap: true } : {}),
  }
}
