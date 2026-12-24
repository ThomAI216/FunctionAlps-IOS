// orbi — THE RULE (the owner, 2026-12-24): everything happens inside Orbi. A page is opened only for somebody who asks to see it, never in the place of an act, and no
// sentence sends them to one. An action of the bank is offered only to somebody who wants a habit. The model is told; this is where it is made sure.
import { normalise } from "../nutrition-coach/guard.ts"
import type { Act, Input } from "./input.ts"
import { readMind } from "./explore.ts"
import { guessShopping } from "./list.ts"

/** Pages about something Orbi does himself. The others (settings, documents, results, the care plan…) have nothing to do in their place. */
const HAS_AN_ACT = ["day", "food", "pantry", "recipes", "workouts", "actions", "supplements"]
const SHOW = /\b(ouvr\w*|montre\w*|affiche\w*|voir|page|onglet|ecran|emmene\w*|va (?:sur|dans|a)|aller (?:sur|dans|a)|ou (?:est|sont|se trouve\w*)|open|show|see|go to|take me|bring me|where (?:is|are|can i find)|screen|tab)\b/
const HABIT = /\b(habitudes?|habits?|routines?|rituels?|rituals?|tous les (?:jours|matins|soirs)|chaque (?:jour|matin|soir)|every (?:day|morning|evening|night)|daily|petite? (?:action|chose|pas)|small (?:thing|step|action)|something small|mon plan d'action|actions?|(?:je (?:veux|voudrais)|j'aimerais|j'ai envie d'|i(?: want|'d like| would like) to|help me|aide[z-]*(?: ?moi| m')|comment|how (?:can|do) i)\b.{0,40}\b(?:etre|devenir|mieux|plus|moins|reduire|arreter|m'y mettre|be|become|better|more|less|stop|start|reduce))\b/
/** "Ouvrez la page des courses pour le faire", "you can add it on the groceries page". */
const SENDS_AWAY = /\b(ouvr\w*|open|allez|rendez-vous|va|go|tap|touche\w*|head)\b.{0,40}\b(pages?|onglet|ecran|section|screen|tab)\b|\b(sur|dans|on|in) (?:la|votre|the|your) (?:page|section|tab)\b/

export const asksToSee = (text: string) => SHOW.test(normalise(text))
export const wantsAHabit = (text: string) => HABIT.test(normalise(text))
export const sendsAway = (said: string) => SENDS_AWAY.test(normalise(said))

/** What stays of the acts, with the act a page or an unrelated action stood for in its place. */
export function inside(acts: Act[], input: Input, now: { date: string; minute: number }): Act[] {
  const shopping = guessShopping(input.text, now), told = acts.some((a) => ["shopping", "groceries", "spent", "discomfort"].includes(a.type))
  // Their groceries are shown here, never on their page.
  const kept = acts.map((a): Act => (a.type === "open" && a.page === "groceries" ? shopping ?? { type: "shopping", do: "read" } : a)).filter((a) => {
    if (a.type === "open") return asksToSee(input.text) || !HAS_AN_ACT.includes(String(a.page))
    if (a.type === "suggest_actions") return shopping === null && (wantsAHabit(input.text) || readMind(input).topic !== null)
    return true
  })
  // They speak of shopping and nothing was made of it: the list is.
  if (shopping && !told && !kept.some((a) => ["open", "shopping", "pantry", "kitchen", "recipes", "checkin", "meal", "question", "message", "plan", "day_change"].includes(a.type))) return [...kept, shopping]
  const gone = acts.filter((a) => a.type === "open" && !kept.includes(a))
  if (kept.length === 0 && gone.some((a) => a.page === "recipes" || a.page === "food")) return [{ type: "kitchen" }]
  return kept
}
