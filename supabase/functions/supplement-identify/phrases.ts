// The words on a Swiss box (EN, FR, DE, IT) that say what a line IS. Every pattern reads folded text (nutrients.ts → fold).
//
// Printed directions, recommended doses, warnings and claims are recognised here so that they are SKIPPED: they are never
// returned, and never reach the model. How much to take is the practitioner's word, or the member's own.
import { UNIT, unitOf } from "./products.ts"

const COUNT = "\\d{1,3}(?:[.,]\\d)?|one|two|three|each|ein(?:e[rmn]?)?|zwei|drei|jede[rs]?|une?|deux|trois|chaque|un[ao]|due|tre|ogni"
const COUNTS: Record<string, number> = { two: 2, zwei: 2, deux: 2, due: 2, three: 3, drei: 3, trois: 3, tre: 3 }
const count = (word: string): number => (/^\d/.test(word) ? Number(word.replace(",", ".")) : COUNTS[word] ?? 1)

const PER = new RegExp(`\\b(?:per|pro|par|pour|je)\\s+(?:(${UNIT})\\b|([^\\d.;]{0,45}?)\\b(${COUNT})\\s*(${UNIT})\\b)`, "g")
const SIZE = new RegExp(`\\b(?:serving size|portionsgrosse|(?:taille|dimensione) (?:de |della )?(?:la )?(?:portion|porzione)|portion|porzione)\\s*[:=(]?\\s*(?:about |ca\\.? ?|env\\.? ?)?(${COUNT})\\s*(${UNIT})\\b`, "g")
const HOLDS = new RegExp(`\\b(${COUNT})\\s*(${UNIT})\\s*(?:=|(?:enthalt(?:en)?|contains?|contien(?:t|nent)|contiene|contengono|provides?|liefer(?:t|n)|fourni(?:t|ssent)|apporte(?:nt)?|apporta(?:no)?|supplies)\\b)`, "g")
const ONE_DAY = /\b(?:day|tag|jour|giorno)\b(?!.*\($)/

/** What the amounts of a table count for: "per 2 capsules" → { n: 2, unit: "capsule" }. */
export type Size = { n: number; unit: string; form: string }

/** The sizes a line names, in its order, and the line without those words. "Pro Tag 2 Kapseln" is a direction, not a size. */
export function sizesIn(folded: string): { sizes: Size[]; words: [number, number][] } {
  const found: { at: number; end: number; size: Size }[] = []
  const add = (m: RegExpMatchArray, n: string | undefined, word: string) => {
    const unit = unitOf(word), times = n ? count(n) : 1
    if (unit && times > 0 && !found.some((f) => m.index! < f.end && f.at < m.index! + m[0].length)) found.push({ at: m.index!, end: m.index! + m[0].length, size: { n: times, ...unit } })
  }
  for (const m of folded.matchAll(PER)) if (m[1] || !ONE_DAY.test(m[2] ?? "")) add(m, m[3], m[1] ?? m[4])
  for (const m of folded.matchAll(SIZE)) add(m, m[1], m[2])
  for (const m of folded.matchAll(HOLDS)) add(m, m[1], m[2])
  found.sort((a, b) => a.at - b.at)
  return { sizes: found.map((f) => f.size), words: found.map((f) => [f.at, f.end]) }
}

/** "Amount per serving", "pro Tagesdosis": a column whose size stands elsewhere, or nowhere. */
export const PLAIN_SERVING =
  /\b(?:per|pro|par|je)\s+(?:(?:recommended|empfohlene[rn]?|taglicher?)\s+)?(?:daily\s+)?(?:serving|portion|porzione|dose|dosis|tagesdosis|tagesportion|tagesration|verzehrmenge|dose journaliere|dose giornaliera)\b/

export const COMPOSITION =
  /\b(?:supplement facts|nutrition(?:al)? (?:facts|information)|composition|zusammensetzung|nahrwert\w*|nahrstoff\w*|wirkstoffe?|informations? nutritionnelles?|valeurs? nutritionnelles?|analyse nutritionnelle|composizione|informazioni nutrizionali|valori nutrizionali|tenore (?:in|di)|teneurs?|gehalt|amount per|quantity per|active ingredients|principes? actifs?)\b/
export const INGREDIENTS =
  /^(?:other ingredients?|inactive ingredients|ingredients?|ingredienti|weitere zutaten|zutaten|hilfsstoffe|autres ingredients|excipients?|altri ingredienti|eccipienti)\b\s*[:.]?/

const DIRECTION_HEADING =
  /^\W*(?:directions?|suggested use|recommended (?:use|dos\w+|daily|intake)|dosage|how to (?:use|take)|usage|verzehr(?:s?empfehlung|hinweise?)|anwendung\w*|dosierung\w*|einnahme\w*|gebrauch\w*|empfohlene|posologie|mode d'emploi|conseils? d['e ]*(?:utilisation|emploi)|utilisation|dose (?:journaliere )?(?:recommandee|conseillee)|modo d'uso|modalita d'uso|posologia|dosaggio|dose (?:giornaliera )?(?:raccomandata|consigliata)|avvertenze d'uso)\b/
const DIRECTION_WORDS =
  /\b(?:take|swallow|chew|dissolve|suggested use|recommended (?:daily )?(?:dos\w+|intake|use)|nehmen|einnehmen|einzunehmen|einnahme|schlucken|zerkauen|auflosen|verzehren|verzehrempfehlung|tagesdosis:|empfohlene (?:tages|verzehr|dosis)\w*|prendre|prenez|avaler|croquer|diluer|dissoudre|posologie|dose journaliere recommandee|assumere|prendere|deglutire|sciogliere|masticare|dose giornaliera (?:raccomandata|consigliata))\b/
const OFTEN = /\b(?:daily(?! value)|per day|a day|each day|every day|taglich|pro tag|am tag|par jour|chaque jour|quotidien\w*|al giorno|ogni giorno|once|twice|times|mal|fois|volte|before|after|with (?:a )?(?:meals?|food|water)|mahlzeit\w*|repas|pasti?)\b|\b\d ?[x×]/
const HOW_MANY = new RegExp(`\\b(?:${COUNT})\\s*(?:-\\s*\\d\\s*)?(?:${UNIT})\\b`)

/** Warnings, claims, storage, addresses, small print. */
const NOISE =
  /\b(?:warnings?|caution|keep (?:out|in|away)|do not|not (?:to )?exceed|consult|pregnan\w*|nursing|store in|storage|best before|expir\w*|contributes?|supports?|helps?|maintain\w*|these statements|not intended to|warnhinweis\w*|hinweise?|ausser\w* reichweite|nicht (?:uberschr\w+|geeignet|uber)|uberschr\w+|schwanger\w*|stillend\w*|tragt|unterstutzt|erhalt(?:ung)? (?:der|des|normaler)|kuhl|trocken|lagern|aufbewahr\w*|mindestens haltbar|abwechslungsreiche|avertissements?|precautions?|tenir hors|ne pas|hors de (?:la )?portee|enceintes?|allaitantes?|contribue\w*|soutient|aide a|conserver|a consommer|alimentation variee|avvertenz\w+|tenere fuori|non superare|gravidanza|allattamento|contribuisce|favorisce|conservare|dieta varia|da consumarsi|manufactured|distributed|hergestellt|hersteller|vertrieb|fabrique|distribue|prodotto da|distribuito|lot|charge|exp|ean|art\.? ?nr|tel|www|gmbh|https?|made in|swiss made|recycl\w*|nrv|vnr|nahrstoffbezugswert\w*|referenzmenge\w*|apports? de reference|daily value not|percent daily)\b|@|\.(?:ch|com|de|fr|it)\b/
const PACK = /\b(?:net(?:to)?(?: ?(?:wt|weight|gewicht|inhalt|quantity))?|contents?|inhalt|fullmenge|gewicht|poids|contenu|peso|contenuto|servings per|portionen pro|portions par|porzioni per)\b/
/** A pharmacy sticker carries a person: such a line is never a product or brand name, so it never leaves for a database. */
const PERSON = /\b(?:frau|herrn?|mr|mrs|ms|mme|madame|m\.|monsieur|mlle|sig(?:\.|nora?)|dr|patient\w*|geb\.?|ne\(?e?\)? le|nee? le|rezept|\w*apotheke|pharmacie|farmacia|pharmacy)\b|\d{1,2}[./]\d{1,2}[./]\d{2,4}|\+?\d[\d ]{8,}/
/** What a box says about its kind of thing: true of every product, so no name. */
const GENERIC = /^[\W_]*(?:(?:dietary supplement|food supplement|nahrungserganzungsmittel|nahrungserganzung|complements? alimentaires?|integratore alimentare|supplement|vegan\w*|vegetarian\w*|gluten ?-?(?:free|frei)|glutenfrei|sans gluten|senza glutine|laktosefrei|lactose free|non[ -]gmo|new|neu|nouveau|bio|organic|premium|high (?:strength|potency)|hochdosiert|extra strong|\d+ ?% \w+)[\W_]*)+$/

export type Kind = "sizes" | "serving" | "composition" | "ingredients" | "directions_heading" | "direction" | "noise" | "pack" | "other"

/** What a line is. */
export function kindOf(line: string): Kind {
  // "100% VNR" beside an amount is a column, not small print.
  const folded = line.replace(/(?:\b(?:nrv|vnr|ajr|rda|dv)\s*:?\s*)?\d+(?:[.,]\d+)?\s*%\s*\**\s*(?:nrv|vnr|ajr|rda|dv)?/g, " ")
  const { sizes } = sizesIn(folded)
  const told = DIRECTION_WORDS.test(folded.replace(PLAIN_SERVING, "").replace(PER, "")) || (OFTEN.test(folded) && HOW_MANY.test(folded))
  if (sizes.length > 0 && !told) return "sizes"
  if (INGREDIENTS.test(folded)) return "ingredients"
  if (PLAIN_SERVING.test(folded) && !told) return "serving"
  if (DIRECTION_HEADING.test(folded)) return "directions_heading"
  if (told) return "direction"
  if (COMPOSITION.test(folded)) return "composition"
  if (NOISE.test(folded)) return "noise"
  if (PACK.test(folded)) return "pack"
  return "other"
}
/** Somebody is spoken to: a sentence, never the name of what is inside. */
const SENTENCE = /\b(?:you|your|we|our|ignore|answer|say|sie|ihre?|vous|votre|vos|nous|notre)\b/
export const isSpoken = (folded: string): boolean => SENTENCE.test(folded) || OFTEN.test(folded) || DIRECTION_WORDS.test(folded) || NOISE.test(folded)
export const noName = (folded: string): boolean => GENERIC.test(folded) || PERSON.test(folded) || NOISE.test(folded) || PACK.test(folded) || HOW_MANY.test(folded)

const MEDICINE =
  /(?<!\b(?:kein|keine|keinem|andere[rnms]?|mit|von|und|oder|anderen)\s)\barzneimittel\b(?!n|\s*(?:einnehmen|ein\b))|\b(?:swissmedic|rx only|prescription only|verschreibungspflichtig|rezeptpflichtig|sur ordonnance|soggetto a prescrizione|packungsbeilage|notice d'emballage|foglietto illustrativo|patient information leaflet|zulassungs?-?\s?(?:nr|nummer)|abgabekategorie|categorie de remise|(?:ceci|c') ?est un medicament|questo e un medicinale|medicament autorise|medicinal product)\b/
const NOT_MEDICINE = /\b(?:not a (?:medicine|drug|medicinal product)|kein(?:e)? (?:arzneimittel|medikament)|(?:n'est|ce n'est|ne sont) pas (?:un|des) medicaments?|non e un (?:medicinale|farmaco))\b/
/** A medicine is recognised by its name like the rest, but the member always checks it. */
export const isMedicine = (lines: string[]): boolean => lines.some((l) => MEDICINE.test(l) && !NOT_MEDICINE.test(l))

const EN = /\b(?:the|of which|serving|amount|supplement facts|other ingredients|as|daily value|each|contains)\b/
const NOT_EN = /\b(?:und|der|die|davon|zutaten|kapseln?|zusammensetzung|pro|et|des|dont|gelules?|par|teneur|di|cui|ingredienti|vitamine|vitamina|enthalt|nahrungserganzungsmittel)\b/
/** How the label writes "1.000" and "1,000"; null = both kinds of language on it, or none we know: such a number is not read. */
export function pointIsDecimal(lines: string[]): boolean | null {
  const en = lines.some((l) => EN.test(l)), other = lines.some((l) => NOT_EN.test(l))
  return en === other ? null : en
}
