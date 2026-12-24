// orbi — what makes him curious (the owner, 2026-12-24: "if I say 'oh la la, I slept badly', he must look into it"). A closed table: what was said or logged → one question about
// habits and circumstances, two at most, never one whose answer is known, never a symptom, never a cause said as a fact. They go on: it is dropped, and not asked again that day.
import { normalise } from "../nutrition-coach/guard.ts"
import type { Act, Ask, Input, Raw } from "./input.ts"
import { isObject } from "./input.ts"
import { four, type Speech } from "./tongues.ts"

export const TRIGGERS = ["slept_badly", "stressed", "tired", "low_mood", "skipped_meal", "hard_workout", "action_missed"] as const
export type Trigger = typeof TRIGGERS[number]
export const MOST_FOLLOW_UPS = 2
/** Ends it, without a call. */
export const SKIP = "skip"

const SAID: [Trigger, RegExp][] = [
  ["slept_badly", four(/\b(?:(?:tres |super |vraiment )?mal dormi|dormi (?:tres |super )?mal|(?:mauvaise|sale|courte|horrible) nuit|peu dormi|pas (?:bien |beaucoup |assez )?dormi|slept (?:really |very |so )?(?:badly|poorly|terribly)|(?:bad|terrible|awful|rough|short) night|(?:didn't|did not|hardly|barely) (?:really )?sle(?:ep|pt)(?: (?:well|much))?)\b/,
    /\b(?:schlecht geschlafen|(?:kaum|wenig|nicht (?:gut|viel)) geschlafen|(?:schlechte|kurze|schlimme|furchtbare) nacht|dormito (?:molto |davvero )?(?:male|poco)|(?:brutta|pessima) (?:notte|nottata)|non ho dormito)\b/)],
  ["low_mood", four(/\b(?:le moral (?:est )?(?:bas|a zero|dans les chaussettes)|pas le moral|un peu triste|suis triste|cafard|deprimante|feel(?:ing)? (?:a (?:bit|little) |really |so |very |pretty )?(?:down|low|sad|blue)|in a bad mood|de mauvaise humeur)\b/, /\b(?:bin traurig|schlecht drauf|schlechte laune|niedergeschlagen|sono triste|giu di morale|di cattivo umore|di malumore)\b/)],
  ["stressed", four(/\b(?:stress\w*|tendue?s?|sous pression|under pressure|overwhelmed|debordee?|a bout)\b/, /\b(?:gestresst\w*|stressig\w*|unter druck|uberfordert|stressat[oa]|stressante|sotto pressione|tes[oa])\b/)],
  ["tired", four(/\b(?:fatiguee?s?|creve\w*|epuisee?s?|tired|exhausted|knackered|coup de (?:barre|mou))\b/, /\b(?:mude|erschopft|kaputt|stanc[oa]|stanchissim[oa]|esaust[oa])\b/)],
  ["skipped_meal", four(/\b(?:saute (?:le |mon |un )?(?:repas|petit[- ]dejeuner|dejeuner|diner)|(?:pas|rien) (?:eu le temps de |mange (?:a midi|ce matin|depuis))|skipped (?:breakfast|lunch|dinner|a meal)|no time (?:to eat|for lunch)|(?:didn't|did not) (?:eat|have) (?:breakfast|lunch|dinner))\b/,
    /\b(?:(?:fruhstuck|mittagessen|abendessen) (?:ausgelassen|ausfallen lassen)|keine zeit (?:zum essen|fur mittag\w*)|nichts zu mittag gegessen|saltato (?:il |la )?(?:pranzo|cena|colazione|pasto)|non ho (?:pranzato|cenato|fatto colazione))\b/)],
]
/** Asked for by the same words, but as a question ("why am I tired?"): an answer, no question back. */
const WHY = four(/\b(?:pourquoi|why)\b/, /\b(?:warum|wieso|perche)\b/)

/** "But I'm fine": nothing to look into. */
const FINE = four(/\b(?:mais (?:ca|je) va\w*(?: bien)?|but (?:i'm|it's|i am|all) (?:fine|ok(?:ay)?|good))\b/, /\b(?:aber (?:es geht|alles gut|mir geht'?s gut)|ma (?:va|sto) bene)\b/)

const low = (act: Act, path: RegExp, at: (index: number) => boolean) => act.type === "checkin" && ((act.sliders as { path: string; index: number }[]) ?? []).some((s) => path.test(s.path) && at(s.index))
/** What was said first, then what was written down. */
export function triggerOf(text: string, acts: Act[], missed: string | null = null): Trigger | null {
  const t = normalise(text)
  if (WHY.test(t) || FINE.test(t) || acts.some((a) => a.type === "discomfort")) return null
  const said = SAID.find(([, rx]) => rx.test(t))?.[0]
  if (said) return said
  if (acts.some((a) => low(a, /^sleep\./, (i) => i <= 1))) return "slept_badly"
  if (acts.some((a) => low(a, /mood/, (i) => i === 0))) return "low_mood"
  if (acts.some((a) => (a.type === "workout" || a.type === "workout_log") && a.effort === "hard" && typeof a.minutes === "number" && a.minutes >= 60)) return "hard_workout"
  return missed ? "action_missed" : null
}

/** What is known already, so that it is not asked: from the day read by code. */
export type Known = { last_coffee?: string; last_meal?: string; bed?: string }
type Words = Record<Speech, string>
const w = (en: string, fr: string, de: string, it: string): Words => ({ en, fr, de, it })
type Question = { text: Words; choices: [string, Words, ((k: Known) => boolean)?][]; settled?: (k: Known) => boolean }

const TABLE: Record<Trigger, Question[]> = {
  slept_badly: [
    { text: w("Oh no. What was different last night?", "Aïe. Qu'est-ce qui était différent hier soir ?", "Oje. Was war gestern Abend anders?", "Che peccato. Cosa c'era di diverso ieri sera?"), choices: [
      ["screen", w("A screen late", "Un écran tard", "Spät am Bildschirm", "Schermo fino a tardi")], ["late_meal", w("A late dinner", "Un dîner tard", "Spät gegessen", "Cena tardi"), (k) => !k.last_meal || k.last_meal >= "20:30"],
      ["coffee", w("Coffee in the afternoon", "Un café l'après-midi", "Kaffee am Nachmittag", "Un caffè nel pomeriggio"), (k) => !k.last_coffee || k.last_coffee >= "14:00"], ["head", w("A full head", "La tête pleine", "Den Kopf voll", "La testa piena")]] },
    { text: w("Around what time did you go to bed?", "Vous vous êtes couché vers quelle heure ?", "Wann sind Sie etwa ins Bett gegangen?", "Verso che ora è andato a letto?"), settled: (k) => !!k.bed, choices: [
      ["early", w("Before 11 pm", "Avant 23 h", "Vor 23 Uhr", "Prima delle 23")], ["midnight", w("Around midnight", "Vers minuit", "Gegen Mitternacht", "Verso mezzanotte")], ["late", w("Later", "Plus tard", "Später", "Più tardi")]] }],
  stressed: [
    { text: w("What weighs the most today?", "Qu'est-ce qui pèse le plus aujourd'hui ?", "Was wiegt heute am schwersten?", "Cosa pesa di più oggi?"), choices: [["work", w("Work", "Le travail", "Die Arbeit", "Il lavoro")], ["home", w("Things at home", "La maison", "Zu Hause", "La casa")], ["all", w("Everything at once", "Tout à la fois", "Alles zusammen", "Tutto insieme")]] },
    { text: w("What usually does you good on such a day?", "Qu'est-ce qui vous fait du bien, d'habitude, un jour comme ça ?", "Was tut Ihnen an so einem Tag sonst gut?", "Cosa le fa bene, di solito, in un giorno così?"), choices: [["walk", w("Going out", "Sortir marcher", "Rausgehen", "Uscire a camminare")], ["calm", w("A quiet moment", "Un moment calme", "Ein ruhiger Moment", "Un momento di calma")], ["people", w("Seeing somebody", "Voir quelqu'un", "Jemanden sehen", "Vedere qualcuno")]] }],
  tired: [
    { text: w("All day, or just now?", "Toute la journée, ou juste là ?", "Den ganzen Tag oder gerade jetzt?", "Tutto il giorno, o proprio adesso?"), choices: [["day", w("All day", "Toute la journée", "Den ganzen Tag", "Tutto il giorno")], ["now", w("Just now", "Juste là", "Gerade jetzt", "Proprio adesso")]] },
    { text: w("Did you get a real break today?", "Vous avez pu faire une vraie pause aujourd'hui ?", "Hatten Sie heute eine richtige Pause?", "Ha potuto fare una vera pausa oggi?"), choices: [["yes", w("Yes", "Oui", "Ja", "Sì")], ["short", w("A short one", "Une petite", "Eine kurze", "Una breve")], ["no", w("Not yet", "Pas encore", "Noch nicht", "Non ancora")]] }],
  low_mood: [{ text: w("What would do you good just now?", "Qu'est-ce qui vous ferait du bien, là ?", "Was würde Ihnen jetzt guttun?", "Cosa le farebbe bene adesso?"), choices: [["air", w("Some air", "Prendre l'air", "Frische Luft", "Un po' d'aria")], ["people", w("Seeing somebody", "Voir quelqu'un", "Jemanden sehen", "Vedere qualcuno")], ["calm", w("Some quiet", "Du calme", "Etwas Ruhe", "Un po' di calma")]] }],
  skipped_meal: [{ text: w("No time, or not hungry?", "Pas le temps, ou pas faim ?", "Keine Zeit oder keinen Hunger?", "Niente tempo, o niente fame?"), choices: [["time", w("No time", "Pas le temps", "Keine Zeit", "Niente tempo")], ["hunger", w("Not hungry", "Pas faim", "Keinen Hunger", "Niente fame")], ["later", w("I'll eat later", "Je mange plus tard", "Ich esse später", "Mangio più tardi")]] }],
  hard_workout: [{ text: w("Harder than you expected?", "Plus dur que prévu ?", "Härter als gedacht?", "Più duro del previsto?"), choices: [["planned", w("Just as planned", "Comme prévu", "Wie geplant", "Come previsto")], ["harder", w("Harder", "Plus dur", "Härter", "Più duro")], ["good", w("Hard, and good", "Dur, et bon", "Hart und gut", "Duro, e bello")]] }],
  action_missed: [{ text: w("A few days without \"{name}\": does it still suit you?", "Quelques jours sans « {name} » : ça vous convient toujours ?", "Ein paar Tage ohne «{name}»: Passt es noch für Sie?", "Qualche giorno senza «{name}»: le va ancora bene?"),
    choices: [["yes", w("Yes, it slipped", "Oui, j'ai oublié", "Ja, vergessen", "Sì, mi è sfuggito")], ["long", w("It takes too long", "C'est trop long", "Es dauert zu lang", "Richiede troppo tempo")], ["pause", w("A break from it", "Une pause", "Eine Pause davon", "Una pausa")]] }],
}
const SKIPS: Words = w("Never mind", "On laisse", "Schon gut", "Lasciamo stare")
export const isTrigger = (topic: unknown): topic is Trigger => (TRIGGERS as readonly unknown[]).includes(topic)

/** The question as they get it: its answers, and the way out. */
export const followUp = (text: string, choices: { key: string; label: string }[], step: number, lang: Speech): Ask => ({ text, choices: [...choices, { key: SKIP, label: SKIPS[lang] }], step, of: MOST_FOLLOW_UPS })

/** The fixed question, when the model has none that may be asked. */
export function fixedFollowUp(trigger: Trigger, step: number, known: Known, input: Input, name = ""): Ask | null {
  const said = input.history.filter((h) => h.role === "orbi").map((h) => normalise(h.text))
  const open = TABLE[trigger].filter((q) => !q.settled?.(known)).map((q) => ({ text: q.text[input.lang].replace("{name}", name), choices: q.choices.filter(([, , fits]) => !fits || fits(known)).map(([key, l]) => ({ key, label: l[input.lang] })) }))
    .find((q) => q.choices.length >= 2 && !said.some((s) => s.includes(normalise(q.text))))
  return open ? followUp(open.text, open.choices, step, input.lang) : null
}

/** For the model: what to be curious about, and what not to ask. */
export function triggerText(trigger: Trigger, step: number, known: Known): string {
  const told = Object.entries({ "last coffee yesterday": known.last_coffee, "last meal yesterday": known.last_meal, "to bed": known.bed }).filter(([, v]) => v).map(([k, v]) => `${k} ${v}`)
  return `BE CURIOUS ABOUT: ${trigger.replace(/_/g, " ")} (questions asked so far: ${step} of ${MOST_FOLLOW_UPS}). One short warm "ask" about habits or circumstances, with 2 to 4 "choices"; no cause said as a fact, no advice, no offer.${told.length > 0 ? ` Known, do not ask: ${told.join(", ")}.` : ""}`
}
export const knownOf = (facts: Raw | undefined): Known => { const f = isObject(facts) ? facts : {}, at = (v: unknown) => (typeof v === "string" && /^\d\d:\d\d$/.test(v) ? v : undefined); return { last_coffee: at(f.last_coffee), last_meal: at(f.last_meal), bed: at(f.bed) } }
