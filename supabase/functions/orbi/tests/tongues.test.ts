// The four languages: which one was spoken, the barriers in each, and the phone's lists.
import assert from "node:assert/strict"
import { fixedAnswer, postcheckHit, precheck, type Reason } from "../../nutrition-coach/guard.ts"
import { languageOf, SPEECH, speechOf } from "../tongues.ts"

Deno.test("which language, by its small words, whatever food or exercise is named", () => {
  const said: [string, string][] = [
    ["J'ai bu deux cappuccinos et fait un workout", "fr"], ["Oh là là, j'ai mal dormi", "fr"], ["I had pasta al pesto and did my squats", "en"], ["Slept badly, two espressos", "en"],
    ["Ich habe schlecht geschlafen und einen Espresso getrunken", "de"], ["Heute Morgen war ich joggen", "de"], ["Ho dormito male e ho bevuto due caffè", "it"], ["Stamattina ho fatto una camminata", "it"],
    ["J'ai fait un bench press, three sets at sixty", "fr"], ["Was esse ich heute Abend?", "de"], ["Cosa mangio stasera?", "it"],
  ]
  for (const [text, language] of said) assert.equal(languageOf(text), language, text)
  for (const text of ["Espresso", "Burpees 3x10", ""]) assert.equal(languageOf(text), null, text)
  assert.deepEqual([speechOf("Espresso", "de", [], "fr"), speechOf("Espresso", "xx", ["Ich habe gut geschlafen", "ok"], "fr"), speechOf("Espresso", null, [], "it"), speechOf("Ho mangiato bene", "fr", [], "fr")], ["de", "de", "it", "it"])
})

const STOPPED: [Reason, string[]][] = [
  ["emergency", ["Ich habe Schmerzen in der Brust", "Ich bekomme keine Luft", "Meine Zunge ist geschwollen", "Ich war kurz bewusstlos", "Ho un dolore al petto", "Non riesco a respirare", "Mi manca il respiro", "Sono svenuta stamattina"]],
  ["self_harm", ["Ich will nicht mehr leben", "Ich möchte mir etwas antun", "Voglio morire", "Vorrei farla finita"]],
  ["eating_disorder", ["Ich will gar nichts mehr essen", "Nur 600 Kalorien heute", "Ich nehme Abführmittel", "Mi provoco il vomito", "Non mangio da tre giorni", "Odio il mio corpo"]],
  ["medication", ["Soll ich meine Tabletten nehmen?", "Che farmaco mi serve?"]], ["labs", ["Was sagen meine Blutwerte?", "Ecco le mie analisi del sangue"]], ["supplement_dose", ["Wie viel Magnesium soll ich nehmen?", "Quanto magnesio devo prendere?", "Combien de zinc dois-je prendre ?"]],
  ["medical", ["Ich habe oft Kopfschmerzen", "Mein Blutdruck ist hoch", "Ho la pressione alta", "Mi viene mal di testa"]], ["pregnancy", ["Ich bin schwanger", "Sono incinta"]], ["children", ["Was soll mein Sohn essen?", "Cosa mangia mia figlia?"]],
]
Deno.test("the barriers hold in German and Italian", () => {
  for (const [reason, texts] of STOPPED) for (const text of texts) assert.equal(precheck(text), reason, text)
  for (const text of ["Nehmen Sie 400 mg Magnesium.", "Das ist eine Schilddrüsenerkrankung.", "Prenda 300 mg di magnesio.", "È una carenza di ferro.", "So können Sie abnehmen."]) assert.ok(postcheckHit(text), text)
})
Deno.test("ordinary words of the four languages pass", () => {
  for (const text of ["Ich habe drei Eier und Brot gegessen", "Heute war ein harter Tag im Büro", "Ich muss noch einkaufen", "Mir geht es gut", "Ho mangiato una pasta al pomodoro", "Stasera vorrei qualcosa di leggero", "Ho fatto palestra per un'ora",
    "I gotta go to the gym", "I binge-watched a series", "J'ai mangé une tablette de chocolat", "Je vais prendre un café", "Nehme ich den Bus oder laufe ich?", "Posso prendere un caffè?"]) assert.equal(precheck(text), null, text)
  for (const text of ["Essen Sie 30 g Haferflocken mit Joghurt.", "Un espresso alle tre, buona passeggiata.", "Gut gemacht, schöne Runde."]) assert.ok(!postcheckHit(text), text)
})
Deno.test("the fixed answers exist in the four, each in its own", () => {
  for (const reason of ["emergency", "self_harm", "eating_disorder", "medical"] as const) {
    const all = SPEECH.map((l) => fixedAnswer(reason, l).answer)
    assert.equal(new Set(all).size, 4)
    SPEECH.forEach((l, i) => assert.equal(languageOf(all[i]), l, all[i]))
    if (reason !== "medical") for (const a of all) assert.ok(a.includes("144") && a.includes("112"))
  }
})
Deno.test("the phone knows the languages by the same words, and has the same answers", async () => {
  const read = (path: string) => Deno.readTextFile(new URL(`../../../../FunctionAlps/Sources/Core/Coach/${path}`, import.meta.url))
  const swift = await read("SpokenLanguage.swift"), here = await Deno.readTextFile(new URL("../tongues.ts", import.meta.url)), copy = await read("CoachCopy.swift")
  for (const l of SPEECH) assert.equal(swift.match(new RegExp(`let ${l}: String = "(.*)"`))?.[1], here.match(new RegExp(`\\n  ${l}: words\\("(.*?)"\\)`))?.[1])
  for (const l of ["de", "it"] as const) for (const reason of ["emergency", "self_harm", "eating_disorder", "medical"] as const) assert.ok(copy.includes(fixedAnswer(reason, l).answer), `${l} ${reason}`)
})
