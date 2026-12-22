// From a printed line ("Magnésium (bisglycinate) 100 mg") to the key of our own nutrient list, or to nothing.
// Code decides this, never the model. The amounts themselves stay as printed: member_supplement_nutrients converts them, with
// the same factors as `inNutrientUnit` below.
//
// WHAT IS LEFT OUT ON PURPOSE: the weight of a salt ("Magnesium bisglycinate 1000 mg" is about 100 mg of magnesium), an
// amount whose factor depends on a form the label does not name, a line that names two nutrients, a number no product carries.

export type Unit = "g" | "mg" | "mcg" | "IU" | "mcg DFE" | "CFU" | "billion CFU"
export type Basis = "elemental" | "compound" | "unknown"

/** Lower case, no accents, one kind of space: every pattern here and in label.ts is written for this. */
export const fold = (s: string): string =>
  s.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/ß/g, "ss").replace(/œ/g, "oe").replace(/[’`´]/g, "'").replace(/\s+/g, " ").trim()

/** `most` = more than any product holds in one serving: above it a unit was misread (mg for µg), so the line gets no key. */
type Nutrient = { key: string; unit: "g" | "mg" | "mcg"; most: number; words: RegExp }

// The word has to end first: "vitamine B6" is not vitamin E.
const vitamin = (letter: string, more = ""): RegExp => new RegExp(`\\bvit(?:amin[ae]?)?\\b\\.?[ -]*${letter}(?![a-z0-9])${more ? `|${more}` : ""}`)

/**
 * The keys of `nb_nutrients` this function may write (CM OS, 20261113_nutrient_cat_2_dictionary). The database drops a key it
 * does not have, so a wrong one here costs a line on the nutrient pages, never a wrong number.
 */
export const VITAMINS: readonly Nutrient[] = [
  { key: "vitamin_a_mcg", unit: "mcg", most: 30_000, words: vitamin("a", "\\bretinol|\\bretinyl") },
  { key: "beta_carotene_mcg", unit: "mcg", most: 100_000, words: /(?:\bbeta|β)[ -]?carot/ },
  { key: "vitamin_c_mg", unit: "mg", most: 10_000, words: vitamin("c", "ascorbinsaure|ascorbic acid|acide l?-?ascorbique|acido l?-?ascorbico") },
  { key: "vitamin_d_mcg", unit: "mcg", most: 2_500, words: vitamin("d ?[23]?", "\\bd3\\b|ch?olecalciferol|ergocalciferol") },
  { key: "vitamin_e_mg", unit: "mg", most: 1_500, words: vitamin("e", "alpha[ -]?toco(?:ph|f)er|α[ -]?toco(?:ph|f)er") },
  { key: "vitamin_k_mcg", unit: "mcg", most: 10_000, words: vitamin("k ?1", "ph?[yi]lloquinon|ph?[yi]tomenadion|phytonadion|fitomenadion") },
  { key: "vitamin_k2_mcg", unit: "mcg", most: 10_000, words: vitamin("k ?2", "menaquinon|menachinon|\\bmk[ -]?[47]\\b") },
  { key: "thiamin_mg", unit: "mg", most: 1_000, words: vitamin("b ?1", "\\bthiamin|\\btiamina") },
  { key: "riboflavin_mg", unit: "mg", most: 1_000, words: vitamin("b ?2", "\\briboflavin") },
  { key: "niacin_mg", unit: "mg", most: 3_000, words: vitamin("(?:b ?3|pp)", "\\bniacin|\\bnicotinamid|nicotinic acid|nicotinsaure|acide nicotinique|acido nicotinico") },
  { key: "pantothenic_mg", unit: "mg", most: 3_000, words: vitamin("b ?5", "pantothen|pantoten") },
  { key: "b6_mg", unit: "mg", most: 500, words: vitamin("b ?6", "pyridox|piridoss") },
  { key: "biotin_mcg", unit: "mcg", most: 100_000, words: vitamin("(?:b ?[78]|h)", "\\bbiotin") },
  { key: "folate_mcg", unit: "mcg", most: 20_000, words: vitamin("b ?(?:9|11)", "\\bfolat|\\bfolsaure|folic acid|acide folique|acido folico|methylfol|\\bmthf\\b") },
  { key: "b12_mcg", unit: "mcg", most: 20_000, words: vitamin("b ?12", "cobalamin") },
  { key: "choline_mg", unit: "mg", most: 5_000, words: /\bcholin|\bcolina\b/ },
]

export const MINERALS: readonly Nutrient[] = [
  { key: "calcium_mg", unit: "mg", most: 5_000, words: /\b(?:calcium|calcio|kalzium)/ },
  { key: "iron_mg", unit: "mg", most: 400, words: /\b(?:iron\b|eisen|fer\b|ferro\b|ferrous|ferric)/ },
  { key: "magnesium_mg", unit: "mg", most: 2_500, words: /\bmagnesi(?:um|o)/ },
  { key: "phosphorus_mg", unit: "mg", most: 3_000, words: /\b(?:phosphorus|phosphore?|fosforo)\b/ },
  { key: "potassium_mg", unit: "mg", most: 5_000, words: /\b(?:potassi(?:um|o)|kalium)/ },
  { key: "sodium_mg", unit: "mg", most: 5_000, words: /\b(?:sodi(?:um|o)\b|natrium)/ },
  { key: "zinc_mg", unit: "mg", most: 300, words: /\b(?:zinco?\b|zink)/ },
  { key: "copper_mg", unit: "mg", most: 30, words: /\b(?:copper|kupfer|cuivre|rame\b)/ },
  { key: "manganese_mg", unit: "mg", most: 100, words: /\bmangan/ },
  { key: "selenium_mcg", unit: "mcg", most: 1_000, words: /\bselen/ },
  { key: "iodine_mcg", unit: "mcg", most: 20_000, words: /\b(?:iodine|iode?\b|iodio|jod)/ },
  { key: "chromium_mcg", unit: "mcg", most: 3_000, words: /\b(?:chrom|cromo\b)/ },
  { key: "molybdenum_mcg", unit: "mcg", most: 3_000, words: /\b(?:molyb|molib)/ },
  { key: "boron_mcg", unit: "mcg", most: 30_000, words: /\b(?:boron|bore?\b|boro\b)/ },
]

export const FATTY_ACIDS: readonly Nutrient[] = [
  { key: "epa_g", unit: "g", most: 10, words: /\bepa\b|eicosapenta|eicosapentaen/ },
  { key: "dha_g", unit: "g", most: 10, words: /\bdha\b|docosahexa/ },
  { key: "dpa_g", unit: "g", most: 10, words: /\bdpa\b|docosapenta/ },
  // "ALA" alone is alpha-lipoic acid as often as not.
  { key: "ala_g", unit: "g", most: 20, words: /(?:\balpha|α)[ -]?linol(?:en|ei?n)/ },
  // "Omega-3 1000 mg" alone is usually the weight of the oil.
  { key: "omega3_total_g", unit: "g", most: 20, words: /omega[ -]?3.*(?:fatty|fettsaure|acid[ei]s? gras|acidi grassi|total|gesamt)|(?:fatty|fettsaure|acid[ei]s? gras|acidi grassi|total|gesamt).*omega[ -]?3/ },
]

/** For the report and the tests: every key we may write. */
export const NUTRIENT_KEYS = [...VITAMINS, ...MINERALS, ...FATTY_ACIDS].map((n) => n.key)

/** A word that makes the amount the weight of a compound, not of the nutrient in it. */
const SALT =
  /ox[iy]d|ossid|citrat|gl[yi]cinat|glu[ck]onat|pi[ck]olinat|malat|taurat|th?reonat|[ck]arbonat|c?h?lorid|chlorur|clorur|sul(?:f|ph)at|solfat|sulfur|phosphat|fosfat|la[ck]tat|lattat|orotat|aspartat|fumarat|[ij]odid|iodur|[ij]odat|selenit|selenat|selenomet|met(?:h)?ionin|acetat|chlorhydrat|\bhcl\b|nitrat|ch?elat|pidolat|ascorbat|stearat|palmitat|succinat|tartrat|pantoth?enat|pangamat|\bsal[tz]\b|\bsels?\b|\bsale\b|hefe|yeast|levure|lievito|\bkelp|alg[aeu]|extra[ckit]|estratt|ferrous|ferric/
const ELEMENTAL = /\belement(?:al|ar|aire|are)/
/** Not the nutrient, although the name holds it. */
const OTHER = /riboside|ribosid|mononucleotid|\bnmn\b|\bnadh?\b|hexanicotinat|hexanicotinate|inositol|gamma[ -]?toco|tocotrien|calcifediol|calcitriol|folin(?:ic|ique|saure|ate|at\b)/
const OIL = /\b(?:oils?|huiles?|olio|ol)\b|(?:fisch|algen|krill|lein|leber)ol\b/
const E_SYNTHETIC = /(?<![a-z])dl[ -]?(?:α|alpha|toco)|all[ -]?rac|synth|sintetic/
const E_NATURAL = /(?<![a-z])d[ -]?(?:α|alpha|toco)|\brrr\b|natur/

/** Which nutrients the words name; several = the line is about none of them alone. */
export function named(words: string): Nutrient[] {
  const w = fold(words)
  const found = [...VITAMINS, ...MINERALS, ...FATTY_ACIDS].filter((n) => n.words.test(w))
  // "Vitamin A beta-carotene" is one nutrient: the vitamin.
  if (found.length === 2 && found[0].key === "vitamin_a_mcg" && found[1].key === "beta_carotene_mcg") return [found[0]]
  return found
}

/** The amount in the unit of the nutrient; null when the factor is not certain. FDA conversion factors (guidance 129863). */
export function inNutrientUnit(n: { key: string; unit: string }, amount: number, unit: string, words: string): number | null {
  const w = fold(words)
  let mcg: number | null = null
  if (unit === "g") mcg = amount * 1_000_000
  else if (unit === "mg") mcg = amount * 1_000
  else if (unit === "mcg") mcg = amount
  else if (unit === "mcg DFE" && n.key === "folate_mcg") mcg = /folic|folique|folsaure|folico/.test(w) && !/methyl/.test(w) ? amount / 1.7 : null
  else if (unit === "IU" && n.key === "vitamin_d_mcg") mcg = amount * 0.025
  // Retinol and supplemental beta-carotene have the same factor.
  else if (unit === "IU" && n.key === "vitamin_a_mcg") mcg = amount * 0.3
  else if (unit === "IU" && n.key === "vitamin_e_mg") mcg = E_SYNTHETIC.test(w) ? amount * 450 : E_NATURAL.test(w) ? amount * 670 : null
  return mcg === null ? null : mcg / (n.unit === "g" ? 1_000_000 : n.unit === "mg" ? 1_000 : 1)
}

/** `name` and `form` as printed: "Magnesium" + "bisglycinate" is an amount of magnesium, "Magnesium bisglycinate" of the salt. */
export function nutrientKey(line: { name: string; form?: string; amount?: number; unit?: string; basis?: Basis }): string | undefined {
  const { amount, unit } = line
  if (!amount || !unit || line.basis === "compound") return undefined
  const name = fold(line.name), all = `${name} ${fold(line.form ?? "")}`
  if (OTHER.test(name)) return undefined
  let found = named(name)
  // "Vitamin K (as menaquinone-7)": the form says which.
  if (found.length === 0 && /\bvit(?:amin[ae]?)?\.?[ -]*k\b/.test(name)) found = named(all)
  if (found.length !== 1) return undefined
  const n = found[0]
  if (FATTY_ACIDS.includes(n)) {
    if (OIL.test(name)) return undefined
  } else if (unit !== "IU" && line.basis !== "elemental" && SALT.test(name) && !ELEMENTAL.test(all)) return undefined
  const value = inNutrientUnit(n, amount, unit, all)
  return value !== null && value > 0 && value <= n.most ? n.key : undefined
}

/** A mineral or vitamin written as its salt: "Magnesiumcitrat", "Zinc picolinate". */
export const isSalt = (name: string): boolean => named(name).length > 0 && SALT.test(fold(name)) && !ELEMENTAL.test(fold(name))
