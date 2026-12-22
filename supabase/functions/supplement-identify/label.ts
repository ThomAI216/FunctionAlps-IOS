// The text of a label, read without any AI: the name, what one unit holds, and the other ingredients.
// Works on the lines Apple Vision gives, in English, French, German and Italian. What it is not sure of it leaves out: an
// amount is only kept when the line says it plainly, and it is divided to one capsule only when the label says how many the
// table counts for. Directions, recommended doses, warnings and claims are skipped (phrases.ts).
import { fold, named, nutrientKey } from "./nutrients.ts"
import { COMPOSITION, INGREDIENTS, isMedicine, isSpoken, kindOf, noName, PLAIN_SERVING, pointIsDecimal, type Size, sizesIn } from "./phrases.ts"
import { alike, clean, type Fact, tidy, UNIT, unitOf, words } from "./products.ts"

export type Line = Fact & { nested?: boolean }
export type Label = {
  name?: string
  brand?: string
  form?: string
  unit?: string
  per: "unit" | "serving"
  units_per_serving?: number
  facts: Fact[]
  other_ingredients?: string
  medicine: boolean
  /** The table was announced as one ("Supplement Facts", "per 2 capsules"). */
  marked: boolean
  /** More than one amount column, and no way to tell which is which. */
  columns: number
  /** The lines that are no direction, warning or claim: all the model ever sees. */
  safe: string[]
}

type Amount = { value: number | null; unit: string; at: number; end: number }

const MASS = "(?:mg|mcg|[µμu] ?g|pg|g)"
const AMOUNT = new RegExp(
  `(?<![\\p{L}\\d.,'])(\\d{1,3}(?:[ '\\u2009]\\d{3})+(?:[.,]\\d+)?|\\d+(?:[.,]\\d+)*)\\s*(?:(billions?|milliards?|milliarden|mrd\\.?|miliard[io]|bn|millions?|millionen|mio\\.?|milion[ei])?\\s*(cfu|kbe|ufc)|(${MASS})(?:\\s*(rae|re|ne|dfe|(?:α|alpha|a)?-?te))?|(i\\.? ?[ue]\\.?|u\\.? ?i\\.?))(?![\\p{L}\\d])`,
  "giu",
)
const LINKS =
  /(?:\b(?:of which|providing|provides|equivalent to|equal to|corresponding to|including|davon|entspricht|entsprechend|liefert|enthält|darin|dont|soit|équivalant? à|équivaut à|correspondant à|apportant|di cui|pari a|corrispondenti? a|equivalente a)\b|=)/iu
const LINKS_ALL = new RegExp(LINKS.source, "giu")

/** "1.000", "1,5", "1 000": null when the label does not tell which it is. */
export function readNumber(text: string, pointDecimal: boolean | null): number | null {
  const s = text.replace(/[ '\u2009]/g, "")
  const marks = s.match(/[.,]/g) ?? []
  if (marks.length === 0) return Number(s)
  if (marks.length > 1) {
    if (new Set(marks).size === 1) return /^\d{1,3}(?:[.,]\d{3})+$/.test(s) ? Number(s.replace(/[.,]/g, "")) : null
    const last = Math.max(s.lastIndexOf("."), s.lastIndexOf(","))
    return Number(`${s.slice(0, last).replace(/[.,]/g, "")}.${s.slice(last + 1)}`)
  }
  const [whole, part] = s.split(/[.,]/)
  if (part.length !== 3 || /^0+$/.test(whole) || whole.length > 3) return Number(`${whole}.${part}`)
  if (pointDecimal === null) return null
  return (marks[0] === ".") === pointDecimal ? Number(`${whole}.${part}`) : Number(whole + part)
}

/** Every amount of a line, in its order. */
export function amountsIn(line: string, pointDecimal: boolean | null): Amount[] {
  const found: Amount[] = []
  for (const m of line.matchAll(AMOUNT)) {
    let digits = m[1], at = m.index!
    const before = line.slice(0, at)
    // "Vitamin B 12 100 µg", "Omega 3 250 mg": the first figure belongs to the name.
    if (/ /.test(digits) && /(?:\bvit\p{L}*\.?|omega|\bcoenzym\p{L}*)[ -]*[bdkq]?[ -]*$/iu.test(before)) {
      const cut = digits.indexOf(" ") + 1
      digits = digits.slice(cut)
      at += cut
    }
    // "100-200 mg" is a range, "< 5 mg" a limit: neither is an amount.
    const range = before.match(/\d[\d.,]*\s*[-–]\s*$|[<≤>≥]\s*$/)
    const unsure = range !== null
    if (range) at = range.index!
    let value = unsure ? null : readNumber(digits, pointDecimal)
    let unit: string
    if (m[3]) {
      unit = /^(?:b|mrd|milliard|miliard)/i.test(m[2] ?? "") ? "billion CFU" : "CFU"
      if (m[2] && unit === "CFU" && value !== null) value *= 1_000_000
    } else if (m[6]) unit = "IU"
    else {
      const mass = m[4].toLowerCase().replace(" ", "")
      unit = mass === "mg" || mass === "g" ? mass : mass === "pg" ? "pg" : "mcg"
      if (/^dfe$/i.test(m[5] ?? "")) unit = "mcg DFE"
    }
    found.push({ value: value && Number.isFinite(value) ? value : null, unit, at, end: m.index! + m[0].length })
  }
  return found
}

const FORM_WORDS = /\s*[,–-]?\s+(?:as|als|aus|from|sous (?:la )?forme (?:de |d')|en tant que|come|sotto forma di|in form von)\s+(.+)$/iu
const strip = (s: string): string =>
  s.replace(LINKS_ALL, " ").replace(/\.{2,}|…|_{2,}/g, " ").replace(/^[\s\-–—•·*:.,;)\]=/|+&]+/u, "").replace(/^(?:de |d'|di |of |an |von |und |and |et |e |mit |with |avec )+/iu, "")
    .replace(/[\s\-–—*†‡¹²³⁴:.,;(\[=/|]+$/u, "").replace(/\s+/g, " ").trim()
const small = (s: string): string => strip(s.replace(/\d+(?:[.,]\d+)?\s*%\s*(?:[*†‡¹²³]+)?|\(\s*\)|\b(?:nrv|vnr|rda|ajr|dv)\b/giu, " "))

/** "Magnesium (as bisglycinate)" → Magnesium + bisglycinate. */
export function splitForm(text: string): { name: string; form?: string } {
  let form: string | undefined
  let name = text.replace(/[(\[]([^()\[\]]*)[)\]]/g, (_, inside: string) => {
    const words = strip(inside.replace(/^\s*(?:as|als|aus|from|sous (?:la )?forme (?:de |d')|en tant que|come|da|in form von)\s*/iu, ""))
    if (!form && /\p{L}{3}/u.test(words) && !/%\s*(?:nrv|vnr|rda|dv)/i.test(words)) form = words
    return " "
  }).replace(/[(\[].*$/, "")
  const tail = name.match(FORM_WORDS)
  if (tail) {
    form ??= strip(tail[1])
    name = name.slice(0, tail.index)
  }
  name = strip(name)
  // "EPA / EPA", "Vitamin E / Vitamine E": one name in two languages.
  const both = name.split(/\s\/\s/)
  if (both.length > 1 && both.every((b) => alike(b, both[0]) === 1)) name = both[0]
  // Everything stood in the brackets.
  return name ? { name, ...(form ? { form } : {}) } : { name: strip(text) }
}

type Raw = { name: string; form?: string; amounts: Amount[]; nested: boolean }

/** The lines of composition one line of text holds: "Fish oil 1000 mg, of which EPA 330 mg, DHA 220 mg" are three. */
export function readLine(line: string, pointDecimal: boolean | null): { rows: Raw[]; bare: Amount[] } {
  const amounts = amountsIn(line, pointDecimal)
  if (amounts.length === 0) return { rows: [], bare: [] }
  // Amounts that follow each other without a word are columns, or the same amount in another unit.
  const groups: Amount[][] = []
  for (const a of amounts) {
    const last = groups.at(-1)?.at(-1)
    const between = last ? line.slice(last.end, a.at) : ""
    if (!last || LINKS.test(between) && between.trim() !== "=" && !between.includes("(=") || small(between)) groups.push([a])
    else if (/[(\[=/]/.test(between) || (last.unit === "IU") !== (a.unit === "IU")) last.end = a.end
    else groups.at(-1)!.push(a)
  }
  const rows: Raw[] = []
  const nameFirst = small(line.slice(0, groups[0][0].at)) !== ""
  let from = 0
  groups.forEach((group, i) => {
    const before = line.slice(from, group[0].at)
    const end = group.at(-1)!.end
    const until = groups[i + 1]?.[0].at ?? line.length
    const nested = LINKS.test(before) && i > 0
    let name = nameFirst ? small(before.replace(/^[^(]*\)/, " ")) : ""
    from = end
    if (!name) {
      // "400 mg Magnesium, 5 mg Zink", "(entspricht 100 mg Magnesium)"
      const after = line.slice(end, until).split(/[,;·•)]|\s(?:und|and|et|e|sowie|plus)\s*$/iu)[0]
      name = small(after)
      from = end + after.length
      // An open bracket is a form: "(as citrate)".
      if (after.includes("(")) {
        const close = line.indexOf(")", end)
        const whole = line.slice(end, close > 0 && close < until ? close + 1 : until)
        name = small(whole)
        if (name) from = end + whole.length
      }
    } else if (!groups[i + 1]) {
      const form = line.slice(end).match(/^\s*[(\[]([^()\d]{3,80})[)\]]/)
      if (form && !name.includes("(")) name = `${name} (${form[1]})`
    }
    if (name) rows.push({ ...splitForm(name), amounts: group, nested })
  })
  return rows.length ? { rows, bare: [] } : { rows: [], bare: groups[0] }
}

/** Which column to read: one unit if there is one, then the smallest number of units, then grams. */
function pick(sizes: Size[]): number {
  const cost = (s: Size) => (s.unit === "g" || s.unit === "ml" ? 1000 : 0) + s.n
  return sizes.reduce((best, s, i) => (cost(s) < cost(sizes[best]) ? i : best), 0)
}

/** One nutrient, one line: a part of another line ("of which"), or the same table in another language, does not count twice. */
export function withKeys(lines: Line[], basis?: (line: Line) => "elemental" | "compound" | "unknown" | undefined): Fact[] {
  const seen = new Map<string, Line>()
  const facts: Fact[] = []
  for (const line of lines) {
    const same = facts.some((f) => f.amount === line.amount && f.unit === line.unit && (fold(f.name) === fold(line.name) || (line.amount !== undefined && alike(f.name, line.name) >= 0.66)) && fold(f.form ?? "") === fold(line.form ?? f.form ?? ""))
    // "Ashwagandha" next to "Ashwagandha root extract 300 mg" says nothing more.
    const said = words(line.name)
    if (same || (line.amount === undefined && said.length > 0 && facts.some((f) => said.every((w) => words(f.name).includes(w))))) continue
    const { nested, ...fact } = line
    delete fact.nutrient_key
    let key = nutrientKey({ ...fact, basis: basis?.(line) })
    const first = key ? seen.get(key) : undefined
    if (key && first) {
      if (first.amount === line.amount && first.unit === line.unit) continue
      // Two sources of one nutrient ("as citrate", "as oxide") add up; anything else is the same amount told again.
      const two = !nested && line.form && first.form && fold(line.form) !== fold(first.form)
      if (!two) key = undefined
    } else if (key) seen.set(key, line)
    facts.push({ ...fact, ...(key ? { nutrient_key: key } : {}) })
  }
  return facts
}

const PRODUCT_WORDS = /\b(?:omega|probioti|ashwagandha|collagen|kollagen|curcum|kurkuma|coenzym|coq10|q10|complex|komplex|multi|melatonin|creatin|kreatin|spirulina|chlorella|rhodiola|berberin|quercetin|glutamin|theanin|electrolyt|elektrolyt|fish oil|fischol|huile de poisson|algae|psyllium|inulin|lion's mane|reishi|glycin|taurin|b-?complex)/
const PACKED = new RegExp(`\\b\\d{1,4}\\s*(${UNIT})\\b`)

function front(raw: string[], folded: string[], until: number): { name?: string; brand?: string } {
  const lines = raw.slice(0, until).slice(0, 25).map((text, i) => ({ text: clean(text, 100) ?? "", f: folded[i], i }))
    .filter(({ text, f }) => text.length <= 70 && /\p{L}{3}/u.test(text) && !noName(f) && kindOf(f) === "other" && !/^\W*\d/.test(f))
  const says = lines.find(({ f }) => named(f).length > 0 || PRODUCT_WORDS.test(f)) ?? lines.at(0)
  if (!says) return {}
  const brand = lines.find((l) => l.i < says.i && l.text.length <= 40 && named(l.f).length === 0) ?? lines.find((l) => l.i === says.i + 1 && l.text.length <= 30 && l.text.split(" ").length <= 3 && named(l.f).length === 0 && !PRODUCT_WORDS.test(l.f))
  const name = strip(says.text.replace(new RegExp(AMOUNT.source, "giu"), " ").replace(/\s+/g, " "))
  return { name: name || undefined, brand: brand ? strip(brand.text) : undefined }
}

export function readLabel(lines: string[]): Label {
  const raw = lines.map((l) => l.normalize("NFC").replace(/[’`´]/g, "'").replace(/\s+/g, " ").trim()).filter(Boolean)
  const folded = raw.map(fold)
  const point = pointIsDecimal(folded)
  const safe: string[] = []
  const rows: (Raw & { line: number })[] = []
  const sizes: Size[] = []
  const other: string[] = []
  let marker = -1, serving = false, directions = 0, inIngredients = false
  let waiting: { name: string; form?: string; line: number }[] = []
  let cells: Amount[] = []

  // Table cells read one by one: a name, then its amounts. Several names in a row cannot be told apart from their amounts.
  const settle = () => {
    if (waiting.length === 1 && cells.length > 0) rows.push({ ...waiting[0], amounts: cells, nested: false })
    else for (const w of waiting) rows.push({ ...w, amounts: [], nested: false })
    waiting = []
    cells = []
  }

  raw.forEach((text, i) => {
    const f = folded[i]
    const kind = kindOf(f)
    if (directions > 0 && (kind === "other" || kind === "noise" || kind === "pack")) {
      const row = readLine(text, point).rows[0]
      if (kind === "other" && row && named(row.name).length === 1 && !isSpoken(f)) directions = 0
      else {
        directions -= 1
        return
      }
    }
    if (kind === "directions_heading" || kind === "direction") {
      directions = kind === "directions_heading" ? 6 : directions
      inIngredients = false
      return
    }
    directions = 0
    if (kind === "noise" || (kind === "pack" && marker >= 0)) {
      inIngredients = false
      return
    }
    safe.push(text)
    if (kind === "ingredients") {
      settle()
      inIngredients = true
      const rest = text.slice((f.match(INGREDIENTS)?.[0] ?? "").length).trim()
      if (rest) other.push(rest)
      return
    }
    if (kind === "sizes" || kind === "serving" || kind === "composition") {
      settle()
      inIngredients = false
      if (marker < 0) marker = i
      if (kind === "serving") serving = true
      const found = sizesIn(f)
      for (const s of found.sizes) if (!sizes.some((x) => x.n === s.n && x.unit === s.unit)) sizes.push(s)
      // The same line may go on with the amounts: "1 Kapsel enthält 400 mg Magnesium". Without those words it reads as a table row.
      if (found.sizes.length > 0) {
        const plain = found.words.reduceRight((line, [a, b]) => line.slice(0, a) + " ".repeat(b - a) + line.slice(b), f.length === text.length ? text : f)
        rows.push(...readLine(plain.replace(COMPOSITION, " "), point).rows.filter((r) => /\p{L}{2}/u.test(r.name)).map((r) => ({ ...r, line: i })))
      }
      return
    }
    const { rows: here, bare } = readLine(text, point)
    if (inIngredients) {
      if (here.length === 1 && !text.includes(",") && named(here[0].name).length === 1) inIngredients = false
      else {
        other.push(text)
        return
      }
    }
    if (here.length > 0) {
      settle()
      rows.push(...here.filter((r) => /\p{L}{2}/u.test(r.name) && r.name.length <= 120 && !isSpoken(fold(r.name))).map((r) => ({ ...r, line: i })))
    } else if (bare.length > 0) {
      if (waiting.length > 0) cells.push(...bare)
    } else if (/^\W*\d+(?:[.,]\d+)?\s*%/.test(f)) {
      // the daily value of the line above
    } else {
      if (cells.length > 0) settle()
      if (marker >= 0 && text.length <= 80 && named(splitForm(text).name).length === 1) waiting.push({ ...splitForm(text), line: i })
      else settle()
    }
  })
  settle()

  // What the front of the pack says ("Magnesium 400 mg") gives way to the table.
  const inTable = rows.filter((r) => marker >= 0 && r.line >= marker)
  const kept = inTable.length > 0 ? inTable : rows.filter((r) => named(r.name).length === 1).length >= 2 ? rows : []
  const known = [...new Set(sizes.map((s) => s.unit))]
  const column = sizes.length > 0 ? pick(sizes) : -1
  const size = column >= 0 ? sizes[column] : undefined
  // "Serving size 2 capsules" and "amount per serving" are one column; "per capsule" next to "per 100 g" are two.
  const columns = Math.max(sizes.length, serving ? 1 : 0)
  const facts: Line[] = kept.map((r) => {
    const cell = r.amounts.length === 0 ? undefined : columns <= 1 ? (r.amounts.length === 1 ? r.amounts[0] : undefined) : r.amounts.length === columns ? r.amounts[column] : undefined
    let unit = cell?.unit
    if (unit === "pg") unit = named(r.name)[0]?.unit === "mcg" ? "mcg" : undefined
    const value = unit && cell?.value ? tidy(cell.value / (size?.n ?? 1)) : undefined
    return { name: r.name, ...(r.form ? { form: r.form } : {}), ...(value ? { amount: value, unit } : {}), ...(r.nested ? { nested: true } : {}) }
  })

  const packed = folded.map((f) => f.match(PACKED)?.[1]).map((w) => (w ? unitOf(w) : undefined)).find((u) => u && u.unit !== "g" && u.unit !== "ml")
  const { name, brand } = front(raw, folded, marker >= 0 ? marker : raw.length)
  const unit = size?.unit ?? packed?.unit
  return {
    name, brand, form: size && known.length === 1 ? size.form : packed?.form ?? size?.form, unit,
    per: size ? "unit" : "serving", ...(size ? { units_per_serving: size.n } : {}),
    facts: withKeys(facts).slice(0, 80),
    other_ingredients: clean(strip(other.join(" ")), 2000),
    medicine: isMedicine(folded), marked: marker >= 0 || PLAIN_SERVING.test(folded.join(" ")), columns, safe,
  }
}
