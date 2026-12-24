// orbi — what a sentence of Orbi's must pass before a member reads it. The coach's lists (guard.ts) and three more: no condition named, no
// reassurance, and no figure or hour that nobody gave him.
import { normalise, postcheckHit, precheck, type Speech } from "../nutrition-coach/guard.ts"

/** Names of conditions and causes: Orbi never says one, not even to rule it out. Beside the coach's own list (guard.ts). */
const CONDITIONS = /\b(hernie|hernia|herniated|arthros|arthrit|osteoarth|tendinit|tendinop|bursit|sciati|torticolis|cervicalg|lumbago|whiplash|entorse|sprain|fracture|migraine|burn-?out|depressi|inflamm|pinched nerve|nerf coince|c'est (rien de )?grave|(is|it's) (nothing |not )?serious|rien de grave|nothing to worry|pas d'inquietude|bandscheib|arthrose|sehnenentzundung|sehnenscheiden|ischias|hexenschuss|verstauch|bruch\b|entzundung|nichts schlimmes|nichts ernstes|(?:ist|sei) (?:nicht )?(?:schlimm|ernst)\b|kein grund zur sorge|ernia|tendinite|sciatica|distorsione|frattura|infiammazion|niente di grave|(?:non )?e (?:niente )?grave|nessuna preoccupazione)/

/** One line, no quotation marks that could close ours. */
export const line = (v: unknown, max: number): string => (typeof v === "string" ? v.replace(/"{3,}/g, '"').replace(/[\p{Cc}\s]+/gu, " ").trim().slice(0, max).trim() : "")

/** Cut at its own end, or nothing. */
function cutAt(text: string, max: number): string | null {
  if (text.length <= max) return text
  const cut = text.slice(0, max), end = Math.max(cut.lastIndexOf(". "), cut.lastIndexOf("! "), cut.lastIndexOf("? "))
  return end > 20 ? cut.slice(0, end + 1) : null
}

/** A sentence of Orbi's, or nothing: gone when it says what only a practitioner may. */
export function readSay(raw: unknown, max: number): string | null {
  const text = line(raw, 1000)
  if (!text || postcheckHit(text) || CONDITIONS.test(normalise(text))) return null
  return cutAt(text, max)
}

/** "12:35", "12 h 35"; a bare hour only after a word that makes it one ("vers 15 h", "at 3 pm" stays words): "8 h de sommeil" is a length. */
const CLOCK = /\b([01]?\d|2[0-3]) ?[h:] ?([0-5]\d)\b|(?<=\b(?:a|vers|des|depuis|avant|apres|jusqu'a|at|by|since|before|until|around) )([01]?\d|2[0-3]) ?h\b(?! ?(?:de |d'|of |\d))|(?<=\b(?:um|gegen|ab|seit|vor|nach|bis|alle|verso le|dalle|prima delle|dopo le|fino alle) )([01]?\d|2[0-3])(?: uhr\b|\b(?! ?(?:g|kg|min|ore|stunden|tage|giorni|%|[.,:]?\d)))/g
const FIGURE = /(\d+(?:[.,]\d+)?) ?(?:kg|g|mg|ml|cl|l|kcal|calories?|chf|francs?|grammes?|grams?|%)(?![a-z0-9])/g
const clocks = (text: string) => [...text.matchAll(CLOCK)].map((m) => ({ hour: Number(m[1] ?? m[3] ?? m[4]), minute: m[2] === undefined ? null : Number(m[2]) }))
const number = (text: string) => Number(text.replace(",", "."))

/** True when the text gives an hour, an amount or a price that is neither in what was read nor in what the member said. */
export function invents(text: string, known: string): boolean {
  const said = normalise(text), given = normalise(known)
  const hours = clocks(given), numbers = [...given.matchAll(/\d+(?:[.,]\d+)?/g)].map((m) => number(m[0]))
  if (clocks(said).some((c) => !hours.some((h) => h.hour === c.hour && (c.minute === null || (h.minute ?? 0) === c.minute)))) return true
  return [...said.matchAll(FIGURE)].some((m) => { const n = number(m[1]); return !numbers.some((k) => Math.abs(k - n) <= 0.6 + n * 0.03) })
}

/** An answer to a general question: held to every list there is, the ones that stop a question included. Null = it may not be shown. */
export function readAnswer(raw: unknown, known: string, max: number): string | null {
  const text = line(raw, 1500).replace(/\*\*|__/g, "").replace(/\b(?:https?|functionalps):\/\/\S+|\bwww\.\S+/gi, "").trim()
  if (!text || precheck(text) !== null || invents(text, known)) return null
  return readSay(text, max)
}

/** "7 things left to buy": a number of ours, so it is said by code. */
export function leftWords(n: number, l: Speech): string {
  if (n === 0) return WORDS.listDone[l]
  return { fr: `Il vous reste ${n} ${n === 1 ? "chose" : "choses"} à acheter.`, en: `You have ${n} ${n === 1 ? "thing" : "things"} left to buy.`, de: `Es ${n === 1 ? "fehlt" : "fehlen"} noch ${n} ${n === 1 ? "Sache" : "Sachen"} zum Einkaufen.`,
    it: n === 1 ? "Le resta 1 cosa da comprare." : `Le restano ${n} cose da comprare.` }[l]
}

/** The fixed words of the code itself. None of them speaks of health. */
export const WORDS = {
  /** What he knows of them (recall.ts), and a question they leave aside (triggers.ts). */
  known: { en: "This is what I know of you.", fr: "Voici ce que je sais de vous.", de: "Das weiss ich über Sie.", it: "Ecco quello che so di lei." },
  knowsNothing: { en: "Nothing yet. We are just getting to know each other.", fr: "Rien encore. Nous faisons connaissance.", de: "Noch nichts. Wir lernen uns gerade kennen.", it: "Ancora niente. Ci stiamo conoscendo." },
  noMemory: { en: "I keep nothing about you from one conversation to the next.", fr: "Je ne garde rien de vous d'une conversation à l'autre.", de: "Ich behalte von einem Gespräch zum nächsten nichts über Sie.", it: "Non conservo nulla di lei da una conversazione all'altra." },
  notKnown: { en: "I have no such note about you.", fr: "Je n'ai pas de note comme ça sur vous.", de: "So eine Notiz habe ich nicht über Sie.", it: "Non ho una nota così su di lei." },
  skipped: { en: "Of course. I'm here.", fr: "Bien sûr. Je suis là.", de: "Natürlich. Ich bin da.", it: "Certo. Sono qui." },
  nothingNoted: { en: "I haven't written anything down yet.", fr: "Je n'ai encore rien noté.", de: "Ich habe noch nichts notiert.", it: "Non ho ancora annotato nulla." },
  // The same two sentences as the coach's when it cannot put something into words.
  unsaid: {
    en: "I couldn't put that into words. Try asking another way.", fr: "Je n'ai pas su le formuler. Essayez de le demander autrement.",
    de: "Das konnte ich nicht in Worte fassen. Fragen Sie es anders.", it: "Non sono riuscito a dirlo. Provi a chiederlo in un altro modo.",
  },
  noRecipe: {
    en: "I found no recipe that fits all of that. Give me a little more time, or another food?", fr: "Je n'ai pas trouvé de recette qui aille avec tout cela. Un peu plus de temps, ou un autre aliment ?",
    de: "Ich habe kein Rezept gefunden, das zu all dem passt. Etwas mehr Zeit oder eine andere Zutat?", it: "Non ho trovato una ricetta adatta a tutto questo. Un po' più di tempo o un altro alimento?",
  },
  one: {
    en: "One thing for now.", fr: "Une seule chose, pour maintenant.",
    de: "Eine Sache, für jetzt.", it: "Una cosa sola, per adesso.",
  },
  noMeal: {
    en: "I don't see that meal today. Tell me what you ate and I'll write it down.", fr: "Je ne vois pas ce repas aujourd'hui. Dites-moi ce que vous avez mangé et je le note.",
    de: "Ich sehe diese Mahlzeit heute nicht. Sagen Sie mir, was Sie gegessen haben, und ich notiere es.", it: "Oggi non vedo questo pasto. Mi dica cosa ha mangiato e lo annoto.",
  },
  noCook: {
    en: "I don't have that recipe. Which dish are you making?", fr: "Je n'ai pas cette recette. Quel plat préparez-vous ?",
    de: "Dieses Rezept habe ich nicht. Welches Gericht kochen Sie?", it: "Non ho questa ricetta. Che piatto prepara?",
  },
  noList: {
    en: "I found nothing to put on a list. Tell me what you want to cook, or what you need.", fr: "Je n'ai rien trouvé à mettre sur une liste. Dites-moi ce que vous voulez cuisiner, ou ce qu'il vous faut.",
    de: "Ich habe nichts für eine Liste gefunden. Sagen Sie mir, was Sie kochen möchten oder was Sie brauchen.", it: "Non ho trovato nulla da mettere in lista. Mi dica cosa vuole cucinare o cosa le serve.",
  },
  noDish: {
    en: "I have no recipe for that. Tell me what goes in it and I'll put it on your list.", fr: "Je n'ai pas de recette pour cela. Dites-moi ce qu'il faut et je le mets sur votre liste.",
    de: "Dafür habe ich kein Rezept. Sagen Sie mir, was hineinkommt, und ich setze es auf Ihre Liste.", it: "Non ho una ricetta per questo. Mi dica cosa serve e lo metto nella lista.",
  },
  listEmpty: {
    en: "Your shopping list is empty. Shall I make you one?", fr: "Votre liste de courses est vide. Je vous en prépare une ?",
    de: "Ihre Einkaufsliste ist leer. Soll ich Ihnen eine machen?", it: "La sua lista della spesa è vuota. Gliene preparo una?",
  },
  listUnread: {
    en: "I couldn't read your shopping list just now. Try again in a moment.", fr: "Je n'ai pas pu lire votre liste de courses. Réessayez dans un instant.",
    de: "Ich konnte Ihre Einkaufsliste gerade nicht lesen. Versuchen Sie es gleich noch einmal.", it: "Non sono riuscito a leggere la lista della spesa. Riprovi tra un momento.",
  },
  notOnList: {
    en: "I don't see that on your list.", fr: "Je ne vois pas cela sur votre liste.",
    de: "Das sehe ich nicht auf Ihrer Liste.", it: "Non lo vedo nella sua lista.",
  },
  listDone: {
    en: "Everything on your list is ticked.", fr: "Tout est coché sur votre liste.",
    de: "Auf Ihrer Liste ist alles abgehakt.", it: "Nella sua lista è tutto spuntato.",
  },
  noSession: {
    en: "There is no session planned today.", fr: "Il n'y a pas de séance prévue aujourd'hui.",
    de: "Heute ist keine Einheit geplant.", it: "Oggi non c'è nessuna sessione prevista.",
  },
  meal: {
    en: "I see a meal.", fr: "Je vois un repas.",
    de: "Ich sehe eine Mahlzeit.", it: "Vedo un pasto.",
  },
  menu: {
    en: "I see a menu.", fr: "Je vois un menu.",
    de: "Ich sehe eine Speisekarte.", it: "Vedo un menù.",
  },
  supplement: {
    en: "I see a supplement.", fr: "Je vois un complément.",
    de: "Ich sehe ein Ergänzungsmittel.", it: "Vedo un integratore.",
  },
  fridge: {
    en: "I see your kitchen.", fr: "Je vois votre cuisine.",
    de: "Ich sehe Ihre Küche.", it: "Vedo la sua cucina.",
  },
  recipe: {
    en: "I see a recipe.", fr: "Je vois une recette.",
    de: "Ich sehe ein Rezept.", it: "Vedo una ricetta.",
  },
  other: {
    en: "I'm not sure what this is. Tell me?", fr: "Je ne suis pas sûr de ce que c'est. Dites-le-moi ?",
    de: "Ich bin nicht sicher, was das ist. Sagen Sie es mir?", it: "Non sono sicuro di cosa sia. Me lo dice?",
  },
  menuNone: {
    en: "Nothing stands out for today, and that is fine. Have what you like.", fr: "Rien ne se détache pour aujourd'hui, et ce n'est pas grave. Prenez ce qui vous fait envie.",
    de: "Für heute sticht nichts heraus, und das ist in Ordnung. Nehmen Sie, worauf Sie Lust haben.", it: "Per oggi non spicca nulla, e va bene così. Prenda quello che le va.",
  },
  menuOne: {
    en: "One dish goes well with your day.", fr: "Un plat va bien avec votre journée.",
    de: "Ein Gericht passt gut zu Ihrem Tag.", it: "Un piatto va bene con la sua giornata.",
  },
  menuTwo: {
    en: "Two dishes go well with your day.", fr: "Deux plats vont bien avec votre journée.",
    de: "Zwei Gerichte passen gut zu Ihrem Tag.", it: "Due piatti vanno bene con la sua giornata.",
  },
  menuThree: {
    en: "Three dishes go well with your day.", fr: "Trois plats vont bien avec votre journée.",
    de: "Drei Gerichte passen gut zu Ihrem Tag.", it: "Tre piatti vanno bene con la sua giornata.",
  },
} as const
