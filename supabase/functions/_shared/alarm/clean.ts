/**
 * Text as every guard and every signature sees it. One file for the page and the server: when the two cleaned a sentence differently, the
 * signature of the next request failed and the visitor was asked to reload. No import; api/lib/ask-guard.ts re-exports what it had here.
 */
/* Cyrillic and Greek letters that look like Latin ones: NFKC does not fold them (audit M4). */
const CONFUSABLE: Record<string, string> = {
  'а': 'a', 'в': 'b', 'е': 'e', 'ё': 'e', 'к': 'k', 'м': 'm', 'н': 'h', 'о': 'o', 'р': 'p', 'с': 'c', 'т': 't', 'у': 'y', 'х': 'x',
  'і': 'i', 'ї': 'i', 'ј': 'j', 'ѕ': 's', 'ԁ': 'd', 'ɡ': 'g', 'ӏ': 'l',
  'А': 'A', 'В': 'B', 'Е': 'E', 'К': 'K', 'М': 'M', 'Н': 'H', 'О': 'O', 'Р': 'P', 'С': 'C', 'Т': 'T', 'Х': 'X', 'І': 'I', 'Ј': 'J', 'Ѕ': 'S',
  'α': 'a', 'ε': 'e', 'ι': 'i', 'ο': 'o', 'ρ': 'p', 'τ': 't', 'υ': 'u', 'ν': 'v', 'κ': 'k',
  'Α': 'A', 'Β': 'B', 'Ε': 'E', 'Ζ': 'Z', 'Η': 'H', 'Ι': 'I', 'Κ': 'K', 'Μ': 'M', 'Ν': 'N', 'Ο': 'O', 'Ρ': 'P', 'Τ': 'T', 'Υ': 'Y', 'Χ': 'X',
}
const CONFUSABLE_RE = new RegExp(`[${Object.keys(CONFUSABLE).join('')}]`, 'g')
/** Invisible, format and control characters out (soft hyphen and zero-width joiners included). */
export function normalise(s: string): string {
  // twice: taking an invisible character away can bring a letter and its accent together, which then are one letter

  return s.normalize('NFKC').replace(/[\u0000-\u0008\u000B-\u001F\u007F-\u009F]|\p{Cf}/gu, '').normalize('NFKC').trim()
}
/** A sentence on "Try Orbi", before it is shown, sent, read or signed: the same on one line. Cleaning it twice changes nothing. */
export const oneLine = (s: string): string => normalise(s.replace(/[\s\u0085\u2028\u2029]+/g, ' ')).replace(/\s+/g, ' ')
/** What the filters look at: normalised, look-alike letters folded, curly apostrophes straight, so a filter cannot be
    walked around. Only for matching: the visitor's own words go to the model as normalise() leaves them. */
export function matchable(s: string): string {
  return normalise(s).replace(CONFUSABLE_RE, c => CONFUSABLE[c]).replace(/[’‘]/g, "'")
}
