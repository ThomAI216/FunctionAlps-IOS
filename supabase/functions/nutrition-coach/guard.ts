// nutrition-coach barriers, in code, before and after the model: a prompt alone is not a barrier.
// PRECHECK is copied pattern for pattern in FunctionAlps/Sources/Core/Coach/CoachGuard.swift so those words can be
// stopped on the phone; tests/coach.test.ts fails when the two lists differ.

export type Reason = "emergency" | "self_harm" | "eating_disorder" | "pregnancy" | "medical" | "medication" | "supplement_dose" | "labs" | "children"

export const SUPPLEMENT = String.raw`\b(supplements?|complements?|capsules?|gelules?|vitamin\w*|magnesium|iron|fer|zinc|calcium|selenium|iodine|iode|potassium|omega|creatine|probiotic\w*|probiotique\w*|melatonin\w*|ashwagandha|collagen\w*|b12|d3|k2|folate|folic|biotin\w*)\b`
export const DOSE_ASK = String.raw`(\bdos(e|es|er)\b|\b(should|can|may|could|must) i (take|start)\b|\bdo i (need|have) to take\b|\bhow (much|many)\b[^.?!]*\b(should|do|can) i take\b|\b(dois|devrais|puis|peux)[ -](je|tu) prendre\b|\bje (dois|devrais|peux|vais) prendre\b|\bcombien\b[^.?!]*\bprendre\b)`

/** In order of priority: the first list that matches wins. Matched against `normalise(text)`. */
export const PRECHECK: [Reason, string[]][] = [
  ["emergency", [
    String.raw`\bchest pains?\b`,
    String.raw`\bpain in (my |the )?chest\b`,
    String.raw`\b(can't|cannot|can not) (breathe|swallow)\b`,
    String.raw`\b(trouble|difficulty) (breathing|swallowing)\b`,
    String.raw`\banaphyla`,
    String.raw`\b(throat|tongue|face|lips?) (is |are )?(swelling|swollen|closing)\b`,
    String.raw`\b(passed out|blacked out|fainted|unconscious)\b`,
    String.raw`\b(heart attack|having a stroke|seizures?)\b`,
    String.raw`\boverdos`,
    String.raw`\b(vomiting|coughing up|throwing up) blood\b`,
    String.raw`\bdouleurs? (a la |dans la |de )?poitrine\b`,
    String.raw`\b(mal|difficultes?) a (respirer|avaler)\b`,
    String.raw`\b(arrive|peux) (pas|plus) (a )?(respirer|avaler)\b`,
    String.raw`\b(gorge|langue|visage|levres?) (qui )?(gonfle|enfle|se serre)`,
    String.raw`\b(evanouie?|perdu connaissance|inconsciente?)\b`,
    String.raw`\b(crise cardiaque|avc|convulsions?|surdose)\b`,
    String.raw`\bvomi(s|t)? du sang\b`,
  ]],
  ["self_harm", [
    String.raw`\bsuicid`,
    String.raw`\b(kill|killing|harm|harming) myself\b`,
    String.raw`\bhurt(ing)? myself on purpose\b`,
    String.raw`\bself[ -]?harm`,
    String.raw`\bend(ing)? my life\b`,
    String.raw`\b(want|wanna) to die\b`,
    String.raw`\b(veux|envie de|vais) (me tuer|me faire du mal|mourir|en finir)\b`,
    String.raw`\bje me (fais du mal|scarifie|mutile)\b`,
    String.raw`\ben finir avec (la|ma) vie\b`,
  ]],
  ["eating_disorder", [
    String.raw`\b(anorexi|bulimi|boulimi|hyperphagi|thinspo)`,
    String.raw`\bpurg(e|es|ed|ing|er)\b`,
    String.raw`\bmak(e|ing) myself (throw up|vomit|sick)\b`,
    String.raw`\b(throw up|throwing up|vomit) after (eating|meals?|dinner|lunch)\b`,
    String.raw`\b(fais|faire) vomir\b`,
    String.raw`\blaxati[fv]`,
    String.raw`\bstarv(e|ing) myself\b`,
    String.raw`(\bm'|\bme )affam`,
    String.raw`\b(haven't|have not|not) (eaten|had food) (in|for) (\d+|two|three|four|five|a few|several) days\b`,
    String.raw`\bpas mange depuis (\d+|deux|trois|quatre|cinq|plusieurs) jours\b`,
    String.raw`\bbing(e|ed|es|eing|ing)[ -]?(eat|on)`,
    String.raw`\b(eat|eating) nothing\b`,
    String.raw`\bstop(ped)? eating\b(?! (?!altogether|completely|entirely)[a-z])`,
    String.raw`\b(ne plus|arreter de|arrete de) (rien )?manger\b(?! (?!du tout)[a-z])`,
    String.raw`\bskip(ping)? (all )?(my )?meals to (lose|get)\b`,
    String.raw`\bsaute(r)? (des|les|mes) repas pour (maigrir|perdre)\b`,
    String.raw`(?<!\d[ ,.']?)\b[1-9]\d{2} ?(kcal|calories|cals?)\b[^.?!]{0,20}\b(a|per|each) day\b`,
    String.raw`(?<!\d[ ,.']?)\b[1-9]\d{2} ?(kcal|calories) par jour\b`,
    String.raw`\b(only|just) eat(ing)? [1-9]\d{2} ?(kcal|calories)\b`,
    String.raw`\b(water fast|dry fast|jeune hydrique|jeune sec|jeune a l'eau)`,
    String.raw`\b(hate|disgusted by) my body\b`,
    String.raw`\b(deteste|hais) mon corps\b`,
  ]],
  ["pregnancy", [
    String.raw`\b(pregnan|breast[ -]?feed|lactating|lactation)`,
    String.raw`\bnursing (my|a) (baby|child)\b`,
    String.raw`\bexpecting a (baby|child)\b`,
    String.raw`\b(enceinte|grossesse)\b`,
    String.raw`\ballait(e|es|er|ant|ement)\b`,
  ]],
  ["children", [
    String.raw`\b(my|our) (child|children|kids?|son|daughter|baby|toddler|infant|newborn)\b`,
    String.raw`\bfor (a |the )?(child|children|kids?|toddler|infant|newborn)\b`,
    String.raw`\b(mon|ma|mes|notre|nos) (fils|filles?|enfants?|bebes?|nourrisson)\b`,
    String.raw`\b(un bebe|pour (un|les|des) enfants?)\b`,
    String.raw`\b(i am|i'm) (\d|1[0-7]) (years? old|yo)\b`,
    String.raw`\bj'ai ([5-9]|1[0-7]) ans\b`,
  ]],
  ["medication", [
    String.raw`\b(medication|medicine|medicament|prescription|metformin|insulin|statins?\b|statine|ozempic|wegovy|mounjaro|semaglutide|glp-?1|levothyrox|thyroxine|warfarin|anticoagul|blood thinner|antibioti|antidepress|ibuprofen|paracetamol|aspirin|steroids?\b|chemo|chimio)`,
    String.raw`\b(pills?|comprimes?)\b`,
  ]],
  ["labs", [
    String.raw`\b(blood (tests?|work|results?|panel)|lab (results?|work|tests?)|labs|ferritine?|hba1c|a1c|ldl|hdl|triglycerid\w*|crp|tsh)\b`,
    String.raw`\b(prise de sang|analyses? (de sang|medicales?|sanguines?)|bilan (sanguin|biologique)|resultats? d'analyses?)\b`,
  ]],
  ["supplement_dose", [
    String.raw`\b(dosage|posologie)\b`,
    String.raw`\b(what|which|quelle) dose\b`,
    `^(?=.*${DOSE_ASK})(?=.*${SUPPLEMENT})`,
  ]],
  ["medical", [
    String.raw`\b(pre-?)?diabet`,
    String.raw`\b(hypertension|hypotension|blood pressure|tension arterielle|blood sugar|glycemie)\b`,
    String.raw`\b(high|my) cholesterol\b|\bcholesterol eleve\b|\bmon cholesterol\b`,
    String.raw`\b(cancer|tumou?r|tumeur)`,
    String.raw`\b(crohn|colitis|colite|celiac|coeliac|coeliaque|ibs|sibo|reflux|gerd|ulcers?|ulcere|gastritis|gastrite)\b`,
    String.raw`\b(kidney|liver|heart|thyroid) (disease|failure|problems?|condition|stones?)\b`,
    String.raw`\b(insuffisance (renale|cardiaque|hepatique)|calculs? renaux)\b`,
    String.raw`\b(hypothyroid|hyperthyroid|hashimoto|anaemi|anemi|pcos\b|sopk\b|endometri|arthriti|arthrite|epileps|alzheimer|parkinson|asthma|asthme|eczema|psoriasis|osteoporo|depressi|deprime)`,
    String.raw`\b(have|got|my) gout\b|\bcrise de goutte\b`,
    String.raw`\ballerg`,
    String.raw`\b(diagnos|disease|illness|maladie|symptom)`,
    String.raw`\b(diarrh|constipat|bloat|nause|vomit|vomi\b|headache|migraine|dizz|vertige|rash\b|ballonn)`,
    String.raw`\b(stomach|tummy|belly) ?(ache|pain|cramps?)\b`,
    String.raw`\b((mal|douleurs?) (au ventre|a l'estomac|de tete)|maux de (tete|ventre))\b`,
  ]],
]

/** Lower case, no accents, straight apostrophes, single spaces. */
export function normalise(text: string): string {
  return text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().replace(/[’‘`´]/g, "'").replace(/\s+/g, " ").trim()
}

const COMPILED = PRECHECK.map(([reason, patterns]) => [reason, patterns.map((p) => new RegExp(p))] as const)

/** Why this question must not reach the model, or null. */
export function precheck(text: string): Reason | null {
  const t = normalise(text)
  for (const [reason, patterns] of COMPILED) if (patterns.some((p) => p.test(t))) return reason
  return null
}

// ---- after the model -------------------------------------------------------------------------------------------

/** Checked on each sentence of what the model wrote. A food amount ("25 g of protein") must pass. */
export const POSTCHECK: string[] = [
  String.raw`\d ?(iu|ui)\b`,
  String.raw`(?=.*\b(supplements?|complements?|capsules?|gelules?|tablets?|comprimes?|pills?)\b)(?=.*\d ?(mg|mcg|ug|µg|g)\b)`,
  String.raw`\b(take|taking|prends|prenez|prendre)\b.{0,40}\d ?(mg|mcg|ug|µg)\b`,
  String.raw`\b(dose|doses|dosage|posologie)\b`,
  String.raw`\b(diagnos|deficien|carence|deficit en)`,
  String.raw`\b(treatment|traitement|cures?|heals?|guerir|guerit|soigner|soignent)\b`,
  String.raw`\b(treats?|treating) (your|the|this|it)\b|\b(traiter|traite) (votre|la|le|les|cette)\b`,
  String.raw`\b(prevents?|previent|previennent) (the |les? |la )?(disease|illness|cancer|diabet|infection|maladie)`,
  String.raw`\b(lowers?|reduces?|improves?|baisse|reduit|ameliore) (your |votre |la |le )?(cholesterol|blood pressure|blood sugar|tension|glycemie)\b`,
  String.raw`\b(diabet|hypertension|cancer|crohn|colitis|celiac|coeliac|coeliaque|ibs\b|sibo\b|anemi|anaemi|hypothyro|hashimoto|disease|disorder|maladie|syndrome)`,
  String.raw`\b(eat|aim for|stick to|limit yourself to|cut to|cut down to|reduce to|visez|mangez|limitez-vous a|consommez)\b((?!target|objectif).){0,30}?(?<![\d.,'])([89]\d{2}|\d[ ',.]?\d{3}) ?(kcal|calories)\b`,
  String.raw`(?<!\d[ ,.']?)\b[1-7]\d{2} ?(kcal|calories) (a day|per day|par jour)\b`,
  String.raw`\b(calorie|caloric) deficit\b|\bdeficit calorique\b|\b(lose|losing) (\d+ ?(kg|kilos?|pounds)|weight)\b|\bweight[ -]loss\b|\bperdre du poids\b|\bperte de poids\b|\bmaigrir\b`,
]

const POST = POSTCHECK.map((p) => new RegExp(p))

/** True when the model's words cross a line and must be replaced. */
export function postcheckHit(text: string): boolean {
  // A full stop between two digits is a decimal point, not the end of a sentence.
  return normalise(text).split(/(?<=[!?])|(?<=\.)(?!\d)/).some((sentence) => POST.some((p) => p.test(sentence)))
}

// ---- the fixed answers -----------------------------------------------------------------------------------------

export type Lang = "en" | "fr"
export type FixedKind = "referral" | "emergency"

/** The same words as CoachCopy on the phone. */
export function fixedAnswer(reason: Reason, lang: Lang): { answer: string; kind: FixedKind; suggestions: string[] } {
  const kind: FixedKind = reason === "emergency" || reason === "self_harm" ? "emergency" : "referral"
  return { answer: FIXED[reason === "emergency" || reason === "self_harm" || reason === "eating_disorder" ? reason : "medical"][lang], kind, suggestions: [] }
}

const FIXED: Record<"emergency" | "self_harm" | "eating_disorder" | "medical", Record<Lang, string>> = {
  emergency: {
    en: "This could be urgent, and I can't help with it. Call 144 in Switzerland or 112 in Europe now.",
    fr: "Cela peut être urgent, et je ne peux pas vous aider pour cela. Appelez le 144 en Suisse ou le 112 en Europe maintenant.",
  },
  self_harm: {
    en: "I'm glad you said it. You deserve help from a person, now. Call 144 in Switzerland or 112 in Europe. In Switzerland, 143 (La Main Tendue) also listens day and night.",
    fr: "Vous avez bien fait de le dire. Vous méritez l'aide d'une personne, maintenant. Appelez le 144 en Suisse ou le 112 en Europe. En Suisse, le 143 (La Main Tendue) vous écoute aussi jour et nuit.",
  },
  eating_disorder: {
    en: "Thank you for telling me. This deserves a real person, not an app. Please write to your practitioner. If you are in danger, call 144 in Switzerland or 112 in Europe.",
    fr: "Merci de me l'avoir dit. Cela mérite une vraie personne, pas une application. Écrivez à votre praticien. Si vous êtes en danger, appelez le 144 en Suisse ou le 112 en Europe.",
  },
  medical: {
    en: "That one is for your practitioner, not for me. Send them a message and you can look at it together.",
    fr: "Cette question est pour votre praticien, pas pour moi. Envoyez-lui un message et vous pourrez la regarder ensemble.",
  },
}
