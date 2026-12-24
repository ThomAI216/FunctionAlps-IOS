// Shopping inside Orbi: the list he proposes, how it changes by words and by touch, and the one that is there. No model is called: its answers are written here.
import assert from "node:assert/strict"
import type { World } from "../../food-day/tests/fixtures.ts"
import { gramsOf, toBuy } from "../foods.ts"
import { asksToSee, sendsAway, wantsAHabit } from "../inside.ts"
import { guessShopping } from "../list.ts"
import { holds } from "../shopping.ts"
import { readPart, recipe, RPCS, run, TODAY } from "./fixtures.ts"

const food = (id: string, name: string, name_fr: string, category: string) => ({ id, name, name_fr, source: "ciqual", category })
const line = (id: string, recipe_id: string, raw_text: string, food_item_id: string | null, grams: number | null) => ({ id, recipe_id, raw_text, food_item_id, grams, is_to_taste: grams === null })
const CARDS = [
  recipe("r-fish", "Baked salmon", { tags: ["dinner"], at_home: 5 }), recipe("r-chili", "Bean chili", { at_home: 4 }), recipe("r-chick", "Chicken and rice", { at_home: 3, chf_per_portion: 6 }),
  recipe("r-soup", "Lentil soup", { at_home: 2, chf_per_portion: 1.5 }), recipe("r-lasagne", "Lasagne", { tags: [], at_home: 0 }), recipe("r-mine", "Liste de courses · 20 déc.", { at_home: 6 }),
]
const lists: Partial<World> = {
  rpcs: {
    member_recipes: (a: Record<string, unknown>) => CARDS.filter((r) => (!a.p_query || r.title.toLowerCase().includes(String(a.p_query).toLowerCase())) && (!a.p_meal || r.id !== "r-lasagne")),
    member_pantry: { items: [{ id: "i1", name: "Rice", food_item_id: "f-rice", grams: 100 }, { id: "i2", name: "Salt", food_item_id: "f-salt" }] },
    member_meal_plan: { from: TODAY, plans: [], days: [] },
    // No amount set: what is at home decides.
    member_food_budget: { from: TODAY, to: "2026-12-27", weekly_chf: null, estimate_chf: null, spent_chf: 0 },
    member_food_names: { "Milk, whole": "f-milk", "Coconut milk": "f-coco" },
    member_home_groceries: {
      plan_id: null, custom: [], aisles: [
        { code: "produce", label: "Fruit & vegetables", items: [{ food_item_id: "f-tom", name: "Tomatoes, raw", checked: false, have: false, for: [{ recipe: "Bean chili" }] }] },
        { code: "dairy_eggs", label: "Dairy", items: [{ food_item_id: "f-milk", name: "Milk, whole", checked: true, have: false, for: [{ recipe: "Liste de courses · 20 déc." }] }, { food_item_id: "f-butter", name: "Butter", checked: false, have: true, for: [] }] },
      ],
      extras: [{ recipe_id: "r-chili", title: "Bean chili", portions: 2 }, { recipe_id: "own1", title: "Liste de courses · 20 déc.", portions: 1 }],
      loose: [{ id: "l-soap", label: "Liquide vaisselle", recipe: "Liste de courses · 20 déc.", checked: false }],
    },
  },
  tables: {
    recipe_ingredients: [
      line("l1", "r-fish", "300 g salmon", "f-salmon", 300), line("l2", "r-fish", "200 g rice", "f-rice", 200), line("l3", "r-fish", "salt", "f-salt", null),
      line("l4", "r-chili", "400 g beans", "f-bean", 400), line("l5", "r-chili", "300 g tomatoes", "f-tom", 300), line("l6", "r-chick", "300 g chicken", "f-chick", 300), line("l7", "r-chick", "160 g rice", "f-rice", 160),
      line("l8", "r-soup", "200 g lentils", "f-len", 200), line("l9", "r-soup", "100 g tomatoes", "f-tom", 100), line("l10", "r-lasagne", "250 g lasagne sheets", null, 250), line("l11", "r-lasagne", "500 g tomatoes", "f-tom", 500),
      line("l-soap", "own1", "Liquide vaisselle", null, null), line("l-milk", "own1", "Lait", "f-milk", 1000),
    ],
    nb_food_items: [food("f-salmon", "Salmon, raw", "Saumon, cru", "meat, egg and fish"), food("f-rice", "Rice", "Riz", "cereal products"), food("f-salt", "Salt", "Sel", "miscellaneous"), food("f-bean", "Kidney beans", "Haricots rouges", "fruits, vegetables, legumes and nuts"),
      food("f-tom", "Tomatoes, raw", "Tomates", "fruits, vegetables, legumes and nuts"), food("f-chick", "Chicken breast", "Blanc de poulet", "meat, egg and fish"), food("f-len", "Lentils", "Lentilles", "fruits, vegetables, legumes and nuts"), food("f-milk", "Milk, whole", "Lait entier", "milk and milk products"),
      food("f-butter", "Butter", "Beurre", "milk and milk products")],
    food_item_meta: [{ food_item_id: "f-bean", aisle_code: "tins_jars" }], food_unit_conversions: [{ food_item_id: "f-tom", unit_code: "piece", grams: 100, is_buy_unit: false }, { food_item_id: "f-bean", unit_code: "tin", grams: 250, is_buy_unit: true, buy_label_en: "tin (400 g)" }, { food_item_id: "f-milk", unit_code: "ml", grams: 1.03 }],
    food_price_estimates: ["f-salmon", "f-rice", "f-bean", "f-tom", "f-chick", "f-len"].map((food_item_id) => ({ food_item_id, chf_per_kg: 10 })),
    food_aisle_category_map: [["meat, egg and fish", "meat_fish"], ["cereal products", "grains_pasta"], ["fruits, vegetables, legumes and nuts", "produce"], ["milk and milk products", "dairy_eggs"]].map(([category, aisle_code]) => ({ source: "ciqual", category, aisle_code })),
    recipes: [{ id: "r-planned", title: "Lentil soup", servings: 2 }, { id: "r-chili", title: "Bean chili", servings: 2 }, { id: "r-soup", title: "Lentil soup", servings: 2 }],
  },
}
const say = (acts: unknown[], words = "Voilà.") => ({ say: words, acts })
const ask = (text: string, answer: unknown, more: Record<string, unknown> = {}, w: Partial<World> = lists) => run({ text, locale: "fr", ...more }, [answer], {}, w)
// deno-lint-ignore no-explicit-any
const items = (act: any): any[] => act.aisles.flatMap((a: any) => a.items)

Deno.test("a list for tomorrow without a plan: lunch and dinner, one line a food, less what is at home, by aisle, with a price", async () => {
  const { body, status, sent } = await ask("Fais-moi une liste de courses pour demain", say([{ type: "shopping", do: "make", from: "2026-12-22", days: 1 }]))
  assert.equal(status, 200)
  const [act] = body.acts
  assert.deepEqual([act.type, act.do, sent.length], ["shopping", "make", 1])
  assert.deepEqual(act.recipes.map((r: { id: string; date: string; slot: string; portions: number; to_add: number }) => [r.id, r.date, r.slot, r.portions, r.to_add]), [["r-fish", "2026-12-22", "lunch", 2, 2], ["r-chili", "2026-12-22", "dinner", 2, 2]])
  assert.deepEqual(act.aisles.map((a: { code: string; label: string }) => [a.code, a.label]), [["produce", "Fruits et légumes"], ["meat_fish", "Viande et poisson"], ["grains_pasta", "Pâtes, riz et céréales"], ["tins_jars", "Conserves et légumineuses"]])
  const rice = items(act).find((i) => i.id === "f-rice"), tomato = items(act).find((i) => i.id === "f-tom"), beans = items(act).find((i) => i.id === "f-bean")
  assert.deepEqual(rice, { id: "f-rice", name: "Riz", qty: 100, unit: "g", chf: 1, for: ["Baked salmon"] })
  assert.deepEqual([tomato.qty, tomato.approx_pieces, beans.buy_count, beans.buy_label], [300, 3, 2, "boîte (400 g)"])
  assert.deepEqual([act.at_home, act.total_chf, act.not_found], [["Sel"], 11, []])
})

Deno.test("what is on the list is never shown to the model; the list of an earlier week is no dish", async () => {
  const { body, sent } = await ask("Fais-moi une liste de courses pour trois jours", say([{ type: "shopping", do: "make", days: 3 }]))
  assert.equal(readPart(sent[0].user), "")
  assert.ok(!body.acts[0].recipes.some((r: { id: string }) => r.id === "r-mine"))
  assert.equal(new Set(body.acts[0].recipes.map((r: { id: string }) => r.id)).size, body.acts[0].recipes.length)
})

Deno.test("the planned meals come first and are not put on the list twice; more people add only the difference", async () => {
  const plan = { ...lists.rpcs, member_meal_plan: { from: TODAY, plans: [{ id: "p", people: 2 }], days: [{ date: "2026-12-22", plan_id: "p", meals: [{ slot_id: "s", meal_type: "dinner", recipe: { id: "r-planned", title: "Lentil soup" }, logged_meal_id: null }] }] } }
  const tables = { ...lists.tables, recipe_ingredients: [line("p1", "r-planned", "200 g lentils", "f-len", 200)] }
  const two = await ask("Une liste de courses pour demain soir", say([{ type: "shopping", do: "make", from: "2026-12-22", slots: ["dinner"] }]), {}, { rpcs: plan, tables })
  assert.deepEqual(two.body.acts[0].recipes.map((r: { id: string; planned: boolean; portions: number; to_add: number }) => [r.id, r.planned, r.portions, r.to_add]), [["r-planned", true, 2, 0]])
  const five = await ask("Une liste de courses pour demain soir, on sera cinq", say([{ type: "shopping", do: "make", from: "2026-12-22", slots: ["dinner"], people: 5 }]), {}, { rpcs: plan, tables })
  assert.deepEqual([five.body.acts[0].recipes[0].portions, five.body.acts[0].recipes[0].to_add, items(five.body.acts[0])[0].qty], [5, 3, 500])
})

Deno.test("for a lasagne: that dish only, for four; a dish nobody knows is said, never made up", async () => {
  const { body } = await ask("Liste de courses pour des lasagnes pour quatre", say([{ type: "shopping", do: "make", dishes: [{ name: "lasagnes", en: "lasagna" }], people: 4 }]))
  assert.deepEqual(body.acts[0].recipes.map((r: { id: string; slot: string; portions: number }) => [r.id, r.slot, r.portions]), [["r-lasagne", "dish", 4]])
  assert.ok(items(body.acts[0]).some((i) => i.id === "l10" && i.name === "250 g lasagne sheets"))
  const none = await ask("Liste de courses pour un ramen", say([{ type: "shopping", do: "make", dishes: [{ name: "ramen" }] }], "Voici la liste du ramen."))
  assert.deepEqual([none.body.acts, none.body.say], [[], "Je n'ai pas de recette pour cela. Dites-moi ce qu'il faut et je le mets sur votre liste."])
})

const first = async () => (await ask("Fais-moi une liste de courses pour demain", say([{ type: "shopping", do: "make", from: "2026-12-22", days: 1 }]))).body.acts[0]
// deno-lint-ignore no-explicit-any
const open = (act: any) => ({ recent: [{ ref: "c1", type: "shopping", about: "proposed" }], proposal: { ref: "c1", ask: act.ask, picks: act.recipes } })

Deno.test("changed by words: no fish swaps that dish and keeps the other; six people; milk and dish soap; the yes", async () => {
  const act = await first()
  const fish = (await ask("Enlève le poisson", say([{ type: "shopping", do: "make", ref: "c1", without: [{ name: "poisson", en: "fish" }] }]), open(act))).body.acts[0]
  assert.deepEqual([fish.ref, fish.recipes.map((r: { id: string }) => r.id)], ["c1", ["r-chick", "r-chili"]])
  assert.ok(!items(fish).some((i) => i.id === "f-salmon"))
  const six = (await ask("Pour six", say([{ type: "shopping", do: "make", ref: "c1", people: 6 }]), open(fish))).body.acts[0]
  assert.deepEqual([six.recipes.map((r: { id: string; portions: number }) => [r.id, r.portions]), six.ask.without[0].en], [[["r-chick", 6], ["r-chili", 6]], "fish"])
  const more = (await ask("Ajoute du lait et du liquide vaisselle", say([{ type: "groceries", add: [{ name: "lait", en: "milk", qty: "1 l" }, { name: "liquide vaisselle", en: "dish soap" }] }]), open(six))).body.acts[0]
  assert.deepEqual([more.type, more.ref, more.own], ["shopping", "c1", [{ name: "lait", qty: "1 l", grams: 1000, food_item_id: "f-milk" }, { name: "liquide vaisselle" }]])
  assert.equal(more.recipes.length, 2)
  assert.deepEqual((await ask("Oui, vas-y", say([{ type: "shopping", do: "yes", ref: "c1" }]), open(more))).body.acts, [{ type: "shopping", do: "yes", ref: "c1" }])
  // A yes nobody said is no yes.
  assert.deepEqual((await ask("Qu'est-ce qu'il y a dessus ?", say([{ type: "shopping", do: "yes", ref: "c1" }]), open(more))).body.acts, [])
  const cheap = (await ask("Moins cher", say([{ type: "shopping", do: "make", ref: "c1", cheap: true }]), open(act))).body.acts[0]
  assert.equal(cheap.recipes[0].id, "r-soup")
})

Deno.test("changed by touch: worked out again without a model and without counting", async () => {
  const act = await first()
  const { body, sent, log } = await run({ text: "", locale: "fr", recount: true, proposal: { ref: "c1", ask: { ...act.ask, skip: ["2026-12-22 lunch"], dropped: ["f-tom"] }, picks: act.recipes }, recent: [{ ref: "c1", type: "shopping", about: "" }] }, [{}], { counted: true }, lists)
  assert.deepEqual([sent.length, log.some((l) => l.startsWith("member_ai_take"))], [0, false])
  assert.deepEqual([body.acts[0].recipes.map((r: { id: string }) => r.id), items(body.acts[0]).map((i) => i.id), body.acts[0].dropped], [["r-chili"], ["f-bean"], [{ id: "f-tom", name: "Tomates" }]])
  // "Make a shopping list" under two recipes: these two, then another in the place of one.
  const chosen = { from: "2026-12-22", days: 1, slots: ["dinner"], meals: false, people: 3, recipes: ["r-chili", "r-soup"] }
  const by = async (ask: Record<string, unknown>) => (await run({ text: "", locale: "fr", recount: true, proposal: { ref: "c1", ask, picks: [] }, recent: [{ ref: "c1", type: "shopping", about: "" }] }, [{}], {}, lists)).body.acts[0]
  const made = await by(chosen)
  assert.deepEqual(made.recipes.map((r: { id: string; pinned: string; to_add: number }) => [r.id, r.pinned, r.to_add]), [["r-chili", "r-chili", 3], ["r-soup", "r-soup", 3]])
  assert.deepEqual((await by({ ...chosen, not: ["r-soup"] })).recipes.map((r: { id: string }) => r.id), ["r-chili", "r-fish"])
  assert.equal((await run({ text: "", recount: true }, [{}], {}, lists)).status, 400)
})

Deno.test("the list that is there: read, ticked, taken off, bought", async () => {
  const read = await ask("Qu'est-ce qu'il me reste à acheter ?", say([{ type: "shopping", do: "read" }]))
  assert.deepEqual([read.body.say, read.body.acts[0].left, read.body.acts[0].done, read.body.acts[0].names["f-tom"]], ["Il vous reste 2 choses à acheter.", 2, 2, "Tomates"])
  const tick = await ask("J'ai pris les tomates", say([{ type: "shopping", do: "tick", items: [{ name: "tomates", en: "tomatoes" }] }]))
  assert.deepEqual(tick.body.acts[0].items, [{ target: "food", id: "f-tom", name: "Tomates" }])
  const off = await ask("Enlève le lait, le liquide vaisselle, les tomates et le chili", say([{ type: "shopping", do: "remove", items: [{ name: "lait", en: "milk" }, { name: "liquide vaisselle", en: "dish soap" }, { name: "tomates", en: "tomatoes" }, { name: "chili", en: "chili" }] }]))
  assert.deepEqual(off.body.acts[0].items, [
    { how: "line", id: "l-milk", recipe_id: "own1", name: "Lait", food_item_id: "f-milk", grams: 1000 }, { how: "line", id: "l-soap", recipe_id: "own1", name: "Liquide vaisselle" },
    { how: "tick", target: "food", id: "f-tom", name: "Tomates" }, { how: "recipe", id: "r-chili", name: "Bean chili", portions: 2 },
  ])
  const all = await ask("J'ai fait toutes les courses sauf les tomates", say([{ type: "shopping", do: "bought", except: [{ name: "tomates", en: "tomatoes" }] }]))
  assert.deepEqual(all.body.acts[0].items.map((i: { id: string }) => i.id), ["l-soap"])
  const extra = await ask("J'ai acheté des tomates et des poires", say([{ type: "shopping", do: "bought", items: [{ name: "tomates", en: "tomatoes" }, { name: "poires", en: "pears" }] }]))
  assert.deepEqual(extra.body.acts.map((a: { type: string }) => a.type), ["shopping", "pantry"])
  const gone = await ask("Enlève le beurre de cacahuète", say([{ type: "shopping", do: "remove", items: [{ name: "beurre de cacahuète", en: "peanut butter" }] }], "C'est enlevé."))
  assert.deepEqual([gone.body.acts, gone.body.say], [[], "Je ne vois pas cela sur votre liste."])
})

Deno.test("an empty list, and one that cannot be read, are not the same", async () => {
  const none = await ask("Lis-moi ma liste de courses", say([{ type: "shopping", do: "read" }]), {}, { ...lists, rpcs: { ...lists.rpcs, member_home_groceries: { plan_id: null, aisles: [], custom: [] } } })
  assert.equal(none.body.say, "Votre liste de courses est vide. Je vous en prépare une ?")
  const lost = await ask("Lis-moi ma liste de courses", say([{ type: "shopping", do: "read" }]), {}, { ...lists, rpcs: { ...lists.rpcs, member_home_groceries: new Error("down") } })
  assert.ok(lost.body.say.startsWith("Je n'ai pas pu lire"))
})

Deno.test("THE RULE: 'faire des courses demain' becomes the list, whatever page or bank action the model chose", async () => {
  const { body } = await ask("Faire des courses demain", say([{ type: "suggest_actions", ids: ["b1"] }, { type: "open", page: "groceries" }], "Ouvrez la page des courses pour le faire."))
  assert.deepEqual([body.acts.map((a: { type: string; do: string }) => [a.type, a.do]), body.acts[0].ask.from, body.say], [[["shopping", "make"]], "2026-12-22", null])
  const seen = await ask("Montre-moi la page des recettes", say([{ type: "open", page: "recipes" }]))
  assert.deepEqual(seen.body.acts, [{ type: "open", page: "recipes" }])
  const hungry = await ask("J'ai rien à manger demain midi", say([{ type: "open", page: "recipes" }]))
  assert.deepEqual(hungry.body.acts.map((a: { type: string }) => a.type), ["kitchen"])
  // What only a page can do stays one.
  assert.deepEqual((await ask("Change la langue de l'app", say([{ type: "open", page: "settings" }]))).body.acts, [{ type: "open", page: "settings" }])
  const calm = await ask("J'aimerais une petite habitude pour le soir", say([{ type: "suggest_actions", ids: ["b1"] }]))
  assert.deepEqual(calm.body.acts, [{ type: "suggest_actions", ids: ["b1"] }])
  assert.deepEqual([wantsAHabit("Prendre rendez-vous chez le coiffeur demain"), asksToSee("Où sont mes documents ?")], [false, true])
  for (const s of ["Vous pouvez l'ajouter sur la page des courses.", "Open the groceries page to add it.", "Allez dans l'onglet Repas."]) assert.ok(sendsAway(s), s)
  for (const s of ["Voici une liste pour demain.", "Noté, bonne marche !", "Here is a list for four."]) assert.ok(!sendsAway(s), s)
})

Deno.test("shopping in plain words, and words that only look like it", () => {
  const at = { date: TODAY, minute: 1000 }, of = (t: string) => { const a = guessShopping(t, at); return a && Object.fromEntries(Object.entries(a).filter(([k]) => k !== "type")) }
  assert.deepEqual(of("Fais-moi une liste de courses pour trois jours pour quatre personnes"), { do: "make", days: 3, people: 4 })
  assert.deepEqual(of("A shopping list for the week, cheap"), { do: "make", days: 7, cheap: true })
  assert.deepEqual(of("Liste de courses pour demain midi"), { do: "make", from: "2026-12-22", days: 1, slots: ["lunch"] })
  assert.deepEqual(of("Qu'est-ce qu'il me reste à acheter ?"), { do: "read" })
  for (const t of ["J'ai payé 84 francs de courses", "J'ai fait les courses", "Une course à pied demain", "J'ai mangé du riz"]) assert.equal(of(t), null, t)
})

Deno.test("foods and amounts", () => {
  const f = (name: string) => ({ name, en: name })
  assert.deepEqual([holds(f("fish"), "300 g salmon fillet"), holds(f("dairy"), "200 ml coconut milk"), holds(f("dairy"), "feta"), holds(f("rice"), "1 tbsp rice vinegar")], [true, false, true, false])
  assert.deepEqual(toBuy(620, undefined), { qty: 650, unit: "g" })
  assert.deepEqual([gramsOf("500 g", undefined), gramsOf("1,5 l", undefined), gramsOf("3", undefined), gramsOf("2 briques", undefined)], [500, 1500, null, null])
})

Deno.test("a drink of their own, a meal put right, the household, a recipe step by step", async () => {
  const drink = await ask("J'ai bu un kombucha", say([{ type: "drink", name: "kombucha", ml: 330 }]))
  assert.deepEqual(drink.body.acts, [{ type: "drink", name: "kombucha", ml: 330 }])
  const log = { id: "m1", patient_id: "p1", logged_at: "2026-12-21T11:35:00Z", name: "Salmon and rice", meal_type: "lunch", analysis_status: "complete" }
  const fix = await ask("À midi il n'y avait pas de riz", say([{ type: "meal_fix", slot: "lunch", words: "pas de riz" }]), {}, { ...lists, tables: { ...lists.tables, nb_meal_logs: [log] } })
  assert.deepEqual(fix.body.acts, [{ type: "meal_fix", meal_id: "m1", name: "Salmon and rice", at: "12:35", slot: "lunch", words: "pas de riz" }])
  assert.deepEqual((await ask("Le petit-déjeuner était plus gros", say([{ type: "meal_fix", slot: "breakfast", words: "plus gros" }]))).body.acts, [])
  const home = await ask("On est deux adultes et un enfant, 600 francs par mois pour manger", say([{ type: "household", adults: 2, children: 1, budget_chf: 600, budget_per: "month" }]))
  assert.deepEqual(home.body.acts, [{ type: "household", adults: 2, children: 1, budget_chf: 138 }])
  const cook = await ask("Guide-moi pour les lasagnes", say([{ type: "cook", query: "lasagne" }]))
  assert.deepEqual(cook.body.acts, [{ type: "cook", recipe_id: "r-lasagne", title: "Lasagne", portions: 2 }])
  const tonight = await run({ text: "Aide-moi à cuisiner le repas de ce soir", locale: "fr" }, [say([{ type: "cook" }])], {}, { rpcs: RPCS })
  assert.equal(tonight.body.acts[0].recipe_id, "r-planned")
})
