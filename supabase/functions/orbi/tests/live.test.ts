// While they talk, and when they have finished; habits; looking further. The model's answers are written here, the careless ones included. No model is called.
import assert from "node:assert/strict"
import { addDays } from "../../food-day/life.ts"
import { asUsual, type Done, type Habit, learn, readHabits } from "../habits.ts"
import { type Input, validInput } from "../input.ts"
import { LIVE } from "../live.ts"
import { readLooks } from "../look.ts"
import { body, run, TODAY } from "./fixtures.ts"

const MENU = { sliders: ["sleep.refreshed", "feeling.energy", "energy.mind"].map((path) => ({ path, label: path, words: ["Very low", "Low", "Okay", "Good", "High"] })), modules: [{ path: "sleep.kept_up", title: "What kept you up?", options: [{ key: "stress", label: "Stress" }, { key: "screen", label: "Screen" }] }] }
const DRINKS = [{ id: "espresso", name: "Expresso" }, { id: "cafe_creme", name: "Café crème" }, { id: "herbal_tea", name: "Tisane" }]
const five = { locale: "fr", acts_version: 5, menu: MENU, drinks: DRINKS, talk: "t1" }
const HABITS: Habit[] = [{ k: "drink|coffee|morning", id: "espresso", ml: 40, n: 9, of: 10, last: TODAY }, { k: "move|walk|morning", minutes: 15, at: "07:30", n: 8, of: 8, last: TODAY }, { k: "pills|evening", names: ["Magnesium"], n: 8, of: 9, last: TODAY }]
const memory = { rpcs: { member_orbi_contexts: () => [{ scope: "habits", period_start: "1970-01-01", facts: { list: HABITS }, notes: [] }, { scope: "day", period_start: TODAY, facts: { days: 0 }, notes: [] }] } }
type Card = { ref: string; act: Record<string, unknown>; touched?: boolean }
// deno-lint-ignore no-explicit-any
const live = async (text: string, cards: Card[], answer: unknown, more: Record<string, unknown> = {}): Promise<any> => await run({ ...five, mode: "live", part: 2, text, cards_so_far: cards, ...more }, [answer], { memory: true }, memory)
const MORNING = new Date(`${TODAY}T07:30:00Z`)

Deno.test("live: only cards that log, no word, no question, no offer; one card for each subject, habits in the gaps", async () => {
  const text = "J'ai mal dormi, je dirais 4 sur 10, j'étais stressé, j'ai lu au lit, et ce matin j'ai pris un café et fait ma marche"
  const { body: b, sent, log } = await run({ ...five, mode: "live", part: 1, text }, [{
    say: "Oh !", ask: { text: "Pourquoi ?" }, cards: [{ type: "checkin", sliders: { "feeling.energy": 1 }, scores: { "sleep.refreshed": 4 }, pills: { "sleep.kept_up": ["stress"] }, ticks: ["lu au lit"] }, { type: "drink", id: "cafe_creme", loose: true }, { type: "workout", kind: "walk" },
      { type: "tips", ids: ["breathe"] }, { type: "kitchen", slot: "dinner" }, { type: "plan", words: "demain" }, { type: "discomfort", area: "neck" }],
  }], { memory: true, now: MORNING }, memory)
  assert.deepEqual(b, { mode: "live", talk: "t1", part: 1, gone: [], language: "fr", acts: [
    { type: "checkin", day: "today", sliders: [{ path: "sleep.refreshed", index: 2, score: 4 }], pills: [{ path: "sleep.kept_up", keys: ["stress"] }], ticks: ["lu au lit"], about: "sleep" },
    { type: "checkin", day: "today", sliders: [{ path: "feeling.energy", index: 1 }], pills: [], about: "energy" },
    { type: "drink", id: "espresso", ml: 40, as_usual: ["id", "ml"] }, { type: "workout", kind: "walk", minutes: 15, as_usual: ["minutes"] }] })
  // Quick: one small call with its fixed part and the lists in the cache, no second provider, no reads but the habits.
  assert.deepEqual([sent.length, sent[0].system, sent[0].body.system[0].cache_control, sent[0].body.messages[0].content.map((p: { cache_control?: unknown }) => !!p.cache_control), sent[0].body.fallbacks], [1, LIVE, { type: "ephemeral" }, [true, false], undefined])
  assert.deepEqual([log.filter((l) => l.startsWith("member_ai_take")), log.includes("nb_meal_logs"), log.some((l) => l.endsWith("_put"))], [["member_ai_take:orbi_live"], false, false])
})

Deno.test("live: a correction changes the card, a thing said twice is one card, a mistake goes, what is right is not sent again", async () => {
  const cards: Card[] = [{ ref: "c1", act: { type: "drink", id: "espresso", count: 2, ml: 40, as_usual: ["id", "ml"] } }, { ref: "c2", act: { type: "checkin", about: "sleep", day: "today", sliders: [{ path: "sleep.refreshed", index: 3, score: 7 }], pills: [], ticks: ["lu au lit"] } }, { ref: "c3", act: { type: "note", words: "douche" } }]
  const one = await live("… non, un seul café, et pas 7, plutôt 5. Et non, pas de douche", cards, { cards: [{ type: "drink", ref: "c1", count: 1 }, { type: "checkin", scores: { "sleep.refreshed": 5 } }], gone: ["c3", "c99"] })
  assert.deepEqual([one.body.acts, one.body.gone], [[{ type: "drink", id: "espresso", count: 1, ml: 40, as_usual: ["id", "ml"], ref: "c1" }, { type: "checkin", about: "sleep", day: "today", sliders: [{ path: "sleep.refreshed", index: 2, score: 5 }], pills: [], ticks: ["lu au lit"], ref: "c2" }], ["c3"]])
  // "Stress, eight": little calm, and the figure stays as it was said.
  const tense = await live("Stress à 8 sur 10", [], { cards: [{ type: "checkin", scores: { "stress.calm": 8 } }] }, { menu: { ...MENU, sliders: [...MENU.sliders, { path: "stress.calm", label: "Calm", words: ["a", "b", "c", "d", "e"] }] } })
  assert.deepEqual([tense.body.acts[0].about, tense.body.acts[0].sliders], ["stress", [{ path: "stress.calm", index: 1, score: 8 }]])
  const same = await live("J'ai pris deux espressos", cards, { cards: [{ type: "drink", id: "espresso", count: 2, ml: 40 }, { type: "note", words: "Douche" }] })
  assert.deepEqual(same.body.acts.filter((a: { type: string }) => a.type !== "drink"), [])
  const second = await live("Puis encore un espresso à dix heures", cards, { cards: [{ type: "drink", id: "espresso", at: "10:00", count: 1 }] })
  assert.deepEqual([second.body.acts.length, second.body.acts[0].ref], [1, undefined])
  assert.ok(second.sent[0].user.includes('ref c1 · drink · {"id":"espresso"') && second.sent[0].user.includes("ref c3 · note"))
})

Deno.test("live: its own limits, silence when something fails, and words that need a person go to no model", async () => {
  const none = { cards: [] }
  assert.deepEqual([(await live("x y z", [], none, { part: 26 })).status, (await live("x y z", [], none, { part: 26 })).sent.length], [429, 0])
  const spent = await run({ ...five, mode: "live", part: 1, text: "un café" }, [none], {}, { take: false })
  assert.deepEqual([spent.status, spent.body.error, spent.sent.length], [429, "enough", 0])
  // The owner's account has no count for its questions; its live calls have one.
  assert.ok((await run({ ...five, mode: "live", part: 1, text: "un café" }, [none], { counted: false })).log.includes("member_ai_take:orbi_live"))
  const broken = await run({ ...five, mode: "live", part: 1, text: "un café" }, ["no json"], {})
  assert.deepEqual([broken.status, broken.sent.length], [503, 1])
  const grave = await live("J'ai une douleur dans la poitrine", [], none)
  assert.deepEqual([grave.status, grave.body.acts, grave.sent.length], [200, [], 0])
})

Deno.test("the end: the cards stand, one short line, one question on its card, and only now something may be offered", async () => {
  const text = "J'ai mal dormi, puis un café et ma marche, et un appel de ma sœur"
  const cards: Card[] = [{ ref: "c1", act: { type: "checkin", about: "sleep", day: "today", sliders: [{ path: "sleep.refreshed", index: 0 }], pills: [] } }, { ref: "c2", act: { type: "drink", id: "espresso", ml: 40 } }, { ref: "c3", act: { type: "workout", kind: "walk", minutes: 15 } }]
  const end = (answer: unknown, more = {}, words = text) => run({ ...five, mode: "end", text: words, cards_so_far: cards, ...more }, [answer], { memory: true }, memory)
  const { body: b, sent, log } = await end({ say: "Courage pour ce matin. Je peux aussi vous proposer une sieste.", acts: [{ type: "workout", ref: "c3", minutes: 20 }, { type: "note", words: "appel de ma sœur" }, { type: "tips", ids: ["breathe"] }], gone: ["c2"] })
  assert.deepEqual([b.mode, b.talk, b.gone, b.say, b.acts], ["end", "t1", ["c2"], "Courage pour ce matin.", [{ type: "workout", kind: "walk", minutes: 20, ref: "c3" }, { type: "note", words: "appel de ma sœur" }]])
  assert.deepEqual([b.topic, b.ask.for_ref, b.ask.text], ["slept_badly", "c1", "Aïe. Qu'est-ce qui était différent hier soir ?"])
  assert.ok(sent[0].user.includes("THE CARDS MADE WHILE THEY TALKED") && log.includes("member_ai_take:orbi"))
  // Nothing to correct is an answer too; an offer that fits is one, not three.
  const right = await end({ say: null, acts: [{ type: "tips", ids: ["breathe", "daylight"] }, { type: "show_workouts", ids: ["t1"] }] }, { asked: ["slept_badly"] })
  assert.deepEqual([right.status, right.body.acts, right.body.ask], [200, [{ type: "tips", ids: ["breathe"] }], null])
  const quiet = await end({ acts: [] }, { asked: ["slept_badly"] })
  assert.deepEqual([quiet.status, quiet.body.acts, quiet.body.say], [200, [], null])
  const his = await end({ say: "Bien.", ask: { text: "C'était dur ?", choices: [{ label: "Oui" }, { label: "Non" }], for: "c3" }, acts: [] }, { asked: ["slept_badly"] })
  assert.equal(his.body.ask?.for_ref, "c3")
})

Deno.test("the end: a workout told on the way gets the library, the last time and its question then", async () => {
  const gym = { tables: { exercises: [{ id: "ex-bench", name: "Bench press", name_fr: "Développé couché", status: "published" }], exercise_variations: [] }, rpcs: { ...memory.rpcs, member_exercise_history: { count: 1, name: "x", times: [{ on: "2026-12-17", sets: 3, reps: 8, weight_kg: 55 }] } } }
  const cards = [{ ref: "c1", act: { type: "workout_log", kind: "strength", exercises: [{ name: "développé couché", en: "bench press", weight_kg: 60 }] } }]
  const { body: b } = await run({ ...five, mode: "end", text: "Du développé couché à 60 kilos", cards_so_far: cards }, [{ say: "Bravo.", acts: [] }], { memory: true }, gym)
  assert.deepEqual([b.acts[0].ref, b.acts[0].exercises[0].exercise_id, b.acts[0].exercises[0].last.weight_kg, b.acts[0].missing, b.ask.for_ref, b.ask.text], ["c1", "ex-bench", 55, ["sets", "reps"], "c1", "Combien de séries et de répétitions pour Développé couché ?"])
})

// ---- habits -------------------------------------------------------------------------------------------------------------------------

const back = (n: number) => addDays(TODAY, -n)
const drink = (n: number, what: string, ml = 40, minute = 450): Done => ({ day: back(n), minute, what, ml })
const logs = (more: Record<string, Done[]>) => ({ drinks: [], moves: [], meals: [], pills: [], ...more })
Deno.test("a habit needs to be there often enough, nearly always the same, and still", () => {
  const drinks = (list: Done[]) => learn(logs({ drinks: list }), null, TODAY).map(({ k, id, ml, n, of, last }) => ({ k, id, ml, n, of, last }))
  const nine = [1, 2, 3, 4, 5, 6, 7, 8, 9].map((d) => drink(d, "espresso"))
  assert.deepEqual(drinks([...nine, drink(10, "latte", 250)]), [{ k: "drink|coffee|morning", id: "espresso", ml: 40, n: 9, of: 10, last: back(1) }])
  assert.deepEqual(drinks(nine.slice(0, 4)), [], "four times")
  assert.deepEqual(drinks([1, 2, 3, 4, 5, 6, 7, 8].map((d) => drink(d, d % 2 ? "espresso" : "latte"))), [], "one in two")
  assert.deepEqual(drinks([11, 12, 13, 14, 15, 16].map((d) => drink(d, "espresso"))), [], "it stopped")
  assert.deepEqual(drinks([22, 23, 24, 25, 26, 27].map((d) => drink(d, "espresso"))), [], "too long ago")
  // Three times running something else: that is it now.
  assert.equal(drinks([1, 2, 3].map((d) => drink(d, "latte", 250)).concat([4, 5, 6, 7, 8, 9, 10].map((d) => drink(d, "espresso"))))[0].id, "latte")
  // The evening is another habit than the morning.
  assert.deepEqual(drinks([...nine, ...[1, 2, 3, 4, 5].map((d) => drink(d, "herbal_tea", 220, 1260))]).map((h) => h.k), ["drink|coffee|morning", "drink|tea|evening"])
  const walk = learn(logs({ moves: [12, 15, 10, 15, 14, 60].map((minutes, i) => ({ day: back(i + 1), minute: 445 + i * 3, what: "walk", minutes })) }), null, TODAY)
  assert.deepEqual(walk.map(({ k, minutes, at }) => [k, minutes, at]), [["move|walk|morning", 15, "07:30"]])
  const off = { "drink|coffee|morning": back(3) }
  assert.deepEqual(learn(logs({ drinks: nine }), null, TODAY, off), [], "forgotten: only what came after counts")
  assert.deepEqual(readHabits({ list: HABITS, off: { "drink|coffee|morning": TODAY } }, TODAY).map((h) => h.k), ["move|walk|morning", "pills|evening"])
  assert.deepEqual(readHabits({ list: HABITS }, addDays(TODAY, 11)), [])
})

Deno.test("what was said wins; a habit only fills what was left open", () => {
  const fill = (text: string, act: Record<string, unknown>, minute = 480) => asUsual(act as never, HABITS, validInput(body({ ...five, text })) as Input, minute)
  assert.deepEqual(fill("J'ai pris un café crème", { type: "drink", id: "cafe_creme" }), { type: "drink", id: "cafe_creme" })
  assert.deepEqual(fill("Un café", { type: "drink", id: "cafe_creme" }), { type: "drink", id: "espresso", ml: 40, as_usual: ["id", "ml"] })
  assert.deepEqual(fill("Ein Kaffee", { type: "drink", name: "Kaffee" }), { type: "drink", id: "espresso", ml: 40, as_usual: ["id", "ml"] })
  assert.deepEqual(fill("Un espresso double de 60 ml", { type: "drink", id: "espresso", ml: 60 }), { type: "drink", id: "espresso", ml: 60 })
  assert.deepEqual(fill("Un café", { type: "drink", id: "cafe_creme" }, 1300), { type: "drink", id: "cafe_creme" }, "no such habit in the evening")
  assert.deepEqual(fill("J'ai marché 40 minutes", { type: "workout", kind: "walk", minutes: 40 }), { type: "workout", kind: "walk", minutes: 40 })
  assert.deepEqual(fill("Ce matin j'ai fait ma marche", { type: "workout", kind: "walk", part: "morning" }, 900), { type: "workout", kind: "walk", minutes: 15, at: "07:30", as_usual: ["minutes", "at"] })
  assert.deepEqual(fill("J'ai pris mes compléments", { type: "supplement", ids: [], usual: true }, 1300), { type: "supplement", ids: ["s1"], as_usual: ["ids"] })
})

// ---- looking further -----------------------------------------------------------------------------------------------------------------

const p = { patient_id: "p1" }, stranger = { patient_id: "p2" }
const DATA = { tables: {
  patient_daily_checkins: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10].map((d) => ({ ...p, checkin_date: back(d), sleep_refreshed: d % 2 ? 30 : 70 })).concat([{ ...stranger, checkin_date: back(1), sleep_refreshed: 100 }]),
  member_drinks: [2, 4, 6, 8, 10, 12].map((d) => ({ ...p, day: back(d), taken_at: `${back(d)}T15:00:00Z`, key: "espresso", ml: 40 })).concat([{ ...stranger, day: back(1), taken_at: `${back(1)}T15:00:00Z`, key: "espresso", ml: 999 }]),
  patient_checkin_moments: [{ ...p, checkin_date: back(20), note: "Longue balade au lac" }, { ...stranger, checkin_date: back(2), note: "balade secrète" }],
} }
Deno.test("a question that needs more: first he says that he looks, then he answers from it; as the member, and no further than asked", async () => {
  const q = { ...five, text: "Est-ce que je dors moins bien quand je bois du café ?" }, asks = { look: [{ read: "compare", a: { of: "signal", name: "rested" }, b: { of: "drink", name: "coffee" }, from: back(30), to: TODAY }] }
  const first = await run(q, [asks], {}, DATA)
  assert.deepEqual(Object.keys(first.body).sort(), ["language", "looking"])
  assert.deepEqual([first.body.looking.text, first.body.looking.look.length, first.log.includes("member_ai_take:orbi"), first.log.includes("member_drinks")], ["Je regarde vos 30 derniers jours.", 1, true, false])
  const second = await run({ ...q, look: first.body.looking.look }, [{ say: "Voici ce que je vois.", acts: [{ type: "answer", words: "Les jours suivant un café, le repos est noté 3 en moyenne." }] }], {}, DATA)
  const seen = second.sent[0].user
  assert.ok(seen.includes("SIDE BY SIDE") && seen.includes("rested: 10 days, 10×, 5 of 10") && seen.includes("the day after drink coffee: 5 days, 5×, 3 of 10") && seen.includes("on days with drink coffee: 5 days, 5×, 7 of 10"), seen.slice(seen.indexOf("SIDE BY SIDE"), seen.indexOf("SIDE BY SIDE") + 700))
  assert.ok(!seen.includes("999") && second.log.includes("member_ai_take:orbi_look") && !second.log.includes("member_ai_take:orbi"))
  assert.equal(second.body.acts[0].type, "answer")
  // A second round at most, whatever the model or the phone sends.
  const again = await run({ ...q, look: [{ ...first.body.looking.look[0], round: 2 }] }, [asks], {}, DATA)
  assert.ok(!again.body.looking && !again.sent[0].user.includes("LOOK FURTHER"))
  // A build that cannot show it has it done in one go.
  const old = await run({ ...q, acts_version: 4 }, [asks, { say: "Voici.", acts: [{ type: "answer", words: "Rien de net." }] }], {}, DATA)
  assert.deepEqual([old.body.looking, old.sent.length, old.sent[1].user.includes("SIDE BY SIDE")], [undefined, 2, true])
})

Deno.test("what may be looked at is a closed list, six months back, and few days are said to be few", async () => {
  const bad = [{ read: "sql", q: "select * from patients" }, { read: "history", of: "labs" }, { read: "history", of: "signal", name: "weight" }, { read: "history", of: "drink", name: "x'; drop table" }, { read: "compare", a: { of: "exercise", name: "squat" }, b: { of: "sleep" } }, { read: "find", words: "a" }, "history", { read: "history", of: "drink", from: "2027-01-01", to: "2027-02-01" }]
  assert.deepEqual(readLooks(bad, TODAY).map((l) => l.read === "history" ? l.what : l.read), [{ of: "drink", name: null }])
  assert.deepEqual(readLooks([{ read: "history", of: "drink", from: "2020-01-01", to: "2030-01-01", by: "year", round: 7 }], TODAY), [{ round: 1, read: "history", what: { of: "drink", name: null }, from: addDays(TODAY, -180), to: TODAY, by: "week" }])
  const look = [{ read: "history", of: "drink", name: "coffee", from: back(5), to: TODAY, by: "day" }, { read: "find", words: "balade" }]
  const { sent } = await run({ ...five, text: "Combien de cafés cette semaine ?", look }, [{ say: "Deux.", acts: [] }], {}, DATA)
  assert.ok(sent[0].user.includes("2 days with an entry. ONLY 2 DAYS") && sent[0].user.includes("Longue balade au lac") && !sent[0].user.includes("secrète"))
})
