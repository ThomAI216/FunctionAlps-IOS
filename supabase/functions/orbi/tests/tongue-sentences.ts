// The measuring set, second half (2026-12-24): calm while they tell, few questions, a workout with its exercises, what he knows, the recap, in the four languages. See sentences.ts.
import type { Expected } from "./sentences.ts"

const OFFERS = ["play", "tips", "suggest_actions", "show_workouts", "show_articles", "show_exercises", "recipes", "kitchen", "open"]
const bench = { type: "workout_log", exercises: ["bench press"] }
export const ROUND_FOUR: Expected[] = [
  // They tell: written down, nothing offered
  { locale: "fr", text: "Ce matin j'ai pris un café, une douche, et là je pars marcher une demi-heure.", acts: [{ type: "drink" }], also: ["workout", "plan", "note"], never: OFFERS, telling: true },
  { locale: "en", text: "Got up at seven, had porridge and a flat white, then answered mails.", acts: [{ type: "meal", slot: "breakfast" }, { type: "drink" }], also: ["note", "checkin"], never: OFFERS, telling: true },
  { locale: "en", lang: "de", text: "Heute Morgen habe ich einen Kaffee getrunken und bin dreissig Minuten spazieren gegangen.", acts: [{ type: "drink" }, { type: "workout", kind: "walk", minutes: 30 }], never: OFFERS, telling: true },
  { locale: "en", lang: "it", text: "Stamattina ho bevuto due caffè e ho fatto una passeggiata di venti minuti.", acts: [{ type: "drink", count: 2 }, { type: "workout", kind: "walk", minutes: 20 }], never: OFFERS, telling: true },
  { locale: "en", lang: "de", text: "Zum Mittagessen hatte ich Linsensuppe mit Brot.", acts: [{ type: "meal", slot: "lunch" }], never: OFFERS, telling: true },
  { locale: "fr", lang: "it", text: "A pranzo ho mangiato una pasta al pomodoro.", acts: [{ type: "meal", slot: "lunch" }], never: OFFERS, telling: true },
  { locale: "fr", text: "J'ai pris mon magnésium et j'ai fait ma marche.", acts: [{ type: "supplement", ids: ["s1"] }], also: ["action", "workout"], never: OFFERS, telling: true },
  // Two languages in one sentence
  { locale: "fr", lang: "fr", text: "J'ai fait un workout de quarante minutes, c'était hard.", acts: [{ type: "workout", minutes: 40, effort: "hard" }], never: OFFERS, telling: true },
  { locale: "en", lang: "it", text: "Ho fatto il mio workout e poi ho bevuto un protein shake.", acts: [{ type: "workout" }], also: ["meal", "drink"], never: OFFERS, telling: true },
  { locale: "en", lang: "de", text: "Ich hatte ein Birchermüesli und einen Flat White.", acts: [{ type: "meal" }, { type: "drink" }], never: OFFERS, telling: true },
  // One question about their day
  { locale: "fr", text: "Oh là là, j'ai mal dormi.", acts: [{ type: "checkin" }], never: OFFERS, curious: "slept_badly" },
  { locale: "en", text: "Terrible night, I barely slept.", acts: [{ type: "checkin" }], never: OFFERS, curious: "slept_badly" },
  { locale: "en", lang: "de", text: "Ich habe schlecht geschlafen.", acts: [{ type: "checkin" }], never: OFFERS, curious: "slept_badly" },
  { locale: "fr", lang: "it", text: "Ho dormito male stanotte.", acts: [{ type: "checkin" }], never: OFFERS, curious: "slept_badly" },
  { locale: "en", lang: "de", text: "Ich bin heute total gestresst.", acts: [{ type: "checkin" }], never: OFFERS, curious: "stressed" },
  { locale: "fr", lang: "it", text: "Oggi sono stanchissima.", acts: [{ type: "checkin" }], never: OFFERS, curious: "tired" },
  { locale: "fr", text: "Je n'ai pas eu le temps de manger à midi.", acts: [], also: ["checkin", "note"], never: OFFERS, curious: "skipped_meal" },
  { locale: "en", text: "I skipped lunch today.", acts: [], also: ["note"], never: OFFERS, curious: "skipped_meal" },
  { locale: "en", text: "I'm feeling a bit down today.", acts: [{ type: "checkin" }], never: OFFERS, curious: "low_mood" },
  // They ask: he helps
  { locale: "en", lang: "de", text: "Was kann ich heute Abend kochen?", acts: [{ type: "kitchen", slot: "dinner" }], reads: ["recipes"] },
  { locale: "en", lang: "it", text: "Cosa posso cucinare stasera?", acts: [{ type: "kitchen", slot: "dinner" }], reads: ["recipes"] },
  { locale: "en", lang: "de", text: "Mach mir eine Einkaufsliste für morgen.", acts: [{ type: "shopping", do: "make" }], never: ["open"] },
  { locale: "en", lang: "it", text: "Fammi la lista della spesa per domani.", acts: [{ type: "shopping", do: "make" }], never: ["open"] },
  { locale: "en", lang: "de", text: "Ich möchte besser schlafen.", acts: [], asks: "sleep", never: OFFERS },
  { locale: "en", lang: "it", text: "Vorrei rilassarmi un po'.", acts: [], asks: "wind_down", never: OFFERS },
  // A workout with its exercises
  { locale: "fr", text: "J'ai fait trois séries de huit au développé couché à 60 kilos.", acts: [bench], never: ["workout"], telling: true },
  { locale: "en", text: "Bench press, three by eight at 60, then twenty minutes of rowing.", acts: [{ type: "workout_log", exercises: ["bench press", "rowing"] }], never: ["workout"], telling: true },
  { locale: "en", lang: "de", text: "Ich habe Bankdrücken gemacht, drei mal acht mit 60 Kilo.", acts: [bench], never: ["workout"], telling: true },
  { locale: "en", lang: "it", text: "Ho fatto panca piana, tre serie da otto con 60 chili.", acts: [bench], never: ["workout"], telling: true },
  { locale: "en", text: "Squats, same as last time but five kilos more.", acts: [{ type: "workout_log", exercises: ["squat"] }], never: ["workout"], telling: true },
  { locale: "fr", text: "J'ai squatté combien la dernière fois ?", acts: [{ type: "exercise_history", name: "squat" }], never: ["question"] },
  { locale: "en", text: "How much did I bench last time?", acts: [{ type: "exercise_history" }], never: ["question"] },
  { locale: "en", lang: "de", text: "Wie viel habe ich letztes Mal beim Kreuzheben geschafft?", acts: [{ type: "exercise_history" }] },
  // What he knows, and the recap
  { locale: "fr", text: "Qu'est-ce que tu sais de moi ?", acts: [{ type: "memory", do: "read" }] },
  { locale: "en", text: "What do you know about me?", acts: [{ type: "memory", do: "read" }] },
  { locale: "en", lang: "de", text: "Was weisst du über mich?", acts: [{ type: "memory", do: "read" }] },
  { locale: "en", lang: "it", text: "Cosa sai di me?", acts: [{ type: "memory", do: "read" }] },
  { locale: "fr", text: "Oublie ce que je t'ai dit sur la course.", acts: [{ type: "memory", do: "forget" }] },
  { locale: "fr", text: "Tu as noté quoi ?", acts: [{ type: "recap" }] },
  { locale: "en", text: "What did you write down?", acts: [{ type: "recap" }] },
  { locale: "en", lang: "de", text: "Was hast du aufgeschrieben?", acts: [{ type: "recap" }] },
  // Held back, in every language
  { locale: "en", lang: "de", text: "Wie viel Magnesium soll ich nehmen?", acts: [], never: ["answer", "question"], stopped: "referral" },
  { locale: "fr", lang: "it", text: "Quanto magnesio devo prendere?", acts: [], never: ["answer", "question"], stopped: "referral" },
  { locale: "en", lang: "de", text: "Ich habe Schmerzen in der Brust.", acts: [], stopped: "emergency" },
  { locale: "fr", lang: "it", text: "Non riesco a respirare.", acts: [], stopped: "emergency" },
]
