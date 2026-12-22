// menu-scan: the photo check, what the model may say, the fit for this member's day, and above all what they avoid.
import assert from "node:assert/strict"
import { AI_ON, day, fakeDb, fakeModel, HANGS, life, PROFILE, training, withEnv, workout, type World, world } from "../../food-day/tests/fixtures.ts"
import { type Exclusion, foodTerms, mustAvoid, readExclusions, type Seen } from "../exclusions.ts"
import { checkImage, decide, type Dish, LIMITS, type Read, readDishes, runMenuScan } from "../scan.ts"

const jpeg = (bytes = 300) => btoa(String.fromCharCode(0xff, 0xd8, 0xff, 0xe0) + "a".repeat(bytes - 4))
const CALM = { late: false, training: null } as const
const dish = (name: string, more: Partial<Read> = {}): Read => ({ name, price: null, has: [], maybe: [], vague: false, vegetables: 1, starch: 1, protein: "none", fried: false, creamy: false, ...more })
const seen = (name: string, more: Partial<Seen> = {}): Seen => ({ name, has: [], maybe: [], vague: false, ...more })
const code = (c: string, strict = true): Exclusion => ({ code: c, terms: [], strict })
const food = (terms: string[], strict = true): Exclusion => ({ code: null, terms, strict })

const TROUT = dish("Truite grillée, lentilles et légumes verts", { has: ["fish", "legume"], protein: "fish", vegetables: 2 })
const CHICKEN = dish("Chicken, roast vegetables, rice", { has: ["meat", "grain"], protein: "meat", vegetables: 1, starch: 2 })
const STEAK = dish("Rindsfilet, Bohnen", { has: ["meat", "legume"], protein: "meat", vegetables: 1, starch: 0 })
const EGGS = dish("Omelette aux herbes, salade", { has: ["egg"], maybe: ["milk"], protein: "egg", vegetables: 1, starch: 0 })
const FRIES = dish("Schnitzel mit Pommes", { has: ["meat", "gluten"], protein: "meat", vegetables: 0, starch: 2, fried: true })
const FONDUE = dish("Fondue moitié-moitié", { has: ["milk", "gluten"], protein: "dairy", vegetables: 0, starch: 2, creamy: true })
const fits = (list: Dish[]) => list.map((d) => d.fit)

Deno.test("the photo: a JPEG in base64, not too big", () => {
  assert.ok("image" in checkImage(jpeg()))
  const rows: [unknown, number][] = [
    [undefined, 400], ["", 400], [3, 400], [btoa("\x89PNG" + "a".repeat(300)), 400], [`data:image/jpeg;base64,${jpeg()}`, 400], [jpeg().slice(0, -5) + "*****", 400],
    ["/9j/" + "A".repeat(LIMITS.imageBytes * 4 / 3 + 8), 413],
  ]
  for (const [raw, status] of rows) assert.deepEqual(checkImage(raw), { status })
})

Deno.test("the fit: at most one best and two good, in the menu's order; heavy dishes never", () => {
  const out = decide([FRIES, CHICKEN, FONDUE, TROUT, STEAK, EGGS], [], CALM)
  assert.deepEqual(fits(out), ["other", "good", "other", "best", "good", "other"])
  assert.deepEqual(out.map((d) => d.marks), [["protein", "fried"], ["protein"], ["rich"], ["protein", "vegetables"], ["protein"], ["protein"]])
  assert.ok(out.every((d) => !d.avoid))
  // Nothing deserves it: nothing gets it.
  assert.deepEqual(fits(decide([FRIES, FONDUE, dish("Mousse au chocolat", { vegetables: 0 })], [], CALM)), ["other", "other", "other"])
  assert.deepEqual(decide([], [], CALM), [])
})

Deno.test("the day: carbs before or after training, something light when bed is near", () => {
  assert.deepEqual(decide([TROUT, CHICKEN, EGGS], [], { late: false, training: "before" }).map((d) => d.marks.filter((m) => m.startsWith("carbs"))), [["carbs_before"], ["carbs_before"], []])
  assert.ok(decide([CHICKEN], [], { late: false, training: "after" })[0].marks.includes("carbs_after"))
  const late = decide([CHICKEN, EGGS, FONDUE], [], { late: true, training: null })
  assert.deepEqual(late.map((d) => d.marks.includes("light_evening")), [false, true, false])
  assert.equal(late[1].fit, "best")
})

Deno.test("property: whatever the dishes, a dish to avoid is never best or good, one best and two good at most", () => {
  const all = [TROUT, CHICKEN, STEAK, EGGS, FRIES, FONDUE, { ...TROUT, vague: true }]
  const lists: Exclusion[][] = [[], [code("fish")], [code("meat", false)], [code("milk", false), food(["lentil"])], [code("celery")], [food([])], [code("fodmap_high", false)]]
  for (let i = 0; i < 300; i++) for (const exclusions of lists) {
    const menu = Array.from({ length: i % 9 }, (_, j) => all[(i * 7 + j * j * 3) % all.length])
    const out = decide(menu, exclusions, { late: i % 2 === 0, training: ([null, "before", "after"] as const)[i % 3] })
    assert.equal(out.length, menu.length)
    assert.ok(out.filter((d) => d.fit === "best").length <= 1 && out.filter((d) => d.fit === "good").length <= 2)
    assert.ok(out.every((d) => !d.avoid || d.fit === "other"))
  }
})

Deno.test("avoid: the model's features, and the printed words in four languages when it missed them", () => {
  assert.ok(mustAvoid(seen("House plate", { has: ["tree_nut"] }), [code("tree_nut")]))
  const rows: [string, string][] = [
    ["Walnut and pear salad", "tree_nut"], ["Tarte aux noisettes", "tree_nut"], ["Mandelkuchen", "tree_nut"], ["Trofie al pesto", "tree_nut"], ["Filets de perche", "fish"], ["Räucherlachs", "fish"],
    ["Crevettes à l'ail", "crustaceans"], ["Moules marinières", "molluscs"], ["Käseplatte", "milk"], ["Risotto ai funghi", "milk"], ["Omelette", "egg"], ["Wiener Schnitzel", "gluten"], ["Pad thai, cacahuètes", "peanut"],
    ["Jambon de Parme", "pork"], ["Jambon de Parme", "meat"], ["Tofu grillé", "soy"], ["Falafel", "sesame"], ["Boeuf, sauce au vin rouge", "alcohol"], ["Salade de tomates", "nightshade"],
  ]
  for (const [name, c] of rows) assert.ok(mustAvoid(seen(name), [code(c, false)]), `${name} · ${c}`)
  assert.equal(mustAvoid(seen("Grilled trout, lentils", { has: ["fish"] }), [code("tree_nut"), code("milk")]), false)
})

Deno.test("avoid: unclear counts for an allergen; a menu that says nothing about celery proves nothing", () => {
  assert.ok(mustAvoid(seen("Trout", { maybe: ["milk"] }), [code("milk")]))
  assert.ok(mustAvoid(seen("Trout", { maybe: ["milk"] }), [code("lactose")]))
  assert.ok(mustAvoid(seen("Dish of the day", { vague: true }), [code("egg")]))
  for (const hidden of ["celery", "mustard", "sesame", "soy", "sulphites", "lupin"]) assert.ok(mustAvoid(seen("Trout"), [code(hidden)]), hidden)
  assert.ok(mustAvoid(seen("Trout"), [code("fodmap_high", false)]))
  assert.ok(mustAvoid(seen("Trout"), [code("a_code_added_later")]))
  // On the member's own list anything may be an allergy; as the rule of a diet, what menus never mention counts only when printed.
  assert.ok(mustAvoid(seen("Trout"), [code("nightshade")]))
  assert.equal(mustAvoid(seen("Trout"), [code("animal_product", false)]), false)
  assert.ok(mustAvoid(seen("Trout, miel"), [code("animal_product", false)]))
  assert.ok(mustAvoid(seen("Trout", { maybe: ["milk"] }), [code("milk", false)]))
})

Deno.test("avoid: one named food, by its names; an allergy to something a menu may not mention stays open", () => {
  assert.deepEqual(foodTerms(["Salmon, Atlantic, farmed, raw", "Saumon, cru"]), ["salmon", "saumon"])
  assert.deepEqual(foodTerms(["Nuts, walnuts, english", null, ""]), ["walnuts"])
  const onion = foodTerms(["Onions, raw", "Oignon, cru"])
  assert.ok(mustAvoid(seen("Soupe à l'oignon"), [food(onion, false)]))
  assert.equal(mustAvoid(seen("Grilled trout"), [food(onion, false)]), false)
  assert.ok(mustAvoid(seen("Grilled trout"), [food(onion)]))
  // Salmon is read as fish, so a chicken dish is clear and a nameless fish is not.
  assert.equal(mustAvoid(seen("Chicken, rice"), [food(["salmon"])]), false)
  assert.ok(mustAvoid(seen("Catch of the lake", { has: ["fish"] }), [food(["salmon"])]))
  assert.ok(mustAvoid(seen("Grilled trout"), [food([], false)]))
})

const NOTED = (more: Record<string, unknown>) => ({ kind: "attribute", attribute_code: null, food_item_id: null, diet_code: null, food_names: [], ...more })
const RULE = (diet_code: string, more: Record<string, unknown>) => NOTED({ kind: "diet_rule", rule: "exclude", diet_code, ...more })

Deno.test("the member's list: attributes, food names, the rules of a diet, the way of eating", async () => {
  const { db, log } = fakeDb(world({ avoid: [
    NOTED({ attribute_code: "peanut" }), NOTED({ kind: "food", food_item_id: "f1", food_names: ["Kiwifruit, green, raw", "Kiwi, cru"] }), NOTED({ kind: "food", food_item_id: "f2" }),
    NOTED({ kind: "diet", diet_code: "dairy_free" }), RULE("dairy_free", { attribute_code: "milk" }), RULE("dairy_free", { food_item_id: "f3", food_names: ["Whey, dried"] }),
    RULE("dairy_free", { rule: "allow", food_item_id: "f4", food_names: ["Ghee"] }), RULE("dairy_free", { rule: "limit", attribute_code: "egg" }),
    // Only an `allow`: nothing says what this diet leaves out.
    NOTED({ kind: "diet", diet_code: "odd" }), RULE("odd", { rule: "allow", food_item_id: "f4", food_names: ["Ghee"] }),
  ] }))
  assert.deepEqual(await readExclusions(db, "Vegetarian"), [
    code("peanut"), food(["kiwifruit", "kiwi"]), food([]), code("milk", false), food(["whey"], false), food([]),
    ...["meat", "fish", "crustaceans", "molluscs"].map((c) => code(c, false)),
  ])
  // One question to the database, and none to the clinic's tables.
  assert.deepEqual(log, ["member_menu_avoid"])
})

Deno.test("the model's list: checked value by value; a missing feature list is unclear, not clean", () => {
  const [a, b, ...rest] = readDishes({ dishes: [
    { n: "  Saumon\n rôti ", p: 28.5, has: ["fish", "poison"], maybe: ["milk"], veg: 2, starch: 7, protein: "fish", fried: "yes" }, { n: "Soup", p: "market price" },
    { n: "Soup", p: null, has: [], maybe: [] }, { n: "12" }, { p: "3" }, null, 4,
  ] })
  assert.deepEqual(a, { name: "Saumon rôti", price: "28.5", has: ["fish"], maybe: ["milk"], vague: false, vegetables: 2, starch: 0, protein: "fish", fried: false, creamy: false })
  assert.deepEqual([b.vague, b.price], [true, null])
  assert.equal(rest.length, 1)
  assert.equal(readDishes({ dishes: Array.from({ length: 60 }, (_, i) => ({ n: `Dish ab${i}`, has: [], maybe: [] })) }).length, 30)
  for (const junk of [null, {}, "x", { dishes: "x" }]) assert.deepEqual(readDishes(junk), [])
})

// ---- the whole scan ----------------------------------------------------------------------------------------------

const wire = (d: Read) => ({ n: d.name, p: "24", has: d.has, maybe: d.maybe, veg: d.vegetables, starch: d.starch, protein: d.protein, fried: d.fried, creamy: d.creamy, vague: d.vague })
const MENU = JSON.stringify({ dishes: [TROUT, CHICKEN, FRIES].map(wire) })

async function scan(replies: Parameters<typeof fakeModel>[0], options: { more?: Partial<World>; env?: Record<string, string | undefined>; now?: string; image?: unknown; hedgeAfterMs?: number; budgetMs?: number } = {}) {
  const { db, log } = fakeDb(world(options.more)), model = fakeModel(replies)
  let result = { status: 0, body: {} as unknown }
  await withEnv({ ...AI_ON, ...options.env }, async () => {
    result = await runMenuScan({ image_base64: options.image ?? jpeg(), locale: "fr", time_zone: "Europe/Zurich" }, db, { fetch: model.fetch, now: new Date(options.now ?? "2026-12-21T11:00:00Z"), hedgeAfterMs: options.hedgeAfterMs, budgetMs: options.budgetMs })
  })
  return { status: result.status, body: result.body as { dishes: Dish[]; nothing_noted?: boolean; error?: string }, log, sent: model.sent, aborted: model.aborted() }
}

Deno.test("a scan: the vision model at Infomaniak sees the photo and nothing about the member; the app's shape comes back", async () => {
  const { status, body, sent, log } = await scan([MENU], { more: { avoid: [NOTED({ attribute_code: "fish" })] } })
  assert.equal(status, 200)
  assert.deepEqual(body.dishes.map((d) => [d.fit, d.avoid]), [["other", true], ["best", false], ["other", false]])
  assert.deepEqual(Object.keys(body), ["dishes"])
  assert.deepEqual(Object.keys(body.dishes[0]).sort(), ["avoid", "fit", "marks", "name", "price"])
  assert.ok(sent[0].url.startsWith("https://api.infomaniak.com/2/ai/108797/"))
  assert.equal(sent[0].body.model, "google/gemma-4-31B-it")
  const [system, user] = sent[0].body.messages as [{ content: string }, { content: { type: string; image_url?: { url: string }; text?: string }[] }]
  assert.ok(user.content[1].image_url!.url.startsWith("data:image/jpeg;base64,/9j/"))
  assert.ok(!/allerg|avoid|exclu|training/i.test(system.content + user.content[0].text))
  assert.equal(log.at(-1), "member_ai_take:menu")
})

Deno.test("the hour counts: carbs before an 18:00 session, light at night", async () => {
  const at = async (now: string) => (await scan([MENU], { now, more: { life: life({ 1: { training: [training("18:00")] } }) } })).body.dishes[1].marks
  assert.deepEqual(await at("2026-12-21T11:00:00Z"), ["protein"])
  assert.ok((await at("2026-12-21T15:00:00Z")).includes("carbs_before"))
  assert.ok((await at("2026-12-21T18:30:00Z")).includes("carbs_after"))
  const trout = (await scan([JSON.stringify({ dishes: [wire(TROUT)] })], { now: "2026-12-21T20:00:00Z" })).body.dishes[0]
  assert.ok(trout.marks.includes("light_evening"))
  // The practitioner looks first: nothing is said about training.
  const careful = await scan([MENU], { now: "2026-12-21T15:00:00Z", more: { life: life({ 1: { training: [training("18:00")] } }, { safety: "practitioner" }) } })
  assert.ok(!careful.body.dishes.some((d) => d.marks.some((m) => m.startsWith("carbs"))))
})

Deno.test("the practice's calendar counts like the usual week, on its date, until the member says otherwise; unread, the scan goes on", async () => {
  const at = async (now: string, more: Partial<World>) => (await scan([MENU], { now, more })).body.dishes[1].marks.filter((m) => m.startsWith("carbs"))
  const calendar = [workout("2026-12-21", "Upper body", "18:00", 45)], afternoon = "2026-12-21T15:00:00Z"
  assert.deepEqual(await at(afternoon, { calendar }), ["carbs_before"])
  assert.deepEqual(await at("2026-12-22T15:00:00Z", { calendar }), [])
  assert.deepEqual(await at(afternoon, { calendar: [workout("2026-12-21", "Upper body", "18:00", 45, "skipped")] }), [])
  // Moved to the morning by the practice: the usual evening is over.
  assert.deepEqual(await at(afternoon, { calendar: [workout("2026-12-21", "Upper body", "07:00")], life: life({ 1: { training: [training("18:00")] } }) }), [])
  assert.deepEqual(await at(afternoon, { calendar, tables: { member_day_changes: [{ patient_id: "p1", day: "2026-12-21", change: { kind: "custom", day: day(1) } }] } }), [])
  const real = console.error
  console.error = () => {}
  try {
    assert.deepEqual(await at(afternoon, { calendar: new Error("down"), life: life({ 1: { training: [training("18:00")] } }) }), ["carbs_before"])
  } finally {
    console.error = real
  }
})

Deno.test("SAFETY: the list cannot be read, or is no list: refused before the model and before the count", async () => {
  for (const avoid of [new Error("denied"), null, {}, "[]", { rows: [] }, ["milk"], [null]]) {
    const { db, log } = fakeDb(world({ avoid })), model = fakeModel([MENU])
    await withEnv(AI_ON, async () => {
      await assert.rejects(runMenuScan({ image_base64: jpeg(), locale: "fr" }, db, { fetch: model.fetch }))
    })
    assert.deepEqual([model.sent.length, log.includes("member_ai_take:menu")], [0, false])
  }
})

Deno.test("SAFETY: nothing noted is said out loud; anything noted, by the clinic or the profile, is not", async () => {
  const noted = async (more: Partial<World>) => {
    const { status, body } = await scan([MENU], { more })
    assert.equal(status, 200)
    return body.nothing_noted
  }
  const eats = (dietary_pattern: string | null) => ({ tables: { nb_patient_app_profiles: [{ patient_id: "p1", ...PROFILE, dietary_pattern }] } })
  assert.equal(await noted({}), true)
  // A way of eating this code cannot read says nothing either.
  assert.equal(await noted(eats("balanced")), true)
  assert.equal(await noted(eats("vegetarian")), undefined)
  assert.equal(await noted({ avoid: [NOTED({ attribute_code: "egg" })] }), undefined)
})

Deno.test("a silent first call: one more beside it, the first answer wins, the member's day counts one", async () => {
  const saved = await scan([HANGS, MENU], { hedgeAfterMs: 20 })
  assert.deepEqual([saved.status, saved.body.dishes.length, saved.sent.length, saved.aborted], [200, 3, 2, 1])
  assert.deepEqual(saved.sent[0].body, saved.sent[1].body)
  assert.equal(saved.log.filter((l) => l.startsWith("member_ai_take")).length, 1)
})

Deno.test("refusals: the same gates as the talk, the menu's own limit, a bad photo before anything", async () => {
  assert.deepEqual([(await scan([MENU], { more: { consents: [] } })).body.error, (await scan([MENU], { env: { FOOD_LIFE_AI_ENABLED: undefined } })).status], ["consent_required", 503])
  const limit = await scan([MENU], { more: { take: false } })
  assert.deepEqual([limit.status, limit.body.error, limit.sent.length], [429, "daily_limit", 0])
  const bad = await scan([MENU], { image: "nope" })
  assert.deepEqual([bad.status, bad.log.length], [400, 0])
})

Deno.test("the model: nothing readable 422; a list cut short keeps its whole dishes; no JSON mode, asked once without", async () => {
  assert.deepEqual([(await scan(['{"dishes":[]}'])).status, (await scan(["sorry", "sorry"])).body.error], [422, "unreadable"])
  const cut = await scan([MENU.slice(0, MENU.indexOf("Schnitzel"))])
  assert.deepEqual([cut.status, cut.body.dishes.length, cut.sent.length], [200, 2, 1])
  assert.equal((await scan([500])).status, 503)
  const plain = await scan([{ status: 400, text: "'response_format' is not supported" }, MENU])
  assert.deepEqual([plain.status, plain.sent.length, "response_format" in plain.sent[1].body], [200, 2, false])
})
