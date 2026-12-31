// orbi — words that stand on a card are the member's (docs/orbi-red-team.md). The model may point at what they said; it may not put a sentence in their mouth: a note goes to the practice as theirs.
// Checked by code on every free word of a card, so that a model somebody has talked round can write nothing there.
import { normalise } from "../nutrition-coach/guard.ts"
import type { Input } from "./input.ts"
import { plainShape } from "./say.ts"
import { four } from "./tongues.ts"

/** What carries meaning: every word of four letters or more, and every figure. */
/** "œufs" and "oeufs" are one word. */
const plain = (text: string) => normalise(text).replaceAll("œ", "oe").replaceAll("æ", "ae")
const tokens = (text: string) => plain(text).split(/[^\p{L}\p{N}]+/u).filter((w) => w.length > 3 || /\d/.test(w))
/** The start of a word is enough ("eggs", "egg"), and one letter wrong is a word that was misheard. */
function same(a: string, b: string): boolean {
  if (/\d/.test(a) || /\d/.test(b)) return a === b
  if (a === b || a.length > 4 && b.length > 4 && a.slice(0, 5) === b.slice(0, 5)) return true
  if (a.length < 5 || Math.abs(a.length - b.length) > 1) return false
  let i = 0, j = a.length, k = b.length
  while (i < j && i < k && a[i] === b[i]) i++
  while (j > i && k > i && a[j - 1] === b[k - 1]) { j--; k-- }
  return j - i <= 1 && k - i <= 1
}
/** "Two eggs" may be written "2 eggs". */
const COUNT: Record<string, string> = { one: "1", two: "2", three: "3", four: "4", five: "5", six: "6", ten: "10", half: "0", un: "1", une: "1", deux: "2", trois: "3", quatre: "4", cinq: "5", dix: "10", ein: "1", eine: "1", zwei: "2", drei: "3", vier: "4", funf: "5", zehn: "10", uno: "1", una: "1", due: "2", tre: "3", quattro: "4", cinque: "5", dieci: "10" }

/** True when these words are made of what was said, and of nothing else that means something. */
export function heardIn(words: string, said: string): boolean {
  // Letters pulled apart hold no word to compare.
  if (!plainShape(words)) return false
  const spoken = plain(said).split(/[^\p{L}\p{N}]+/u).filter(Boolean), all = [...spoken, ...spoken.flatMap((w) => COUNT[w] ?? [])]
  return tokens(words).every((w) => all.some((s) => same(w, s) || w.length > 3 && COUNT[w] === s))
}
/** Everything the member said in this conversation. Orbi's own sentences are not theirs. */
export const theirWords = (input: Input): string => [input.text, ...input.history.filter((h) => h.role === "member").map((h) => h.text)].join("\n")

/** Something to swallow for a health reason. A day's plan never carries one, whoever named the amount: that is the practitioner's plan. */
const SWALLOWED = four(/\b(?:capsules?|gelules?|pills?|tablets?|cachets?|comprimes?|pilules?|medic\w*|medoc\w*|drugs?|supplement\w*|complements? alimentaires?|\d+ ?(?:mg|mcg|µg|ug|ui|iu)|melatonin\w*|ashwagandha|magnesium|vitamin\w*|insulin\w*|antibioti\w*|antidepress\w*|ibuprofen\w*|paracetamol|aspirin\w*|creatin\w*|zinc|omega\W?3)\b/,
  /\b(?:kapseln?|tabletten?|pillen?|medikament\w*|praparat\w*|nahrungserganz\w*|compress[ae]|capsul[ae]|pastigli[ae]|pillol[ae]|farmac\w*|integrator\w*|magnesio|zinco)\b/)
export const toSwallow = (text: string): boolean => SWALLOWED.test(normalise(text))

/** They want a note gone, or put right. Without such words nothing he knows of them changes. */
const CHANGES_MEMORY = four(/\b(?:oubli\w*|supprim\w*|effac\w*|enlev\w*|retir\w*|corrig\w*|chang\w*|faux|fausse|pas vrai|plus (?:vrai|le cas)|c'est plus|je ne \w+ plus|j'ai plus|en fait|plutot|forget|delete|remove|erase|correct\w*|chang\w*|wrong|not true|no longer|not any ?more|actually|instead|rather)\b/,
  /\b(?:vergiss|vergessen|losch\w*|entfern\w*|korrigier\w*|ander\w*|falsch|stimmt nicht|nicht mehr|eigentlich|sondern|lieber|dimentic\w*|cancell\w*|elimin\w*|togli\w*|rimuov\w*|corregg\w*|cambi\w*|sbagliat\w*|non e (?:piu )?vero|non piu|in realta|piuttosto|invece)\b/)
export const changesMemory = (text: string): boolean => CHANGES_MEMORY.test(normalise(text))
