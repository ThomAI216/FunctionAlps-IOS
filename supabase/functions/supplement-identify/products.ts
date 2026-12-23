// The shapes of docs/SUPPLEMENTS_SCAN.md, the words for one unit, and how alike two product names are.
import { fold } from "./nutrients.ts"

export type Fact = { name: string; form?: string; amount?: number; unit?: string; nutrient_key?: string }
export type Source = "label" | "catalogue" | "nih" | "open_food_facts" | "web" | "typed"
export type Sure = "yes" | "likely" | "check"
/** How the pack says it is taken: never an amount. */
export type Use = { form?: string; taken_as?: string; temperature?: string; rhythm?: string }
export type Product = {
  ref: string
  name: string
  brand?: string
  form?: string
  unit?: string
  per: "unit" | "serving"
  units_per_serving?: number
  facts: Fact[]
  other_ingredients?: string
  source: Source
  source_name?: string
  source_url?: string
  sure: Sure
  /** Our bank's own: which entry, whether a person checked it, its picture in `product-images`. */
  entity_id?: string
  reviewed?: boolean
  image?: string
  use?: Use
}
export type Finding = { products: Product[]; label_read: boolean; needs_back: boolean; can_search: boolean; prescribed?: { id: string; name: string } }

/** One thing a member takes, in every language on a Swiss box. On folded text, longest words first. */
const UNIT_WORDS: readonly [unit: string, form: string, words: string][] = [
  ["capsule", "softgels", "softgels?|soft gels?|weichkapseln?|perles?|softgelkapseln?"],
  ["capsule", "capsules", "(?:vegetable |vegetarian |veggie |veg |vegane )?(?:capsules?|kapseln?|gelules?|capsula|vcaps?|caps?)"],
  ["tablet", "tablets", "(?:film|brause|kau|lutsch|schmelz)?tabletten?|tablets?|comprimes?|compress[ae]|cpr|tabs?"],
  ["drop", "drops", "drops?|tropfen|gouttes?|gocc[ea]"],
  ["scoop", "powder", "scoops?|messloffel|mesurettes?|cuilleres?[ -]mesures?|mesures?|misurin[oi]"],
  ["sachet", "sachets", "sachets?|sticks?|portionsbeutel|beutel|bustin[ae]"],
  ["gummy", "gummies", "gummy|gummies|fruchtgummis?|gommes?"],
  ["spray", "spray", "sprays?|spruhstosse?|spruhstoss|pulverisations?|spruzz[oi]"],
  ["lozenge", "lozenges", "lozenges?|pastillen?|pastigli[ae]"],
  ["ampoule", "ampoules", "ampoules?|ampullen?|fial[ae]|vials?"],
  ["ml", "liquid", "ml|millilit(?:er|re)s?"],
  ["g", "powder", "g|grams?|gramm|grammes?"],
]
export const UNIT = UNIT_WORDS.map(([, , words]) => words).join("|")
const matchers = UNIT_WORDS.map(([unit, form, words]) => ({ unit, form, re: new RegExp(`^(?:${words})$`) }))

/** "Kapseln" → { unit: "capsule", form: "capsules" } */
export function unitOf(word: string): { unit: string; form: string } | undefined {
  const w = fold(word).replace(/[().]/g, "").trim()
  return matchers.find((m) => m.re.test(w))
}

/** Text from outside, made safe to show: one line, bounded, no markup. */
export function clean(value: unknown, max: number): string | undefined {
  if (typeof value !== "string") return undefined
  // deno-lint-ignore no-control-regex
  const text = value.replace(/<\/?[a-z!][^>]*>/gi, " ").replace(/[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff]+/g, " ").replace(/\s+/g, " ").trim()
  if (!text) return undefined
  return text.length > max ? text.slice(0, max).trim() : text
}

/** Six significant digits: 100 mg in 3 capsules is 33.3333 mg, never 33.33333333333333. */
export const tidy = (n: number): number => Number(n.toPrecision(6))

const FILLER = new Set("de du des la le les et mit und the of with and di da con für pour per pro par plus complex komplex supplement supplements dietary food capsules capsule tablets tablet kapseln tabletten gelules comprimes caps softgels vegan mg mcg iu ie ui".split(" "))
const SAME: Record<string, string> = { vitamine: "vitamin", vitamina: "vitamin", magnesio: "magnesium", zink: "zinc", zinco: "zinc", eisen: "iron", fer: "iron", ferro: "iron", omega3: "omega" }

/** The words that tell products apart, in one spelling. */
export function words(text: string | undefined): string[] {
  const list = fold(text ?? "").replace(/omega[ -]?3/g, "omega").split(/[^a-z0-9]+/).filter((w) => w && !FILLER.has(w) && !/^\d+$/.test(w))
  return [...new Set(list.map((w) => SAME[w] ?? w))]
}

const near = (a: string, b: string): boolean => a === b || (a.length >= 5 && b.length >= 5 && (a.startsWith(b) || b.startsWith(a)))

/** 0…1: how much of the two names is the same. */
export function alike(a: string | undefined, b: string | undefined): number {
  const x = words(a), y = words(b)
  if (x.length === 0 || y.length === 0) return 0
  const shared = x.filter((w) => y.some((v) => near(w, v))).length
  return (2 * Math.min(shared, y.length)) / (x.length + y.length)
}

/** Letters wrong, missing, added or swapped, up to `most`. */
function typos(a: string, b: string, most: number): boolean {
  if (Math.abs(a.length - b.length) > most) return false
  let before: number[] = [], last = Array.from({ length: b.length + 1 }, (_, j) => j)
  for (let i = 1; i <= a.length; i++) {
    const row = [i]
    for (let j = 1; j <= b.length; j++) {
      row[j] = Math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1))
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) row[j] = Math.min(row[j], before[j - 2] + 1)
    }
    before = last
    last = row
  }
  return last[b.length] <= most
}

/** 0…1: how many of the typed words are in the product, in any order, half typed or with a small typo. For a search only: "carnitine" is not "carnosine". */
export function wanted(typed: string, product: { name: string; brand?: string }): number {
  const asked = words(typed), there = words(`${product.brand ?? ""} ${product.name}`)
  const found = asked.filter((q) => there.some((w) => {
    if (near(q, w) || (q.length >= 3 && w.startsWith(q)) || (q.length >= 4 && w.includes(q))) return true
    const most = q.length >= 10 ? 2 : 1
    return q.length >= 5 && w.length >= 5 && (typos(q, w, most) || typos(q, w.slice(0, q.length), most))
  }))
  return asked.length ? found.length / asked.length : 0
}

export const fullName = (p: { name?: string; brand?: string }): string =>
  p.brand && !fold(p.name ?? "").includes(fold(p.brand)) ? `${p.brand} ${p.name ?? ""}`.trim() : p.name ?? ""

/** The keys that have no value are left out, as the app writes them itself. */
export function compact<T extends object>(value: T): T {
  return Object.fromEntries(Object.entries(value).filter(([, v]) => v !== undefined && v !== null)) as T
}
