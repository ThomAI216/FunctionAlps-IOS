// The shapes of docs/SUPPLEMENTS_SCAN.md, the words for one unit, and how alike two product names are.
import { fold } from "./nutrients.ts"

export type Fact = { name: string; form?: string; amount?: number; unit?: string; nutrient_key?: string }
export type Source = "label" | "catalogue" | "nih" | "open_food_facts" | "web" | "typed"
export type Sure = "yes" | "likely" | "check"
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
}
export type Finding = { products: Product[]; label_read: boolean; needs_back: boolean; prescribed?: { id: string; name: string } }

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

export const fullName = (p: { name?: string; brand?: string }): string =>
  p.brand && !fold(p.name ?? "").includes(fold(p.brand)) ? `${p.brand} ${p.name ?? ""}`.trim() : p.name ?? ""

/** The keys that have no value are left out, as the app writes them itself. */
export function compact<T extends object>(value: T): T {
  return Object.fromEntries(Object.entries(value).filter(([, v]) => v !== undefined && v !== null)) as T
}
