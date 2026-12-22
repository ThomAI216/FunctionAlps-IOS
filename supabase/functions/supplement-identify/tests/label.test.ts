// The label reader without AI: one unit, four languages, and what it must never return.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { readLabel, readNumber } from "../label.ts"
import { inNutrientUnit, NUTRIENT_KEYS, nutrientKey } from "../nutrients.ts"
import { kindOf } from "../phrases.ts"
import { fold } from "../nutrients.ts"
import { LABEL_EN } from "./fixtures.ts"

/** "Magnesium/bisglycinate 100 mg →magnesium_mg" */
const brief = (lines: string[]) => readLabel(lines).facts.map((f) => `${f.name}${f.form ? `/${f.form}` : ""}${f.amount ? ` ${f.amount} ${f.unit}` : ""}${f.nutrient_key ? ` →${f.nutrient_key}` : ""}`)

Deno.test("an American label, per capsule", () => {
  const { safe, ...l } = readLabel(LABEL_EN)
  assertEquals(l, {
    name: "Magnesium Bisglycinate", brand: "PURE", form: "capsules", unit: "capsule", per: "unit", units_per_serving: 2, medicine: false, marked: true, columns: 1,
    other_ingredients: "hypromellose, rice flour, magnesium stearate",
    facts: [
      { name: "Magnesium", form: "magnesium bisglycinate", amount: 100, unit: "mg", nutrient_key: "magnesium_mg" },
      { name: "Vitamin D3", form: "cholecalciferol", amount: 12.5, unit: "mcg", nutrient_key: "vitamin_d_mcg" },
      { name: "Vitamin B6", amount: 1, unit: "mg", nutrient_key: "b6_mg" },
    ],
  })
  assert(!/take 2|as directed|children/i.test(safe.join(" ")), "the model never sees a direction or a warning")
})

Deno.test("a German box: the serving in brackets, commas, B 12 with a space", () => {
  const box = ["Burgerstein", "Magnesiumvital", "Nahrungsergänzungsmittel", "Zutaten: Magnesiumcitrat, Füllstoff (Cellulose)", "Verzehrempfehlung: 2 Kapseln täglich mit Wasser", "einnehmen.",
    "Zusammensetzung pro Tagesdosis (2 Kapseln)", "Magnesium 300 mg 80 %*", "Vitamin B 12 100 µg", "Zink (als Zinkcitrat) 5,5 mg", "Die empfohlene Tagesdosis nicht überschreiten.", "Kein Arzneimittel"]
  assertEquals(brief(box), ["Magnesium 150 mg →magnesium_mg", "Vitamin B 12 50 mcg →b12_mcg", "Zink/Zinkcitrat 2.75 mg →zinc_mg"])
  const l = readLabel(box)
  assertEquals([l.name, l.brand, l.medicine, l.other_ingredients], ["Magnesiumvital", "Burgerstein", false, "Magnesiumcitrat, Füllstoff (Cellulose)"])
})

Deno.test("French and Italian: the salt keeps its weight, the mineral in it gets the key", () => {
  assertEquals(brief(["Composition pour 2 gélules", "Oxyde de magnésium 500 mg, dont magnésium 300 mg", "Vitamine B6 1,4 mg 100% VNR", "Posologie : 2 gélules par jour"]),
    ["Oxyde de magnésium 250 mg", "magnésium 150 mg →magnesium_mg", "Vitamine B6 0.7 mg →b6_mg"])
  assertEquals(brief(["Valori nutrizionali per dose giornaliera (2 capsule)", "Olio di pesce 2.000 mg", "di cui EPA 660 mg", "di cui DHA 440 mg", "Assumere 2 capsule al giorno"]),
    ["Olio di pesce 1000 mg", "EPA 330 mg →epa_g", "DHA 220 mg →dha_g"])
})

Deno.test("a sentence, a bracket, and table cells read one by one", () => {
  assertEquals(brief(["1 Kapsel enthält 400 mg Magnesium, 5 mg Zink und 10 µg Vitamin D"]), ["Magnesium 400 mg →magnesium_mg", "Zink 5 mg →zinc_mg", "Vitamin D 10 mcg →vitamin_d_mcg"])
  assertEquals(brief(["Par capsule", "- davon EPA / dont EPA 100 mg", "Vitamin E / Vitamine E 5 mg"]), ["EPA 100 mg →epa_g", "Vitamin E 5 mg →vitamin_e_mg"])
  assertEquals(brief(["Je Tablette:", "Magnesiumcitrat 680 mg (entspricht 100 mg Magnesium)"]), ["Magnesiumcitrat 680 mg", "Magnesium 100 mg →magnesium_mg"])
  assertEquals(brief(["Supplement Facts", "Serving Size 1 Softgel", "EPA", "330 mg", "DHA", "220 mg", "**"]), ["EPA 330 mg →epa_g", "DHA 220 mg →dha_g"])
})

Deno.test("never guessed: columns, stacks, ranges, limits, a serving nobody describes", () => {
  assertEquals(brief(["Nährwerte pro 100 g pro Kapsel", "Magnesium 20 g 100 mg", "Zink 5 mg"]), ["Magnesium 100 mg →magnesium_mg", "Zink"])
  assertEquals(brief(["Nutrition facts per capsule", "Magnesium", "Zinc", "100 mg", "10 mg"]), ["Magnesium", "Zinc"])
  assertEquals(brief(["Per capsule:", "Zinc 10-20 mg", "Iron < 5 mg"]), ["Zinc", "Iron"])
  const l = readLabel(["Vitamin C", "Amount per serving", "Vitamin C 500 mg"])
  assertEquals([l.per, l.units_per_serving, l.facts[0].amount], ["serving", undefined, 500])
  // The front of a pack is a name, not a composition.
  assertEquals([readLabel(["Solgar", "Vitamin C 1000 mg", "100 tablets"]).facts, readLabel(["Solgar", "Vitamin C 1000 mg", "100 tablets"]).name], [[], "Vitamin C"])
})

Deno.test("the same table in two languages counts once", () => {
  assertEquals(brief(["Pro Kapsel / Par gélule", "Magnesium 100 mg", "Zink 5 mg", "Magnésium 100 mg", "Zinc 5 mg"]).filter((l) => l.includes("→")), ["Magnesium 100 mg →magnesium_mg", "Zink 5 mg →zinc_mg"])
})

Deno.test("directions, doses, warnings and claims are skipped; a serving size is read", () => {
  for (const line of ["Take 2 capsules daily", "2 capsules twice a day", "Verzehrempfehlung: 1 Kapsel", "Empfohlene Tagesdosis: 2 Kapseln", "1-2 Kapseln täglich", "Posologie", "Prendre 1 gélule par jour", "2 gélules par jour", "Assumere 1 compressa", "1 compressa al giorno", "Pro Tag 2 Kapseln"]) {
    assert(["direction", "directions_heading"].includes(kindOf(fold(line))), line)
  }
  for (const line of ["Magnesium contributes to normal muscle function", "Trägt zu einer normalen Funktion bei", "Contribue à réduire la fatigue", "Do not exceed the stated dose", "Ne pas dépasser la dose", "Nicht überschreiten"]) assertEquals(kindOf(fold(line)), "noise", line)
  for (const line of ["per 2 capsules", "Serving Size: 2 Capsules", "pro Tagesdosis (2 Kapseln)", "Par gélule", "2 Kapseln enthalten", "per dose giornaliera (2 capsule)"]) assertEquals(kindOf(fold(line)), "sizes", line)
  const all = JSON.stringify(readLabel([...LABEL_EN, "Take 3 capsules to supply 900 mg of magnesium per day"]))
  assert(!/900|take|directed/i.test(all), all)
})

Deno.test("a medicine is marked, a supplement that says it is none is not", () => {
  for (const line of ["Dies ist ein Arzneimittel", "Zulassungsnummer 12345 (Swissmedic)", "Rx only", "Ceci est un médicament", "Lesen Sie die Packungsbeilage"]) assert(readLabel(["Magnesiocard", line]).medicine, line)
  for (const line of ["Kein Arzneimittel", "Ceci n'est pas un médicament", "If you take medication, ask your doctor", "Bei Einnahme von Arzneimitteln fragen"]) assert(!readLabel(["Magnesium", line]).medicine, line)
})

Deno.test("a pharmacy sticker's person is never a name", () => {
  const l = readLabel(["Frau Muster", "geb. 01.02.1980", "Magnesium Complex", "Musterapotheke", "Apotheke Beispiel"])
  assertEquals([l.name, l.brand], ["Magnesium Complex", undefined])
})

Deno.test("a hostile label is read in no time", () => {
  const at = performance.now()
  for (const bit of ["vegan ", "1 000 ", "per ", "(as ", "2 capsules ", "- - ", "mg ", "1.", "Magnesium 1 mg "]) readLabel(Array(200).fill(bit.repeat(160).slice(0, 160)))
  assert(performance.now() - at < 3_000, `${performance.now() - at} ms`)
})

Deno.test("figures", () => {
  assertEquals([readNumber("1,000", true), readNumber("1.000", false), readNumber("1.000", null), readNumber("0,025", null), readNumber("2,5", null), readNumber("1.000,5", null), readNumber("1 000", null)], [1000, 1000, null, 0.025, 2.5, 1000.5, 1000])
})

Deno.test("keys: what the amount is of, and nothing that needs guessing", () => {
  const key = (name: string, amount = 100, unit = "mg", form?: string) => nutrientKey({ name, amount, unit, form })
  assertEquals([key("Magnesium"), key("Magnesium", 100, "mg", "bisglycinate"), key("Magnesium bisglycinate"), key("Elemental magnesium (oxide)")], ["magnesium_mg", "magnesium_mg", undefined, "magnesium_mg"])
  assertEquals([key("Vitamin E", 100, "IU"), key("Vitamin E", 100, "IU", "d-alpha tocopherol"), key("Vitamin D", 2000, "IU"), key("Magnesium", 100, "IU")], [undefined, "vitamin_e_mg", "vitamin_d_mcg", undefined])
  assertEquals([key("Vitamin K", 75, "mcg"), key("Vitamin K", 75, "mcg", "menaquinone-7"), key("Omega-3", 1000), key("ALA", 300), key("Fish oil EPA DHA", 500), key("Nicotinamide riboside", 300)], [undefined, "vitamin_k2_mcg", undefined, undefined, undefined, undefined])
  assertEquals([key("Vitamin B12", 1000, "mg"), key("Folate", 680, "mcg DFE"), key("Folate", 680, "mcg DFE", "folic acid"), key("Vitamine B6", 2), key("Vitamina C"), key("Vitamine E", 12), key("Magnésium"), key("Eisen", 14), key("Ferro", 14)], [undefined, undefined, "folate_mcg", "b6_mg", "vitamin_c_mg", "vitamin_e_mg", "magnesium_mg", "iron_mg", "iron_mg"])
  assertEquals(Math.round(inNutrientUnit({ key: "vitamin_e_mg", unit: "mg" }, 100, "IU", "dl-alpha")!), 45)
  assertEquals(new Set(NUTRIENT_KEYS).size, NUTRIENT_KEYS.length)
})
