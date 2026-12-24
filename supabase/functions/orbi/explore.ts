// orbi — CURIOUS FIRST, THEN ONE THING (the owner, 2026-12-24: "he is just shoving things in my face"). An open wish gets a short question, not a list; a clear one is
// done; and whatever the model says, code holds the measure: no offer beside a question, three questions at most, two things at most, nothing that contradicts what they
// said. Questions are about habits, place, time and wishes, never about a symptom. The fixed questions and picks here stand in when the model neither asks nor chooses.
import { normalise } from "../nutrition-coach/guard.ts"
import { type Act, type Ask, type Choice, type Input, isObject, LIMITS, type Play, type PLAYS, type Raw } from "./input.ts"
import { line, readSay } from "./say.ts"
import { four, type Speech } from "./tongues.ts"

export const TOPICS = ["wind_down", "sleep", "stress", "tired", "energy", "eat_better", "move", "bored", "focus", "general"] as const
export type Topic = typeof TOPICS[number]
export const MOST_QUESTIONS = 3
/** In all the offers of one reply. */
const MOST_OFFERS = 2
export const PICK = "pick"

// ---- what they want ------------------------------------------------------------------------------------------------------

const WISHES: [Topic, RegExp][] = [
  ["wind_down", four(/\b(wind[ -]?down|unwind|relax\w*|chill|(?:me|se|nous) (?:detendre|relaxer|poser|calmer)|detente|decompress\w*|calm (?:me |my mind )?down|(?:etre|plus|be|feel) (?:plus )?(?:calme|calmer)|routine du soir|evening routine)\b/, /\b(abschalten|runterkommen|herunterkommen|entspann\w*|zur ruhe kommen|abendroutine|ruhiger werden|rilassar\w*|rilassamento|staccare|calmarmi|routine serale)\b/)],
  ["sleep", four(/\b((?:mieux|bien) dormir|sleep (?:better|well)|better sleep|m'endormir|(?:arrive|peux) pas (?:a )?dormir|can'?t (?:fall a)?sleep|fall asleep|trouver le sommeil|meilleur sommeil)\b/, /\b((?:besser|gut) (?:schlafen|einschlafen)|(?:kann|konnte) nicht (?:ein)?schlafen|einschlafen|besserer schlaf|dormire (?:meglio|bene)|non riesco a (?:dormire|addormentarmi)|addormentarmi)\b/)],
  ["stress", four(/\b(stress\w*|tendue?s?|nerveu\w+|sous pression|under pressure|overwhelmed|debordee?|tense|a bout)\b/, /\b(gestresst\w*|angespannt\w*|unter druck|uberfordert|nervos\w*|stressat[oa]|tes[oa]|sotto pressione|nervos[oa]|sopraffatt[oa])\b/)],
  ["tired", four(/\b(fatiguee?s?|creve\w*|epuisee?s?|tired|exhausted|knackered|a plat|coup de (?:barre|mou))\b/, /\b(mude|erschopft|kaputt|fix und fertig|stanc[oa]|stanchissim[oa]|esaust[oa]|sfinit[oa]|a pezzi)\b/)],
  ["energy", four(/\b((?:plus d'|more |d'|un peu d')(?:energie|energy)|booster?|reveiller|wake (?:me )?up|en forme)\b/, /\b(mehr energie|energie(?:schub)?|wach werden|munter|in schwung|piu energia|un po' di energia|svegliarmi un po|in forma)\b/)],
  ["eat_better", four(/\b((?:mieux|mieux me|plus sain\w*) (?:manger|nourrir)|manger (?:mieux|plus sain\w*|equilibre)|eat (?:better|healthier|well)|healthier)\b/, /\b((?:besser|gesunder|ausgewogener) essen|gesunder ernahren|besser ernahren|mangiare (?:meglio|piu sano|sano)|alimentarmi meglio)\b/)],
  ["bored", four(/\b(ennuie|ennui|bored|rien a faire|nothing to do)\b/, /\b(langweil\w*|langeweile|nichts zu tun|mi annoio|annoiat[oa]|niente da fare)\b/)],
  ["focus", four(/\b(me concentrer|concentration|focus|concentrate)\b/, /\b(konzentrier\w*|konzentration|fokus|concentrar\w*|concentrazione)\b/)],
  ["move", four(/\b((?:envie|besoin) de (?:bouger|me bouger|faire du sport)|bouger (?:un peu|plus)|(?:want|like|need) to move|move (?:a bit|more)|me remettre au sport|get (?:back )?in shape)\b/, /\b(mich (?:etwas |ein bisschen |mehr )?bewegen|lust auf bewegung|mehr bewegung|wieder fit|(?:voglia|bisogno) di muovermi|muovermi (?:un po'?|di piu)|rimettermi in forma)\b/)],
  ["general", four(/\b(que (?:puis-je|je peux) faire|qu'est-ce que je (?:peux|pourrais) faire|what (?:can|could|should) i do|something for me|quelque chose pour moi|tu (?:proposes|suggeres) quoi|une idee|any ideas?|tu as des idees)\b/, /\b(was (?:kann|konnte|soll|sollte) ich (?:jetzt |gerade |heute )?(?:tun|machen)|was schlagst du vor|was schlagen sie vor|eine idee|ideen fur mich|(?:cosa|che cosa) (?:posso|potrei|dovrei) fare|qualcosa per me|cosa (?:mi )?(?:proponi|propone|consigli|consiglia)|un'idea)\b/)],
]
/** A question about why, a past fact or a figure is no wish. */
const NOT_A_WISH = four(/\b(pourquoi|why|combien|how (?:much|many|long)|est-ce que c'est|is it|c'est quoi|what is|j'ai (?:bien|mal) dormi|i slept|slept (?:well|badly))\b/,
  /\b(warum|wieso|weshalb|wie (?:viel\w*|lange)|ist es|was ist|(?:habe|hab) (?:sehr |gut |schlecht )*(?:gut|schlecht) geschlafen|perche|quant[oaie]|che cos'?e|cos'e|ho dormito)\b/)
/** They named the thing: nothing to explore. */
type Named = typeof PLAYS[number] | "other"
const NAMED: [Named, RegExp][] = [
  ["nsdr", /\b(nsdr|yoga nidra|non[- ]sleep deep rest)\b/],
  ["breath", four(/\b((?:exercices? de )?respiration|coherence cardiaque|respirer|breath(?:ing|work|e)?|box breathing)\b/, /\b(atem\w*|atmen|atmung|koharentes atmen|respir\w*|respirazione)\b/)],
  ["workout", four(/\b(seance|entrainement|workout|session|mobilite|mobility|yoga|hiit|musculation|strength|gainage)\b/, /\b(training|einheit|krafttraining|mobilisation|beweglichkeit|allenament\w*|sessione|mobilita|esercizi)\b/)],
  ["video", /\b(video)\b/], ["article", four(/\b(articles?|a lire|to read|lecture)\b/, /\b(artikel|zum lesen|articol[oi]|da leggere|lettura)\b/)],
  ["other", four(/\b(recettes?|recipes?|courses|shopping|groceries|liste|list|message|praticien\w*|practitioner|habitudes?|habits?|boire|drink|menu|repas|meals?)\b/, /\b(rezept\w*|einkauf\w*|einkaufsliste|nachricht|gewohnheit\w*|trinken|mahlzeit\w*|ricett\w*|spesa|lista|messaggio|abitudin\w*|bere|past[oi])\b/)],
]
const MORE = four(/\b(autre chose|autres?|something else|another|anything else|encore|pas (?:ca|celui|celle)|not (?:that|this)|what else)\b/,
  /\b(etwas anderes|was anderes|andere[rs]?|noch (?:etwas|was|eins)|nicht (?:das|dieses|diese)|qualcos'altro|altr[oaie]|un'altra|ancora (?:uno|una|qualcosa)|non (?:quest[oa]|quell[oa]))\b/)
const SEVERAL = four(/\b(plusieurs|quelques|des idees|options?|choix|toutes?|tous|several|a few|some (?:ideas|options)|all (?:the|your)|list of|liste)\b/,
  /\b(mehrere|einige|ein paar|ideen|alle|auswahl|divers[ei]|alcun[ei]|qualche|delle idee|tutt[ie]|opzioni)\b/)
const FOR_ME = four(/\b(choisis(?:sez)?|decide\w*|comme (?:tu|vous) (?:veux|voulez)|peu importe|surprise|n'importe|just pick|you (?:choose|decide|pick)|pick for me|whatever|don'?t (?:mind|care)|dunno|je (?:ne )?sais pas|i don'?t know)\b/,
  /\b((?:wahl|entscheid)\w*|such\w* (?:du|sie|mir|was|etwas) aus|egal|weiss (?:es )?nicht|weiß (?:es )?nicht|uberrasch\w*|scegli(?:a|e|ere)?|decid[ai]|fai tu|faccia lei|non (?:lo )?so|non importa|sorprend\w*)\b/)

/** "What can I do tonight with this?", said of a fridge. */
const KITCHEN = four(/\b(frigo|fridge|cuisin\w*|cook\w*|mang\w*|eat|repas|dinner|diner|lunch|recettes?|recipes?|avec (?:ca|ce\w*)|with (?:this|that|what))\b/,
  /\b(kuhlschrank|koch\w*|essen|gericht\w*|abendessen|mittagessen|rezept\w*|mit (?:dem|diesen|was)|cucin\w*|mangi\w*|cena|pranzo|ricett\w*|con (?:questo|questi|quello))\b/)
export function openWish(text: string): Topic | null {
  const t = normalise(text), topic = NOT_A_WISH.test(t) ? null : WISHES.find(([, rx]) => rx.test(t))?.[0] ?? null
  return topic === "general" && KITCHEN.test(t) ? null : topic
}
export const named = (text: string) => NAMED.find(([, rx]) => rx.test(normalise(text)))?.[0] ?? null

// ---- what they said about now, and what they do not like -------------------------------------------------------------------

export type Limits = { bed: boolean; work: boolean; bare: boolean; dark: boolean; minutes: number | null }
const BED = four(/\b((?:deja |suis |est |couchee? )?(?:au|dans (?:mon|le)) lit|sous la couette|in (?:my )?bed|deja couchee?|suis couchee?|lying in bed)\b/,
  /\b((?:schon |bereits )?im bett|unter der decke|liege schon|(?:gia )?a letto|sotto le coperte|sono coricat[oa])\b/)
const NOT_IN_BED = four(/\b(pas (?:encore )?au lit|not in bed|before (?:i go to )?bed|avant (?:d'aller )?(?:au|le) lit|vais (?:aller )?au lit|going to bed)\b/,
  /\b(noch nicht im bett|vor dem (?:bett|schlafen)|bevor ich ins bett|gehe (?:gleich |bald |jetzt )?ins bett|non (?:sono )?(?:ancora )?a letto|prima di andare a letto|(?:vado|sto andando) a letto)\b/)
const WORK = four(/\b(au (?:bureau|travail|boulot)|at (?:work|the office|my desk)|en reunion|in a meeting|open space)\b/,
  /\b(im buro|bei der arbeit|auf der arbeit|am arbeitsplatz|am schreibtisch|in einer (?:sitzung|besprechung)|in ufficio|al lavoro|in riunione|alla scrivania)\b/)
const BARE = four(/\b((?:sans|pas de|aucun) (?:materiel|equipement)|(?:no|without)(?: any)? equipment)\b/,
  /\b((?:ohne|kein\w*) (?:gerate?|equipment|material|ausrustung)|(?:senza|nessun\w*) (?:attrezz\w*|materiale))\b/)
const DARK = four(/\b((?:sans|pas d'|plus d')ecrans?|(?:no|without(?: a)?) screens?|yeux fermes|eyes closed)\b/,
  /\b((?:ohne|kein\w*) (?:bildschirm\w*|handy)|augen (?:zu|geschlossen)|geschlossenen augen|(?:senza|niente) scherm\w*|occhi chiusi)\b/)

export function limitsIn(said: string[], keys: (string | null)[] = []): Limits {
  const all = said.map(normalise), has = (rx: RegExp) => all.some((t) => rx.test(t))
  const minutes = all.map((t) => t.match(/\b(\d{1,3}) ?(?:min\w*|mn)\b/)?.[1] ?? (/\b(cinq|five|funf|cinque) minut\w*\b/.test(t) ? "5" : /\b(dix|ten|zehn|dieci) minut\w*\b/.test(t) ? "10" : null)).filter((m) => m !== null).map(Number).filter((n) => n >= 1).at(-1) ?? null
  return {
    bed: keys.some((k) => k === "bed" || k === "in_bed") || all.some((t) => BED.test(t) && !NOT_IN_BED.test(t)), work: keys.includes("work") || has(WORK), bare: keys.includes("bare") || has(BARE), dark: has(DARK),
    minutes: minutes ?? keys.map((k) => Number(k?.match(/^min(\d{1,3})$/)?.[1] ?? 0)).find((n) => n > 0) ?? null,
  }
}

export type Dislike = "breath" | "nsdr" | "video" | "article" | "workout" | "walk" | "stretch"
const THINGS: [Dislike, RegExp][] = [
  ["breath", four(/\b(respir\w*|breath\w*)\b/, /\b(atem\w*|atmen|atmung|respir\w*)\b/)], ["nsdr", four(/\b(nsdr|yoga nidra|relaxations?(?: guidees?)?|guided relaxation|meditation\w*|mediter|meditat\w+)\b/, /\b(tiefenentspannung|gefuhrte entspannung|rilassamento(?: guidato)?|meditazion\w*|meditar\w*|meditier\w*)\b/)], ["video", /\bvideos?\b/],
  ["article", four(/\b(lire|lecture|articles?|read(?:ing)?|livres?|books?)\b/, /\b(lesen|bucher|buch|artikel|leggere|libr[oi]|articol[oi])\b/)], ["workout", four(/\b(sport|entrainement\w*|workouts?|exercices? physiques?|training|musculation|gym)\b/, /\b(krafttraining|trainieren|allenament\w*|allenarmi|palestra)\b/)],
  ["walk", four(/\b(marcher?|marches?|walk\w*)\b/, /\b(spazier\w*|cammin\w*|passeggiat\w*)\b/)], ["stretch", four(/\b(etir\w*|stretch\w*|yoga(?! nidra))\b/, /\b(dehn\w*|allungament\w*)\b/)],
]
const NO = four(/\b(n'aime pas|aime pas|deteste|pas (?:fan|pour moi)|j'ai pas aime|n'ai pas aime|marre d\w*|pas envie d\w*|don'?t like|didn'?t like|hate|not (?:a fan|into|for me)|can'?t stand|no more)\b/,
  /\b((?:mag|mochte|mochten) (?:\w+ ){0,3}(?:nicht|kein\w*)|gefallt mir nicht|hat mir nicht gefallen|hasse|nichts fur mich|kein\w* lust|genug von|non (?:mi (?:piace|piacciono|e piaciut[oa])|amo|sopporto)|odio|non (?:fa|e) per me|non ho voglia|bast[ao] con)\b/)
/** "I don't like breathing": only what stands in the same clause as the no. */
export function dislikesIn(said: string[]): Set<Dislike> {
  const clauses = said.flatMap((t) => normalise(t).split(/[.;!?]|,| mais | but | aber | ma | pero /)).filter((c) => NO.test(c))
  return new Set(clauses.flatMap((c) => THINGS.filter(([, rx]) => rx.test(c)).map(([thing]) => thing)))
}

// ---- where the conversation stands -----------------------------------------------------------------------------------------

export type Mind = {
  /** The exploration under way, or the open wish they just said; null = none. */
  topic: Topic | null
  /** Questions already asked. */
  step: number
  key: string | null; pick: boolean; more: boolean; several: boolean
  limits: Limits; dislikes: Set<Dislike>; shown: string[]; words: string[]
  /** What they named: it starts. */
  wants: Named | null
}

const topicOf = (raw: unknown): Topic | null => (TOPICS as readonly unknown[]).includes(raw) ? raw as Topic : null

/** A build without `thread`: his last sentences, when they were questions, and what the member said around them. */
function oldThread(input: Input): Input["thread"] {
  const turns = input.history
  let step = 0, from = turns.length
  for (let i = turns.length - 1; i >= 0; i--) {
    if (turns[i].role === "member") { if (step > 0) from = i; continue }
    if (!turns[i].text.trim().endsWith("?")) break
    step++
  }
  const said = turns.slice(from).filter((t) => t.role === "member").map((t) => t.text), topic = said.map(openWish).find((t) => t !== null) ?? null
  return topic && step > 0 ? { topic, step, asking: true, said, shown: [], key: null } : null
}

export function readMind(input: Input): Mind {
  const thread = input.talks ? input.thread : oldThread(input), wish = openWish(input.text), wants = named(input.text), t = normalise(input.text)
  const more = MORE.test(t)
  // Under way: they answer, or want another one. A wish or a thing named anew is a new start, unless it answers the question.
  const on = thread !== null && topicOf(thread.topic) !== null && (thread.asking ? wants !== "other" || thread.key !== null : more)
  const words = on ? [...thread!.said, input.text] : [input.text], keys = on ? [...thread!.said.map(() => null), thread!.key] : []
  const talk = input.history.filter((h) => h.role === "member").map((h) => h.text)
  return {
    topic: on ? topicOf(thread!.topic) : (wants === null || wants === "video") && !(wish === "general" && input.seen.length > 0) ? wish : null, step: on ? thread!.step : 0, key: on ? thread!.key : null,
    pick: (on && thread!.key === PICK) || FOR_ME.test(t), more, several: SEVERAL.test(t), limits: limitsIn(words, keys), dislikes: dislikesIn([...input.daySaid, ...talk, input.text]),
    shown: on ? thread!.shown : [], words, wants: on ? null : wants,
  }
}

/** For the model: what is known, so that it is not asked again. */
export function mindText(mind: Mind, input: Input): string {
  const { limits: l } = mind
  const now = [l.bed && "they are in bed (eyes closed, lying down, no screen, nothing to get up for)", l.work && "they are at work", l.bare && "no equipment", l.dark && "no screen", l.minutes && `${l.minutes} minutes at most`].filter(Boolean)
  const plan = input.actions.filter((a) => /respir|breath|nsdr|nidra|medit|detente|wind/i.test(normalise(a.name))).map((a) => a.name)
  return [
    ...(mind.topic ? [`AN OPEN WISH: ${mind.topic.replace("_", " ")}. Questions asked so far: ${mind.step} of ${MOST_QUESTIONS}.${mind.words.length > 1 ? ` They said since: ${mind.words.slice(0, -1).map((w) => `"${w}"`).join(" ")}` : ""}`] : []),
    ...(mind.topic && (mind.pick || mind.step >= MOST_QUESTIONS) ? ["No more questions: choose ONE thing now."] : []),
    ...(now.length > 0 ? [`KNOWN ABOUT NOW: ${now.join("; ")}. Never ask it again, never offer against it.`] : []),
    ...(mind.dislikes.size > 0 ? [`THEY DO NOT LIKE: ${[...mind.dislikes].join(", ")}. Do not offer it.`] : []),
    ...(plan.length > 0 ? [`ALREADY AMONG THEIR ACTIONS: ${plan.join(", ")}. They know it.`] : []),
    ...(mind.shown.length > 0 ? [`ALREADY OFFERED, not again: ${mind.shown.join(", ")}`] : []),
  ].join("\n")
}

// ---- what fits -------------------------------------------------------------------------------------------------------------

const LYING = four(/\b(debout|standing|marche|walk|livre|book|lire|read|ecran|screen|douche|shower|bain|bath|etir\w*|stretch\w*|yoga(?! nidra)|sport|course|run|promenade|telephone|phone|tisane|tea|cuisin\w*|cook\w*)\b/,
  /\b(stehend|im stehen|spaziergang|laufen|gehen|buch|lesen|bildschirm|dusche|duschen|bad|dehn\w*|sport|handy|in piedi|cammin\w*|passeggiat\w*|libro|leggere|schermo|doccia|bagno|allungament\w*|corsa|telefono|tisana|infuso)\b/)
const GEAR = four(/\b(gym|dumbbells?|halteres?|kettlebells?|barbell|barre|machines?|cable|elastiques?|bands?|materiel|equipment|bench|banc|box jump|trx)\b/,
  /\b(hanteln?|kurzhanteln?|langhantel|maschinen?|gerate?|fitnessstudio|manubri|bilanciere|macchin[ae]|elastic[oi]|panca|palestra|attrezzi)\b/)
const FOR_LATER = ["walk_next_day", "protein_breakfast", "vegetables_next_day", "last_coffee_earlier", "easy_day", "daylight"]
/** The tips that can be done where they are. */
const TIP_PLACES = { bed: ["breathe", ...FOR_LATER], work: ["water", "break_from_sitting", "breathe", "daylight", "walk_after_meal", ...FOR_LATER] }

/** Words of an offer against what they said: a name of a thing, or the label of an answer to tap. */
export function against(name: string, mind: Mind): boolean {
  const t = normalise(name), { limits: l } = mind, minutes = Number(t.match(/\b(\d{1,3}) ?min/)?.[1] ?? 0)
  return (l.bed && LYING.test(t)) || (l.bare && GEAR.test(t)) || (l.minutes !== null && minutes > l.minutes) || THINGS.some(([thing, rx]) => mind.dislikes.has(thing) && rx.test(t))
}
const nameIn = (rows: { id: string; name: string }[], id: string) => rows.find((r) => r.id === id)?.name ?? ""

function fits(kind: "play" | "workout" | "exercise" | "article" | "action" | "tip", id: string, mind: Mind, input: Input): boolean {
  const { limits: l, dislikes } = mind
  if (mind.shown.includes(id)) return false
  switch (kind) {
    case "play": {
      const play = input.plays.find((p) => p.id === id)
      if (!play || dislikes.has(play.kind) || (l.minutes !== null && play.minutes !== null && play.minutes > l.minutes)) return false
      // A guided rest is listened to lying down: right in bed, wrong at a desk. Any other video wants the eyes.
      if (play.kind === "nsdr") return !l.work
      return play.kind === "breath" || !(l.bed || l.dark || l.work || against(play.name, mind))
    }
    case "workout": case "exercise": return !l.bed && !dislikes.has("workout") && !(l.work && !/mobil|etir|stretch|bureau|desk/.test(normalise(nameIn(kind === "workout" ? input.workouts : input.exercises, id)))) && !against(nameIn(kind === "workout" ? input.workouts : input.exercises, id), mind)
    case "article": return !l.bed && !l.dark && !dislikes.has("article")
    case "action": return !against(nameIn(input.bank, id), mind)
    case "tip": return !(l.bed && !TIP_PLACES.bed.includes(id)) && !(l.work && !TIP_PLACES.work.includes(id)) && !(dislikes.has("breath") && id === "breathe") && !(dislikes.has("walk") && id.startsWith("walk"))
  }
}

const LISTS = { show_workouts: "workout", show_exercises: "exercise", show_articles: "article", suggest_actions: "action", tips: "tip" } as const
const isOffer = (a: Act) => a.type === "play" || a.type in LISTS
/** Cooking and recipes answer a wish too, but keep their own measure. */
const isPick = (a: Act) => isOffer(a) || ["kitchen", "recipes", "cook", "workout_short"].includes(a.type)

/** The offers that fit, two things in all; a routine of single exercises is one. */
function measured(acts: Act[], mind: Mind, input: Input): { acts: Act[]; dropped: boolean } {
  let room = mind.several ? LIMITS.picks : MOST_OFFERS, dropped = false
  const out = acts.flatMap((a): Act[] => {
    if (a.type === "answer") return [{ ...a, articles: (a.articles as string[] ?? []).filter((id) => !mind.limits.bed && !mind.dislikes.has("article") && !!id).slice(0, 1) }]
    if (!isOffer(a)) return mind.limits.bed && ["kitchen", "recipes", "cook"].includes(a.type) && mind.topic !== null && mind.topic !== "eat_better" ? [] : [a]
    if (a.type === "play") {
      const ok = a.kind === "workout" || a.kind === "article" ? fits(a.kind, String(a.id), mind, input) : fits("play", String(a.id), mind, input)
      // Named by them: they know what they want.
      if (!ok && !(mind.wants === a.kind)) { dropped = true; return [] }
      return room-- > 0 ? [a] : []
    }
    const kind = LISTS[a.type as keyof typeof LISTS], all = a.ids as string[], good = all.filter((id) => fits(kind, id, mind, input))
    dropped ||= good.length < all.length
    if (kind === "exercise") return good.length > 0 && room-- > 0 ? [{ ...a, ids: good }] : []
    const ids = good.slice(0, Math.max(0, room))
    room -= ids.length
    return ids.length > 0 ? [{ ...a, ids }] : []
  })
  return { acts: out, dropped }
}

// ---- the question ------------------------------------------------------------------------------------------------------------

/** Words about the body's state: his questions never go there. */
const SYMPTOM = four(/\b(douleurs?|mal (?:a|au|aux) |fait mal|pain\w*|hurts?|ache\w*|symptom\w*|palpitation\w*|vertiges?|dizz\w*|nause\w*|anxi\w*|angoiss\w*|panic|panique|depri\w*|insomni\w*|essouffl\w*|depuis (?:quand|combien)|since when|how long have you)\b/,
  /\b(schmerz\w*|tut (?:es |etwas )?weh|weh ?tun|beschwerden|schwindel\w*|ubel\w*|angst\w*|panik|seit wann|wie lange (?:haben|schon)|herzrasen|dolor[ei]|fa male|mal di|sintom\w*|vertigin\w*|ansia|da quando|da quanto)\b/)
const slug = (v: unknown) => normalise(line(v, 40)).replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, "").slice(0, 24)

export function readChoices(raw: unknown, mind: Mind): Choice[] {
  const out = new Map<string, Choice>()
  for (const c of (Array.isArray(raw) ? raw : []).map((c) => (isObject(c) ? c : { label: c })) as Raw[]) {
    const label = readSay(c.label, 48), key = slug(c.key) || slug(c.label)
    if (label && key && key !== PICK && !SYMPTOM.test(normalise(label)) && !against(label, mind) && ![...out.values()].some((o) => o.label === label)) out.set(key, { key, label })
  }
  return [...out.values()].slice(0, 4)
}

/** The model's question, or nothing: too long, about a symptom, asked before, or with nothing to tap in an exploration. */
export function readAsk(raw: unknown, mind: Mind, input: Input): Ask | null {
  const r = isObject(raw) ? raw : { text: raw }, text = readSay(r.text, 140)
  if (!text || SYMPTOM.test(normalise(text))) return null
  const choices = readChoices(r.choices, mind)
  if (mind.topic === null) return { text, choices: choices.length >= 2 ? choices : [], step: 1, of: 1 }
  if (choices.length < 2 || input.history.some((h) => h.role === "orbi" && normalise(h.text).includes(normalise(text)))) return null
  return exploring(text, choices, mind, input)
}
const exploring = (text: string, choices: Choice[], mind: Mind, input: Input): Ask =>
  ({ text, choices: [...choices, { key: PICK, label: { fr: "Choisissez pour moi", en: "Just pick for me", de: "Wählen Sie für mich", it: "Scelga lei per me" }[input.lang] }], step: mind.step + 1, of: MOST_QUESTIONS })

type Words = Record<Speech, string>
const w = (en: string, fr: string, de: string, it: string): Words => ({ en, fr, de, it })
type Fixed = { of: "place" | "known" | "time" | "wish"; text: Words; choices: [string, Words][] }
const PLACE: Fixed = { of: "place", text: w("Where are you right now?", "Vous êtes où, là ?", "Wo sind Sie gerade?", "Dove si trova adesso?"), choices: [["bed", w("Already in bed", "Déjà au lit", "Schon im Bett", "Già a letto")],
  ["sofa", w("On the sofa", "Sur le canapé", "Auf dem Sofa", "Sul divano")], ["work", w("At work", "Au travail", "Bei der Arbeit", "Al lavoro")], ["up", w("Up and about", "Debout, à la maison", "Auf den Beinen", "In piedi, a casa")]] }
const TIME: Fixed = { of: "time", text: w("How long do you have?", "Vous avez combien de temps ?", "Wie viel Zeit haben Sie?", "Quanto tempo ha?"),
  choices: [["min5", w("5 minutes", "5 minutes", "5 Minuten", "5 minuti")], ["min10", w("10 minutes", "10 minutes", "10 Minuten", "10 minuti")], ["min30", w("Half an hour", "Une demi-heure", "Eine halbe Stunde", "Mezz'ora")]] }
const KNOWN: Fixed = { of: "known", text: w("Slow breathing or a guided rest: have you tried either?", "La respiration lente ou une relaxation guidée : vous connaissez ?", "Langsames Atmen oder eine geführte Entspannung: Kennen Sie das?", "Respirazione lenta o rilassamento guidato: li conosce?"),
  choices: [["breath", w("Breathing, yes", "La respiration, oui", "Atmen, ja", "La respirazione, sì")], ["nsdr", w("Guided rest, yes", "La relaxation guidée, oui", "Geführte Entspannung, ja", "Il rilassamento guidato, sì")], ["new", w("Neither yet", "Ni l'une ni l'autre", "Beides noch nicht", "Nessuno dei due")]] }
const wish = (text: Words, choices: [string, Words][]): Fixed => ({ of: "wish", text, choices })
const REST = wish(w("Would you rather move a little, or settle down?", "Plutôt bouger un peu, ou vous poser ?", "Lieber etwas bewegen oder zur Ruhe kommen?", "Preferisce muoversi un po' o fermarsi?"),
  [["move", w("Move a little", "Bouger un peu", "Etwas bewegen", "Muovermi un po'")], ["rest", w("Settle down", "Me poser", "Zur Ruhe kommen", "Fermarmi")]])
const FIXED: Record<Topic, Fixed[]> = {
  wind_down: [PLACE, KNOWN, TIME], sleep: [PLACE, KNOWN, TIME], stress: [PLACE, KNOWN, TIME], tired: [REST, PLACE, TIME], energy: [REST, PLACE, TIME], focus: [PLACE, REST, TIME],
  eat_better: [wish(w("What would help you most just now?", "Qu'est-ce qui vous aiderait le plus en ce moment ?", "Was würde Ihnen gerade am meisten helfen?", "Cosa le sarebbe più utile adesso?"),
    [["ideas", w("Ideas for meals", "Des idées de repas", "Ideen für Mahlzeiten", "Idee per i pasti")], ["quick", w("Cooking faster", "Cuisiner plus vite", "Schneller kochen", "Cucinare più in fretta")], ["shop", w("Better shopping", "Mieux faire mes courses", "Besser einkaufen", "Fare meglio la spesa")]]),
    { ...TIME, text: w("How long do you have to cook?", "Vous avez combien de temps pour cuisiner ?", "Wie viel Zeit haben Sie zum Kochen?", "Quanto tempo ha per cucinare?") }],
  move: [wish(w("What do you feel like?", "Qu'est-ce qui vous fait envie ?", "Worauf haben Sie Lust?", "Di cosa ha voglia?"),
    [["strength", w("Something strong", "Du renforcement", "Etwas Kraft", "Un po' di forza")], ["mobility", w("Loosening up", "Me délier", "Mich lockern", "Sciogliermi")], ["walk", w("A walk", "Une marche", "Ein Spaziergang", "Una passeggiata")]]), TIME],
  bored: [wish(w("Something for the body, the head or the kitchen?", "Plutôt le corps, la tête ou la cuisine ?", "Eher Körper, Kopf oder Küche?", "Meglio il corpo, la testa o la cucina?"),
    [["move", w("The body", "Le corps", "Der Körper", "Il corpo")], ["read", w("The head", "La tête", "Der Kopf", "La testa")], ["cook", w("The kitchen", "La cuisine", "Die Küche", "La cucina")]]), TIME],
  general: [wish(w("What do you feel like right now?", "De quoi avez-vous envie, là ?", "Worauf haben Sie gerade Lust?", "Di cosa ha voglia adesso?"),
    [["rest", w("Some calm", "Du calme", "Etwas Ruhe", "Un po' di calma")], ["move", w("Moving", "Bouger", "Bewegung", "Muovermi")], ["cook", w("Eating well", "Bien manger", "Gut essen", "Mangiare bene")], ["read", w("Learning something", "Apprendre quelque chose", "Etwas lernen", "Imparare qualcosa")]]), PLACE, TIME],
}

/** The next fixed question whose answer is not known yet. */
export function fixedAsk(mind: Mind, input: Input): Ask | null {
  if (mind.topic === null) return null
  const { limits: l } = mind, said = [...input.history.filter((h) => h.role === "orbi").map((h) => normalise(h.text))]
  const settled = { place: l.bed || l.work, time: l.minutes !== null, known: mind.dislikes.has("breath") || mind.dislikes.has("nsdr"), wish: l.bed || mind.key !== null }
  for (const q of FIXED[mind.topic]) {
    const text = q.text[input.lang]
    if (settled[q.of] || said.some((s) => s.includes(normalise(text)))) continue
    const choices = q.choices.map(([key, said]) => ({ key, label: said[input.lang] })).filter((c) => !against(c.label, mind))
    if (choices.length >= 2) return exploring(text, choices, mind, input)
  }
  return null
}

// ---- the one thing -------------------------------------------------------------------------------------------------------------

/** Chosen by code when the model did not: what they tapped or said first, then what suits the wish. */
export function pickOne(mind: Mind, input: Input): Act | null {
  const t = normalise(mind.words.join(" . ")), key = mind.key ?? ""
  const play = (kind: Play["kind"]): Act | null => {
    const found = input.plays.filter((p) => p.kind === kind && fits("play", p.id, mind, input)).sort((a, b) => (b.minutes ?? 0) - (a.minutes ?? 0))[0]
    if (found) return { type: "play", kind, id: found.id }
    // A build that sends no `play`: the card of the bank that holds it.
    const card = input.plays.length === 0 ? input.bank.find((b) => (kind === "nsdr" ? /nsdr|nidra/ : /respir|breath/).test(normalise(b.name)) && fits("action", b.id, mind, input)) : undefined
    return card ? { type: "suggest_actions", ids: [card.id] } : null
  }
  const workout = (rx = /./): Act | null => { const w = input.workouts.find((w) => rx.test(normalise(w.name)) && fits("workout", w.id, mind, input)); return w ? (input.talks ? { type: "play", kind: "workout", id: w.id } : { type: "show_workouts", ids: [w.id] }) : null }
  const tip = (...ids: string[]): Act | null => { const id = ids.find((id) => fits("tip", id, mind, input)); return id ? { type: "tips", ids: [id] } : null }
  const article = (): Act | null => { const a = input.articles.find((a) => fits("article", a.id, mind, input)); return a ? { type: "show_articles", ids: [a.id] } : null }
  const calm = () => (key === "breath" || (/\b(respir\w*|breath\w*|atem\w*|atmen|atmung)\b/.test(t) && !mind.dislikes.has("breath")) ? play("breath") ?? play("nsdr") : play("nsdr") ?? play("breath")) ?? tip("breathe", "easy_day")
  const move = () => (/\b(mobil\w*|delier|loosen\w*|locker\w*|sciogli\w*)\b/.test(t) || key === "mobility" ? workout(/mobil|etir|stretch|yoga/) : null) ?? (key === "walk" ? tip("walk_after_meal", "walk_next_day") : null) ?? workout() ?? tip("break_from_sitting", "daylight", "easy_day")
  const wantsMove = key === "move" || key === "strength" || key === "mobility" || key === "walk" || /\b(bouger|move|bewegen|bewegung|muover\w*)\b/.test(t)
  if (key === "read") return article() ?? calm()
  if (key === "cook" || mind.topic === "eat_better") return key === "shop" ? { type: "shopping", do: "make" } : { type: "kitchen" }
  if (!mind.limits.bed && (mind.topic === "move" || wantsMove)) return move()
  if (mind.topic === "bored") return move() ?? article()
  return calm()
}

// ---- all together ------------------------------------------------------------------------------------------------------------------

export type Shaped = { ask: Ask | null; acts: Act[]; topic: string | null; /** The sentence was about something that is not there any more. */ unsaid: boolean }

/** What the member gets of the model's acts and question. `medical` and an ache never come here. */
export function shape(acts: Act[], rawAsk: unknown, mind: Mind, input: Input): Shaped {
  const { acts: kept, dropped } = measured(acts, mind, input), offers = kept.filter(isPick), rest = kept.filter((a) => !isPick(a))
  const asked = readAsk(rawAsk, mind, input)
  if (mind.topic === null) return { ask: asked, acts: kept, topic: null, unsaid: dropped && offers.length === 0 }
  const { limits: l } = mind, told = l.bed || l.work || l.bare || l.dark || l.minutes !== null
  const over = mind.pick || mind.step >= MOST_QUESTIONS || mind.more
  // They went on to something else in the middle of it ("two coffees"): that is done, and nothing is held against them.
  if (mind.step > 0 && !over && rest.length > 0 && offers.length === 0 && !asked) return { ask: null, acts: rest, topic: null, unsaid: false }
  // They told how it is and asked for nothing ("a stressful day"): written down, that is all.
  if (mind.step === 0 && !asked && offers.length === 0 && rest.length > 0) return { ask: null, acts: rest, topic: null, unsaid: false }
  if (!over) {
    const first = mind.step === 0 && !told
    const ask = asked ?? (first ? fixedAsk(mind, input) : null)
    if (ask && (asked || first)) return { ask, acts: rest.map((a) => (a.type === "answer" ? { ...a, articles: [] } : a)), topic: mind.topic, unsaid: offers.length > 0 && !asked }
  }
  if (offers.length > 0) return { ask: null, acts: kept, topic: mind.topic, unsaid: false }
  const one = pickOne(mind, input)
  return { ask: null, acts: one ? [...rest, one] : rest, topic: one ? mind.topic : null, unsaid: true }
}
