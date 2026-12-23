// What `supplement-identify` does with a barcode, the lines of a label or a typed name (docs/SUPPLEMENTS_SCAN.md):
//   the label itself → our bank, checked and unchecked → NIH DSLD and Open Food Facts.
// The label they photographed wins. Every source may be silent: the answer is then what the others know. The model is an extra:
// without the switch, the consent or a turn left today, the rest still answers. When nothing is sure, `can_search` tells the app
// that supplement-research can look on the web.
import { orbiOpen } from "../_shared/orbi-anthropic.ts"
import { type AiOptions, lang } from "../food-day/ai.ts"
import type { Result } from "../food-day/day.ts"
import { type Db, must, patientId, readProfile } from "../food-day/member.ts"
import { type Label, type Line, readLabel, splitForm, withKeys } from "./label.ts"
import { type Basis, fold, named } from "./nutrients.ts"
import { isBarcode, researchOpen } from "./open.ts"
import { alike, clean, compact, type Finding, fullName, type Product, type Sure, wanted, words } from "./products.ts"
import { closeness, dsldByBarcode, dsldByName, offByBarcode, type Send } from "./sources.ts"
import { tidyLabel } from "./tidy.ts"

export const LIMITS = { bodyChars: 80_000, lines: 200, lineChars: 160, query: 160, products: 5 }

export type Question = { barcode?: string; lines: string[]; query?: string; locale: "en" | "fr" }

/** null = nothing to go by. A barcode that is no barcode is left aside when there is something else. */
export function readQuestion(body: unknown): Question | null {
  if (!body || typeof body !== "object" || Array.isArray(body)) return null
  const b = body as Record<string, unknown>
  const typed = clean(b.query, LIMITS.query), digits = typed?.replace(/\s/g, "") ?? ""
  const code = typeof b.barcode === "string" && /^\d{8,14}$/.test(b.barcode.trim()) ? b.barcode.trim() : undefined
  const lines = (Array.isArray(b.lines) ? b.lines : []).slice(0, LIMITS.lines).map((l) => clean(l, LIMITS.lineChars)).filter((l): l is string => !!l)
  // The figures under the bars, typed by hand.
  const query = isBarcode(digits) ? undefined : typed, barcode = code ?? (isBarcode(digits) ? digits : undefined)
  return barcode || lines.length > 0 || query ? { barcode, lines, query, locale: lang(b.locale) } : null
}

/** Consent, "AI off" and the day's limit, asked once and only when something needs them. Never a refusal: false = without. */
function turn(db: Db, patient: string, locale: string): () => Promise<boolean> {
  let asked: Promise<boolean> | undefined
  const ask = async () => {
    try {
      const consents = (await must(db.rpc("member_pending_consents", { p_locale: locale, p_include_drafts: false }))) as { consent_key: string; accepted: boolean }[] | null
      if (!(consents ?? []).some((c) => c.consent_key === "health_data_processing" && c.accepted === true)) return false
      if ((await readProfile(db, patient))?.ai_processing_opted_out_at) return false
      return (await must(db.rpc("member_ai_take", { p_feature: "supplement" }))) === true
    } catch {
      return false
    }
  }
  return () => (asked ??= ask())
}

async function softRows(db: Db, name: string, args?: Record<string, unknown>): Promise<Record<string, unknown>[]> {
  try {
    const rows = await must(db.rpc(name, args))
    return Array.isArray(rows) ? rows : []
  } catch {
    console.error(`[supplement-identify] ${name} failed`)
    return []
  }
}

/** Our own products: the nutrient keys are given here, from the names and what each amount is of (`amount_basis`). */
export function fromCatalogue(rows: Record<string, unknown>[]): Product[] {
  return (rows as unknown as Product[]).map((p) => {
    const facts = (p.facts as (Line & { amount_basis?: Basis })[] ?? []).map(({ amount_basis, ...f }) => ({ basis: amount_basis, line: { ...f, ...splitForm(f.name) } as Line }))
    const basis = new Map(facts.map((f) => [f.line, f.basis]))
    return { ...p, facts: withKeys(facts.map((f) => f.line), (line) => basis.get(line)) }
  })
}

const catalogue = async (db: Db, name: string, most = LIMITS.products): Promise<Product[]> => fromCatalogue(await softRows(db, "member_supplement_catalogue", { p_query: name.slice(0, 160), p_limit: most }))

/** What they typed, best first. The database matches the beginnings of words: when it finds nothing good, the first letters of
 * each word are asked for, and the typos are weighed here. */
async function typedInBank(db: Db, query: string): Promise<{ p: Product; near: number }[]> {
  const weigh = (rows: Product[]) => rows.map((p) => ({ p, near: Math.max(closeness({ name: query }, p), 0.7 * wanted(query, p)) }))
  const first = weigh(await catalogue(db, query))
  const starts = words(query).map((w) => (w.length >= 6 ? w.slice(0, 4) : w)).join(" ")
  if (!starts || first.some((f) => f.near >= 0.6)) return first
  const more = weigh(await catalogue(db, starts, 10))
  return [...first, ...more.filter((m) => !first.some((f) => f.p.ref === m.p.ref))]
}

/** The label as a product. Without a name, what is inside names it, and the member checks. */
export function fromLabel(label: Label): Product | null {
  const inside = label.facts.filter((f) => f.nutrient_key).slice(0, 3).map((f) => f.name).join(" + ")
  const name = clean(label.name ?? inside, 160)
  if (!name) return null
  const sure: Sure = label.medicine || !label.name ? "check" : label.facts.some((f) => f.amount) && label.per === "unit" ? "yes" : "likely"
  return compact({
    ref: "label", name, brand: clean(label.brand, 120), form: label.form, unit: label.unit, per: label.per, units_per_serving: label.units_per_serving,
    facts: label.facts, other_ingredients: label.other_ingredients, source: "label" as const, sure,
  })
}

/** The label wins on what is inside; a sure match gives it its proper name and what the photo did not show, our bank its entry. */
function complete(label: Product, match: Product | undefined, ours: Product | undefined): Product {
  if (!match) return label
  return compact({ ...label, entity_id: ours?.entity_id, image: ours?.image, use: ours?.use, name: match.name, brand: match.brand ?? label.brand, form: label.form ?? match.form, unit: label.unit ?? match.unit, other_ingredients: label.other_ingredients ?? match.other_ingredients })
}

/** The prescription this product looks like: the same name, or the one nutrient both are about. */
export function prescribedLike(product: Product, plans: Record<string, unknown>[]): Finding["prescribed"] {
  const keys = [...new Set(product.facts.map((f) => f.nutrient_key).filter(Boolean))]
  const about = keys.length > 0 && keys.length <= 2 ? keys : named(product.name).map((n) => n.key)
  let best: { id: string; name: string; near: number } | undefined
  for (const plan of plans) {
    if (typeof plan.id !== "string" || typeof plan.name !== "string") continue
    const brand = typeof plan.brand_label === "string" ? plan.brand_label : undefined
    const theirs = named(plan.name)
    let near = Math.max(alike(product.name, plan.name), alike(fullName(product), plan.name), brand ? alike(fullName(product), brand) : 0)
    if (theirs.length === 1 && about.length > 0 && about.length <= 2 && about.includes(theirs[0].key)) near = Math.max(near, 0.6)
    if (near >= 0.6 && near > (best?.near ?? 0)) best = { id: plan.id, name: plan.name, near }
  }
  return best && { id: best.id, name: best.name }
}

const inside = (p: Product): boolean => p.facts.length > 0
const same = (a: Product, b: Product): boolean => a.ref === b.ref || (a.source === b.source && fold(fullName(a)) === fold(fullName(b)))

export async function runIdentify(body: unknown, db: Db, options: AiOptions = {}): Promise<Result> {
  const asked = readQuestion(body)
  if (!asked) return { status: 400, body: { error: "bad_request" } }
  const patient = await patientId(db)
  if (!patient) return { status: 403, body: { error: "no_member" } }
  const send: Send = options.fetch ?? fetch
  const mayAsk = turn(db, patient, asked.locale)
  const plansSoon = softRows(db, "member_supplements")

  let label = readLabel(asked.lines)
  const aiOn = options.claude === true || ((orbiOpen() || Deno.env.get("FOOD_LIFE_AI_ENABLED") === "true") && !!Deno.env.get("INFOMANIAK_AI_API_KEY"))
  const [tidied, coded, nih, off] = await Promise.all([
    aiOn && label.safe.length >= 2 ? mayAsk().then((yes) => (yes ? tidyLabel(label, options) : label)) : label,
    // Our bank matches beginnings: a full code can only meet itself, a short one of 8 figures could begin a longer one.
    asked.barcode ? catalogue(db, asked.barcode) : [],
    asked.barcode ? dsldByBarcode(send, asked.barcode) : [],
    asked.barcode ? offByBarcode(send, asked.barcode, asked.locale) : [],
  ])
  label = tidied
  const read = fromLabel(label)
  const byCode = [...coded.map((p): Product => ({ ...p, sure: asked.barcode!.length >= 12 ? "yes" : "likely" })), ...nih, ...off]

  // What to look for by name: what they typed, else what the barcode says, else the label.
  const known = asked.query ? { name: asked.query } : byCode[0] ? { name: byCode[0].name, brand: byCode[0].brand } : label.name ? { name: label.name, brand: label.brand } : undefined
  const composed = (read && inside(read)) || byCode.some(inside)
  const [ours, byName] = await Promise.all([
    asked.query ? typedInBank(db, asked.query) : known ? catalogue(db, fullName(known)).then((rows) => rows.map((p) => ({ p, near: closeness(known, p) }))) : [],
    known && !composed ? dsldByName(send, known, asked.query ? 3 : 1) : [],
  ])
  const oursClose = ours.filter((o) => o.near >= (asked.query ? 0.3 : 0.6)).sort((a, b) => b.near - a.near)
    .map(({ p, near }): Product => ({ ...p, sure: near >= 0.85 ? "yes" : near >= 0.6 ? "likely" : "check" }))
  const found = [...oursClose, ...byCode, ...byName]

  // Best first: the label with its table, then what is sure and says what is inside, then the name alone, then what to check.
  const mine = [...byCode.filter((p) => p.source === "catalogue"), ...oursClose].find((p) => p.sure === "yes")
  const labelled = read && complete(read, byCode[0]?.sure === "yes" ? byCode[0] : mine, mine)
  const typed = !!asked.query && asked.lines.length === 0
  const rank = (p: Product): number => (p.source === "label" ? (inside(p) ? 0 : 3) : inside(p) ? (p.sure === "check" ? (typed ? 1 : 4) : 1) : p.sure === "check" ? 5 : 2)
  let products = [...(labelled ? [labelled] : []), ...found].map((p, i) => ({ p, i })).sort((a, b) => rank(a.p) - rank(b.p) || a.i - b.i).map(({ p }) => p)
  products = products.filter((p, i) => products.findIndex((q) => same(p, q)) === i).slice(0, LIMITS.products)
  if (label.medicine) products = products.map((p) => ({ ...p, sure: "check" as Sure }))

  const first = products[0]
  const prescribed = first ? prescribedLike(first, await plansSoon) : undefined
  // A medicine is not looked up; a photo without a name or a barcode gives nothing to look for.
  const can_search = researchOpen() && !label.medicine && !!(known || asked.barcode) && !products.some((p) => p.sure === "yes" && inside(p))
  const finding: Finding = { products, label_read: asked.lines.length > 0 && label.facts.length > 0, needs_back: !!first && !inside(first), can_search, ...(prescribed ? { prescribed } : {}) }
  return { status: 200, body: finding as unknown as Record<string, unknown> }
}
