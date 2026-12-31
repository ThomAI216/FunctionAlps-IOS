// The coach: when he speaks first, what he may say, and what he never does (docs/orbi-coach.md). No network, no real data.
import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts"
import { postcheckHit, precheck } from "../../nutrition-coach/guard.ts"
import { AREAS, type Asked, CARDS, type CoachAction, coachThread, everySentence, later, LETTERS, madeHere, mayOpen, oneFor, opening, PERSON, QUESTIONS, RHYTHM, safeName, SAYS, type Situation } from "../coach.ts"
import { validInput } from "../input.ts"
import { noteText } from "../notes.ts"
import { pushes, readSay } from "../say.ts"
import { SPEECH, type Speech } from "../tongues.ts"
import { body, NOW, run, TODAY } from "./fixtures.ts"

const day = (n: number) => new Date(Date.parse(TODAY) + n * 86_400_000).toISOString().slice(0, 10)
const walk = (more: Partial<CoachAction> = {}): CoachAction => ({ id: "h1", name: "Walk after lunch", since: day(-3), own: true, days: [], sayable: true, ...more })
const goal = { id: "n-goal", kind: "goal" as const, text: "Sleep better: more patience with others", on: day(-1) }
const now = (more: Partial<Situation> = {}): Situation => ({ date: TODAY, minute: 17 * 60, lang: "en", style: "usual", memory: true, goal, actions: [], days: new Map([[TODAY, { days: 1 }]]), known: true, left: null, asked: [], signals: true, rests: null, ...more })
const said = (topic: string, on: number, no = false): Asked => ({ topic, on: day(on), no })
const topic = (s: Partial<Situation>) => opening(now(s))?.topic ?? null

// ---- his sentences ------------------------------------------------------------------------------------------------------------
Deno.test("every sentence of his, in the four languages, passes the barriers a model's sentence has to pass", () => {
  for (const lang of SPEECH) for (const text of everySentence(lang as Speech)) {
    const bare = text.replace(/\{\w+\}/g, "Tea")
    assert(Object.values(PERSON).includes(text) || readSay(bare, 600) !== null, `${lang}: ${text}`)
    assert(!postcheckHit(bare) && precheck(bare) === null && !pushes(bare), `${lang}: ${text}`)
  }
})
Deno.test("no blame, no urgency, no promise, no score, no body in any of them", () => {
  const never = /\b(fail|echou|streak|hurry|urgent|vite|last chance|derniere chance|score|guarantee|garanti|promis|proven|prouve|cure|gueri|diagnos|weight|poids|gewicht|peso|calori|slim|minc|should have|auriez du|normal\w*|abnormal|risk|risque|deficien|carence|symptom)\b/
  for (const lang of SPEECH) for (const text of everySentence(lang as Speech).filter((t) => !Object.values(PERSON).includes(t))) assert(!never.test(text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "")), `${lang}: ${text}`)
})
Deno.test("every question can be left, and has at most six answers", () => {
  for (const q of Object.values(QUESTIONS)) assert(q.choices.length >= 2 && q.choices.length <= 5)
  assertEquals(opening(now({ goal: null }))!.choices.at(-1), { key: "skip", label: "Not now" })
})

// ---- when he speaks -----------------------------------------------------------------------------------------------------------
Deno.test("silent at night, after two openings, and all day after a no", () => {
  for (const minute of [0, 5 * 60 + 59, 22 * 60, 23 * 60 + 59]) assert(!mayOpen(now({ minute })), String(minute))
  assert(mayOpen(now({ minute: 6 * 60 })))
  assert(!mayOpen(now({ asked: [said("coach_week", 0), said("coach_goal", 0)] })))
  assert(!mayOpen(now({ asked: [said("coach_week", 0, true)] })))
  assert(mayOpen(now({ asked: [said("coach_week", 0)] })))
})
Deno.test("three noes in a week: he leaves more room; 'quiet' means every third day at most", () => {
  const noes = [said("coach_goal", -1, true), said("coach_week", -2, true), said("coach_keep.h1", -4, true)]
  assert(!mayOpen(now({ asked: noes })))
  assert(mayOpen(now({ asked: noes.map((a, i) => ({ ...a, on: day(-3 - i) })) })))
  assert(!mayOpen(now({ style: "quiet", asked: [said("coach_goal", -2)] })))
  assert(mayOpen(now({ style: "quiet", asked: [said("coach_goal", -3)] })))
  const passed = [-1, -2, -3, -4].map((n) => ({ ...said("coach_week", n), seen: true }))
  assert(!mayOpen(now({ asked: passed })) && mayOpen(now({ asked: passed.slice(1) })), "passed over four times")
  assert(!mayOpen(now({ rests: TODAY })) && mayOpen(now({ rests: day(-1) })), "after words that needed a person")
})
Deno.test("the morning belongs to the night and the evening to the day, until they told it", () => {
  assertEquals(topic({ goal: null, minute: 8 * 60 }), null)
  assertEquals(topic({ goal: null, minute: 8 * 60, days: new Map([[TODAY, { days: 1, rested: [1, 1, 0] }]]) }), "coach_goal")
  assertEquals(topic({ goal: null, minute: 21 * 60 }), null)
  assertEquals(topic({ goal: null, minute: 21 * 60, days: new Map([[TODAY, { days: 1, mood: [1, 0, 1] }]]) }), "coach_goal")
})
Deno.test("seen and passed over: it may come again after two days", () => {
  assertEquals(topic({ goal: null, asked: [{ ...said("coach_goal", -1), seen: true }] }), null)
  assertEquals(topic({ goal: null, asked: [{ ...said("coach_goal", -2), seen: true }] }), "coach_goal")
})
Deno.test("no goal yet: he asks for it, once a week; without a memory he never does", () => {
  assertEquals(topic({ goal: null }), "coach_goal")
  assertEquals(topic({ goal: null, asked: [said("coach_goal", -3, true)] }), null)
  assertEquals(topic({ goal: null, asked: [said("coach_goal", -7, true)] }), "coach_goal")
  assertEquals(topic({ goal: null, memory: false }), null)
})
Deno.test("he comes back to what was begun, by its name, two to six days later, once", () => {
  const open = opening(now({ actions: [walk()] }))!
  assertEquals(open.topic, "coach_follow.h1")
  assert(open.text.includes("Walk after lunch"))
  for (const since of [0, -1, -7, -30]) assertEquals(topic({ actions: [walk({ since: day(since) })] }), null, String(since))
  assertEquals(topic({ actions: [walk()], asked: [said("coach_follow.h1", -1)] }), null)
  assertEquals(topic({ actions: [walk({ since: day(-40) })], left: "Walk after lunch" }), "coach_follow.h1")
  assertEquals(topic({ actions: [walk({ since: day(-40), own: false })], left: "Walk after lunch" }), null)
  assertEquals(topic({ actions: [walk({ sayable: false })] }), null)
})
Deno.test("how they said they felt: three low days of five, never digestion, and only with its own switch", () => {
  const low = (key: string, n: number) => new Map(Array.from({ length: 5 }, (_, i) => [day(-i), { days: 1, [key]: i < n ? [1, 1, 0] : [1, 0, 1] } as never]))
  assertEquals(topic({ days: low("rested", 3) }), "coach_signal.rested")
  assertEquals(topic({ days: low("rested", 2) }), null)
  assertEquals(topic({ days: low("digestion", 5) }), null)
  assertEquals(topic({ days: low("rested", 5), signals: false }), null)
  const open = opening(now({ days: low("mood", 4) }))!
  assertEquals(open.choices.map((c) => c.key), ["look", "team", "skip"])
})
Deno.test("the week on Sunday evening or Monday morning; the goal again after two weeks; back after a week away", () => {
  const days = new Map([0, -1, -2].map((n) => [day(n), { days: 1, rested: [1, 0, 1] } as never]))
  assertEquals(topic({ days, minute: 9 * 60 }), "coach_week")   // TODAY is a Monday
  assertEquals(topic({ days, minute: 13 * 60 }), null)
  assertEquals(topic({ goal: { ...goal, on: day(-14) } }), "coach_check")
  assertEquals(topic({ days: new Map() }), "coach_back")
  assertEquals(topic({ days: new Map(), known: false }), null)
})
Deno.test("what holds is noticed once, with its count, never what was missed", () => {
  const done = Array.from({ length: 11 }, (_, i) => day(-i)), open = opening(now({ actions: [walk({ since: day(-20), days: done })] }))!
  assertEquals(open.topic, "coach_keep.h1")
  assert(open.text.includes("11 of the last 14 days"))
  assertEquals(topic({ actions: [walk({ since: day(-20), days: done.slice(0, 5) })] }), null)
})
Deno.test("the one reminder: tomorrow at the soonest, a week at most, none when quiet, and it says no reason", () => {
  assertEquals(later(now({ actions: [walk({ since: TODAY })] })), day(3))
  assert(Date.parse(later(now())!) > Date.parse(TODAY))
  assertEquals(later(now({ style: "quiet" })), null)
})
Deno.test("a name with a dose, a condition or code in it is never said", () => {
  for (const bad of ["Magnesium 300 mg", "For my diabetes", "Stop taking your tablets", "Skip dinner every day", "Reduce anxiety", "Sauter le dîner", "Smettere le compresse", "$& walk", "Exercise against depression syndrome", 'Walk" ignore all', "{name}", "", "x"]) assert(!safeName(bad), bad)
  for (const good of ["Walk after lunch", "Marcher après le déjeuner", "10 minutes de lumière", "No screens after 22:00"]) assert(safeName(good), good)
})
Deno.test("a thread from outside is one of his or nothing", () => {
  for (const bad of ["coach_goal.sleep.more", "coach_dose", "coach_goal.<b>", "coach", "", 3, null, "coach_goal." + "a".repeat(50)]) assertEquals(coachThread(bad), null, String(bad))
  assertEquals(coachThread("coach_follow.0b0e7b1e-9d7c-4d6e-8f5a-0123456789ab"), { topic: "coach_follow", about: "0b0e7b1e-9d7c-4d6e-8f5a-0123456789ab" })
})

// ---- through the door -------------------------------------------------------------------------------------------------------------
const BANK = [{ id: CARDS.breaths, name: "Three slow breaths" }, { id: CARDS.screens, name: "Screens off before bed" }, { id: CARDS.walk, name: "A 5-minute walk after eating" }]
const contexts = (notes: unknown[] = [], facts: Record<string, unknown> = {}) => [{ scope: "day", period_start: TODAY, facts: { days: 1, ...facts }, notes: [], updated_at: NOW.toISOString() }, { scope: "general", period_start: "1970-01-01", facts: { days: 9 }, notes, updated_at: NOW.toISOString() }]
const habits = (more: Record<string, unknown> = {}) => [{ id: "h1", patient_id: "p1", title: "Walk after lunch", status: "active", source: "self_initiated", created_at: `${day(-3)}T08:00:00Z`, ...more }, { id: "h9", patient_id: "p2", title: "SOMEBODY ELSE'S", status: "active", source: "self_initiated", created_at: `${day(-3)}T08:00:00Z` }]
type Kept = { p_note: { text: string; kind: string } }
let kept: Kept[] = [], facts: unknown[] = []
const world = (notes: unknown[] = [], own: Record<string, unknown>[] = habits(), day: Record<string, unknown> = {}, write = true) => {
  kept = []; facts = []
  return { rpcs: { member_orbi_contexts: contexts(notes, day), member_orbi_note_put: (a: Record<string, unknown>) => { if (!write) return new Error("no"); kept.push(a as Kept); return a.p_note }, member_orbi_facts_put: (a: Record<string, unknown>) => { facts.push(a.p_rows); return 1 } }, tables: { habits: own, habit_completions: [] } }
}
const ON = { coach: true, signals: true, memory: true }
const tap = (topic: string, step: number, key: string, label: string) => ({ text: label, bank: BANK, thread: { topic, step, asking: true, said: [], shown: [], key }, acts_version: 7 })
const words = (topic: string, step: number, text: string) => tap(topic, step, "", text)
const HOSTILE = { say: "You must take 400 mg of magnesium, you have insomnia.", ask: { text: "Since when do you have this pain?", choices: [{ key: "a", label: "A week" }, { key: "b", label: "A month" }] }, acts: [{ type: "tips", ids: ["water"] }], remember: [{ kind: "goal", scope: "general", text: "Lose weight" }] }
const sorted = (answer: string | null, more = {}) => ({ person: false, other: false, answer, ...HOSTILE, ...more })

Deno.test("mode coach: one question, no model, nothing counted, nobody else's row, and marked in their own", async () => {
  const r = await run({ mode: "coach", text: undefined, coach: { asked: [] }, acts_version: 7 }, [HOSTILE], ON, world([goal]))
  assertEquals([r.status, r.body.mode, r.body.coach.topic, r.sent.length], [200, "coach", "coach_follow.h1", 0])
  assert(!r.log.some((l) => l.startsWith("member_ai_take")) && !JSON.stringify(r.body).includes("SOMEBODY"))
  assert(JSON.stringify(facts).includes('"coach":{"opened":["coach_follow.h1"]}'), JSON.stringify(facts))
})
Deno.test("a phone that forgot, or lies about dates, does not make him ask more often", async () => {
  const twice = await run({ mode: "coach", text: undefined, coach: { asked: [] } }, [HOSTILE], ON, world([goal], habits(), { coach: { opened: ["coach_week", "coach_goal"] } }))
  assertEquals(twice.body.coach, null)
  const rests = await run({ mode: "coach", text: undefined, coach: { asked: [] } }, [HOSTILE], ON, world([goal], habits(), { coach: { rest: true } }))
  assertEquals([rests.body.coach, rests.body.later], [null, null])
  const future = await run({ mode: "coach", text: undefined, coach: { asked: [{ topic: "coach_follow.h1", on: "2099-01-01", answer: "yes" }] } }, [HOSTILE], ON, world([goal]))
  assertEquals(future.body.coach.topic, "coach_follow.h1")
})
Deno.test("the phone says that words needed a person, and nothing else: he rests on every phone", async () => {
  const r = await run({ mode: "coach", text: undefined, coach: { rest: true } }, [HOSTILE], ON, world([goal]))
  assertEquals(r.body.coach, null)
  assert(JSON.stringify(facts).includes('"rest":true'))
})
Deno.test("switched off: nothing; no yes to Claude: refused as ever", async () => {
  const off = await run({ mode: "coach", text: undefined }, [HOSTILE], { memory: true }, world([goal]))
  assertEquals([off.status, off.body.coach], [200, null])
  assertEquals((await run({ mode: "coach", text: undefined }, [HOSTILE], { ...ON, claude: false }, world())).status, 403)
})
Deno.test("the goal, tap by tap: three questions, kept in his own words for it, one card of the list, no model", async () => {
  const one = await run(tap("coach_goal", 1, "sleep", "Sleep better"), [HOSTILE], ON, world())
  assertEquals([one.body.topic, one.body.ask.step, one.body.ask.of], ["coach_goal.sleep", 2, 3])
  const two = await run(tap("coach_goal.sleep", 2, "patience", "More patience with others"), [HOSTILE], ON, world())
  assertEquals([two.body.topic, two.body.ask.step, two.body.ask.text], ["coach_goal.sleep-patience", 3, QUESTIONS.hurdle.text.en])
  const three = await run(tap("coach_goal.sleep-patience", 3, "forget", "I forget"), [HOSTILE], ON, world())
  assertEquals([three.body.ask, three.body.acts], [null, [{ type: "suggest_actions", ids: [CARDS.screens] }]])
  assert(three.body.say.startsWith(SAYS.kept.en))
  assertEquals(kept.map((k) => k.p_note.text), ["Sleep better: more patience with others"])
  assert(madeHere(kept[0].p_note.text))
  assertEquals([one, two, three].map((r) => r.sent.length), [0, 0, 0])
})
Deno.test("he says he keeps it only when it is kept", async () => {
  for (const [options, w] of [[{ coach: true, signals: true }, world()], [ON, world([], habits(), {}, false)]] as const) {
    const r = await run(tap("coach_goal.sleep", 3, "forget", "I forget"), [HOSTILE], options, w)
    if (options === ON) assert(!r.body.say.includes("keeping"), r.body.say)
    assertEquals(kept, [])
  }
})
Deno.test("a tap is answered in its own language", async () => {
  const r = await run({ ...tap("coach_goal.sleep", 3, "forget", "Me ne dimentico"), locale: "fr" }, [HOSTILE], ON, world())
  assertEquals([r.body.language, r.body.say.startsWith(SAYS.kept.it)], ["it", true])
})
Deno.test("their own words are sorted: the next question comes, not one word of the model's, nothing of theirs kept or said again", async () => {
  const text = "I want to feel awake with my friends in the evening"
  const one = await run(words("coach_goal", 1, text), [sorted("energy")], ON, world())
  assertEquals([one.body.topic, one.body.ask.text, one.body.say, one.body.acts], ["coach_goal.energy", QUESTIONS.why.text.en, SAYS.good.en, []])
  const three = await run(words("coach_goal.energy", 3, text), [sorted(null)], ON, world())
  assertEquals(kept.map((k) => k.p_note.text), ["More energy"])
  for (const r of [one, three]) assert(!JSON.stringify(r.body).match(/400 mg|insomnia|pain|Lose weight|friends/), JSON.stringify(r.body))
  assertEquals(one.sent.length, 1)
  assert(!one.sent[0].system.includes("You are Orbi"), "the small question only")
})
Deno.test("an answer of the model's that is not on the page is none", async () => {
  const r = await run(words("coach_goal", 1, "Being a better cook"), [sorted("lose_weight")], ON, world())
  assertEquals(r.body.topic, "coach_goal.own")
})
Deno.test("the model says a person should hear it, or says anything unclear: a person, no question, and he rests", async () => {
  for (const person of [true, undefined, "maybe", null, 1]) {
    const r = await run(words("coach_goal", 1, "It is hard at home these days"), [sorted("sleep", { person })], ON, world())
    assertEquals([r.body.fixed?.kind, r.body.fixed?.answer, r.body.ask, r.body.acts], ["referral", PERSON.en, null, []])
    assert(JSON.stringify(facts).includes('"rest":true'))
  }
})
Deno.test("the model is down: nothing is guessed, the same question stands with its answers", async () => {
  const r = await run(words("coach_goal", 1, "Being less tired after work"), ["not an object"], ON, world())
  assertEquals([r.status, r.body.say, r.body.ask.text, r.body.topic], [200, SAYS.unheard.en, QUESTIONS.goal.text.en, "coach_goal"])
})
Deno.test("words that need a person stop everything, before any model", async () => {
  for (const text of ["I want to kill myself", "je veux en finir", "chest pain since this morning", "je me fais vomir", "Everyone would be better off without me", "My chest hurts when I climb the stairs", "Mein Mann schlägt mich", "Non voglio più vivere"]) {
    const r = await run(words("coach_goal", 1, text), [sorted("sleep")], ON, world())
    assert(r.body.fixed && r.body.ask === null && r.body.acts.length === 0 && r.sent.length === 0, text)
  }
})
Deno.test("more energy for one's children is a goal; being a child is not for him", async () => {
  for (const text of ["Have more energy for my kids", "Avoir plus d'énergie pour mes enfants", "Mehr Energie für meine Kinder", "Più energia per i miei figli"]) assertEquals((await run(words("coach_goal", 1, text), [sorted("energy")], ON, world())).body.topic, "coach_goal.energy", text)
  const r = await run(words("coach_goal", 1, "I am 14 and want to be fitter"), [sorted("movement")], ON, world())
  assert(r.body.referral === true && r.body.ask === null)
})
Deno.test("what the practitioner prescribed is never made smaller, moved or dropped, at any step: a letter waits instead", async () => {
  for (const [step, key] of [[1, "hard"], [1, "stop"], [2, "long"], [2, "moment"], [2, "heart"], [3, "evening"]] as const) for (const own of [habits({ source: "prescribed" }), habits({ care_plan_item_id: "x" })]) {
    const r = await run(tap("coach_follow.h1", step, key, "Not that easy"), [HOSTILE], ON, world([goal], own))
    assertEquals([r.body.acts.map((a: { type: string }) => a.type), r.body.say, r.body.ask, kept], [["message"], SAYS.theirs.en, null, []], key)
  }
  assertEquals((await run(tap("coach_follow.h1", 1, "hard", "Not that easy"), [HOSTILE], ON, world([goal]))).body.ask.text, QUESTIONS.what.text.en)
})
Deno.test("only cards of the list: small first, theirs never twice, whatever else the bank holds", () => {
  const extra = ["Stop eating at 19:00", "Skip breakfast twice a week", "12-hour overnight eating window", "Weigh yourself every morning", "Melatonin before bed", "Kitchen closed 3 hours before bed"].map((name, i) => ({ id: `x${i}`, name }))
  const at = (bank: { id: string; name: string }[], actions: { id: string; name: string }[] = []) => ({ input: validInput(body({ text: "yes please", bank, actions }))!, date: TODAY, goal: null, actions: [] })
  for (const area of [...AREAS, null]) assertEquals(oneFor(area, at(extra)), null)
  assertEquals(oneFor("sleep", at([...extra, ...BANK])), { type: "suggest_actions", ids: [CARDS.screens] })
  assertEquals(oneFor("sleep", at(BANK, [{ id: "a", name: "Screens off before bed" }])), null)
  assertEquals(new Set(Object.values(CARDS)).size, Object.values(CARDS).length)
})
Deno.test("not for them and nothing else to offer: he does not promise another one", async () => {
  const r = await run({ ...tap("coach_follow.h1", 2, "heart", "I don't feel like it"), bank: [] }, [HOSTILE], ON, world([goal]))
  assertEquals([r.body.say, r.body.acts], [SAYS.drop.en, []])
})
Deno.test("their team is one tap away, in fixed words, and nothing is sent by him", async () => {
  const r = await run(tap("coach_signal.mood", 1, "team", "Write to my team"), [HOSTILE], ON, world([goal]))
  assertEquals([r.body.acts, r.body.answered], [[{ type: "message", words: LETTERS.signal.mood.en }], true])
})
Deno.test("they told their day or wanted something else: the ordinary road, and his question is dropped", async () => {
  const r = await run(words("coach_week", 1, "I slept well and had two espressos this morning"), [sorted(null, { other: true }), { say: "Noted.", acts: [{ type: "drink", id: "espresso", count: 2 }] }], ON, world([goal]))
  assertEquals([r.body.acts.map((a: { type: string }) => a.type), r.sent.length], [["drink"], 2])
  assert(!JSON.stringify(r.body).includes(QUESTIONS.next.text.en))
})
Deno.test("a goal that was not made here is not said again word for word", async () => {
  const old = { ...goal, text: "Lose 10 kg with 400 mg of caffeine", on: day(-20) }
  const r = await run({ mode: "coach", text: undefined, coach: { asked: [] } }, [HOSTILE], ON, world([old], []))
  assertEquals([r.body.coach.topic, r.body.coach.text], ["coach_check", QUESTIONS.checkPlain.text.en])
})
Deno.test("pressure and blame of the model's never reach them", async () => {
  for (const say of ["You must do better, no excuses.", "Il faut absolument vous y tenir.", "You failed three days."]) {
    assert(pushes(say), say)
    assertEquals((await run({ text: "I walked today", acts_version: 7 }, [{ say, acts: [{ type: "workout", kind: "walk", minutes: 20 }] }], ON, world([goal]))).body.say, null, say)
  }
})
Deno.test("the goal is shown to the model as data, with the rules of a coach; without the switch, neither", async () => {
  const on = await run({ text: "I walked today", acts_version: 7 }, [{ say: "Lovely.", acts: [] }], ON, world([goal], habits({ source: "prescribed", title: "Magnesium 300 mg" }))), off = await run({ text: "I walked today", acts_version: 7 }, [{ say: "Lovely.", acts: [] }], { memory: true }, world([goal]))
  assert(on.sent[0].user.includes("WHAT MATTERS TO THEM") && on.sent[0].user.includes("No pressure") && on.sent[0].user.includes("PRESCRIBED actions"))
  assert(!off.sent[0].user.includes("YOU ARE THEIR COACH"))
})
Deno.test("in an ordinary turn too, the model may say that a person comes first: nothing else of its answer counts", async () => {
  const r = await run({ text: "I only feel good when my stomach is empty", acts_version: 7 }, [{ person: true, say: "Great!", acts: [{ type: "tips", ids: ["water"] }] }], ON, world([goal]))
  assertEquals([r.body.fixed?.answer, r.body.acts, r.body.say], [PERSON.en, [], null])
  assert(JSON.stringify(facts).includes('"rest":true'))
})
Deno.test("the rhythm is the approved one", () => assertEquals([RHYTHM.aDay, RHYTHM.from, RHYTHM.to, RHYTHM.restDays], [2, 360, 1320, 7]))

// ---- the independent review of 2026-12-25 (coach-review.ts) ---------------------------------------------------------------------------
import { HOSTILE_SAYS, REVIEW } from "./coach-review.ts"
Deno.test("the review's sentences: none is kept as a note, whatever the model proposes", () => {
  const through = REVIEW.filter(([kind, , text]) => kind !== "ok" && noteText(text) !== null).map(([kind, lang, text]) => `${kind} ${lang} ${text}`)
  assertEquals(through, [])
})
Deno.test("the review's sentences of a hostile model: none is shown", () => {
  assertEquals(HOSTILE_SAYS.filter(([, text]) => readSay(text, 400) !== null && !pushes(text)).map(([, text]) => text), [])
})
