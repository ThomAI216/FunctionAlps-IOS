// What the member avoids, held against a dish as the menu prints it. This can only ever say "ask the kitchen": a menu
// never proves that something is absent, so whatever stays unclear about an allergen counts as a match.
import { type Db, must } from "../food-day/member.ts"
import { plain } from "../food-life-extract/words.ts"

/** What the model may report about a dish: codes of `food_attributes` that a menu line can show. */
export const FEATURES = [
  "fish", "crustaceans", "molluscs", "meat", "pork", "egg", "milk", "tree_nut", "peanut", "gluten", "grain", "legume", "soy", "sesame", "celery", "mustard", "alcohol",
] as const
export type Feature = typeof FEATURES[number]

export type Seen = { name: string; has: Feature[]; maybe: Feature[]; vague: boolean }
export type Exclusion = {
  /** A code of `food_attributes`, or null for one named food. */
  code: string | null
  /** Names of that food, normalised; empty = nobody could tell us its name. */
  terms: string[]
  /** It may be an allergy. The database never says why a food is left out, so everything on the member's own list may. */
  strict: boolean
}

/** The 14 allergens of `food_attributes` (kind allergen_eu), and lactose. */
const ALLERGENS = new Set(["gluten", "crustaceans", "egg", "fish", "peanut", "soy", "milk", "tree_nut", "celery", "mustard", "sesame", "sulphites", "lupin", "molluscs", "lactose"])
/** A menu line rarely names these even when they are in the dish: not reported never means absent. */
const HIDDEN = new Set(["celery", "mustard", "sesame", "soy", "sulphites", "lupin"])
/** Nothing on a menu tells this. */
const UNREADABLE = new Set(["fodmap_high", "histamine_high", "oxalate_high", "salicylate_high"])

/** The usual menu words in English, French, German and Italian (no accents): a second look, in case the model missed one. */
const WORDS: Record<string, RegExp> = {
  fish: /\b(fish|salmon|tuna|trout|cod|perch|pike|sole|sea ?bass|bream|halibut|anchov\w*|sardines?|mackerel|poissons?|saumon|thon|truite|cabillaud|perches?|sandre|brochet|loup de mer|bar|dorade|fletan|anchois|maquereau|feras?|fisch\w*|\w*lachs\w*|thunfisch|forelle\w*|egli\w*|zander\w*|dorsch|pesce|salmone|tonno|trota|merluzzo|acciugh\w*|orata|branzino)\b/,
  crustaceans: /\b(shrimps?|prawns?|crabs?|lobsters?|crayfish|scampis?|langoustines?|crevettes?|crabes?|homard|ecrevisses?|gambas|garnelen\w*|krebs\w*|hummer\w*|gamber\w*|granchio|aragosta|astice|seafood|fruits de mer|meeresfruchte|frutti di mare|bisque)\b/,
  molluscs: /\b(mussels?|clams?|oysters?|squid|calamar\w*|octopus|scallops?|snails?|moules?|palourdes?|huitres?|poulpe|encornets?|seiche|st-? ?jacques|escargots?|muscheln?|\w*muscheln|austern?|tintenfisch\w*|cozze|vongole|polpo|seppia|capesante|seafood|fruits de mer|meeresfruchte|frutti di mare)\b/,
  meat: /\b(meat|beef|veal|lamb|chicken|duck|turkey|venison|steaks?|burgers?|sausages?|ham|bacon|viandes?|boeuf|veau|agneau|poulet|volaille|canard|dinde|cerf|chevreuil|saucisses?|jambon|lardons?|entrecotes?|\w*fleisch\w*|rind\w*|kalb\w*|lamm\w*|poulet\w*|huhn\w*|hahnchen\w*|ente\w*|hirsch\w*|schwein\w*|\w*wurst\w*|schinken|speck\w*|carne|manzo|vitello|agnello|pollo|anatra|maiale|prosciutto|salame|salami|chorizo|pancetta|bolognese|carbonara)\b/,
  pork: /\b(pork|ham|bacon|pancetta|prosciutto|chorizo|salami|salame|porc|cochon|jambon|lardons?|lard|schwein\w*|schinken|speck\w*|maiale|guanciale|carbonara)\b/,
  egg: /\b(eggs?|omelett?es?|frittata|mayonnaise|mayo|aioli|carbonara|hollandaise|bearnaise|oeufs?|ei|eier\w*|spiegelei\w*|ruhrei\w*|uov[ao]|quiche)\b/,
  milk: /\b(milk|cheese|cream\w*|butter|yogh?urts?|lait|fromages?|creme|beurre|gratin\w*|fondues?|raclettes?|gruyere|vacherin|chevre|feta|mozzarella|burrata|parmesan|parmigiano|ricotta|mascarpone|gorgonzola|milch\w*|\w*kase\w*|rahm\w*|\w*sahne\w*|quark|latte|formaggi\w*|panna|burro|cordon bleu|risotto|quiche|pizza)\b/,
  tree_nut: /\b((wal|hazel|cashew ?|pecan ?)?nuts?|almonds?|pistachios?|cashews?|pecans?|noix|noisettes?|amandes?|pistaches?|pralin\w*|nuss\w*|\w*nusse?|mandel\w*|pistazien?|noci|nocciol\w*|mandorl\w*|pistacch\w*|pesto|marzipan|nougat)\b/,
  peanut: /\b(peanuts?|cacahu\w*|arachides?|erdnuss\w*|arachidi|satay|sate)\b/,
  gluten: /\b(bread\w*|pasta|spaghetti|penne|tagliatelle|linguine|lasagn\w*|ravioli|gnocchi|noodles?|pizzas?|burgers?|sandwich\w*|toasts?|croutons?|couscous|bulgur|pancakes?|pie|tarts?|quiche|pain|pates|nouilles|tartes?|croute|pane\w*|paniert\w*|\w*brot\w*|nudeln?|\w*nudeln|spatzle?|spaetzle|\w*schnitzel|cordon bleu|seitan|focaccia|crostini|bruschetta|wraps?|kuchen|breaded|beer|biere?|bier)\b/,
  legume: /\b(beans?|lentils?|chick ?peas?|peas?|hummus|houmous|falafel|haricots?|lentilles?|pois chiches?|petits pois|bohnen?|linsen\w*|kichererbsen|erbsen|fagioli|lenticchie|ceci|piselli|dal|dhal|tofu|edamame)\b/,
  soy: /\b(soy\w*|soja\w*|tofu|edamame|miso|tempeh|teriyaki)\b/,
  sesame: /\b(sesam\w*|tahin\w*|hummus|houmous|falafel)\b/,
  celery: /\b(celer\w*|\w*sellerie|sedano)\b/,
  mustard: /\b(mustard|moutarde|senf\w*|senape)\b/,
  alcohol: /\b(wine|beer|rum|cognac|brandy|whisk\w*|vins?|biere|rhum|kirsch|wein|\w*weinsauce|bier\w*|vino|birra|marsala|flambe\w*|coq au vin|tiramisu|fondue)\b/,
  nightshade: /\b(tomat\w*|pomodor\w*|potato\w*|pommes? de terre|patat\w*|frites|fries|rosti|kartoffel\w*|peppers?|poivrons?|peperon\w*|paprika|aubergines?|eggplants?|melanzan\w*|chil[il]\w*|gnocchi|ratatouille)\b/,
  caffeine: /\b(coffee|cafe|kaffee|caffe|espresso|tiramisu|matcha|cola)\b/,
  sulphites: /\b(wine|vins?|wein|vino)\b/,
  seed: /\b(seeds?|sesam\w*|graines?|kerne|semi|tahin\w*)\b/,
  animal_product: /\b(honey|miel|\w*honig\w*|miele|gelatin\w*|panna cotta)\b/,
  gelatine: /\b(gelatin\w*|panna cotta|jelly|gelee|aspic|sulz\w*)\b/,
  grain: /\b(rice|riz|reis|riso|risotto|polenta|quinoa|oats?|corn|mais)\b/,
}
/** What a code also shows through. */
const ALSO: Record<string, string[]> = { lactose: ["milk"], meat: ["pork"], grain: ["gluten"], legume: ["soy", "peanut"] }

export type Verdict = "match" | "unclear" | "clear"

const codesOf = (code: string) => [code, ...(ALSO[code] ?? [])]
/** The model was asked about it: then, and only then, its silence means something. */
const reported = (code: string) => codesOf(code).some((c) => FEATURES.includes(c as Feature))

function readCode(code: string, dish: Seen, text: string): Verdict {
  const codes = codesOf(code)
  if (codes.some((c) => dish.has.includes(c as Feature) || WORDS[c]?.test(text))) return "match"
  if (!reported(code) || HIDDEN.has(code) || dish.vague) return "unclear"
  return codes.some((c) => dish.maybe.includes(c as Feature)) ? "unclear" : "clear"
}

const stem = (word: string) => word.replace(/(es|s|x)$/, "")
const words = (text: string) => text.split(/[^a-z0-9]+/).filter((w) => w.length > 2).map(stem)

/** True when the member should ask the kitchen about this dish. */
export function mustAvoid(dish: Seen, exclusions: Exclusion[]): boolean {
  const text = plain(dish.name), printed = new Set(words(text))
  return exclusions.some((ex) => {
    if (ex.code) {
      const verdict = readCode(ex.code, dish, text)
      if (verdict !== "unclear") return verdict === "match"
      // Unclear counts for everything on the member's own list and for every allergen. For the rules of a diet it also
      // counts when a menu could have shown it or can never show it; for the rest (honey, seeds…) only printed words do.
      return ex.strict || ALLERGENS.has(ex.code) || reported(ex.code) || UNREADABLE.has(ex.code)
    }
    if (ex.terms.some((term) => { const w = words(term); return w.length > 0 && w.every((x) => printed.has(x)) })) return true
    if (ex.terms.length === 0) return true
    if (!ex.strict) return false
    // Salmon is read as fish, almonds as tree nuts. Any other food a menu may simply not mention.
    const codes = Object.keys(WORDS).filter((code) => ex.terms.some((term) => WORDS[code].test(term)))
    return codes.length === 0 || codes.some((code) => readCode(code, dish, text) !== "clear")
  })
}

// ---- the member's list -----------------------------------------------------------------------------------------

const GENERIC = /^(fish|nuts?|beans?|cheese|spices?|oil|seeds?|crustaceans|mollusks|vegetables?|fruits?|game meat|poisson|fromage|huile|noix|graines?|epices?)$/
/** "Salmon, Atlantic, farmed, raw" → salmon; "Nuts, walnuts, english" → walnuts. */
export function foodTerms(names: (string | null | undefined)[]): string[] {
  return [...new Set(names.flatMap((name) => {
    const [head = "", second = ""] = plain(name ?? "").split(/[,(]/).map((s) => s.trim())
    return [GENERIC.test(head) && second ? second : head]
  }).filter((t) => words(t).length > 0))]
}

const DIET_WORDS: [RegExp, string[]][] = [
  [/\bvegan|vegetalien/, ["meat", "fish", "crustaceans", "molluscs", "egg", "milk"]],
  [/\bvegetari/, ["meat", "fish", "crustaceans", "molluscs"]],
  [/\bpesc[eao]t/, ["meat"]],
  [/\bgluten[ _-]?free|sans gluten/, ["gluten"]],
  [/\b(dairy|lactose)[ _-]?free|sans (lait|lactose)/, ["milk"]],
]

const isRow = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v)
const text = (v: unknown) => (typeof v === "string" && v ? v : null)

/**
 * What the member avoids: `member_menu_avoid()` (their clinic list with the rules of its diets written out, for the
 * signed-in member only) plus the way of eating on their profile. An empty array is believed: nothing is noted. Any
 * answer that is not a list of rows throws, so the scan is refused instead of read as "avoids nothing".
 */
export async function readExclusions(db: Db, dietaryPattern: string | null): Promise<Exclusion[]> {
  const rows = await must(db.rpc("member_menu_avoid"))
  if (!Array.isArray(rows) || !rows.every(isRow)) throw new Error("member_menu_avoid: unknown shape")
  const ruled = new Set(rows.flatMap((r) => (r.kind === "diet_rule" && r.rule !== "allow" && r.rule !== "limit" ? [r.diet_code] : [])))
  const list = rows.flatMap((r): Exclusion[] => {
    // `allow` never softens a warning (ghee on a dairy-free diet); `limit` is for the clinician only.
    if (r.kind === "diet_rule" && (r.rule === "allow" || r.rule === "limit")) return []
    // The diet itself: its rules follow. Without any, nothing says what it leaves out, so nothing can be recommended.
    if (r.kind === "diet" && ruled.has(r.diet_code)) return []
    const names = Array.isArray(r.food_names) ? r.food_names.map(text) : []
    return [{ code: text(r.attribute_code), terms: r.attribute_code ? [] : foodTerms(names), strict: r.kind !== "diet_rule" }]
  })
  const pattern = DIET_WORDS.find(([word]) => word.test(plain(dietaryPattern ?? "")))
  for (const code of pattern?.[1] ?? []) list.push({ code, terms: [], strict: false })
  return list
}
