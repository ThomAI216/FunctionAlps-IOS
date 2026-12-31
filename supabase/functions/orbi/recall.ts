// orbi — two acts that look back: `recap`, the cards of a stretch once more, and `memory`, what he knows of them, to see, to correct and to forget. Nothing is written here: the phone forgets and
// corrects, as the member, with an Undo. Both words and lists are code's; the model only says that they asked.
import { oneOf } from "../food-day/life.ts"
import { normalise } from "../nutrition-coach/guard.ts"
import { LOGS, type Pace } from "./calm.ts"
import { type Knowledge, knownParts, sentences, shownNotes } from "./contexts.ts"
import { type Act, type Input, type Raw } from "./input.ts"
import { noteText } from "./notes.ts"
import { changesMemory, heardIn, theirWords } from "./own.ts"
import { line, WORDS } from "./say.ts"
import { four } from "./tongues.ts"

/** "What did you write down?" */
const WRITTEN = four(/\b(?:qu'est-ce que (?:tu as|vous avez|t'as) (?:note|enregistre|ecrit)|(?:tu as|vous avez) note quoi|(?:recap\w*|resume)(?:[- ]moi)?(?: (?:ma|la|cette) (?:journee|conversation|matinee))?[ .!?]*$|what (?:did|have) you (?:write|written|noted?|logged?|saved?)(?: down)?|recap)\b/,
  /\b(?:was (?:hast du|haben sie) (?:\w+ )?(?:notiert|aufgeschrieben|gespeichert)|zusammenfassung|(?:che )?cosa (?:hai|ha) (?:annotato|scritto|segnato|salvato)|riepilog\w*|riassunto)\b/)
/** "What do you know about me?" */
const KNOWS = four(/\b(?:(?:que|qu'est-ce que|quoi) (?:sais-tu|savez-vous|tu sais|vous savez|retiens-tu|retenez-vous)|(?:tu sais|vous savez) quoi) .{0,12}(?:de|sur|a propos de) moi\b|\bwhat do you (?:know|remember) about me\b/,
  /\b(?:was (?:weisst du|weißt du|wissen sie) .{0,8}uber mich|(?:che )?cosa (?:sai|sa|ricordi|ricorda) (?:di|su) me)\b/)

const TITLE = { en: "What I wrote down", fr: "Ce que j'ai noté", de: "Was ich notiert habe", it: "Quello che ho annotato" }
const logged = (input: Input) => input.recent.filter((r) => LOGS.includes(r.type))

/** Three things or more, and the telling is over. The things of this very reply are added by the phone, which has their refs. */
export function recapAct(input: Input, acts: Act[], pace: Pace): Act | null {
  if (!input.knows) return null
  const all = logged(input).map((r) => r.ref), fresh = all.filter((r) => !input.recapped.includes(r)), now = acts.filter((a) => LOGS.includes(a.type) && !a.ref).length
  const wanted = acts.some((a) => a.type === "recap") || WRITTEN.test(normalise(input.text))
  if (wanted) return all.length + now > 0 ? { type: "recap", title: TITLE[input.lang], refs: all } : null
  return pace.over && fresh.length + now >= 3 ? { type: "recap", title: TITLE[input.lang], refs: fresh } : null
}
export const asksRecap = (text: string) => WRITTEN.test(normalise(text))
export const asksMemory = (text: string) => KNOWS.test(normalise(text))

const DOES = ["read", "forget", "correct"] as const
export function readMemory(a: Raw): Act | null {
  const what = oneOf(DOES, a.do) ?? "read", numbers = (Array.isArray(a.notes) ? a.notes : [a.notes ?? a.note]).map(Number).filter((n) => Number.isInteger(n) && n >= 1 && n <= 40)
  if (what === "forget") return a.all === true || numbers.length > 0 ? { type: "memory", do: what, numbers, ...(a.all === true ? { all: true } : {}) } : null
  if (what === "correct") return numbers.length === 1 && line(a.text, 200) ? { type: "memory", do: what, numbers, text: line(a.text, 200) } : null
  return { type: "memory", do: what }
}
/** Everything goes only when their words say everything. */
const ALL = four(/\b(?:tout|everything|all of it)\b/, /\b(?:alles|tutto)\b/)

export function memoryAct(act: Act, input: Input, known: Knowledge | null): { act: Act | null; say: string | null } {
  if (!known) return { act: null, say: WORDS.noMemory[input.lang] }
  const picked = (act.numbers as number[] ?? []).flatMap((n) => shownNotes(known)[n - 1] ?? [])
  // Nothing he knows of them goes because a model says so: their own words have to ask for it. A note is put right in their words only.
  if (act.do === "forget" && !changesMemory(input.text)) return { act: null, say: null }
  switch (act.do) {
    case "forget":
      if (act.all && ALL.test(normalise(input.text))) return { act: { type: "memory", do: "forget", all: true }, say: null }
      return picked.length > 0 ? { act: { type: "memory", do: "forget", items: picked.map(({ id, text }) => ({ id, text })) }, say: null } : { act: null, say: WORDS.notKnown[input.lang] }
    case "correct": {
      const text = noteText(act.text)
      return picked[0] && text && heardIn(text, `${theirWords(input)}\n${picked[0].text}`) ? { act: { type: "memory", do: "correct", id: picked[0].id, text, was: picked[0].text }, say: null } : { act: null, say: WORDS.notKnown[input.lang] }
    }
    default: {
      const parts = knownParts(known, input.lang, new Map(input.drinks.map((d) => [d.id, d.name])))
      return parts.length > 0 ? { act: { type: "memory", do: "read", parts }, say: WORDS.known[input.lang] } : { act: null, say: WORDS.knowsNothing[input.lang] }
    }
  }
}
/** For a build without the card: the notes in a sentence. */
export function memorySay(input: Input, known: Knowledge | null): string | null {
  if (!known) return WORDS.noMemory[input.lang]
  const said = [...known.notes().slice(0, 3).map((n) => n.text), ...sentences(known.of("week", known.periodOf("week"))?.facts ?? {}, input.lang).slice(0, 2)]
  return said.length > 0 ? `${WORDS.known[input.lang]} ${said.join(" · ")}` : WORDS.knowsNothing[input.lang]
}
