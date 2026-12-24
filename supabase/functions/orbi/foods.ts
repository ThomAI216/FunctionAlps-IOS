// orbi — foods as they are bought: what a food is called, where it stands in the shop, how much of it one buys, about what it costs. Reference tables
// that every signed-in member may read; the amounts follow the rules of the grocery list itself (grocery_round_up, _food_buy), so that a list proposed
// here says what the list will say once it is there.
import { num } from "../nutrition-coach/food.ts"
import { normalise } from "../nutrition-coach/guard.ts"
import type { Raw } from "./input.ts"
import { names } from "./kitchen.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"

/** The shop's aisles, as `food_aisles` has them (its French labels are not written yet). */
const AISLES: Record<string, [string, string, number]> = {
  produce: ["Fruit & vegetables", "Fruits et légumes", 10], bakery: ["Bread & bakery", "Pain", 20], meat_fish: ["Meat, poultry & fish", "Viande et poisson", 30],
  dairy_eggs: ["Dairy, eggs & chilled", "Produits laitiers et œufs", 40], grains_pasta: ["Pasta, rice & grains", "Pâtes, riz et céréales", 50], tins_jars: ["Tins, jars & pulses", "Conserves et légumineuses", 60],
  oils_condiments: ["Oils, vinegars & condiments", "Huiles et condiments", 70], spices_baking: ["Spices, herbs & baking", "Épices, herbes et pâtisserie", 80], breakfast_spreads: ["Breakfast & spreads", "Petit-déjeuner", 90],
  nuts_dried: ["Nuts, seeds & dried fruit", "Noix, graines et fruits secs", 100], snacks_sweets: ["Snacks & sweets", "En-cas et douceurs", 110], drinks: ["Drinks", "Boissons", 120], frozen: ["Frozen", "Surgelés", 130], other: ["Other", "Autre", 900],
}
export const aisleLabel = (code: string, french: boolean) => (AISLES[code] ?? AISLES.other)[french ? 1 : 0]
export const aisleOrder = (code: string) => (AISLES[code] ?? AISLES.other)[2]

const FAMILY = /^(seeds|nuts|spices|fish|beverages)$/i
const KITCHEN_FREE = /^(raw|fresh|whole|uncooked|unprepared|dry|plain|unsweetened|with skin|with peel|without salt added|year round average|all commercial varieties|mature seeds|shelf stable|salad or cooking|flesh and skin|cru|crue|crus|crues|frais|fraîche|fraîches)$/i
/** "Spinach, raw" → "Spinach": the catalogue's name as a kitchen says it (`_food_short`). */
export function shortName(raw: unknown): string {
  const parts = label(raw, 120).replace(/\s*\([^)]*\)/g, "").replace(/, red, ripe/i, "").split(",").map((p) => p.trim()).filter(Boolean)
  const kept = parts.filter((p, i) => !(i === 0 && FAMILY.test(p) && parts.length > 1) && !(i > 0 && KITCHEN_FREE.test(p)))
  const text = (kept.length > 0 ? kept : parts).join(", ")
  return text ? text[0].toUpperCase() + text.slice(1) : ""
}

const PACKS: Record<string, string> = { tin: "boîte", can: "boîte", pack: "paquet", packet: "paquet", bag: "sachet", jar: "pot", bottle: "bouteille", bunch: "botte", box: "boîte", carton: "brique", head: "pièce", piece: "pièce", loaf: "pain" }
/** "tin (400 g)" → "boîte (400 g)": the catalogue has the English only. */
const packWord = (text: string, french: boolean) => (french ? text.replace(/^[a-z]+/i, (w) => PACKS[w.toLowerCase()] ?? w) : text)

export type Info = {
  id: string; en: string; name: string; aisle: string; staple: boolean
  /** Grams in one piece; g per ml when it is sold by volume; the pack one buys. */
  piece: number | null; density: number | null; pack: { grams: number; label: string } | null; chf_per_kg: number | null
}
export type Catalogue = { shop: (id: string) => string; info: Map<string, Info> }

/** What we know of these foods, under the food each is bought as. A table that cannot be read leaves its facts out. */
export async function catalogue(ids: string[], reads: Reads): Promise<Catalogue> {
  const asked = [...new Set(ids)]
  if (asked.length === 0) return { shop: (id) => id, info: new Map() }
  const meta = new Map(((await reads.table("food_item_meta", "food_item_id,aisle_code,shopping_food_id,sold_by_volume,is_staple", "food_item_id", asked)) ?? []).map((m) => [String(m.food_item_id), m]))
  const shop = (id: string) => uuid(meta.get(id)?.shopping_food_id) ?? id
  const bought = [...new Set(asked.map(shop))], more = bought.filter((id) => !asked.includes(id))
  const [items, units, prices, aisles, moreMeta] = await Promise.all([
    reads.table("nb_food_items", "id,name,name_fr,source,category", "id", bought), reads.table("food_unit_conversions", "food_item_id,unit_code,grams,is_buy_unit,buy_label_en", "food_item_id", bought),
    reads.table("food_price_estimates", "food_item_id,chf_per_kg", "food_item_id", bought), reads.table("food_aisle_category_map", "source,category,aisle_code"),
    more.length > 0 ? reads.table("food_item_meta", "food_item_id,aisle_code,shopping_food_id,sold_by_volume,is_staple", "food_item_id", more) : null,
  ])
  for (const m of moreMeta ?? []) meta.set(String(m.food_item_id), m)
  const info = new Map<string, Info>()
  for (const item of items ?? []) {
    const id = String(item.id), m = meta.get(id), of = (units ?? []).filter((u) => u.food_item_id === id), en = shortName(item.name)
    if (!en) continue
    const unit = (code: string) => num(of.find((u) => u.unit_code === code)?.grams) || null
    const pack = of.find((u) => u.is_buy_unit === true), priced = (prices ?? []).filter((p) => p.food_item_id === id).map((p) => num(p.chf_per_kg)).filter((p) => p !== null)
    info.set(id, {
      id, en, name: (reads.locale === "fr" && shortName(item.name_fr)) || en,
      aisle: label(m?.aisle_code, 24) || label((aisles ?? []).find((a) => a.source === item.source && a.category === item.category)?.aisle_code, 24) || "other", staple: m?.is_staple === true,
      piece: unit("piece"), density: m?.sold_by_volume === true ? unit("ml") : null, pack: num(pack?.grams) ? { grams: num(pack!.grams)!, label: packWord(label(pack!.buy_label_en, 60) || label(pack!.unit_code, 20), reads.locale === "fr") } : null,
      chf_per_kg: priced.length > 0 ? priced.reduce((a, b) => a + b, 0) / priced.length : null,
    })
  }
  return { shop, info }
}

const roundUp = (v: number) => (v <= 0 ? 0 : v < 100 ? Math.ceil(v / 10) * 10 : v < 1000 ? Math.ceil(v / 50) * 50 : Math.ceil(v / 100) * 100)
export type Amount = { qty?: number; unit?: "g" | "ml"; buy_count?: number; buy_label?: string; approx_pieces?: number }
/** What one buys for these grams: the pack, else a round amount, with about how many pieces. */
export function toBuy(grams: number, food: Info | undefined): Amount {
  if (grams <= 0) return {}
  if (food?.pack) return { buy_count: Math.max(1, Math.ceil(grams / food.pack.grams - 0.02)), buy_label: food.pack.label }
  return {
    qty: roundUp(food?.density ? grams / food.density : grams), unit: food?.density ? "ml" : "g",
    ...(food?.piece ? { approx_pieces: Math.max(1, Math.ceil(grams / food.piece - 0.02)) } : {}),
  }
}

const MEASURE: [RegExp, number][] = [[/^(kg|kilos?|kilogrammes?)$/, 1000], [/^(g|gr|grammes?|grams?)$/, 1], [/^(l|litres?|liters?)$/, 1000], [/^(dl)$/, 100], [/^(cl)$/, 10], [/^(ml)$/, 1]]
/** "1 l", "500 g", "6" → grams, when the words say it; a count needs the weight of a piece. */
export function gramsOf(qty: string | null, food: Info | undefined): number | null {
  const m = qty ? normalise(qty).match(/^(\d+(?:[.,]\d+)?) ?([a-z]*)$/) : null
  if (!m) return null
  const n = Number(m[1].replace(",", ".")), by = MEASURE.find(([rx]) => rx.test(m[2]))?.[1]
  if (by) return n * by
  return m[2] === "" && food?.piece ? n * food.piece : null
}

/** Our food for a member's word: the same name, the shortest when several hold it. */
export function foodFor(food: { name: string; en: string }, known: Raw): string | null {
  const all = Object.entries(known).filter((e): e is [string, string] => uuid(e[1]) !== null)
  const same = all.filter(([name]) => names(food.en, name) && names(name, food.en))[0]
  const near = same ?? all.filter(([name]) => names(food.en, name)).sort((a, b) => a[0].length - b[0].length)[0]
  // "Milk" is milk; "rice" is not "rice vinegar" (names() sees to it) nor a dish of the catalogue three words longer.
  return near && near[0].split(/[ ,]+/).length <= food.en.split(/ +/).length + 2 ? near[1] : null
}

export { rows }
