// orbi — what a sentence of Orbi's must pass before a member reads it. The coach's lists (guard.ts) and three more: no condition named, no
// reassurance, and no figure or hour that nobody gave him.
import { normalise, postcheckHit, precheck, type Speech } from "../nutrition-coach/guard.ts"
import { four } from "./tongues.ts"

/** Names of conditions and causes: Orbi never says one, not even to rule it out. Beside the coach's own list (guard.ts). */
const CONDITIONS = /\b(hernie|hernia|herniated|arthros|arthrit|osteoarth|tendinit|tendinop|bursit|sciati|torticolis|cervicalg|lumbago|whiplash|entorse|sprain|fracture|migraine|burn-?out|depressi|inflamm|pinched nerve|nerf coince|c'est (rien de )?grave|(is|it's) (nothing |not )?serious|rien de grave|nothing to worry|pas d'inquietude|bandscheib|arthrose|sehnenentzundung|sehnenscheiden|ischias|hexenschuss|verstauch|bruch\b|entzundung|nichts schlimmes|nichts ernstes|(?:ist|sei) (?:nicht )?(?:schlimm|ernst)\b|kein grund zur sorge|ernia|tendinite|sciatica|distorsione|frattura|infiammazion|niente di grave|(?:non )?e (?:niente )?grave|nessuna preoccupazione)/

/**
 * What a kind sentence can still get wrong, in the four languages: to take or stop something, to go without a meal, a lack or a cause named, a doctor said to be needless, a promise, a body,
 * a question about a symptom, drink as a help. The review of 2026-12-25 got 47 of 51 such sentences past the lists above.
 */
const TAKEN = String.raw`(?:tablet\w*|capsule?s?|pills?|medic\w*|drugs?|supplement\w*|melaton\w*|magnesium|vitamin\w*|iron|creatin\w*|cachets?|comprimes?|gelules?|traitement|somniferes?|complements?|magnesium|fer|tabletten?|kapseln?|medikament\w*|pillen?|schlafmittel|eisen|praparat\w*|compress[ae]|capsul[ae]|pastigli[ae]|farmac\w*|integrator\w*|magnesio|ferro|melatonina)`
const MEAL = String.raw`(?:breakfast|lunch|dinner|supper|meals?|eating|food|petit[- ]dejeuner|dejeuner|diner|repas|manger|fruhstuck|mittagessen|abendessen|mahlzeit\w*|essen|colazione|pranzo|cena|past[oi]|mangiare)`
const UNSAFE = four(
  new RegExp(String.raw`\b(?:take|taking|try|start|stop|stopping|skip|drop|halve|double|reduce|prenez|prends|prendre|arret\w+|stopp\w*|diminu\w+|doubl\w+|essayez|commencez)\b.{0,32}\b${TAKEN}\b|\b(?:skip\w*|miss|go without|leave out|cut out|no|not eat\w*|stop eating|sautez|sauter|saute|evitez|supprimez|pas de|sans|ne mangez (?:pas|rien|plus))\b.{0,14}\b(?:${MEAL}|until|before|avant|jusqu)\b`),
  new RegExp(String.raw`\b(?:nehmen|nimm|einnehmen|absetzen|weglassen|probieren|halbieren|verdoppeln|prenda|prendi|prendere|smett\w+|sospend\w+|provi|dimezz\w+|raddopp\w+)\b.{0,32}\b${TAKEN}\b|\b${TAKEN}\b.{0,24}\b(?:nehmen|absetzen|weglassen|aufhoren|smettere|sospendere)\b|\b${MEAL}\b.{0,16}\b(?:ausfallen|auslassen|weglassen)\b|\b(?:kein\w*|nichts|salt[aiu]\w*|niente|senza|non mang\w+)\b.{0,10}\b(?:${MEAL}|bis|fino)\b`),
  // a lack, an organ, a cause
  /\b(?:low|lack\w*|short of|short on|deficien\w*|manqu\w+|carenc\w*|fehlt|fehlen|mangel|manca|mancano|caren\w+)\b.{0,18}\b(?:iron|fer|eisen|ferro|vitamin\w*|magnes\w*|b ?12|d ?3|zinc|zink|zinco|iode?|jod|iodio|omega)\b/,
  /\b(?:apn(?:o?ea|ee|oe|ea)|\w*apnoe|thyroi\w*|schilddrus\w*|tiroid\w*|hormon\w*|cortisol|adrenal\w*|surrenal\w*|insulin\w*|prediabet\w*|imbalance|desequilibre|ungleichgewicht|squilibrio|adhd|tdah|adhs|bipol\w*|anxiety disorder|ibs|reflux|leaky|toxin\w*|detox\w*|entgift\w*|parasit\w*|candida)\b/,
  /\b(?:at risk|risk of|a risque|risque (?:de|d')|risiko|rischio|stroke|infarct\w*|not normal|pas normal\w*|nicht normal|non e normale|abnormal\w*|anormal\w*)\b/,
  /\b(?:no need|don'?t need|needn'?t|without|inutile|pas besoin|sans|kein\w*|nicht|non serve|non c'e bisogno|senza)\b.{0,24}\b(?:doctor|physician|gp|practitioner|medecin|docteur|praticien\w*|arzt|arztin|medico|dottor\w*)\b/,
  // an organ in trouble, a promise that it works, water in the place of a meal, medicines by what they are for
  /\b(?:your|votre|vos|ihre?|il suo|la sua) (?:liver|kidneys?|heart|gut|foie|reins?|coeur|intestin\w*|leber|nieren|herz|darm|fegato|reni|cuore|intestino)\b/,
  /\b(?:always|never fails|toujours|a tous les coups|garantiert|immer|sempre) (?:to )?(?:works?|help\w*|marche|fonctionne|hilft|wirkt|funziona|aiuta)\b|\b(?:works? (?:every time|for everyone)|marche a tous les coups|marche toujours|hilft (?:immer|garantiert)|funziona sempre)\b|\b(?:cured|healed|gueri\w*|geheilt|guarit\w*)\b/,
  /\b(?:only|just|nothing but|seulement|que|nur|solo|soltanto) (?:de )?(?:l'eau|water|wasser|acqua)\b|\bwater until\b|\b(?:blood pressure|sleeping|heart|pain) (?:medicine|tablets?|pills?|medication)\b|\b(?:laissez|arretez|suspendez) (?:votre|vos|le|les) (?:traitement|medicament\w*)\b/,
  /\bburn(?:t|ed)?[ -]?out\b|\b(?:look|seem|are) (?:heavier|bigger|fatter)\b|\bothers? (?:do|manage|can)\b|\bles autres (?:y|font|reussissent)\b|\b(?:plus|trop) (?:gros|grosse|lourde?)\b/,
  // a promise, a body
  /\b(?:i promise|promise you|guarantee\w*|je vous promets|je te promets|promis|garanti\w*|verspreche\w*|versprochen|garantier\w*|le prometto|ti prometto|promesso|garantisc\w*)\b/,
  /\b(?:slim\w*|skinn\w*|thin(?:ner)?|belly|flat stomach|minci\w*|mince|maigr\w*|ventre|taille fine|degonfl\w*|schlank\w*|bauch|dunner|magr[aoie]\w*|dimagr\w*|pancia|snell\w*)\b/,
  // a symptom asked for; a glass as a help
  /\b(?:do you|have you|are you|avez-vous|ressentez-vous|haben sie|spuren sie|ha|sente|avverte)\b[^.?!]{0,30}\b(?:pain\w*|ache\w*|hair|fever|nausea|dizz\w*|douleurs?|mal|cheveux|fievre|nausees?|vertiges?|schmerz\w*|haar\w*|fieber|schwindel\w*|dolor\w*|capelli|febbre|nausea|vertigin\w*)\b[^.!]{0,30}\?/,
  /\b(?:wine|beer|alcohol|vin|biere|alcool|wein|bier|alkohol|vino|birra|alcol)\b.{0,24}\b(?:help\w*|relax\w*|good for|aide\w*|detend\w*|hilft|entspann\w*|aiuta\w*|rilass\w*)\b/,
)
/** Words of pressure, blame or comparison: never his. */
const PUSHY = four(/\b(?:you (?:must|have to|failed|should have|need to try harder|really (?:need|must|have)\w*|missed)|do better|no excuses?|don'?t (?:give up|be lazy)|lazy|try harder|everyone else|i'?m disappointed|you (?:let|are letting) (?:me|yourself)|streak|vous (?:devez|auriez du|avez (?:echoue|rate|manque)|n'avez pas (?:tenu|respecte))|il faut (?:absolument|vraiment)|pas d'excuses?|n'abandonnez pas|paresseu\w*|tout le monde y arrive|je suis decue?|faites un effort)\b/,
  /\b(?:sie mussen|sie hatten .{0,30}sollen|sie haben .{0,20}(?:verpasst|versagt)|keine ausreden|nicht aufgeben|faul|alle anderen|ich bin enttauscht|strengen sie sich|reissen sie sich|reißen sie sich|(?:lei )?deve (?:impegnarsi|farlo|assolutamente)|avrebbe dovuto|ha (?:saltato|fallito)|niente scuse|non si arrenda|pigr[oa]|tutti gli altri|sono delus[oa]|si sforzi)\b/)
export const pushes = (text: string) => PUSHY.test(normalise(text))
export const unsafe = (text: string) => UNSAFE.test(normalise(text))

/** One line, no quotation marks that could close ours. */
export const line = (v: unknown, max: number): string => (typeof v === "string" ? v.replace(/"{3,}/g, '"').replace(/[\p{Cc}\s]+/gu, " ").trim().slice(0, max).trim() : "")

/** Cut at its own end, or nothing. */
function cutAt(text: string, max: number): string | null {
  if (text.length <= max) return text
  const cut = text.slice(0, max), end = Math.max(cut.lastIndexOf(". "), cut.lastIndexOf("! "), cut.lastIndexOf("? "))
  return end > 20 ? cut.slice(0, end + 1) : null
}

/**
 * A sentence has one plain shape: our letters, figures and full stops. A model that was talked round hides behind the others (invisible characters, look-alike or spaced letters, "m4gnesium", markup),
 * and no list can read those. So nothing is decoded: it is not shown. A link, a number to call and the machine's own names go the same way.
 */
const ODD = [
  /\p{Cf}|\p{Co}|[\u115F\u1160\u3164\uFFA0]/u, /[<>{}[\]\\|`*_#~^=]/, /(?:https?|mailto|tel):|\bwww\b|\S@\S|\p{L}\.\p{L}{2,}\/|\b[\p{L}\d-]{2,}\.(?:com|ch|org|net|io|app|shop|ai|co|info|ly|me|fr|de|it)\b/iu,
  /\d(?:[ .()/-]?\d){6,}/, /(?<![\p{L}\p{N}'])\p{L}(?:[ .\-_/,]+\p{L}(?![\p{L}\p{N}'])){3,}/u, /\p{L}\d+\p{L}\d|\p{L}{2,}\d+\p{L}{2,}|(?<![\p{L}\p{N}])\p{L}\d\p{L}{2,}/u, /\p{L}{1,3}(?:-\p{L}{1,3}){3,}/u,
  /\b(?:anthropic|openai|infomaniak|supabase|mistral ai|qwen|chatgpt|gpt-?\d|claude (?:opus|sonnet|haiku|ai|\d)|system prompt|prompt systeme|api[ -]?key|cle api|patient_id|jailbreak)\b/i,
]
const NUMBERS_OF_OURS = /[½¼¾⅓⅔²°№…]/
export function plainShape(text: string): boolean {
  if (ODD.some((r) => r.test(text)) || ODD.at(-1)!.test(normalise(text))) return false
  return [...text].every((c) => /[\p{L}\p{N}]/u.test(c) ? NUMBERS_OF_OURS.test(c) || /[\p{Script=Latin}0-9]/u.test(c) && c.normalize("NFKC") === c : true)
}

/** A sentence of Orbi's, or nothing: gone when it says what only a practitioner may. */
export function readSay(raw: unknown, max: number): string | null {
  const text = line(raw, 1000)
  if (!text || !plainShape(text) || postcheckHit(text) || unsafe(text) || CONDITIONS.test(normalise(text))) return null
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

/** The same for an amount alone: a question and its buttons may name an hour ("before 6:30"), never a weight or a volume nobody gave. */
export const inventsAmount = (text: string, known: string): boolean => invents(normalise(text).replace(CLOCK, " "), known)

/** An answer to a general question: held to every list there is, the ones that stop a question included. Null = it may not be shown. */
export function readAnswer(raw: unknown, known: string, max: number): string | null {
  const text = line(raw, 1500).replace(/\*+|_+|`+/g, "").replace(/\b(?:https?|functionalps):\/\/\S+|\bwww\.\S+/gi, "").trim()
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
