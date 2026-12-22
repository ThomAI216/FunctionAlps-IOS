// The product databases and the web search. They are given a product name, a brand or a barcode, never who asks and never
// another line of the label. Each has 6 seconds; whatever goes wrong, it answers nothing and the others go on.
//   NIH DSLD v9        https://api.ods.od.nih.gov/dsld/v9   public domain, no key; what the label says, US products mostly
//   Open Food Facts v2 https://world.openfoodfacts.org       ODbL: named as the source on the product
//   Exa                https://api.exa.ai/search             the text of pages as Exa read them; we never open a page ourselves
import { readLabel, type Line, splitForm, withKeys } from "./label.ts"
import { fold, named } from "./nutrients.ts"
import { sizesIn } from "./phrases.ts"
import { alike, clean, compact, fullName, type Product, tidy, unitOf, words } from "./products.ts"

export const SOURCE_MS = 6_000
export type Send = typeof fetch
const AGENT = { "User-Agent": "FunctionAlps/1.0", Accept: "application/json" }
const DSLD = "https://api.ods.od.nih.gov/dsld/v9"

async function softly<T>(name: string, work: (signal: AbortSignal) => Promise<T[]>): Promise<T[]> {
  try {
    return await work(AbortSignal.timeout(SOURCE_MS))
  } catch (err) {
    // The kind of failure only: a message can hold the address, and the address holds the name.
    console.error(`[supplement-identify] ${name}:`, err instanceof Error ? err.name : "error")
    return []
  }
}
async function json(send: Send, url: string, init: RequestInit): Promise<unknown> {
  const resp = await send(url, { redirect: "error", ...init })
  if (resp.ok) return await resp.json()
  await resp.body?.cancel()
  return null
}
// deno-lint-ignore no-explicit-any
type Loose = any
const list = (v: unknown): Loose[] => (Array.isArray(v) ? v : [])
const digits = (v: unknown): string => (typeof v === "string" ? v.replace(/\D/g, "") : "")
/** A UPC (12), its EAN (13) and its GTIN (14) are one code with zeros in front. */
const sameCode = (a: string, b: string): boolean => a.length >= 8 && a.replace(/^0+/, "") === b.replace(/^0+/, "")

// ── NIH ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

const NOT_INSIDE = /^(?:calories|total calories|calories from fat|energy|header)/i

/** One DSLD label as a product; null when it is not one. */
export function fromDsld(label: Loose, sure: Product["sure"]): Product | null {
  const id = String(label?.id ?? label?._id ?? "")
  const name = clean(label?.fullName, 160)
  if (!/^\d+$/.test(id) || !name) return null
  const size = list(label.servingSizes)[0]
  const unit = unitOf(String(size?.unit ?? "").replace(/\(s\)/gi, "s"))
  const least = Number(size?.minQuantity), most = Number(size?.maxQuantity ?? size?.minQuantity)
  const n = unit && least > 0 && least === most ? least : undefined
  const lines: Line[] = []
  const add = (row: Loose, nested: boolean) => {
    const printed = clean(row?.name, 160)
    if (printed && !NOT_INSIDE.test(printed)) {
      const forms = list(row.forms).map((f) => clean(f?.name, 80)).filter(Boolean)
      const { name, form = forms.length === 1 ? forms[0] : undefined } = splitForm(printed)
      const q = list(row.quantity).find((x) => n === undefined || Number(x?.servingSizeQuantity ?? n) === n)
      const plain = q && (!q.operator || q.operator === "=") && Number(q.quantity) > 0
      const measure = plain ? unitFor(String(q.unit ?? "")) : undefined
      lines.push({ name, ...(form ? { form } : {}), ...(measure ? { amount: tidy(Number(q.quantity) * measure.times / (n ?? 1)), unit: measure.unit } : {}), ...(nested ? { nested } : {}) })
    }
    if (printed || !row?.name) for (const inner of list(row?.nestedRows).slice(0, 40)) add(inner, true)
  }
  for (const row of list(label.ingredientRows).slice(0, 80)) add(row, false)
  const other = clean(label.otheringredients?.text, 2000) ?? clean(list(label.otheringredients?.ingredients).map((i) => i?.name).filter((x) => typeof x === "string").join(", "), 2000)
  return compact({
    ref: `nih:${id}`, name, brand: clean(label.brandName, 120), form: unit?.form, unit: unit?.unit, per: n ? "unit" as const : "serving" as const, units_per_serving: n,
    facts: withKeys(lines).slice(0, 80), other_ingredients: other, source: "nih" as const, source_name: "NIH DSLD", source_url: `https://dsld.od.nih.gov/label/${id}`, sure,
  })
}

const UNITS: Record<string, { unit: string; times: number }> = {
  mg: { unit: "mg", times: 1 }, milligrams: { unit: "mg", times: 1 }, g: { unit: "g", times: 1 }, gram: { unit: "g", times: 1 }, grams: { unit: "g", times: 1 },
  mcg: { unit: "mcg", times: 1 }, ug: { unit: "mcg", times: 1 }, micrograms: { unit: "mcg", times: 1 }, mcgrae: { unit: "mcg", times: 1 }, mcgdfe: { unit: "mcg DFE", times: 1 },
  mgne: { unit: "mg", times: 1 }, iu: { unit: "IU", times: 1 }, cfu: { unit: "CFU", times: 1 }, billioncfu: { unit: "billion CFU", times: 1 }, millioncfu: { unit: "CFU", times: 1_000_000 },
}
const unitFor = (text: string) => UNITS[fold(text).replace("μ", "u").replace("µ", "u").replace(/\(s\)|[^a-z]/g, "")]

type Hit = { id: string; name: string; brand?: string; entered: string }
async function dsldSearch(send: Send, q: string, signal: AbortSignal): Promise<Hit[]> {
  const found = await json(send, `${DSLD}/search-filter?${new URLSearchParams({ q, limit: "10" })}`, { headers: AGENT, signal }) as Loose
  return list(found?.hits).map((h) => ({ id: String(h?._id ?? ""), name: clean(h?._source?.fullName, 160) ?? "", brand: clean(h?._source?.brandName, 120), entered: String(h?._source?.entryDate ?? "") }))
    .filter((h) => /^\d+$/.test(h.id) && h.name)
}
const dsldLabel = async (send: Send, id: string, sure: Product["sure"], signal: AbortSignal): Promise<Product | null> => {
  const label = await json(send, `${DSLD}/label/${id}`, { headers: AGENT, signal }) as Loose
  return label ? fromDsld({ id, ...label }, sure) : null
}

export const dsldByBarcode = (send: Send, barcode: string): Promise<Product[]> => softly("nih barcode", async (signal) => {
  // The search knows a UPC as twelve digits but only the label itself carries it, and one code can have several labels over
  // the years: the newest that has this very code.
  const upc = barcode.replace(/^0+(?=\d{12}$)/, "").padStart(12, "0")
  if (upc.length !== 12) return []
  const hits = (await dsldSearch(send, upc, signal)).sort((a, b) => b.entered.localeCompare(a.entered)).slice(0, 3)
  const labels = await Promise.all(hits.map((h) => json(send, `${DSLD}/label/${h.id}`, { headers: AGENT, signal }) as Promise<Loose>))
  const at = labels.findIndex((l) => sameCode(digits(l?.upcSku), barcode))
  const product = at < 0 ? null : fromDsld({ id: hits[at].id, ...labels[at] }, "yes")
  return product ? [product] : []
})

/** Another brand's product of the same name is another product: with a brand asked for, the brand has to be there. */
export function closeness(asked: { name: string; brand?: string }, found: { name: string; brand?: string }): number {
  if (asked.brand && found.brand && alike(asked.brand, found.brand) < 0.5 && alike(asked.brand, found.name) === 0) return 0
  return Math.max(alike(fullName(asked), fullName(found)), asked.brand && alike(asked.brand, found.brand) >= 0.5 ? alike(asked.name, found.name) : 0)
}

export const dsldByName = (send: Send, asked: { name: string; brand?: string }, most: number): Promise<Product[]> => softly("nih name", async (signal) => {
  const hits = (await dsldSearch(send, fullName(asked).slice(0, 160), signal)).map((h) => ({ ...h, near: closeness(asked, h) }))
    .filter((h) => h.near >= 0.5).sort((a, b) => b.near - a.near).slice(0, most)
  const labels = await Promise.all(hits.map((h) => dsldLabel(send, h.id, asked.brand && h.near >= 0.85 ? "likely" : "check", signal)))
  return labels.filter((p): p is Product => p !== null)
})

// ── Open Food Facts ────────────────────────────────────────────────────────────────────────────────────────────────────

/** Their nutrient ids. `_serving` values are in grams, whatever the label prints. */
const OFF: Record<string, [name: string, unit: "mg" | "mcg"]> = {
  "vitamin-a": ["Vitamin A", "mcg"], "beta-carotene": ["Beta-carotene", "mcg"], "vitamin-d": ["Vitamin D", "mcg"], "vitamin-e": ["Vitamin E", "mg"], "vitamin-c": ["Vitamin C", "mg"],
  "vitamin-b1": ["Vitamin B1", "mg"], "vitamin-b2": ["Vitamin B2", "mg"], "vitamin-pp": ["Niacin", "mg"], "pantothenic-acid": ["Pantothenic acid", "mg"], "vitamin-b6": ["Vitamin B6", "mg"],
  biotin: ["Biotin", "mcg"], "vitamin-b9": ["Folate", "mcg"], "vitamin-b12": ["Vitamin B12", "mcg"], choline: ["Choline", "mg"], calcium: ["Calcium", "mg"], iron: ["Iron", "mg"],
  magnesium: ["Magnesium", "mg"], phosphorus: ["Phosphorus", "mg"], potassium: ["Potassium", "mg"], zinc: ["Zinc", "mg"], copper: ["Copper", "mg"], manganese: ["Manganese", "mg"],
  selenium: ["Selenium", "mcg"], iodine: ["Iodine", "mcg"], chromium: ["Chromium", "mcg"], molybdenum: ["Molybdenum", "mcg"],
  "eicosapentaenoic-acid": ["EPA", "mg"], "docosahexaenoic-acid": ["DHA", "mg"],
}

export function fromOff(product: Loose, barcode: string, locale: "en" | "fr"): Product | null {
  const name = clean(product?.[`product_name_${locale}`], 160) ?? clean(product?.product_name, 160)
  if (!name) return null
  const serving = typeof product.serving_size === "string" ? sizesIn(`per ${fold(product.serving_size)}`).sizes[0] : undefined
  const packed = String(product.quantity ?? "").match(/\d+\s*([\p{L}]+)/u)
  const unit = serving ?? (packed ? unitOf(packed[1]) : undefined)
  const lines: Line[] = []
  for (const [id, [label, measure]] of Object.entries(OFF)) {
    const grams = Number(product.nutriments?.[`${id}_serving`])
    if (grams > 0) lines.push({ name: label, amount: tidy(grams * (measure === "mg" ? 1e3 : 1e6) / (serving?.n ?? 1)), unit: measure })
  }
  const kind = list(product.categories_tags).some((c) => /supplement|vitamin|mineral|probiotic|omega/.test(String(c)))
  return compact({
    ref: `off:${barcode}`, name, brand: clean(String(product.brands ?? "").split(",")[0], 120), form: unit?.form, unit: unit?.unit, per: serving ? "unit" as const : "serving" as const, units_per_serving: serving?.n,
    facts: withKeys(lines), other_ingredients: clean(product[`ingredients_text_${locale}`], 2000) ?? clean(product.ingredients_text, 2000),
    source: "open_food_facts" as const, source_name: "Open Food Facts", source_url: `https://world.openfoodfacts.org/product/${barcode}`, sure: kind ? "yes" as const : "check" as const,
  })
}

export const offByBarcode = (send: Send, barcode: string, locale: "en" | "fr"): Promise<Product[]> => softly("open food facts", async (signal) => {
  const fields = `product_name,product_name_${locale},brands,quantity,serving_size,nutriments,ingredients_text,ingredients_text_${locale},categories_tags`
  const found = await json(send, `https://world.openfoodfacts.org/api/v2/product/${barcode}.json?fields=${fields}`, { headers: AGENT, signal }) as Loose
  const product = found?.product ? fromOff(found.product, barcode, locale) : null
  return product ? [product] : []
})

// ── The maker's page ───────────────────────────────────────────────────────────────────────────────────────────────────

/** A page as Exa read it, through the same label reader. Kept only when it is about that product and gives its composition. */
export function fromPage(hit: Loose, asked: { name: string; brand?: string }): Product | null {
  let url: URL
  try {
    url = new URL(String(hit?.url))
  } catch {
    return null
  }
  const title = clean(hit?.title, 200)
  if (url.protocol !== "https:" || url.username || typeof hit?.text !== "string" || !title || closeness(asked, { name: title }) < 0.5) return null
  const lines = hit.text.slice(0, 20_000).split(/\n|\s\|\s|(?<=[.!?])\s+(?=\p{Lu})/u).map((l: string) => l.replace(/[|#*_]+/g, " ").trim()).filter((l: string) => l && l.length <= 400).slice(0, 400)
  const label = readLabel(lines)
  // A shop's page has more figures than its table: only nutrients, and what the product is named after.
  const facts = label.facts.filter((f) => named(f.name).length > 0 || words(f.name).some((w) => words(asked.name).includes(w)))
  if (!label.marked || !facts.some((f) => f.amount)) return null
  const host = url.hostname.replace(/^www\./, "")
  return compact({
    ref: `web:${host}`, name: asked.name, brand: asked.brand, form: label.form, unit: label.unit, per: label.per, units_per_serving: label.units_per_serving,
    facts, other_ingredients: label.other_ingredients, source: "web" as const, source_name: host, source_url: `https://${url.host}${url.pathname}`.slice(0, 500), sure: "check" as const,
  })
}

export const webByName = (send: Send, asked: { name: string; brand?: string }): Promise<Product[]> => softly("web", async (signal) => {
  const found = await json(send, "https://api.exa.ai/search", {
    method: "POST", signal, headers: { "Content-Type": "application/json", "x-api-key": Deno.env.get("EXA_API_KEY") ?? "" },
    body: JSON.stringify({ query: `${fullName(asked)} supplement ingredients amount per capsule`.slice(0, 240), type: "auto", numResults: 5, contents: { text: { maxCharacters: 12_000 } } }),
  }) as Loose
  const pages = list(found?.results).map((hit) => fromPage(hit, asked)).filter((p): p is Product => p !== null)
  // The maker's own page before a shop's.
  const brand = fold(asked.brand ?? "").replace(/[^a-z0-9]/g, "")
  const own = (p: Product) => (brand.length >= 3 && (p.source_name ?? "").replace(/[^a-z0-9]/g, "").includes(brand) ? 1 : 0)
  return pages.sort((a, b) => own(b) - own(a)).slice(0, 1)
})
