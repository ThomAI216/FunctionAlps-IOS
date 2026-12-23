// The model's answer, checked line by line before anything is kept: known words only, bounded texts, units we know, https
// addresses on hosts the search really saw, and no word about how much to take.
import { amountsIn, type Line, splitForm, withKeys } from "../supplement-identify/label.ts"
import { fold } from "../supplement-identify/nutrients.ts"
import { kindOf } from "../supplement-identify/phrases.ts"
import { clean, compact, type Fact, type Product, tidy, UNIT } from "../supplement-identify/products.ts"
import { FORMS, MOMENTS, RHYTHMS, TAKEN, TEMPERATURES, UNITS } from "./prompt.ts"
import { publicUrl } from "./web.ts"

export type Moment = (typeof MOMENTS)[number]
export type Use = { form: string; taken_as: string; temperature: string; rhythm?: string }
export type Kept = { kind: "front" | "label"; storage_path: string; source_url: string }
export type Source = { title: string; url: string; about: "product" | "moment" }
export type Found = Product & {
  maker?: string
  use: Use
  best_moments: Moment[]
  /** One sentence for the person who looks at it, never shown to a member before that. */
  moments_why?: { moment: Moment; reason: string; source_url: string }[]
  with_food: boolean | null
  images: Kept[]
}
export type Pages = { url: string; title: string; kind: "maker" | "shop" | "other" }[]
export type Read = { product: Found; sources: Source[]; pages: Pages; pictures: { url: string; kind: "front" | "label" }[] }

const MOST = { ingredients: 60, pages: 4, pictures: 8, moments: 3, name: 160, brand: 120, other: 2_000, reason: 300, title: 200 }

type Loose = Record<string, unknown>
const rows = (v: unknown, most: number): Loose[] => (Array.isArray(v) ? v : []).slice(0, most).filter((r): r is Loose => !!r && typeof r === "object" && !Array.isArray(r))
const one = <T extends string>(v: unknown, of: readonly T[]): T | undefined => of.find((o) => o === v)

// ── No amount to take ──────────────────────────────────────────────────────────────────────────────────────────────────

const NUMBER_WORD = "\\d+(?:[.,']\\d+)*|half|one|two|three|four|five|six|une?|deux|trois|quatre|ein(?:e[rnm]?)?|zwei|drei|vier|un[ao]|due|tre|quattro"
const HOW_MANY = new RegExp(`\\b(?:${NUMBER_WORD})\\s*(?:(?:-|–|to|a|bis|or|ou|oder)\\s*(?:${NUMBER_WORD})\\s*)?(?:[a-z]+\\s)?(?:${UNIT}|mg|mcg|[µμu]g|iu|ie|ui|cfu|kbe|ufc|pills?|doses?|dosen|portions?|servings?|teaspoons?|tablespoons?|cafe|essloffel|teeloffel|glass(?:es)?)\\b`)
const HOW_OFTEN = /\b(?:\d+|once|twice|two|three|one|deux|trois|une|zwei|drei|ein|due|tre)\s*(?:times?|x|×|fois|mal|volt[ae])\b|\b(?:once|twice|thrice|einmal|zweimal|dreimal)\b|\b(?:per|a|each|every) day\b|\bpar jour\b|\b(?:pro|am) tag\b|\bal giorno\b|\bdaily (?:dos|intake|amount|limit|maximum)/
const DOSE = /\w*(?:dosis|dosierung)|\b(?:dos(?:es?|ages?|ing|en|aggio|i)|verzehrempfehlung|tagesration|posologi[ea]|overdos\w*|recommended (?:daily|amount|intake|use)|suggested use|up to \d|(?:at least|at most|maximum|max\.?|minimum) \d|do not exceed|loading phase)\b/
export function tellsAmount(text: string): boolean {
  const f = fold(text)
  return HOW_MANY.test(f) || HOW_OFTEN.test(f) || DOSE.test(f)
}
const isDirection = (text: string): boolean => ["direction", "directions_heading"].includes(kindOf(fold(text)))
/** The sentences that say nothing about how much; undefined when none is left. */
export function withoutAmounts(text: string | undefined): string | undefined {
  const kept = text?.split(/(?<=[.!?;])\s+/).filter((s) => !tellsAmount(s)).join(" ").trim()
  return kept || undefined
}
/** A list of ingredients can hold weights and percentages; what goes is a direction. */
const withoutDirections = (text: string | undefined): string | undefined =>
  text?.split(/(?<=[.!?;])\s+/).filter((s) => !isDirection(s) && !HOW_OFTEN.test(fold(s)) && !DOSE.test(fold(s))).join(" ").trim() || undefined

// ── Composition ────────────────────────────────────────────────────────────────────────────────────────────────────────

/** More than any scoop holds: a unit was misread. */
const HEAVIEST_MG = 100_000
const IN_MG: Record<string, number> = { g: 1_000, mg: 1, mcg: 0.001, "mcg DFE": 0.001 }

function measure(amount: unknown, unit: unknown): { amount: number; unit: string } | undefined {
  if (typeof amount !== "number" || !Number.isFinite(amount) || amount <= 0 || typeof unit !== "string") return undefined
  // The label reader knows how units are written: "µg" is mcg, "Mrd. KBE" a billion CFU, "million CFU" a million of them.
  const known = amountsIn(`1 ${unit.slice(0, 30)}`, true)[0]
  if (!known?.value || known.unit === "pg") return undefined
  const value = amount * known.value
  return value * (IN_MG[known.unit] ?? 0) <= HEAVIEST_MG && value <= 1e14 ? { amount: value, unit: known.unit } : undefined
}

export type Composition = { per: "unit" | "serving"; unit?: string; units_per_serving?: number; facts: Fact[]; other_ingredients?: string }

export function readComposition(value: unknown): Composition {
  const v = (value && typeof value === "object" ? value : {}) as Loose
  const unit = one(v.amounts_unit, UNITS)
  const n = typeof v.amounts_count === "number" && v.amounts_count > 0 && v.amounts_count <= 100 ? v.amounts_count : undefined
  const lines: Line[] = []
  for (const row of rows(v.ingredients, MOST.ingredients)) {
    const printed = clean(row.name, 160)
    if (!printed || !/\p{L}{2}/u.test(printed) || HOW_OFTEN.test(fold(printed)) || DOSE.test(fold(printed)) || isDirection(printed)) continue
    const split = splitForm(printed), form = clean(row.form, 120) ?? split.form
    const found = measure(row.amount, row.unit)
    lines.push({ name: split.name, ...(form && !tellsAmount(form) ? { form } : {}), ...(found ? { amount: tidy(found.amount / (unit && n ? n : 1)), unit: found.unit } : {}) })
  }
  return compact({ per: unit && n ? "unit" as const : "serving" as const, unit, units_per_serving: unit && n ? n : undefined, facts: withKeys(lines), other_ingredients: withoutDirections(clean(v.other_ingredients, MOST.other)) })
}

// ── The whole answer ───────────────────────────────────────────────────────────────────────────────────────────────────

const PACK_SIZE = new RegExp(`\\s*[,(–-]?\\s*\\b\\d{1,4}\\s*(?:${UNIT})\\b\\)?`, "giu")
/** A name can say "One a day" or "High dose"; a direction is no name. */
const title = (v: unknown, most: number): string | undefined => {
  const text = clean(v, most)?.replace(PACK_SIZE, " ").replace(/\s+/g, " ").trim()
  return text && /\p{L}{2}/u.test(text) && !isDirection(text) ? text : undefined
}

/** Swallowed, unless the form says otherwise: only used when the page said nothing. */
const TAKEN_BY_FORM: Record<string, string> = { capsule: "swallow", tablet: "swallow", softgel: "swallow" }

/** null = no product in it. `seen` = the hosts the search answered from: an address on another host was made up. */
export function readAnswer(value: unknown, seen: Set<string>): Read | null {
  const v = (value && typeof value === "object" ? value : {}) as Loose
  const name = title(v.name, MOST.name)
  if (v.found !== true || !name) return null
  const onSeen = (raw: unknown): string | undefined => {
    const url = publicUrl(raw)
    return url && url.href.length <= 500 && seen.has(url.hostname.replace(/^www\./, "")) ? url.href : undefined
  }
  const order = { maker: 0, shop: 1, other: 2 }
  const pages: Pages = rows(v.pages, 10).flatMap((p) => {
    const url = onSeen(p.url), kind = one(p.kind, ["maker", "shop", "other"] as const) ?? "other"
    return url ? [{ url, title: withoutAmounts(clean(p.title, MOST.title)) ?? new URL(url).hostname, kind }] : []
  }).sort((a, b) => order[a.kind] - order[b.kind]).filter((p, i, all) => all.findIndex((q) => q.url === p.url) === i).slice(0, MOST.pages)
  // Not one page it can point at: nothing a person could check.
  if (pages.length === 0) return null

  const moments = rows(v.moments, 10).flatMap((m) => {
    const moment = one(m.moment, MOMENTS), url = onSeen(m.source_url), reason = withoutAmounts(clean(m.reason, MOST.reason))
    return moment && url && reason ? [{ moment, reason, url, title: withoutAmounts(clean(m.source_title, MOST.title)) ?? new URL(url).hostname }] : []
  }).filter((m, i, all) => all.findIndex((q) => q.moment === m.moment) === i).slice(0, MOST.moments)

  const form = one(v.form, FORMS)
  const composition = readComposition(v)
  const host = new URL(pages[0].url).hostname.replace(/^www\./, "").slice(0, 120)
  const brand = title(v.brand, MOST.brand)
  const product: Found = {
    ...compact({
      ref: `web:${host}`, name, brand, maker: title(v.maker, MOST.brand), form, ...composition,
      source: "web" as const, source_name: host, source_url: pages[0].url, sure: "check" as const,
      moments_why: moments.length ? moments.map(({ moment, reason, url }) => ({ moment, reason, source_url: url })) : undefined,
    }),
    use: compact({ form: form ?? "other", taken_as: one(v.taken_as, TAKEN) ?? TAKEN_BY_FORM[form ?? ""] ?? "other", temperature: one(v.temperature, TEMPERATURES) ?? "any", rhythm: one(v.rhythm, RHYTHMS) }),
    best_moments: moments.map((m) => m.moment),
    with_food: typeof v.with_food === "boolean" ? v.with_food : null,
    images: [],
  }
  const sources: Source[] = [...pages.map((p) => ({ title: p.title, url: p.url, about: "product" as const })), ...moments.map((m) => ({ title: m.title, url: m.url, about: "moment" as const }))]
  const pictures = rows(v.pictures, MOST.pictures).flatMap((p) => {
    const url = publicUrl(p.url), kind = one(p.kind, ["front", "label"] as const)
    return url && kind ? [{ url: url.href, kind }] : []
  })
  return { product, sources: sources.filter((s, i) => sources.findIndex((t) => t.url === s.url) === i), pages, pictures }
}
