// orbi — calm while they tell (the owner, 2026-12-24: "in the morning, or while the person is talking, he should not throw things out"). Somebody who tells their day is written
// down and listened to: no offer, one short line. An offer needs a request, or the end of the telling, and then it is one.
import { normalise } from "../nutrition-coach/guard.ts"
import type { Act } from "./input.ts"
import { four } from "./tongues.ts"

/** What is written down. */
export const LOGS = ["meal", "drink", "workout", "workout_log", "moment", "checkin", "supplement", "action", "note", "pantry", "spent", "meal_fix"]
const OFFERS = ["play", "tips", "suggest_actions", "show_workouts", "show_exercises", "show_articles", "recipes", "kitchen", "cook", "photo", "open"]

/** They want something of him, not only to tell. A voice puts no question mark, so the words count. */
const ASKS = four(
  /\?|\b(?:please|s'il (?:te|vous) plait|stp|svp|je veux|il me faut|regarde\w*|i want|look at|peux[- ]tu|pouvez[- ]vous|tu peux|vous pouvez|donne\w*|proposes?|proposez|trouve[- ]|trouvez|montre\w*|conseil\w*|aide[- ]|aidez|fais[- ]moi|faites[- ]moi|lance\w*|cherche[- ]|j'aimerais|je voudrais|j'ai besoin|j'ai envie|qu'est-ce que|que (?:puis-je|dois-je|faire|manger)|quoi (?:faire|manger)|combien|comment (?:je|faire|puis)|dis[- ]moi|une idee|can you|could you|would you|give me|find me|show me|suggest|recommend|help me|make me|start (?:a|the|my)|i'd like|i would like|i need|what (?:should|can|could|do|is|did)|how (?:much|many|do|can|should)|tell me|any ideas?)\b/,
  /\b(?:bitte|ich will|schau\w*|voglio|guarda\w*|per favore|per piacere|kannst du|konnen sie|konntest du|konnten sie|gib mir|geben sie|zeig\w*|such\w* mir|finde mir|schlag\w* .{0,12}vor|empfiehl|empfehlen|hilf mir|helfen sie|mach mir|machen sie mir|ich mochte|ich hatte gern\w*|ich brauche|was (?:soll|kann|konnte|esse|mache|hast|haben)|wie (?:viel|kann|soll)|sag mir|eine idee|puoi|puo|potresti|potrebbe|dammi|mi dia|mostra\w*|trovami|mi trovi|consigli\w*|aiutami|mi aiuti|fammi|mi faccia|vorrei|ho bisogno|cosa (?:posso|devo|mangio|faccio|hai|ha)|quant[oaie]|come (?:posso|faccio)|dimmi|mi dica|un'idea)\b/)
/** "That's all": the telling is over. */
const ENOUGH = four(/\b(?:c'est tout|voila(?: voila)?(?: pour (?:ce matin|aujourd'hui|l'instant))?[ .!]*$|j'ai fini|that's (?:all|it)|that is all|i'm done|nothing else)\b|\bvoila[ .!]*$/, /\b(?:das war'?s|das ist alles|mehr nicht|ich bin fertig|e tutto|ecco tutto|basta cosi|ho finito|nient'altro)\b/)
/** "I can also …", "if you like": a list of what he could do is no answer to a day that was told. */
const PROMISES = four(
  /\b(?:je peux (?:aussi|vous|te|egalement)|voulez-vous que|si vous (?:voulez|le souhaitez|souhaitez)|n'hesitez pas|dites-moi si|i can (?:also|help|suggest|give|show)|would you like me|if you(?:'d)? (?:like|want)|let me know|feel free)\b/,
  /\b(?:ich kann (?:ihnen|auch|gern\w*)|mochten sie,? dass|wenn sie (?:wollen|mochten)|sagen sie (?:mir )?bescheid|posso (?:anche|aiutar\w*|proporl\w*|suggerir\w*)|vuole che|se vuole|mi faccia sapere)\b/)

export const asksForSomething = (text: string) => ASKS.test(normalise(text))
export const isEnough = (text: string) => ENOUGH.test(normalise(text))

export type Pace = {
  /** They tell and ask for nothing. */
  telling: boolean
  /** They said it is all. */
  over: boolean
}
export const paceOf = (text: string, acts: Act[]): Pace => ({ telling: acts.some((a) => LOGS.includes(a.type)) && !asksForSomething(text), over: isEnough(text) })

/** Nothing is offered to somebody who is telling. */
export const quiet = (acts: Act[], pace: Pace): Act[] => (pace.telling && !pace.over ? acts.filter((a) => !OFFERS.includes(a.type)) : acts)

/** Neither asked for nor telling: one thing at most, the first. */
export function oneOffer(acts: Act[]): Act[] {
  let room = 1
  return acts.flatMap((a) => (!OFFERS.includes(a.type) ? [a] : room-- > 0 ? [["suggest_actions", "tips", "show_articles", "show_workouts"].includes(a.type) ? { ...a, ids: (a.ids as string[]).slice(0, 1) } : a] : []))
}
export const isOffer = (a: Act) => OFFERS.includes(a.type)

/** One short human line, without what he could also do. Null = nothing of it stays. */
export function shortSay(say: string | null, pace: Pace): string | null {
  if (!say) return null
  const sentences = say.split(/(?<=[.!?…])\s+/).filter((s) => !PROMISES.test(normalise(s)))
  if (!pace.telling) return sentences.join(" ") || null
  return sentences.find((s) => !s.trim().endsWith("?")) ?? null
}
