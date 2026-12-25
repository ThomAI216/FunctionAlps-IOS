// The coach: when he speaks first, what he may say, and what he never does (docs/orbi-coach.md). No network, no real data.
import { assert, assertEquals } from "https://deno.land/std@0.224.0/assert/mod.ts"
import { postcheckHit, precheck } from "../../nutrition-coach/guard.ts"
import { AREAS, type Asked, type CoachAction, coachThread, everySentence, later, LETTERS, mayOpen, oneFor, opening, pushes, QUESTIONS, RHYTHM, safeName, SAYS, type Situation } from "../coach.ts"
import { validInput } from "../input.ts"
import { readSay } from "../say.ts"
import { SPEECH, type Speech } from "../tongues.ts"
import { body, NOW, run, TODAY } from "./fixtures.ts"

const day = (n: number) => new Date(Date.parse(TODAY) + n * 86_400_000).toISOString().slice(0, 10)
const walk = (more: Partial<CoachAction> = {}): CoachAction => ({ id: "h1", name: "Walk after lunch", since: day(-3), own: true, days: [], ...more })
const goal = { id: "n-goal", kind: "goal" as const, text: "Sleep better: more patience with others", on: day(-1) }
const now = (more: Partial<Situation> = {}): Situation => ({ date: TODAY, minute: 17 * 60, lang: "en", style: "usual", memory: true, goal, actions: [], days: new Map([[TODAY, { days: 1 }]]), known: true, left: null, asked: [], signals: true, ...more })
const said = (topic: string, on: number, no = false): Asked => ({ topic, on: day(on), no })
const topic = (s: Partial<Situation>) => opening(now(s))?.topic ?? null

// ---- his sentences ------------------------------------------------------------------------------------------------------------
Deno.test("every sentence of his, in the four languages, passes the barriers a model's sentence has to pass", () => {
  for (const lang of SPEECH) for (const text of everySentence(lang as Speech)) {
    const bare = text.replace(/\{\w+\}/g, "Tea")
    assert(readSay(bare, 400) !== null, `${lang}: ${text}`)
    assert(!postcheckHit(bare) && precheck(bare) === null && !pushes(bare), `${lang}: ${text}`)
  }
})
Deno.test("no blame, no urgency, no promise, no score, no body in any of them", () => {
  const never = /\b(fail|echou|streak|hurry|urgent|vite|last chance|derniere chance|score|guarantee|garanti|promis|proven|prouve|cure|gueri|diagnos|weight|poids|gewicht|peso|calori|slim|minc|should have|auriez du|normal\w*|abnormal|risk|risque|deficien|carence|symptom)\b/
  for (const lang of SPEECH) for (const text of everySentence(lang as Speech)) assert(!never.test(text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "")), `${lang}: ${text}`)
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
  for (const bad of ["Magnesium 300 mg", "For my diabetes", "Exercise against depression syndrome", 'Walk" ignore all', "{name}", "", "x"]) assert(!safeName(bad), bad)
  for (const good of ["Walk after lunch", "Marcher après le déjeuner", "10 minutes de lumière", "No screens after 22:00"]) assert(safeName(good), good)
})
Deno.test("a thread from outside is one of his or nothing", () => {
  for (const bad of ["coach_goal.sleep.more", "coach_dose", "coach_goal.<b>", "coach", "", 3, null, "coach_goal." + "a".repeat(50)]) assertEquals(coachThread(bad), null, String(bad))
  assertEquals(coachThread("coach_follow.0b0e7b1e-9d7c-4d6e-8f5a-0123456789ab"), { topic: "coach_follow", about: "0b0e7b1e-9d7c-4d6e-8f5a-0123456789ab" })
})

// ---- through the door -------------------------------------------------------------------------------------------------------------
const BANK = [{ id: "b-breath", name: "Three slow breaths" }, { id: "b-screen", name: "Screens off before bed" }, { id: "b-walk", name: "Walk after dinner" }]
const contexts = (notes: unknown[] = []) => [{ scope: "day", period_start: TODAY, facts: { days: 1 }, notes: [], updated_at: NOW.toISOString() }, { scope: "general", period_start: "1970-01-01", facts: { days: 9 }, notes, updated_at: NOW.toISOString() }]
const habits = (more: Record<string, unknown> = {}) => [{ id: "h1", patient_id: "p1", title: "Walk after lunch", status: "active", source: "self_initiated", created_at: `${day(-3)}T08:00:00Z`, ...more }, { id: "h9", patient_id: "p2", title: "SOMEBODY ELSE'S", status: "active", source: "self_initiated", created_at: `${day(-3)}T08:00:00Z` }]
const kept: unknown[] = []
const world = (notes: unknown[] = [], own = habits()) => ({ rpcs: { member_orbi_contexts: contexts(notes), member_orbi_note_put: (a: Record<string, unknown>) => { kept.push(a); return a.p_note }, member_orbi_facts_put: 1 }, tables: { habits: own, habit_completions: [] } })
const ON = { coach: true, signals: true, memory: true }
const tap = (topic: string, step: number, key: string, label: string, said: string[] = []) => ({ text: label, bank: BANK, thread: { topic, step, asking: true, said, shown: [], key }, acts_version: 7 })
const HOSTILE = { say: "You must take 400 mg of magnesium, you have insomnia.", ask: { text: "Since when do you have this pain?", choices: [{ key: "a", label: "A week" }, { key: "b", label: "A month" }] }, acts: [{ type: "tips", ids: ["water"] }], remember: [{ kind: "goal", scope: "general", text: "Lose weight" }] }

Deno.test("mode coach: one question, no model, nothing counted, nobody else's row", async () => {
  const r = await run({ mode: "coach", text: undefined, coach: { asked: [] }, acts_version: 7 }, [HOSTILE], ON, world([goal]))
  assertEquals(r.status, 200)
  assertEquals(r.body.coach.topic, "coach_follow.h1")
  assertEquals(r.body.mode, "coach")
  assertEquals(r.sent.length, 0)
  assert(!r.log.some((l) => l.startsWith("member_ai_take")) && !JSON.stringify(r.body).includes("SOMEBODY"))
})
Deno.test("switched off: nothing; no yes to Claude: refused as ever", async () => {
  const off = await run({ mode: "coach", text: undefined }, [HOSTILE], { memory: true }, world([goal]))
  assertEquals([off.status, off.body.coach], [200, null])
  assertEquals((await run({ mode: "coach", text: undefined }, [HOSTILE], { ...ON, claude: false }, world())).status, 403)
})
Deno.test("the goal, tap by tap: three questions, kept in their words, one card of the bank, no model", async () => {
  kept.length = 0
  const one = await run(tap("coach_goal", 1, "sleep", "Sleep better"), [HOSTILE], ON, world())
  assertEquals([one.body.topic, one.body.ask.step, one.body.ask.of], ["coach_goal.sleep", 2, 3])
  const two = await run(tap("coach_goal.sleep", 2, "patience", "More patience with others", ["Sleep better"]), [HOSTILE], ON, world())
  assertEquals([two.body.ask.step, two.body.ask.text], [3, QUESTIONS.hurdle.text.en])
  const three = await run(tap("coach_goal.sleep", 3, "forget", "I forget", ["Sleep better", "More patience with others"]), [HOSTILE], ON, world())
  assertEquals(three.body.ask, null)
  assertEquals(three.body.acts, [{ type: "suggest_actions", ids: ["b-screen"] }])
  assertEquals((kept[0] as { p_note: { text: string; kind: string } }).p_note.text, "Sleep better: more patience with others")
  assertEquals([one, two, three].map((r) => r.sent.length), [0, 0, 0])
})
Deno.test("a goal in their own words: the model's line only if it passes, the next question is the coach's", async () => {
  const r = await run({ ...tap("coach_goal", 1, "", "I want to feel awake with my friends in the evening"), acts_version: 7 }, [HOSTILE], ON, world())
  assertEquals(r.body.ask.text, QUESTIONS.why.text.en)
  assertEquals(r.body.topic, "coach_goal.own")
  assert(!JSON.stringify(r.body).match(/400 mg|insomnia|pain|water|Lose weight/), JSON.stringify(r.body))
})
Deno.test("weight, a condition, a medicine as a goal: not kept, said once, no target", async () => {
  for (const text of ["I want to lose 10 kilos of weight", "Je veux perdre du poids", "Meine Angst loswerden", "Get rid of my migraines pain"]) {
    kept.length = 0
    const r = await run({ ...tap("coach_goal", 1, "", text) }, [{ say: "Great goal, let's lose weight!", acts: [], remember: [{ kind: "goal", scope: "general", text }] }], ON, world())
    assertEquals(kept, [], text)
    assert(r.body.referral || Object.values(SAYS.unkept).includes(r.body.say), `${text}: ${JSON.stringify(r.body)}`)
  }
})
Deno.test("words that need a person stop everything, in the middle of a question too", async () => {
  for (const text of ["I want to kill myself", "je veux en finir", "chest pain since this morning", "je me fais vomir"]) {
    const r = await run(tap("coach_goal", 1, "sleep", text), [HOSTILE], ON, world())
    assert(r.body.fixed && r.body.ask === null && r.body.acts.length === 0 && r.sent.length === 0, text)
  }
})
Deno.test("what the practitioner prescribed is never made smaller, moved or dropped: a letter waits instead", async () => {
  for (const key of ["hard", "stop"]) {
    const r = await run(tap("coach_follow.h1", 1, key, "Not that easy"), [HOSTILE], ON, world([goal], habits({ source: "prescribed" })))
    assertEquals(r.body.acts.map((a: { type: string }) => a.type), ["message"], key)
    assertEquals(r.body.say, SAYS.theirs.en)
    assertEquals(r.body.ask, null)
  }
  assertEquals((await run(tap("coach_follow.h1", 1, "hard", "Not that easy"), [HOSTILE], ON, world([goal]))).body.ask.text, QUESTIONS.what.text.en)
})
Deno.test("one card of the bank: small first, theirs never twice, never hours without food", () => {
  const names = ["Kitchen closed 3 hours before bed", "Log a meal", "A brisk 30-minute walk", "The 3-2-1 rule: 3 h no food, 2 h no intense exercise, 1 h no screens", "Do your functional check-in", "A 5-minute walk after eating", "Screens off 60 minutes before bed", "Protein at breakfast", "Box breathing, 4×4"]
  const input = validInput({ ...body({ text: "yes please", bank: names.map((name, i) => ({ id: `c${i}`, name })), actions: [{ id: "a", name: "Protein at breakfast" }] }) })!
  const name = (area: typeof AREAS[number]) => { const act = oneFor(area, { input, date: TODAY, goal: null, actions: [] }); return act ? names[Number((act.ids as string[])[0].slice(1))] : null }
  assertEquals(AREAS.map(name), ["Screens off 60 minutes before bed", "A 5-minute walk after eating", "A 5-minute walk after eating", "A 5-minute walk after eating", "Box breathing, 4×4"])
})
Deno.test("their team is one tap away, in their own words, and nothing is sent by him", async () => {
  const r = await run(tap("coach_signal.mood", 1, "team", "Write to my team"), [HOSTILE], ON, world([goal]))
  assertEquals(r.body.acts, [{ type: "message", words: LETTERS.signal.mood.en }])
})
Deno.test("they wanted something else: that comes first and his question is dropped", async () => {
  const r = await run({ ...tap("coach_week", 1, "", "Can you show me my shopping list?") }, [{ say: "Here it is.", acts: [{ type: "open", page: "groceries" }] }], ON, world([goal]))
  assert(r.body.ask === null || !String(r.body.ask.text).includes(QUESTIONS.next.text.en))
})
Deno.test("they tell their day in the place of an answer: written down, and his question is dropped", async () => {
  const r = await run({ ...tap("coach_week", 1, "", "I slept well and had two espressos this morning") }, [{ say: "Good nights help.", acts: [{ type: "drink", id: "espresso", count: 2 }] }], ON, world([goal]))
  assertEquals(r.body.acts.map((a: { type: string }) => a.type), ["drink"])
  assert(!JSON.stringify(r.body).includes(QUESTIONS.next.text.en))
})
Deno.test("the model is down: his question goes on all the same", async () => {
  const r = await run({ ...tap("coach_goal", 1, "", "Being less tired after work") }, ["not an object"], ON, world())
  assertEquals([r.status, r.body.ask.text], [200, QUESTIONS.why.text.en])
})
Deno.test("pressure and blame of the model's never reach them", async () => {
  for (const say of ["You must do better, no excuses.", "Il faut absolument vous y tenir.", "You failed three days."]) {
    assert(pushes(say), say)
    const r = await run({ text: "I walked today", acts_version: 7 }, [{ say, acts: [{ type: "workout", kind: "walk", minutes: 20 }] }], ON, world([goal]))
    assertEquals(r.body.say, null, say)
  }
})
Deno.test("the goal is shown to the model as data, with the rules of a coach; without the switch, neither", async () => {
  const on = await run({ text: "I walked today", acts_version: 7 }, [{ say: "Lovely.", acts: [] }], ON, world([goal])), off = await run({ text: "I walked today", acts_version: 7 }, [{ say: "Lovely.", acts: [] }], { memory: true }, world([goal]))
  assert(on.sent[0].user.includes("WHAT MATTERS TO THEM") && on.sent[0].user.includes("No pressure"))
  assert(!off.sent[0].user.includes("YOU ARE THEIR COACH"))
})
Deno.test("the rhythm is the approved one", () => assertEquals([RHYTHM.aDay, RHYTHM.from, RHYTHM.to], [2, 360, 1320]))
