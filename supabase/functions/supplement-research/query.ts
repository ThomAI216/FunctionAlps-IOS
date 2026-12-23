// What leaves for the web search: a product name, a brand, a barcode, a language. Nothing that could be about a person.
import { lang } from "../food-day/ai.ts"
import { fold } from "../supplement-identify/nutrients.ts"
import { isBarcode } from "../supplement-identify/open.ts"
import { clean, fullName } from "../supplement-identify/products.ts"

export const LIMITS = { bodyChars: 2_000, name: 120, brand: 80, words: 12 }

export type Asked = { name?: string; brand?: string; barcode?: string; locale: "en" | "fr" }

const EMAIL = /\S*@\S*/g
const LINK = /\b(?:https?:\/\/|www\.)\S*/gi
/** Seven digits or more, however they are grouped: a phone, an insurance or an order number. */
const LONG_NUMBER = /\+?\(?\d(?:[\s().\/-]{0,2}\d){6,}/g
const DATE = /\b\d{1,2}[./-]\d{1,2}[./-]\d{2,4}\b/g
/** "… for my sleep", "… pour ma mère": what it is for is nobody's business but theirs. */
const FOR_WHOM = /\s(?:for|against|because of|pour|contre|a cause de|für|fuer|gegen|wegen|per|contro)\s+(?:my|our|me|mon|ma|mes|notre|nos|moi|mein\p{L}*|unser\p{L}*|mich|il mio|la mia|mio|mia|me)(?![\p{L}\d]).*$/iu
/** Somebody is talking: never the name of a product. */
const TALK =
  /(?:^|\s)(?:i (?:am|have|take|took|need|want|feel|use|was)|i'm|i've|my (?:doctor|wife|husband|son|daughter|mother|father|name)|(?:s?he|elle|il) (?:is|has|takes|est|a|prend)|je|j'ai|moi|mon (?:medecin|mari|fils|pere)|ma (?:femme|fille|mere)|ich|mein(?:e[nmr]?)? (?:arzt|arztin|frau|mann|sohn|tochter|mutter|vater)|wir|prendo|please|bitte|s'il vous plait|because|parce que|weil)(?:\s|$)/
/** The words before a person's name, on a pharmacy sticker. "Dr." is a brand as often as not. */
const PERSON = /\b(?:frau|herrn?|mr|mrs|ms|mme|madame|monsieur|mlle|signora?|patient\w*|geb|rezept)\b/

/** One field without what does not belong in it; nothing at all when it reads like a sentence. */
export function cleanName(value: unknown, most: number): string | undefined {
  const text = clean(value, 400)?.replace(LINK, " ").replace(EMAIL, " ").replace(DATE, " ").replace(LONG_NUMBER, " ").replace(FOR_WHOM, "").replace(/\s+/g, " ").trim()
  if (!text || !/\p{L}{2}/u.test(text)) return undefined
  const folded = fold(text)
  if (text.split(" ").length > LIMITS.words || /[!?]|[.;:]\s+\p{L}+(?:\s+\p{L}+){2}/u.test(text) || TALK.test(folded) || PERSON.test(folded)) return undefined
  return text.slice(0, most).trim()
}

/** null = nothing to look for. */
export function readAsked(body: unknown): Asked | null {
  if (!body || typeof body !== "object" || Array.isArray(body)) return null
  const b = body as Record<string, unknown>
  const code = typeof b.barcode === "string" ? b.barcode.trim() : ""
  const typed = typeof b.query === "string" ? b.query.replace(/\s/g, "") : ""
  const barcode = /^\d{8,14}$/.test(code) ? code : isBarcode(typed) ? typed : undefined
  const name = cleanName(b.query, LIMITS.name), brand = cleanName(b.brand, LIMITS.brand)
  // A brand alone is a shelf, not a product.
  return name || barcode ? { ...(name ? { name } : {}), ...(brand ? { brand } : {}), ...(barcode ? { barcode } : {}), locale: lang(b.locale) } : null
}

/** One product, one key, so that it is searched and paid for once: its code, else brand and name without case or accents. */
export const keyOf = (asked: Asked): string =>
  asked.barcode ? asked.barcode.replace(/^0+/, "").padStart(13, "0") : fold(fullName(asked)).replace(/[^a-z0-9]+/g, " ").trim().slice(0, 200)
