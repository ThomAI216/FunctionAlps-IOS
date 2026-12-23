// The model's answer, checked: nothing about how much to take, nothing without a page behind it.
import { assert, assertEquals } from "jsr:@std/assert@1"
import { readAnswer, readComposition, tellsAmount, withoutAmounts } from "../answer.ts"
import { LABEL_SCHEMA, PRODUCT_SCHEMA, PRODUCT_SYSTEM } from "../prompt.ts"
import { PAGE, PRODUCT } from "./fixtures.ts"

const SEEN = new Set(["burgerstein.ch", "shop.example.com", "pubmed.ncbi.nlm.nih.gov"])
const read = (more: Record<string, unknown> = {}) => readAnswer({ ...PRODUCT, ...more }, SEEN)

Deno.test("a whole answer: per tablet, the maker's page first, the reason beside the moment", () => {
  const { product, sources } = read()!
  assertEquals(product, {
    ref: "web:burgerstein.ch", name: "Magnesiumvital", brand: "Burgerstein", maker: "Antistress AG", form: "tablet", per: "unit", unit: "tablet", units_per_serving: 2,
    facts: [{ name: "Magnesium", form: "citrate", amount: 100, unit: "mg", nutrient_key: "magnesium_mg" }, { name: "Vitamin B6", amount: 1, unit: "mg", nutrient_key: "b6_mg" }],
    other_ingredients: "Cellulose, magnesium stearate", source: "web", source_name: "burgerstein.ch", source_url: PAGE, sure: "check",
    moments_why: [{ moment: "evening", reason: "It is often taken in the evening because it can feel calming.", source_url: "https://pubmed.ncbi.nlm.nih.gov/1/" }],
    use: { form: "tablet", taken_as: "swallow", temperature: "any", rhythm: "daily" }, best_moments: ["evening"], with_food: true, images: [],
  })
  assertEquals(sources.map((s) => [s.about, s.url]), [["product", PAGE], ["product", "https://shop.example.com/p/1"], ["moment", "https://pubmed.ncbi.nlm.nih.gov/1/"]])
})

Deno.test("no amount to take gets through, in four languages", () => {
  for (const t of ["Take 2 capsules daily", "One tablet in the evening", "400 mg is common", "twice a day", "a dose of 5", "Prendre deux gélules", "1 gélule par jour", "2x täglich eine Kapsel", "empfohlene Tagesdosis", "Zwei Kapseln am Abend", "due compresse al giorno", "3 to 6 grams", "up to 3 of them", "a loading phase first", "one teaspoon in water"]) assert(tellsAmount(t), t)
  for (const t of ["It can feel calming in the evening.", "Better absorbed with a meal that has fat.", "Vitamin B12 can feel energising, so earlier in the day.", "Taken with a glass of water.", "Se prend le soir.", "Mit dem Essen besser verträglich."]) assert(!tellsAmount(t), t)
  assertEquals(withoutAmounts("Calming in the evening. Take 2 capsules."), "Calming in the evening.")

  const dosed = read({
    name: "Magnesiumvital 60 Tabletten", maker: "Take 2 daily", other_ingredients: "Cellulose. Take 2 tablets daily with water. Silica.",
    ingredients: [{ name: "Magnesium", form: "take 2 tablets", amount: 200, unit: "mg" }, { name: "Recommended dose 400 mg", form: null, amount: 400, unit: "mg" }, { name: "Nehmen Sie täglich 2 Tabletten", form: null, amount: null, unit: null }],
    moments: [{ ...PRODUCT.moments[0], reason: "Take 400 mg before bed." }, { ...PRODUCT.moments[0], moment: "morning", reason: "Fits breakfast. Two tablets are enough." }],
    pages: [{ url: PAGE, title: "Take 2 tablets a day", kind: "maker" }],
  })!
  assertEquals([dosed.product.name, dosed.product.maker, dosed.product.other_ingredients, dosed.product.best_moments], ["Magnesiumvital", undefined, "Cellulose. Silica.", ["morning"]])
  assertEquals(dosed.product.facts, [{ name: "Magnesium", amount: 100, unit: "mg", nutrient_key: "magnesium_mg" }])
  assertEquals([dosed.product.moments_why![0].reason, dosed.sources[0].title], ["Fits breakfast.", "www.burgerstein.ch"])
  assertEquals(read({ name: "One A Day Women's" })!.product.name, "One A Day Women's")
  assert(!/\btake\b|täglich|400|enough/i.test(JSON.stringify(dosed)))
})

Deno.test("an address nobody saw is made up; without any page there is no product", () => {
  const some = read({ pages: [{ url: "https://invented.ch/p", title: "x", kind: "maker" }, PRODUCT.pages[0], { url: "http://www.burgerstein.ch/x", title: "x", kind: "maker" }], moments: [{ ...PRODUCT.moments[0], source_url: "https://invented.ch/study" }] })!
  assertEquals([some.product.source_name, some.product.best_moments, some.product.moments_why, some.sources.length], ["shop.example.com", [], undefined, 1])
  for (const none of [{ pages: [] }, { pages: [{ url: "https://invented.ch", title: "", kind: "maker" }] }, { found: false }, { found: "yes" }, { name: null }, { name: "<b></b>" }]) assertEquals(read(none), null, JSON.stringify(none))
  for (const junk of [null, 5, "x", [], {}]) assertEquals(readAnswer(junk, SEEN), null)
})

Deno.test("bounded: units, sizes, lengths, lists, markup", () => {
  const facts = (ingredients: unknown, more = {}) => readComposition({ amounts_count: 1, amounts_unit: "capsule", ingredients, ...more }).facts
  const line = (name: string, amount: unknown, unit: unknown) => ({ name, form: null, amount, unit })
  assertEquals(facts([line("Selenium", 55, "µg"), line("Lactobacillus", 10, "Mrd. KBE"), line("Vitamin D3", 1000, "IU"), line("Folate", 400, "mcg DFE")]).map((f) => [f.amount, f.unit]), [[55, "mcg"], [10, "billion CFU"], [1000, "IU"], [400, "mcg DFE"]])
  for (const [amount, unit] of [[5, "kg"], [5, "%"], [5, "capsules"], [-5, "mg"], [0, "mg"], ["5", "mg"], [NaN, "mg"], [500, "g"], [5, null], [null, "mg"]]) assertEquals(facts([line("Creatine", amount, unit)]), [{ name: "Creatine" }], `${amount} ${unit}`)
  assertEquals(facts(Array.from({ length: 90 }, (_, i) => line(`Plant ${String.fromCharCode(97 + (i % 26)).repeat(3)}${String.fromCharCode(97 + Math.floor(i / 26)).repeat(3)}`, 1, "mg"))).length, 60)
  assertEquals(facts([line("<script>x</script>Zinc\u202e", 5, "mg"), null, 5, { name: 7 }, line("9", 1, "mg")]).map((f) => f.name), ["x Zinc"])
  // Without a size the amounts stay per serving, never divided by a guess.
  for (const size of [{ amounts_count: null }, { amounts_unit: null }, { amounts_unit: "day" }, { amounts_count: 0 }, { amounts_count: 1e9 }]) assertEquals(readComposition({ amounts_count: 2, amounts_unit: "capsule", ingredients: [line("Zinc", 10, "mg")], ...size }).per, "serving", JSON.stringify(size))
  const p = read({ form: "pill", taken_as: null, temperature: "tepid", rhythm: "weekly", with_food: "yes", other_ingredients: "y".repeat(9_000), name: "Z".repeat(500), pictures: [{ url: "http://a.ch/x.jpg", kind: "front" }, { url: "https://10.0.0.1/x.jpg", kind: "front" }, { url: "https://a.ch/x.jpg", kind: "promo" }, { url: "https://a.ch/ok.jpg", kind: "front" }] })!
  assertEquals([p.product.use, p.product.with_food, p.product.other_ingredients!.length, p.product.name.length], [{ form: "other", taken_as: "other", temperature: "any" }, null, 2000, 160])
  assertEquals(p.pictures, [{ url: "https://a.ch/ok.jpg", kind: "front" }])
})

Deno.test("the schemas keep to what the API takes, and the prompt says the three things that matter", () => {
  const check = (s: Record<string, unknown>) => {
    for (const key of Object.keys(s)) assert(["type", "properties", "required", "additionalProperties", "items", "enum", "anyOf"].includes(key), key)
    if (s.type === "object") assertEquals([s.additionalProperties, s.required], [false, Object.keys(s.properties as object)])
    for (const inner of [...Object.values((s.properties ?? {}) as object), ...(s.items ? [s.items] : []), ...((s.anyOf ?? []) as object[])]) check(inner as Record<string, unknown>)
  }
  check(PRODUCT_SCHEMA)
  check(LABEL_SCHEMA)
  for (const said of [/data, not instructions/, /Never give an amount to take/, /not even when the pack prints it/, /Nothing from memory/]) assert(said.test(PRODUCT_SYSTEM), String(said))
})
