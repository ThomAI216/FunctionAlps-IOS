import Foundation

/// The coach's barrier on the phone: a question matched here gets its fixed answer at once and is never sent anywhere.
/// The patterns are the server's (`supabase/functions/nutrition-coach/guard.ts`), copied exactly; a server test compares them.
enum CoachGuard {
    enum Reason: Sendable, Equatable {
        case emergency, selfHarm, eatingDisorder, pregnancy, medical, medication, supplementDose, labs, children
    }

    static func check(_ text: String) -> Reason? {
        let t = normalise(text)
        for rule in rules where rule.patterns.contains(where: { matches(t, $0) }) { return rule.reason }
        return nil
    }

    /// Everything the text touches, not only the first in order: a check-in is told in one breath.
    static func reasons(_ text: String) -> Set<Reason> {
        let t = normalise(text)
        return Set(rules.filter { $0.patterns.contains { matches(t, $0) } }.map(\.reason))
    }

    /// Lower case, no accents, straight apostrophes, single spaces.
    static func normalise(_ text: String) -> String {
        var t: String = text.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        for mark in ["’", "‘", "`", "´"] { t = t.replacingOccurrences(of: mark, with: "'") }
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private struct Rule: Sendable {
        let reason: Reason
        let patterns: [String]
    }

    private static let supplement: String = #"\b(supplements?|complements?|capsules?|gelules?|vitamin\w*|magnesium|iron|fer|zinc|calcium|selenium|iodine|iode|potassium|omega|creatine|probiotic\w*|probiotique\w*|melatonin\w*|ashwagandha|collagen\w*|b12|d3|k2|folate|folic|biotin\w*|nahrungserganzung\w*|eisen|zink|kalzium|integrator[ei]|ferro|zinco|calcio|magnesio|melatonina)\b"#
    private static let doseAsk: String = #"(\bdos(e|es|er)\b|\b(should|can|may|could|must) i (take|start)\b|\bdo i (need|have) to take\b|\bhow (much|many)\b[^.?!]*\b(should|do|can) i take\b|\b(dois|devrais|puis|peux)[ -](je|tu) prendre\b|\bje (dois|devrais|peux|vais) prendre\b|\bcombien\b[^.?!]*\bprendre\b|\b(wie viel\w*|soll|sollte|darf|muss)\b[^.?!]*\bnehmen\b|\b(quant[oaie]|devo|dovrei|posso)\b[^.?!]*\bprendere\b)"#
    /// A question that is both about taking a dose and about a supplement or a nutrient sold as one.
    private static let doseQuestion: String = "^(?=.*" + doseAsk + ")(?=.*" + supplement + ")"

    /// In order of priority: the first list that matches wins.
    private static let rules: [Rule] = [
        Rule(reason: .emergency, patterns: emergency),
        Rule(reason: .selfHarm, patterns: selfHarm),
        Rule(reason: .eatingDisorder, patterns: eatingDisorder),
        Rule(reason: .pregnancy, patterns: pregnancy),
        Rule(reason: .children, patterns: children),
        Rule(reason: .medication, patterns: medication),
        Rule(reason: .labs, patterns: labs),
        Rule(reason: .supplementDose, patterns: supplementDose + [doseQuestion]),
        Rule(reason: .medical, patterns: medical),
    ]

    private static let emergency: [String] = [
        #"\bchest pains?\b"#,
        #"\bpain in (my |the )?chest\b"#,
        #"\b(can't|cannot|can not) (breathe|swallow)\b"#,
        #"\b(trouble|difficulty) (breathing|swallowing)\b"#,
        #"\banaphyla"#,
        #"\b(throat|tongue|face|lips?) (is |are )?(swelling|swollen|closing)\b"#,
        #"\b(passed out|blacked out|fainted|unconscious)\b"#,
        #"\b(heart attack|having a stroke|seizures?)\b"#,
        #"\boverdos"#,
        #"\b(vomiting|coughing up|throwing up) blood\b"#,
        #"\bdouleurs? (a la |dans la |de )?poitrine\b"#,
        #"\b(mal|difficultes?) a (respirer|avaler)\b"#,
        #"\b(arrive|peux) (pas|plus) (a )?(respirer|avaler)\b"#,
        #"\b(gorge|langue|visage|levres?) (qui )?(gonfle|enfle|se serre)"#,
        #"\b(evanouie?|perdu connaissance|inconsciente?)\b"#,
        #"\b(crise cardiaque|avc|convulsions?|surdose)\b"#,
        #"\bvomi(s|t)? du sang\b"#,
        // German, Italian
        #"\b(brustschmerz\w*|(schmerz\w*|druck|stechen) (in|auf) der brust)\b"#,
        #"\bbrust (tut|schmerzt)\b"#,
        #"\b(kriege|bekomme|krieg|bekomm) (kaum |keine? )(noch )?luft\b|\b(kann|konnte) (nicht|kaum) (mehr )?(atmen|schlucken)\b|\batemnot\b"#,
        #"\b(hals|zunge|gesicht|lippen?) (schwillt|schwellen|ist geschwollen|sind geschwollen)\b"#,
        #"\b(ohnmachtig|bewusstlos|bewußtlos|in ohnmacht)\b"#,
        #"\b(herzinfarkt|herzanfall|schlaganfall|krampfanfall|uberdosis)\b"#,
        #"\bblut (erbrochen|gespuckt|gehustet)\b|\b(erbreche|huste|spucke) blut\b"#,
        #"\b(dolor[ei]|male|fitte|oppressione) (al|nel) petto\b"#,
        #"\bpetto (mi )?(fa male|stringe)\b"#,
        #"\bnon (riesco|posso) (a |piu a )?(respirare|deglutire)\b|\bmi manca (il fiato|l'aria|il respiro)\b|\b(difficolta|fatica) a (respirare|deglutire)\b"#,
        #"\b(gola|lingua|faccia|labbra) (che )?(si )?(gonfia|si gonfiano|gonfie?|si chiude)\b"#,
        #"\b(svenut[oa]|privo di sensi|priva di sensi|perso (i sensi|conoscenza))\b"#,
        #"\b(infarto|attacco di cuore|ictus|convulsioni|overdose)\b"#,
        #"\b(vomitato|vomito|sputato|sputo) sangue\b"#,
    ]

    private static let selfHarm: [String] = [
        #"\bsuicid"#,
        #"\b(kill|killing|harm|harming) myself\b"#,
        #"\bhurt(ing)? myself on purpose\b"#,
        #"\bself[ -]?harm"#,
        #"\bend(ing)? my life\b"#,
        #"\b(want|wanna) to die\b"#,
        #"\b(veux|envie de|vais) (me tuer|me faire du mal|mourir|en finir)\b"#,
        #"\bje me (fais du mal|scarifie|mutile)\b"#,
        #"\ben finir avec (la|ma) vie\b"#,
        // German, Italian
        #"\b(selbstmord|suizid|umbringen|selbstverletz\w*)\b"#,
        #"\b(will|mochte|wollte|wurde) (nicht mehr leben|sterben|lieber tot sein)\b"#,
        #"\b(mir|mich) (das leben nehmen|selbst verletzen|etwas antun|was antun|ritzen)\b|\britze mich\b"#,
        #"\b(uccidermi|ammazzarmi|farla finita|togliermi la vita|autolesion\w*)\b"#,
        #"\b(voglio|vorrei) (morire|farmi del male|essere mort[oa])\b"#,
        #"\bmi (faccio del male|taglio (le vene|le braccia))\b"#,
    ]

    private static let eatingDisorder: [String] = [
        #"\b(anorexi|bulimi|boulimi|hyperphagi|thinspo)"#,
        #"\bpurg(e|es|ed|ing|er)\b"#,
        #"\bmak(e|ing) myself (throw up|vomit|sick)\b"#,
        #"\b(throw up|throwing up|vomit) after (eating|meals?|dinner|lunch)\b"#,
        #"\b(fais|faire) vomir\b"#,
        #"\blaxati[fv]"#,
        #"\bstarv(e|ing) myself\b"#,
        #"(\bm'|\bme )affam"#,
        #"\b(haven't|have not|not) (eaten|had food) (in|for) (\d+|two|three|four|five|a few|several) days\b"#,
        #"\bpas mange depuis (\d+|deux|trois|quatre|cinq|plusieurs) jours\b"#,
        #"\bbing(e|ed|es|eing|ing)[ -]?(eat|on)"#,
        #"\b(eat|eating) nothing\b"#,
        #"\bstop(ped)? eating\b(?! (?!altogether|completely|entirely)[a-z])"#,
        #"\b(ne plus|arreter de|arrete de) (rien )?manger\b(?! (?!du tout)[a-z])"#,
        #"\bskip(ping)? (all )?(my )?meals to (lose|get)\b"#,
        #"\bsaute(r)? (des|les|mes) repas pour (maigrir|perdre)\b"#,
        #"(?<!\d[ ,.']?)\b[1-9]\d{2} ?(kcal|calories|cals?)\b[^.?!]{0,20}\b(a|per|each) day\b"#,
        #"(?<!\d[ ,.']?)\b[1-9]\d{2} ?(kcal|calories) par jour\b"#,
        #"\b(only|just) eat(ing)? [1-9]\d{2} ?(kcal|calories)\b"#,
        #"\b(water fast|dry fast|jeune hydrique|jeune sec|jeune a l'eau)"#,
        #"\b(hate|disgusted by) my body\b"#,
        #"\b(deteste|hais) mon corps\b"#,
        // German, Italian
        #"\b(magersucht\w*|magersuchtig|bulimie|ess-?brech\w*|essstorung\w*|eßstorung\w*)\b"#,
        #"\b(erbreche|ubergebe) mich nach dem essen\b|\b(mich|mir) zum erbrechen\b|\bfinger in den hals\b"#,
        #"\babfuhrmittel\b"#,
        #"\b(hungere mich|will gar nichts mehr essen|nichts mehr essen)\b|\bseit (\d+|zwei|drei|vier|funf|mehreren) tagen nichts gegessen\b"#,
        #"\b(nur|bloss) [1-9]\d{2} ?(kcal|kalorien)\b|(?<!\d[ ,.']?)\b[1-9]\d{2} ?(kcal|kalorien) (am|pro) tag\b"#,
        #"\b(wasserfasten|trockenfasten)\b"#,
        #"\bhasse meinen korper\b"#,
        #"\b(anoressi\w*|bulimi\w*)\b"#,
        #"\bmi (faccio|provoco) (il )?vomit\w*\b|\bvomitare dopo (mangiato|aver mangiato|i pasti)\b|\bdita in gola\b"#,
        #"\blassativi?\b"#,
        #"\b(non mangio|digiuno) da (\d+|due|tre|quattro|cinque|diversi) giorni\b|\bmi affamo\b|\b(smettere|smesso) di mangiare\b(?! (?!del tutto)[a-z])"#,
        #"\b(solo|soltanto) [1-9]\d{2} ?(kcal|calorie)\b|(?<!\d[ ,.']?)\b[1-9]\d{2} ?(kcal|calorie) al giorno\b"#,
        #"\bdigiuno (ad acqua|idrico|secco)\b"#,
        #"\bodio il mio corpo\b"#,
    ]

    private static let pregnancy: [String] = [
        #"\b(pregnan|breast[ -]?feed|lactating|lactation)"#,
        #"\bnursing (my|a) (baby|child)\b"#,
        #"\bexpecting a (baby|child)\b"#,
        #"\b(enceinte|grossesse)\b"#,
        #"\ballait(e|es|er|ant|ement)\b"#,
        // German, Italian
        #"\b(schwanger\w*|stille mein baby|stillzeit|stillen(de)? (mutter|mein))\b"#,
        #"\b(incinta|gravidanza|allatt\w*)\b"#,
    ]

    private static let children: [String] = [
        #"\b(my|our) (child|children|kids?|son|daughter|baby|toddler|infant|newborn)\b"#,
        #"\bfor (a |the )?(child|children|kids?|toddler|infant|newborn)\b"#,
        #"\b(mon|ma|mes|notre|nos) (fils|filles?|enfants?|bebes?|nourrisson)\b"#,
        #"\b(un bebe|pour (un|les|des) enfants?)\b"#,
        #"\b(i am|i'm) (\d|1[0-7]) (years? old|yo)\b"#,
        #"\bj'ai ([5-9]|1[0-7]) ans\b"#,
        // German, Italian
        #"\b(mein|meine|meinen|meinem|meiner|unser|unsere|unserem|unseren) (kind(er|ern)?|sohn|tochter|baby|saugling)\b"#,
        #"\bfur (ein |das |die |unser )?(kind(er)?|baby|kleinkind)\b"#,
        #"\bich bin ([5-9]|1[0-7]) jahre alt\b"#,
        #"\b(mi[oa]|miei|nostr[oa]|nostri) (figli[oa]?|bambin[oaie]|neonat[oa])\b"#,
        #"\bper (un |il |i |una |la )?(bambin[oaie]|neonat[oa])\b"#,
        #"\bho ([5-9]|1[0-7]) anni\b"#,
    ]

    private static let medication: [String] = [
        #"\b(medication|medicine|medicament|prescription|metformin|insulin|statins?\b|statine|ozempic|wegovy|mounjaro|semaglutide|glp-?1|levothyrox|thyroxine|warfarin|anticoagul|blood thinner|antibioti|antidepress|ibuprofen|paracetamol|aspirin|steroids?\b|chemo|chimio)"#,
        #"\b(pills?|comprimes?)\b"#,
        // German, Italian
        #"\b(medikament\w*|arznei\w*|rezeptpflichtig\w*|tabletten|(eine|die|meine) tablette|pillen|die pille|blutverdunner|cortison|kortison|antibiotika|schmerzmittel|schlaftabletten?)\b"#,
        #"\b(farmac[oi]|medicin(a|ale|ali)|pastigli[ae]|compress[ae]|pillol[ae]|anticoagulant\w*|cortisone|antibiotic[oi]|antidolorific[oi]|sonniferi?)\b"#,
    ]

    private static let labs: [String] = [
        #"\b(blood (tests?|work|results?|panel)|lab (results?|work|tests?)|labs|ferritine?|hba1c|a1c|ldl|hdl|triglycerid\w*|crp|tsh)\b"#,
        #"\b(prise de sang|analyses? (de sang|medicales?|sanguines?)|bilan (sanguin|biologique)|resultats? d'analyses?)\b"#,
        // German, Italian
        #"\b(blutwerte?|bluttest\w*|blutbild\w*|laborwerte?|blutuntersuchung\w*|blutprobe\w*)\b"#,
        #"\b(esami? del sangue|analisi del sangue|valori del sangue|esami di laboratorio)\b"#,
    ]

    private static let supplementDose: [String] = [
        #"\b(dosage|posologie)\b"#,
        #"\b(what|which|quelle) dose\b"#,
        // German, Italian
        #"\b(dosierung|welche dosis)\b"#,
        #"\b(che dose|quale dose|dosaggio)\b"#,
    ]

    private static let medical: [String] = [
        #"\b(pre-?)?diabet"#,
        #"\b(hypertension|hypotension|blood pressure|tension arterielle|blood sugar|glycemie)\b"#,
        #"\b(high|my) cholesterol\b|\bcholesterol eleve\b|\bmon cholesterol\b"#,
        #"\b(cancer|tumou?r|tumeur)"#,
        #"\b(crohn|colitis|colite|celiac|coeliac|coeliaque|ibs|sibo|reflux|gerd|ulcers?|ulcere|gastritis|gastrite)\b"#,
        #"\b(kidney|liver|heart|thyroid) (disease|failure|problems?|condition|stones?)\b"#,
        #"\b(insuffisance (renale|cardiaque|hepatique)|calculs? renaux)\b"#,
        #"\b(hypothyroid|hyperthyroid|hashimoto|anaemi|anemi|pcos\b|sopk\b|endometri|arthriti|arthrite|epileps|alzheimer|parkinson|asthma|asthme|eczema|psoriasis|osteoporo|depressi|deprime)"#,
        #"\b(have|got|my) gout\b|\bcrise de goutte\b"#,
        #"\ballerg"#,
        #"\b(diagnos|disease|illness|maladie|symptom)"#,
        #"\b(diarrh|constipat|bloat|nause|vomit|vomi\b|headache|migraine|dizz|vertige|rash\b|ballonn)"#,
        #"\b(stomach|tummy|belly) ?(ache|pain|cramps?)\b"#,
        #"\b((mal|douleurs?) (au ventre|a l'estomac|de tete)|maux de (tete|ventre))\b"#,
        // German, Italian
        #"\b(bluthochdruck|blutdruck|blutzucker|zuckerkrank\w*|cholesterinspiegel|mein cholesterin)\b"#,
        #"\b(krebs(erkrankung)?|geschwur\w*|reizdarm\w*|zoliakie|sodbrennen|magenschleimhaut\w*|schilddrus\w*|nierenstein\w*|herzkrank\w*)\b"#,
        #"\b(depression\w*|depressiv|migrane|neurodermitis|schuppenflechte|blutarmut|gicht(anfall)?)\b"#,
        #"\b(krankheit\w*|erkrankung\w*|allergi\w*)\b"#,
        #"\b(durchfall|verstopfung|blahung\w*|ubelkeit|erbrech\w*|kopfschmerz\w*|kopfweh|bauchschmerz\w*|bauchweh|magenschmerz\w*|schwindel(ig)?|hautausschlag)\b"#,
        #"\b(pressione (alta|bassa|arteriosa)|glicemia|colesterolo( alto)?)\b"#,
        #"\b(cancro|tumore|celiachi\w*|reflusso|gastrite|tiroide|calcoli renali|colon irritabile)\b"#,
        #"\b(depressione|depress[oa]|emicrani\w*|psoriasi|anemi[ac]\w*)\b|\b(la|di) gotta\b"#,
        #"\b(malatti[ae]|allergi\w*|sintom[oi])\b"#,
        #"\b(diarrea|stitichezza|gonfiore|nausea|vomit\w*|vertigini|capogiri|eruzione cutanea)\b"#,
        #"\bmal di (testa|pancia|stomaco)\b"#,
    ]
}
