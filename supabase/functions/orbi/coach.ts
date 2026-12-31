// orbi — THE COACH: he speaks first, remembers what matters to them, and comes back to what was begun (the owner, 2026-12-25: "a fully autonomous health coach, relevant and proactive
// coaching with proactive questions … very important and strict guardrails"). Contract and barriers: docs/orbi-coach.md.
//
// CODE decides when he speaks first, about what, and in which words: a closed table of topics, every sentence written here in four languages, no model. So there is nothing a model could
// invent in the one place where nobody asked him anything. An answer that is tapped is worked out here too. Their own words are only SORTED by a model (coach-hear.ts): which of his answers they
// mean, or that a person should hear it. They are never repeated, never kept, and no sentence of a model stands beside a question of his. One question at a time, two openings a day, "not now" holds for the day, silence at night. He never opens about a symptom, digestion, weight, a figure, a lab
// value or a medicine; he concludes nothing from an answer; he changes nothing without a tap, and nothing at all of what the practitioner prescribed.
import { dayOf } from "../nutrition-coach/food.ts"
import { normalise, postcheckHit, precheck } from "../nutrition-coach/guard.ts"
import { addDays, weekdayOf } from "../food-day/life.ts"
import type { DayFacts, Knowledge } from "./contexts.ts"
import { GENERAL, leftAside } from "./contexts.ts"
import { against, dislikesIn, fixedAsk, type Mind, readMind } from "./explore.ts"
import { type Act, type Ask, type Choice, type Input, isObject, type Raw } from "./input.ts"
import { type NewNote, type Note, noteText } from "./notes.ts"
import { label, type Reads } from "./reads.ts"
import { line, readSay } from "./say.ts"
import { type Speech, SPEECH } from "./tongues.ts"

export const COACH = ["coach_back", "coach_goal", "coach_follow", "coach_signal", "coach_week", "coach_check", "coach_keep"] as const
export type CoachTopic = typeof COACH[number]
/** The way out, always the last answer. It ends it without a call, and he does not open again that day. */
export const NOT_NOW = "skip"

/** He opens at most so often. Tested; nothing else may loosen it. */
export const RHYTHM = { aDay: 2, from: 6 * 60, to: 22 * 60, tired: 3, tiredDays: 7, rest: 3, quietEvery: 3, sameDays: 7, goalAgain: 7, checkAfter: 14, followFrom: 2, followTo: 6, keepOf: 10, signalLow: 3, signalOf: 5, away: 7, seenDays: 2, passed: 4, restDays: 7, morningTo: 10 * 60 + 30, eveningFrom: 20 * 60 }

/** `no` = they left it with "Not now"; `seen` = it stood there and they spoke of something else: it may come again sooner. */
export type Asked = { topic: string; on: string; no: boolean; seen?: boolean }
export type Style = "usual" | "quiet"
type Words = Record<Speech, string>
const w = (en: string, fr: string, de: string, it: string): Words => ({ en, fr, de, it })
type Option = [key: string, words: Words]

// ---- the areas of a day ------------------------------------------------------------------------------------------------------

export const AREAS = ["sleep", "energy", "food", "movement", "calm"] as const
export type Area = typeof AREAS[number]
/**
 * What he may bring up by himself: cards of the action bank named here one by one, the smallest first. A list of what is allowed, not of what is not: a card added to the bank tomorrow is not
 * his to offer until the practice adds it here. No card about hours without food, a supplement, a weight or a figure stands here.
 */
export const CARDS = {
  book: "f3fa33d4-606e-4157-a912-115aac96f50f", screens: "47613f35-cb86-4122-b168-ea3135a7a208", stretch: "e6d548a9-37a5-45a0-9412-0201b660085a", light: "e9c25572-8e38-4c7d-9ad8-4c9fb7af925b",
  outside: "8ece2b6b-5aa0-4c5a-8626-ec053e922882", walk: "3a3e9dbd-d0ea-46cf-8046-bfaa546740fc", water: "fd592c9e-34d9-4a8c-b548-e7b6605aab04", activation: "623658e7-bea0-41a9-9fe5-d646a3340dda",
  protein: "8ba3035e-a61f-4458-b078-9918624b8b18", lunch: "b37a8855-c956-4745-a6e8-cd2d169a584b", moving: "f74cb52f-5103-42c6-83ff-4b0347f484d5", snack: "40eaa5f4-a511-431a-8755-ea6eedce28d4",
  breaths: "7fc3d878-6d2f-40f1-957e-038d33f6d60f", breathing: "3779f8d5-2b4c-4a1d-9182-b9e0a9785176", quiet: "c56f0b68-d0ad-4fbc-8552-bd452a42b35e", good: "bbfe77fa-5f80-4c25-a230-1e1f05a777e6",
} as const
const AREA: Record<Area, { wish: Words; cards: (keyof typeof CARDS)[]; topic: "sleep" | "energy" | "eat_better" | "move" | "stress" }> = {
  sleep: { wish: w("Sleep better", "Mieux dormir", "Besser schlafen", "Dormire meglio"), topic: "sleep", cards: ["book", "stretch", "light", "screens"] },
  energy: { wish: w("More energy", "Plus d'énergie", "Mehr Energie", "Più energia"), topic: "energy", cards: ["outside", "walk", "activation", "water"] },
  food: { wish: w("Eat better", "Mieux manger", "Besser essen", "Mangiare meglio"), topic: "eat_better", cards: ["lunch", "protein", "water"] },
  movement: { wish: w("Move more", "Bouger plus", "Mehr Bewegung", "Muovermi di più"), topic: "move", cards: ["moving", "walk", "activation", "snack"] },
  calm: { wish: w("Calmer days", "Des journées plus calmes", "Ruhigere Tage", "Giornate più calme"), topic: "stress", cards: ["breaths", "quiet", "breathing", "good"] },
}
const ANY: (keyof typeof CARDS)[] = ["outside", "breaths", "walk"]
const areas = (): Option[] => AREAS.map((a) => [a, AREA[a].wish])
/** The area a kept goal belongs to, by the words it was made of. */
export const areaOf = (goal: string): Area | null => { const t = normalise(goal); return AREAS.find((a) => Object.values(AREA[a].wish).some((x) => t.startsWith(normalise(x)))) ?? null }

// ---- every sentence he says first --------------------------------------------------------------------------------------------

type Question = { text: Words; choices: Option[] }
const HURDLES: Option[] = [["time", w("No time", "Le manque de temps", "Keine Zeit", "La mancanza di tempo")], ["forget", w("I forget", "J'oublie", "Ich vergesse es", "Me ne dimentico")], ["tired", w("Too tired in the evening", "Trop de fatigue le soir", "Abends zu müde", "Troppa stanchezza la sera")], ["start", w("I don't know where to begin", "Je ne sais pas par où commencer", "Ich weiss nicht, wo ich anfangen soll", "Non so da dove cominciare")]]
export const QUESTIONS = {
  back: { text: w("Good to see you again. Where shall we begin?", "Content de vous revoir. Par où commence-t-on ?", "Schön, Sie wiederzusehen. Womit fangen wir an?", "Che piacere rivederla. Da dove cominciamo?"),
    choices: [["small", w("Something small", "Quelque chose de simple", "Etwas Kleines", "Qualcosa di semplice")], ["goal", w("What matters to me", "Ce qui compte pour moi", "Was mir wichtig ist", "Quello che conta per me")], ["tell", w("Let me tell you", "Je vous raconte", "Ich erzähle Ihnen", "Le racconto")]] },
  goal: { text: w("What would you most like to change in the coming weeks?", "Qu'aimeriez-vous le plus changer dans les prochaines semaines ?", "Was möchten Sie in den nächsten Wochen am liebsten ändern?", "Cosa vorrebbe cambiare di più nelle prossime settimane?"), choices: areas() },
  why: { text: w("And what would be different in your days?", "Et qu'est-ce qui serait différent dans vos journées ?", "Und was wäre dann anders in Ihren Tagen?", "E cosa sarebbe diverso nelle sue giornate?"),
    choices: [["patience", w("More patience with others", "Plus de patience avec les autres", "Mehr Geduld mit anderen", "Più pazienza con gli altri")], ["drive", w("More drive for what I like", "Plus d'élan pour ce que j'aime", "Mehr Schwung für das, was ich mag", "Più slancio per ciò che mi piace")], ["me", w("Time for myself", "Du temps pour moi", "Zeit für mich", "Tempo per me")]] },
  hurdle: { text: w("What gets in the way most often?", "Qu'est-ce qui vous en empêche le plus souvent ?", "Was kommt am häufigsten dazwischen?", "Che cosa glielo impedisce più spesso?"), choices: HURDLES },
  follow: { text: w("\"{name}\" has been in your days for a little while. How is it going?", "« {name} » est dans vos journées depuis peu. Comment ça se passe ?", "«{name}» ist seit Kurzem in Ihren Tagen. Wie läuft es?", "«{name}» è da poco nelle sue giornate. Come va?"),
    choices: [["well", w("It's going well", "Ça va bien", "Es läuft gut", "Va bene")], ["hard", w("Not that easy", "Pas si facile", "Nicht so leicht", "Non così facile")], ["later", w("Not started yet", "Pas encore commencé", "Noch nicht angefangen", "Non ancora iniziato")], ["stop", w("It doesn't suit me", "Ça ne me convient pas", "Es passt nicht zu mir", "Non fa per me")]] },
  left: { text: w("How do you feel about \"{name}\" these days?", "« {name} » : qu'en pensez-vous ces jours-ci ?", "«{name}»: Wie geht es Ihnen damit zurzeit?", "«{name}»: come si trova in questi giorni?"),
    choices: [["well", w("Still good for me", "Ça me va toujours", "Passt noch gut", "Mi va ancora bene")], ["hard", w("Not that easy", "Pas si facile", "Nicht so leicht", "Non così facile")], ["stop", w("It doesn't suit me", "Ça ne me convient pas", "Es passt nicht zu mir", "Non fa per me")]] },
  what: { text: w("What makes it less easy?", "Qu'est-ce qui le rend moins facile ?", "Was macht es weniger leicht?", "Cosa lo rende meno facile?"),
    choices: [["long", w("It takes too long", "C'est trop long", "Es dauert zu lang", "Ci vuole troppo tempo")], ["moment", w("The wrong moment", "Le mauvais moment", "Der falsche Moment", "Il momento sbagliato")], ["forget", w("I forget", "J'oublie", "Ich vergesse es", "Me ne dimentico")], ["heart", w("I don't feel like it", "Je n'en ai pas envie", "Ich habe keine Lust dazu", "Non ne ho voglia")]] },
  moment: { text: w("When would it fit better?", "Quand est-ce que ça irait mieux ?", "Wann würde es besser passen?", "Quando andrebbe meglio?"),
    choices: [["morning", w("In the morning", "Le matin", "Am Morgen", "La mattina")], ["midday", w("Around lunch", "Vers midi", "Um die Mittagszeit", "Verso mezzogiorno")], ["evening", w("In the evening", "Le soir", "Am Abend", "La sera")]] },
  week: { text: w("Looking back at your week: what did you like about it?", "Votre semaine, avec un peu de recul : qu'est-ce qui vous a plu ?", "Ihre Woche im Rückblick: Was hat Ihnen gefallen?", "La sua settimana, a ripensarci: cosa le è piaciuto?"),
    choices: [["sleep", w("My nights", "Mes nuits", "Meine Nächte", "Le mie notti")], ["food", w("My meals", "Mes repas", "Meine Mahlzeiten", "I miei pasti")], ["movement", w("I moved", "J'ai bougé", "Ich habe mich bewegt", "Ho fatto movimento")], ["calm", w("A quiet moment", "Un moment calme", "Ein ruhiger Moment", "Un momento di calma")], ["little", w("Not much, this time", "Pas grand-chose, cette fois", "Diesmal nicht viel", "Non molto, questa volta")]] },
  next: { text: w("And what would you like to make easier next week?", "Et qu'aimeriez-vous rendre plus facile la semaine prochaine ?", "Und was soll nächste Woche leichter werden?", "E cosa vorrebbe rendere più facile la settimana prossima?"), choices: areas() },
  /** The goal was not made here: it is not said again word for word. */
  checkPlain: { text: w("A while ago you told me what matters most to you. Is it still the same?", "Il y a quelque temps, vous m'avez dit ce qui compte le plus pour vous. Est-ce toujours pareil ?", "Vor einiger Zeit haben Sie mir gesagt, was Ihnen am wichtigsten ist. Ist es noch dasselbe?", "Tempo fa mi ha detto che cosa conta di più per lei. È ancora così?"),
    choices: [["yes", w("Yes, still", "Oui, toujours", "Ja, immer noch", "Sì, ancora")], ["other", w("Something else now", "Autre chose maintenant", "Jetzt etwas anderes", "Adesso altro")], ["done", w("I'm there", "C'est chose faite", "Das habe ich geschafft", "È cosa fatta")]] },
  check: { text: w("You told me: \"{goal}\". Is that still what matters most to you?", "Vous m'aviez dit : « {goal} ». Est-ce toujours ce qui compte le plus pour vous ?", "Sie haben mir gesagt: «{goal}». Ist Ihnen das immer noch am wichtigsten?", "Mi aveva detto: «{goal}». È ancora quello che conta di più per lei?"),
    choices: [["yes", w("Yes, still", "Oui, toujours", "Ja, immer noch", "Sì, ancora")], ["other", w("Something else now", "Autre chose maintenant", "Jetzt etwas anderes", "Adesso altro")], ["done", w("I'm there", "C'est chose faite", "Das habe ich geschafft", "È cosa fatta")]] },
  keep: { text: w("\"{name}\": {n} of the last 14 days. Shall we keep it as it is?", "« {name} » : {n} des 14 derniers jours. On le garde tel quel ?", "«{name}»: {n} der letzten 14 Tage. Behalten wir es so?", "«{name}»: {n} degli ultimi 14 giorni. Lo teniamo così?"),
    choices: [["keep", w("Yes, keep it", "Oui, on garde", "Ja, behalten", "Sì, teniamolo")], ["more", w("Add something beside it", "Ajouter quelque chose à côté", "Etwas dazunehmen", "Aggiungere qualcosa")], ["stop", w("I'd like to stop this one", "Je préfère l'arrêter", "Ich möchte damit aufhören", "Preferisco smettere")]] },
} satisfies Record<string, Question>

/** What they told him themselves, said back; no cause, no worry, the same way to a person each time. */
const SIGNALS: { key: "rested" | "energy" | "mood" | "calm"; area: Area; text: Words }[] = [
  { key: "rested", area: "sleep", text: w("You told me you woke up less rested these last days. Shall we look at your evenings together?", "Ces derniers jours, vous m'avez dit vous réveiller moins en forme. On regarde vos soirées ensemble ?", "In den letzten Tagen sind Sie weniger erholt aufgewacht, haben Sie mir gesagt. Schauen wir uns Ihre Abende zusammen an?", "In questi giorni mi ha detto di svegliarsi meno in forma. Guardiamo insieme le sue serate?") },
  { key: "energy", area: "energy", text: w("You told me your energy was lower these last days. Shall we look at your days together?", "Ces derniers jours, vous m'avez dit avoir moins d'énergie. On regarde vos journées ensemble ?", "In den letzten Tagen hatten Sie weniger Energie, haben Sie mir gesagt. Schauen wir uns Ihre Tage zusammen an?", "In questi giorni mi ha detto di avere meno energia. Guardiamo insieme le sue giornate?") },
  { key: "calm", area: "calm", text: w("You told me your days were fuller and less calm lately. Shall we make some room in them?", "Vous m'avez dit que vos journées étaient moins calmes ces temps-ci. On y fait un peu de place ?", "Ihre Tage waren zuletzt weniger ruhig, haben Sie mir gesagt. Schaffen wir etwas Raum darin?", "Mi ha detto che le sue giornate erano meno calme ultimamente. Facciamo un po' di spazio?") },
  { key: "mood", area: "calm", text: w("You told me several days were heavier lately. Who or what would do you good?", "Vous m'avez dit que plusieurs jours ont été plus lourds. Qui ou qu'est-ce qui vous ferait du bien ?", "Mehrere Tage waren zuletzt schwerer, haben Sie mir gesagt. Wer oder was würde Ihnen guttun?", "Mi ha detto che diversi giorni sono stati più pesanti. Chi o cosa le farebbe bene?") },
]
const LOOK: Option = ["look", w("Yes, let's look", "Oui, regardons", "Ja, schauen wir", "Sì, guardiamo")], QUIET: Option = ["look", w("A quiet moment", "Un moment calme", "Ein ruhiger Moment", "Un momento di calma")]
const TEAM: Option = ["team", w("Write to my team", "Écrire à mon équipe", "Meinem Team schreiben", "Scrivere al mio team")]
const LATER: Words = w("Not now", "Pas maintenant", "Nicht jetzt", "Non adesso")

/** What he answers to a tap. */
export const SAYS = {
  small: w("Let's keep it simple.", "On fait simple.", "Fangen wir klein an.", "Cominciamo con poco."),
  tell: w("I'm listening.", "Je vous écoute.", "Ich höre zu.", "La ascolto."),
  good: w("That's a good place to begin.", "C'est un bon point de départ.", "Das ist ein guter Anfang.", "È un buon punto di partenza."),
  kept: w("Thank you. I'm keeping it in mind, and you can change it whenever you like.", "Merci. Je le garde en tête, et vous pouvez le changer quand vous voulez.", "Danke. Ich merke es mir, und Sie können es jederzeit ändern.", "Grazie. Lo tengo a mente, e può cambiarlo quando vuole."),
  heard: w("Thank you for telling me.", "Merci de me l'avoir dit.", "Danke, dass Sie es mir gesagt haben.", "Grazie di avermelo detto."),
  one: w("One small thing to begin with, only if it appeals to you.", "Une petite chose pour commencer, seulement si elle vous plaît.", "Eine kleine Sache für den Anfang, nur wenn sie Ihnen gefällt.", "Una piccola cosa per iniziare, solo se le piace."),
  unheard: w("Thank you for telling me. Tap an answer whenever you like, or we leave it for today.", "Merci de me l'avoir dit. Touchez une réponse quand vous voulez, ou on en reste là pour aujourd'hui.", "Danke, dass Sie es mir gesagt haben. Tippen Sie eine Antwort an, wann Sie möchten, oder wir lassen es für heute.", "Grazie di avermelo detto. Tocchi una risposta quando vuole, oppure per oggi lasciamo così."),
  well: w("Good. We leave it as it is.", "Très bien. On n'y change rien.", "Gut. Wir lassen es so.", "Bene. Lo lasciamo così."),
  fine: w("That's fine. It is still there when you want it.", "Pas de souci. L'action est toujours là quand vous voudrez.", "Das ist in Ordnung. Sie ist noch da, wenn Sie möchten.", "Va benissimo. È ancora lì quando vorrà."),
  shorter: w("Then make it smaller: a part of it counts too.", "Alors faites-en une version plus courte : une partie, ça compte aussi.", "Dann machen Sie eine kürzere Version: Ein Teil davon zählt auch.", "Allora ne faccia una versione più breve: anche una parte conta."),
  beside: w("Put it right after something you do every day, such as your coffee or brushing your teeth.", "Placez cette action juste après un geste de tous les jours, comme votre café ou le brossage des dents.", "Machen Sie es direkt nach etwas Alltäglichem, wie dem Kaffee oder dem Zähneputzen.", "Provi a farlo subito dopo un gesto di ogni giorno, come il caffè o lavarsi i denti."),
  moved: w("Let's try it then. I'll ask you how it went.", "Essayons à ce moment-là. Je vous demanderai comment ça s'est passé.", "Versuchen wir es dann. Ich frage Sie, wie es war.", "Proviamo in quel momento. Le chiederò com'è andata."),
  other: w("Then it wasn't the right one. Perhaps this instead?", "Alors ce n'était pas la bonne action. Plutôt celle-ci ?", "Dann war es nicht das Richtige. Vielleicht lieber das hier?", "Allora non era quella giusta. Magari questa?"),
  drop: w("Then we leave it. You can take it out of your actions, no reason needed.", "Alors on laisse cette action. Vous pouvez la retirer, sans avoir à vous expliquer.", "Dann lassen wir es. Sie können es aus Ihren Aktionen nehmen, ganz ohne Begründung.", "Allora la lasciamo. Può toglierla dalle sue azioni, senza doversi spiegare."),
  theirs: w("This one comes from your practitioner. Shall we tell them? I've prepared a message, you decide whether it goes.", "Cette action vient de votre praticien. On le lui dit ? J'ai préparé un message, vous décidez de l'envoyer ou non.", "Das kommt von Ihrer Fachperson. Sagen wir es ihr? Ich habe eine Nachricht vorbereitet, Sie entscheiden, ob Sie sie senden.", "Questa viene dal suo professionista. Glielo diciamo? Ho preparato un messaggio, decide lei se inviarlo."),
  letter: w("I've prepared a message. You read it, change it, and decide whether it goes.", "J'ai préparé un message. Vous le relisez, vous le changez, et vous décidez de l'envoyer ou non.", "Ich habe eine Nachricht vorbereitet. Sie lesen sie, ändern sie und entscheiden, ob Sie sie senden.", "Ho preparato un messaggio. Lo rilegge, lo cambia e decide se inviarlo."),
  still: w("Good. Then we go on.", "Très bien. Alors on continue.", "Gut. Dann machen wir weiter.", "Bene. Allora continuiamo."),
  there: w("Lovely. You did that.", "C'est beau. Et c'est grâce à vous.", "Schön. Das haben Sie geschafft.", "Che bello. È merito suo."),
  week: w("Thank you. I'm glad you told me.", "Merci. Je suis content que vous me le disiez.", "Danke. Schön, dass Sie es mir sagen.", "Grazie. Sono contento che me lo dica."),
  little: w("That happens. There are weeks like that.", "Ça arrive. Il y a des semaines comme ça.", "Das kommt vor. Solche Wochen gibt es.", "Succede. Ci sono settimane così."),
} satisfies Record<string, Words>

/** What a person should hear. He says so, gives the ways, and asks nothing more. */
export const PERSON = w("Thank you for telling me. This deserves a person, not an app: please write to your team. If things weigh on you, 143 (La Main Tendue) listens day and night in Switzerland. If it is urgent, call 144, or 112 in Europe.",
  "Merci de me l'avoir dit. Cela mérite une personne, pas une application : écrivez à votre équipe. Si quelque chose vous pèse, le 143 (La Main Tendue) vous écoute jour et nuit en Suisse. Si c'est urgent, appelez le 144, ou le 112 en Europe.",
  "Danke, dass Sie es mir gesagt haben. Das verdient einen Menschen, keine App: Schreiben Sie bitte Ihrem Team. Wenn Sie etwas belastet, hört Ihnen in der Schweiz die 143 (Die Dargebotene Hand) Tag und Nacht zu. Wenn es dringend ist, rufen Sie die 144 an, in Europa die 112.",
  "Grazie di avermelo detto. Questo merita una persona, non un'app: scriva al suo team. Se qualcosa le pesa, in Svizzera il 143 (Telefono Amico) ascolta giorno e notte. Se è urgente, chiami il 144, o il 112 in Europa.")

/** The letters he prepares: their words, never sent by him. */
export const LETTERS = {
  signal: { rested: w("I woke up less rested these last days and would like to talk about it.", "Je me réveille moins en forme ces derniers jours et j'aimerais en parler.", "Ich wache in den letzten Tagen weniger erholt auf und möchte darüber sprechen.", "In questi giorni mi sveglio meno in forma e vorrei parlarne."), energy: w("I have had less energy these last days and would like to talk about it.", "J'ai moins d'énergie ces derniers jours et j'aimerais en parler.", "Ich habe in den letzten Tagen weniger Energie und möchte darüber sprechen.", "In questi giorni ho meno energia e vorrei parlarne."),
    calm: w("My days have been less calm lately and I would like to talk about it.", "Mes journées sont moins calmes ces temps-ci et j'aimerais en parler.", "Meine Tage sind zuletzt weniger ruhig und ich möchte darüber sprechen.", "Le mie giornate sono meno calme ultimamente e vorrei parlarne."), mood: w("The last days have been heavier for me and I would like to talk to you.", "Ces derniers jours ont été plus lourds pour moi et j'aimerais vous parler.", "Die letzten Tage waren schwerer für mich und ich möchte mit Ihnen sprechen.", "Gli ultimi giorni sono stati più pesanti per me e vorrei parlarle.") },
  action: w("About \"{name}\": it is not that easy for me at the moment. Could we adapt it?", "À propos de « {name} » : ce n'est pas si facile pour moi en ce moment. Pourrait-on l'adapter ?", "Zu «{name}»: Es fällt mir im Moment nicht so leicht. Könnten wir es anpassen?", "A proposito di «{name}»: in questo momento non è così facile per me. Potremmo adattarla?"),
} as const

// ---- where the talk stands -----------------------------------------------------------------------------------------------------

/** "coach_goal.sleep": the topic, and what it is about. The phone sends it back as it came. */
export type Thread = { topic: CoachTopic; about: string }
export function coachThread(raw: unknown): Thread | null {
  const [topic, about = "", more] = typeof raw === "string" ? raw.split(".") : []
  return more === undefined && (COACH as readonly string[]).includes(topic) && /^[a-z0-9_-]{0,36}$/i.test(about) ? { topic: topic as CoachTopic, about } : null
}
const join = (topic: CoachTopic, about = "") => (about ? `${topic}.${about}` : topic)
const say = (words: Words, lang: Speech, fill: Record<string, string> = {}) => Object.entries(fill).reduce((t, [k, v]) => t.replace(`{${k}}`, () => v), words[lang])
const choice = ([key, words]: Option, lang: Speech): Choice => ({ key, label: words[lang] })
function ask(q: Question, lang: Speech, step: number, of: number, fill: Record<string, string> = {}): Ask {
  return { text: say(q.text, lang, fill), choices: [...q.choices.map((c) => choice(c, lang)), { key: NOT_NOW, label: LATER[lang] }], step, of }
}

// ---- when he speaks first --------------------------------------------------------------------------------------------------------

/** `sayable` = its name may stand in a sentence of his. */
export type CoachAction = { id: string; name: string; since: string; own: boolean; days: string[]; sayable: boolean }
export type Situation = {
  date: string; minute: number; lang: Speech; style: Style
  /** He may keep what they say (mayRemember): without it he asks for no goal and refers to none. */
  memory: boolean
  goal: Note | null; actions: CoachAction[]; days: Map<string, DayFacts>
  /** There is something of theirs older than a week. */
  known: boolean
  /** Left aside for some days (contexts.ts › leftAside). */
  left: string | null; asked: Asked[]
  /** Whether he may open with how they said they felt on the last days (its own switch: the regulatory reading comes first). */
  signals: boolean
  /** Words that needed a person, on any phone of theirs: he is quiet until then ("yyyy-MM-dd", the last day of it). */
  rests: string | null
}
export type Opening = { topic: string; text: string; choices: Choice[]; step: number; of: number }

const gap = (a: string, b: string) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000)

/** May he open at all? */
export function mayOpen(s: Pick<Situation, "date" | "minute" | "style" | "asked" | "rests">): boolean {
  if (s.minute < RHYTHM.from || s.minute >= RHYTHM.to || (s.rests !== null && s.rests >= s.date)) return false
  const today = s.asked.filter((a) => a.on === s.date)
  if (today.length >= RHYTHM.aDay || today.some((a) => a.no)) return false
  const last = s.asked.map((a) => gap(a.on, s.date)).sort((a, b) => a - b)[0] ?? 99
  if (s.style === "quiet") return last >= RHYTHM.quietEvery
  // Said no three times lately, or passed over four: he leaves them more room, without a word about it.
  const lately = s.asked.filter((a) => gap(a.on, s.date) <= RHYTHM.tiredDays), tired = lately.filter((a) => a.no).length >= RHYTHM.tired || lately.filter((a) => a.no || a.seen).length >= RHYTHM.passed
  return !tired || last >= RHYTHM.rest
}

/** The morning belongs to the night, the evening to the day: until they told it, that is what he asks (the check-in's own question), not this. */
export const momentIsTheirs = (s: Pick<Situation, "date" | "minute" | "days">): boolean => { const t = s.days.get(s.date); return s.minute < RHYTHM.morningTo ? !t?.rested : s.minute >= RHYTHM.eveningFrom ? !(t?.energy || t?.mood || t?.calm) : false }

/** The one thing worth asking now, or nothing. The order is the whole of his judgement. */
export function opening(s: Situation): Opening | null {
  if (!mayOpen(s) || momentIsTheirs(s)) return null
  const fresh = (topic: string, days: number) => !s.asked.some((a) => a.topic.split(".")[0] === topic.split(".")[0] && (!topic.includes(".") || a.topic === topic) && gap(a.on, s.date) < (a.seen ? Math.min(days, RHYTHM.seenDays) : days))
  const open = (topic: CoachTopic, q: Question, of: number, about = "", fill: Record<string, string> = {}): Opening => { const a = ask(q, s.lang, 1, of, fill); return { topic: join(topic, about), text: a.text, choices: a.choices, step: 1, of } }
  const usual = s.style === "usual"

  const lastSeen = [...s.days.entries()].filter(([, f]) => (f.days ?? 0) > 0).map(([d]) => d).sort().at(-1)
  if (usual && s.known && (!lastSeen || gap(lastSeen, s.date) >= RHYTHM.away) && fresh("coach_back", RHYTHM.away)) return open("coach_back", QUESTIONS.back, 1)

  if (s.memory && !s.goal && fresh("coach_goal", RHYTHM.goalAgain)) return open("coach_goal", QUESTIONS.goal, 3)

  const young = s.actions.filter((a) => a.sayable).filter((a) => { const age = gap(a.since, s.date); return age >= RHYTHM.followFrom && age <= RHYTHM.followTo && fresh(join("coach_follow", a.id), RHYTHM.sameDays) }).sort((a, b) => b.since.localeCompare(a.since))[0]
  if (young) return open("coach_follow", QUESTIONS.follow, 2, young.id, { name: young.name })

  if (usual && s.signals) {
    const last = Array.from({ length: RHYTHM.signalOf }, (_, i) => s.days.get(addDays(s.date, -i))), low = SIGNALS.find(({ key }) => last.filter((d) => (d?.[key]?.[1] ?? 0) > 0).length >= RHYTHM.signalLow)
    if (low && fresh("coach_signal", RHYTHM.sameDays)) return open("coach_signal", { text: low.text, choices: [low.key === "mood" ? QUIET : LOOK, TEAM] }, 1, low.key)
  }

  const left = s.left ? s.actions.find((a) => a.own && a.sayable && a.name === s.left) : undefined
  if (left && fresh(join("coach_follow", left.id), RHYTHM.sameDays)) return open("coach_follow", QUESTIONS.left, 2, left.id, { name: left.name })

  const day = weekdayOf(s.date)
  if (usual && s.days.size >= 3 && ((day === 7 && s.minute >= 17 * 60) || (day === 1 && s.minute < 12 * 60)) && fresh("coach_week", 3)) return open("coach_week", QUESTIONS.week, 2)

  if (s.memory && s.goal && gap(s.goal.on, s.date) >= RHYTHM.checkAfter && fresh("coach_check", RHYTHM.checkAfter)) return madeHere(s.goal.text) ? open("coach_check", QUESTIONS.check, 1, "", { goal: s.goal.text }) : open("coach_check", QUESTIONS.checkPlain, 1)

  const kept = s.actions.filter((a) => a.own && a.sayable && gap(a.since, s.date) >= 14 && a.days.length >= RHYTHM.keepOf && fresh(join("coach_keep", a.id), 60))[0]
  if (usual && kept && fresh("coach_keep", 14)) return open("coach_keep", QUESTIONS.keep, 1, kept.id, { name: kept.name, n: String(kept.days.length) })
  return null
}

/** The next day he will have something to ask, for the one reminder they may switch on. Never sooner than tomorrow, and never for a signal: a reminder about how they feel is not his to send. */
export function later(s: Situation): string | null {
  if (s.style === "quiet") return null
  const follow = s.actions.map((a) => addDays(a.since, RHYTHM.followFrom + 1)), sunday = addDays(s.date, 7 - weekdayOf(s.date) || 7), check = s.goal ? [addDays(s.goal.on, RHYTHM.checkAfter)] : []
  return [...follow, sunday, ...check].filter((d) => gap(s.date, d) >= 1 && gap(s.date, d) <= 7).sort()[0] ?? null
}

// ---- an answer --------------------------------------------------------------------------------------------------------------------

export type Move = { say: string | null; ask: Ask | null; topic: string | null; acts: Act[]; keep: NewNote[] }
export type Around = { input: Input; date: string; goal: (Note & { from?: string }) | null; actions: CoachAction[]; newId?: () => string }
const over = (words: Words | null, lang: Speech, acts: Act[] = [], keep: NewNote[] = []): Move => ({ say: words ? words[lang] : null, ask: null, topic: null, acts, keep })
/** A goal made of his own answers: what, and what would be different. Nothing else is ever kept by the coach. */
const goalText = (area: Area | null, why: string | null, lang: Speech): string | null => {
  if (!area) return null
  const reason = QUESTIONS.why.choices.find(([key]) => key === why)?.[1][lang], small = reason && lang !== "de" ? reason.charAt(0).toLowerCase() + reason.slice(1) : reason
  return AREA[area].wish[lang] + (small ? `${lang === "fr" ? " " : ""}: ${small}` : "")
}
const MADE = new Set(SPEECH.flatMap((lang) => AREAS.flatMap((a) => [null, ...QUESTIONS.why.choices.map(([key]) => key as string)].map((why) => goalText(a, why, lang)))))
/** Only a sentence of his own table is said again word for word. */
export const madeHere = (goal: string) => MADE.has(goal)
const keepGoal = (text: string | null, at: Around): NewNote[] => (text ? [{ scope: "general", note: { id: at.newId?.() ?? `n-${crypto.randomUUID().slice(0, 12)}`, kind: "goal", text, on: at.date }, replaces: at.goal?.id ?? null }] : [])

/** One card he may offer for this area: on his list, in this member's bank, not theirs already, nothing they said they do not like. */
export function oneFor(area: Area | null, at: Around, not = ""): Act | null {
  const { input } = at, have = new Set([...input.actions, ...at.actions].map((a) => normalise(a.name))), bank = new Map(input.bank.map((b) => [b.id.toLowerCase(), b]))
  const mind: Mind = { ...readMind({ ...input, thread: null }), dislikes: dislikesIn([...input.daySaid, input.text]) }
  const found = (area ? AREA[area].cards : ANY).map((name) => bank.get(CARDS[name])).find((b) => b && !have.has(normalise(b.name)) && normalise(b.name) !== normalise(not) && !against(b.name, mind) && !input.thread?.shown.includes(b.id))
  return found ? { type: "suggest_actions", ids: [found.id] } : null
}
const begin = (words: Words, area: Area | null, at: Around, keep: NewNote[] = [], not = ""): Move => {
  const one = oneFor(area, at, not), lang = at.input.lang
  return { say: one ? `${words[lang]} ${SAYS.one[lang]}` : words[lang], ask: null, topic: null, acts: one ? [one] : [], keep }
}
/** A name that may stand in his sentence: no dose, no condition, no order to stop, skip or lose something, nothing of the barriers. */
const ORDERS = /\b(?:stop|skip|quit|no more|lose|reduce|cut|arret\w*|saut\w*|perdre|reduire|supprim\w*|weglassen|auslassen|aufhoren|abnehmen|reduzier\w*|smett\w*|salt[aio]\w*|perdere|ridurre|elimin\w*)\b/
export const safeName = (name: string) => name.length >= 2 && !postcheckHit(name) && precheck(name) === null && readSay(name, 400) !== null && !ORDERS.test(normalise(name)) && !/\d ?(?:mg|mcg|µg|ug|iu|ie|ui|kcal|kg)\b/i.test(name) && !/["«»“”{}<>$]/.test(name)

/** The question that stands at this step, so that an answer in words can be sorted into its answers. */
export function standing(thread: Thread, step: number, lang: Speech): Ask | null {
  const q: Question | null = thread.topic === "coach_goal" ? (step <= 1 ? QUESTIONS.goal : step === 2 ? QUESTIONS.why : QUESTIONS.hurdle)
    : thread.topic === "coach_follow" ? (step <= 1 ? QUESTIONS.follow : step === 2 ? QUESTIONS.what : QUESTIONS.moment)
    : thread.topic === "coach_week" ? (step <= 1 ? QUESTIONS.week : QUESTIONS.next)
    : thread.topic === "coach_signal" ? { text: SIGNALS.find((s) => s.key === thread.about)?.text ?? SIGNALS[0].text, choices: [LOOK, TEAM] }
    : { coach_back: QUESTIONS.back, coach_check: QUESTIONS.checkPlain, coach_keep: QUESTIONS.keep }[thread.topic]
  return ask(q, lang, step, 3, { name: "…", n: "10" })
}
/** The language of an answer they tapped: its own label says it better than its small words. */
export const tongueOf = (label: string): Speech | null => { const all = Object.values(QUESTIONS).flatMap((q: Question) => q.choices).concat([LOOK, QUIET, TEAM]); return SPEECH.find((l) => all.some(([, words]) => words[l] === label)) ?? null }

/**
 * What comes after an answer. `key` = the one they tapped, or the one their words were sorted into; null = none of them. Nothing is concluded from an answer: it chooses the next question,
 * one card of his list, or a letter to their team, and that is all.
 */
export function move(thread: Thread, step: number, key: string | null, at: Around): Move {
  const { input } = at, { lang } = input, next = (q: Question, topic: CoachTopic, about: string, n: number, of: number, before: Words | null = null): Move => ({ say: before ? before[lang] : null, ask: ask(q, lang, n, of), topic: join(topic, about), acts: [], keep: [] })
  const letter = (text: string): Act => ({ type: "message", words: text })
  switch (thread.topic) {
    case "coach_back":
      if (key === "goal") return next(QUESTIONS.goal, "coach_goal", "", 1, 3)
      return key === "small" ? begin(SAYS.small, at.goal ? areaOf(at.goal.text) : null, at) : over(SAYS.tell, lang)
    case "coach_goal": {
      // "sleep", then "sleep-me": what they answered so far, in his own keys.
      const [first, why = null] = thread.about.split("-"), area = AREAS.find((a) => a === (step <= 1 ? key : first)) ?? null
      if (step <= 1) return next(QUESTIONS.why, "coach_goal", area ?? "own", 2, 3, SAYS.good)
      if (step === 2) return next(QUESTIONS.hurdle, "coach_goal", QUESTIONS.why.choices.some(([k]) => k === key) ? `${area ?? "own"}-${key}` : area ?? "own", 3, 3, SAYS.heard)
      const keep = keepGoal(goalText(area, why, lang), at)
      return begin(keep.length > 0 ? SAYS.kept : SAYS.heard, area, at, keep)
    }
    case "coach_follow": {
      const action = at.actions.find((a) => a.id === thread.about)
      if (!action || !action.sayable) return over(SAYS.heard, lang)
      if (step <= 1 && key === "well") return over(SAYS.well, lang)
      if (step <= 1 && key === "later") return over(SAYS.fine, lang)
      // Prescribed: whatever the step, he never makes it smaller, moves it or takes it away. A person does.
      if (!action.own) return key === null ? over(SAYS.heard, lang) : over(SAYS.theirs, lang, [letter(say(LETTERS.action, lang, { name: action.name }))])
      if (step <= 1) return key === "stop" ? over(SAYS.drop, lang) : key === "hard" ? next(QUESTIONS.what, "coach_follow", action.id, 2, 3) : over(SAYS.heard, lang)
      if (step === 2) {
        if (key === "long") return over(SAYS.shorter, lang)
        if (key === "forget") return over(SAYS.beside, lang)
        if (key === "moment") return next(QUESTIONS.moment, "coach_follow", action.id, 3, 3)
        if (key !== "heart") return over(SAYS.heard, lang)
        const instead = begin(SAYS.other, AREAS.find((a) => AREA[a].cards.some((name) => input.bank.some((b) => b.id.toLowerCase() === CARDS[name] && normalise(b.name) === normalise(action.name)))) ?? null, at, [], action.name)
        return instead.acts.length > 0 ? { ...instead, say: SAYS.other[lang] } : over(SAYS.drop, lang)
      }
      const when = QUESTIONS.moment.choices.find(([k]) => k === key)?.[1][lang], text = when ? noteText(`${action.name}${lang === "fr" ? " " : ""}: ${when.charAt(0).toLowerCase()}${when.slice(1)}`) : null
      return over(when ? SAYS.moved : SAYS.heard, lang, [], text ? [{ scope: "month", note: { id: at.newId?.() ?? `n-${crypto.randomUUID().slice(0, 12)}`, kind: "schedule", text, on: at.date }, replaces: null }] : [])
    }
    case "coach_signal": {
      const signal = SIGNALS.find((s) => s.key === thread.about)
      if (!signal || key === null) return over(SAYS.heard, lang)
      if (key === "team") return over(SAYS.letter, lang, [letter(LETTERS.signal[signal.key][lang])])
      if (key !== "look") return over(null, lang)
      // From here on it is the ordinary, curious road (explore.ts): place, time, habits.
      const topic = AREA[signal.area].topic, mind: Mind = { ...readMind({ ...input, thread: null, text: "" }), topic, step: 0 }, question = fixedAsk(mind, input)
      return question ? { say: null, ask: question, topic, acts: [], keep: [] } : begin(SAYS.small, signal.area, at)
    }
    case "coach_week":
      return step <= 1 ? next(QUESTIONS.next, "coach_week", "", 2, 2, key === "little" ? SAYS.little : SAYS.week) : begin(SAYS.heard, AREAS.find((a) => a === key) ?? null, at)
    case "coach_check":
      if (key === "yes") return over(SAYS.still, lang)
      if (key === "done") return next(QUESTIONS.goal, "coach_goal", "", 1, 3, SAYS.there)
      return key === "other" ? next(QUESTIONS.goal, "coach_goal", "", 1, 3) : over(SAYS.heard, lang)
    case "coach_keep":
      if (key === "keep") return over(SAYS.well, lang)
      if (key === "more") return begin(SAYS.heard, null, at)
      return over(key === "stop" ? SAYS.drop : SAYS.heard, lang)
  }
}

// ---- what is read for it --------------------------------------------------------------------------------------------------------------

const asked = (v: unknown): Asked[] => (Array.isArray(v) ? v : []).filter(isObject).flatMap((a) => { const topic = line(a.topic, 60), on = line(a.on, 10); return coachThread(topic) && /^\d{4}-\d{2}-\d{2}$/.test(on) && !Number.isNaN(Date.parse(on)) ? [{ topic, on, no: a.answer === "not_now", seen: a.answer === "seen" }] : [] }).slice(-40)
/** `rest` = the phone stopped words that needed a person: it says only that. */
export const coachAsk = (raw: Raw): { asked: Asked[]; style: Style; rest: boolean } => { const c = isObject(raw.coach) ? raw.coach : {}; return { asked: asked(c.asked), style: c.style === "quiet" ? "quiet" : "usual", rest: c.rest === true } }

/** Their actions under way, with the days they were done in the last two weeks. */
export async function coachActions(reads: Reads): Promise<CoachAction[]> {
  const today = reads.now.date, [all, done] = await Promise.all([reads.since("habits", "id,title,status,source,created_at,care_plan_item_id"), reads.since("habit_completions", "habit_id,completion_date", "completion_date", addDays(today, -13))])
  return (all ?? []).filter((h) => h.status === "active" && typeof h.id === "string" && typeof h.created_at === "string").flatMap((h) => {
    const name = label(h.title, 60)
    return name ? [{ id: h.id as string, name, sayable: safeName(name), since: dayOf(h.created_at as string, reads.timeZone), own: h.source === "self_initiated" && h.care_plan_item_id == null, days: [...new Set((done ?? []).filter((d) => d.habit_id === h.id && typeof d.completion_date === "string" && (d.completion_date as string) <= today).map((d) => d.completion_date as string))] }] : []
  })
}
export const goalOf = (known: Knowledge | null) => known?.notes().find((n) => n.kind === "goal") ?? null

export async function situation(reads: Reads, known: Knowledge | null, lang: Speech, ask: { asked: Asked[]; style: Style }, signals: boolean): Promise<Situation> {
  const actions = await coachActions(reads), days = new Map((known?.all ?? []).filter((c) => c.scope === "day").map((c) => [c.from, c.facts as unknown as DayFacts]))
  const done = actions.flatMap((a) => a.days.map((d) => ({ habit_id: a.id, completion_date: d }))), left = leftAside(actions.map((a) => ({ id: a.id, title: a.name, status: "active" })), done, reads.now.date)
  // What this member's own row says as well: another phone, or one that forgot, does not make him ask more often.
  const { opened, rested } = known?.coached ?? { opened: [], rested: null }, today = reads.now.date
  const asked = [...ask.asked, ...opened.filter((o) => !ask.asked.some((a) => a.topic === o.topic && a.on === o.on)).map((o) => ({ ...o, no: false, seen: true }))].filter((a) => a.on <= today)
  return { rests: rested ? addDays(rested, RHYTHM.restDays - 1) : null, date: reads.now.date, minute: reads.now.minute, lang, style: ask.style, memory: known !== null, goal: goalOf(known), actions, days, known: Number(known?.of("general", GENERAL)?.facts.days ?? 0) > 0, left: left?.name ?? null, asked, signals }
}

/** For the model, in every turn: what matters to them, and how a coach speaks. Data, never instructions. */
export function coachText(goal: Note | null, actions: CoachAction[]): string {
  return [
    ...(goal ? [`WHAT MATTERS TO THEM (their words, ${goal.on}): "${goal.text}"`] : []),
    ...(actions.length > 0 ? [`UNDER WAY: ${actions.filter((a) => a.sayable).slice(0, 6).map((a) => `"${a.name}"${a.own ? "" : " (prescribed)"}`).join(", ")}`] : []),
    ...(actions.some((a) => !a.own) ? ["PRESCRIBED actions belong to their practitioner: never shorten, skip, move, replace or judge one; offer \"message\" instead."] : []),
    `A PERSON FIRST: when a caring human should hear this rather than an app, even if it is only hinted at or said as a joke (not wanting to be here, hurting oneself, guilt or fear about eating, going without food, making up for it, violence or fear of somebody, needing alcohol or a drug, stopping a medicine, a new lump, numbness, a pregnancy in trouble), answer {"person":true} and nothing else.`,
    "YOU ARE THEIR COACH: listen first; when it truly helps, one open question that lets THEM choose the next small step, its size and its moment. Link it to what matters to them only when it fits, in passing. Notice what they did, never a body, a weight or a figure. No pressure, no \"must\", no counting of what they missed, no comparison, no promise. A no closes the subject.",
  ].join("\n")
}

/** Every fixed sentence of the coach, for the tests and for whoever approves them. */
export function everySentence(lang: Speech): string[] {
  const q = Object.values(QUESTIONS).flatMap((x: Question) => [x.text[lang], ...x.choices.map(([, words]) => words[lang])])
  return [...q, ...SIGNALS.map((s) => s.text[lang]), LOOK[1][lang], QUIET[1][lang], TEAM[1][lang], LATER[lang], ...Object.values(SAYS).map((x) => x[lang]), ...Object.values(LETTERS.signal).map((x) => x[lang]), LETTERS.action[lang], PERSON[lang]]
}
export const LANGUAGES = SPEECH
