// Calm while they tell, one question when it matters, a workout with its exercises, the recap: small dialogues with the model's answers written here, the too eager ones included. No model is called.
import assert from "node:assert/strict"
import { asksForSomething, isEnough, shortSay } from "../calm.ts"
import { TRIGGERS, triggerOf } from "../triggers.ts"
import { run, TODAY } from "./fixtures.ts"

const four = { locale: "fr", acts_version: 4 }
// deno-lint-ignore no-explicit-any
const talk = async (text: string, answer: unknown, more: Record<string, unknown> = {}, world = {}): Promise<any> => ({ ...(await run({ text, ...four, ...more }, [answer], {}, world)) })
const types = (body: { acts: { type: string }[] }) => body.acts.map((a) => a.type)
const EAGER = [{ type: "tips", ids: ["breathe"] }, { type: "suggest_actions", ids: ["b1"] }, { type: "show_workouts", ids: ["t1"] }, { type: "kitchen", slot: "lunch" }]

Deno.test("they tell their morning: written down, not one offer, one short line, no question", async () => {
  const { body, sent } = await talk("Ce matin j'ai pris un café, une douche, et là je pars marcher", {
    say: "Belle matinée. Je peux aussi vous proposer une séance. Voulez-vous que je la prépare ?", ask: { text: "Et le petit déjeuner ?", choices: [{ label: "Oui" }, { label: "Non" }] }, acts: [{ type: "drink", id: "espresso" }, { type: "note", words: "une douche" }, ...EAGER],
  })
  assert.deepEqual([types(body), body.say, body.ask, body.topic, body.language], [["drink", "note"], "Belle matinée.", null, null, "fr"])
  assert.ok(sent[0].system.includes("CALM WHILE THEY TELL"))
  // The same words with a request: he answers it.
  const asked = await talk("J'ai pris un café, tu peux me proposer une séance ?", { say: "Voilà.", acts: [{ type: "drink", id: "espresso" }, { type: "show_workouts", ids: ["t1"] }] })
  assert.deepEqual(types(asked.body), ["drink", "show_workouts"])
  // The telling is over: one thing at most, and the recap when three things or more were written down.
  const recent = [{ ref: "r1", type: "drink", about: "Espresso" }, { ref: "r2", type: "note", about: "une douche" }, { ref: "r3", type: "workout", about: "Marche" }, { ref: "r4", type: "open", about: "food" }]
  const over = await talk("C'est tout.", { say: "Bonne journée.", acts: EAGER }, { recent })
  assert.deepEqual([types(over.body), over.body.acts[0].ids, over.body.acts[1]], [["tips", "recap"], ["breathe"], { type: "recap", title: "Ce que j'ai noté", refs: ["r1", "r2", "r3"] }])
  const again = await talk("C'est tout.", { say: "Bonne journée.", acts: [] }, { recent, recapped: ["r1", "r2", "r3"] })
  assert.deepEqual(types(again.body), [])
  const wanted = await talk("Tu as noté quoi ?", { say: "Voilà.", acts: [] }, { recent, recapped: ["r1", "r2", "r3"] })
  assert.deepEqual(wanted.body.acts[0].refs, ["r1", "r2", "r3"])
  const none = await talk("What did you write down?", { say: "Here.", acts: [] }, { recent: [] })
  assert.deepEqual([types(none.body), none.body.say, none.body.language], [[], "I haven't written anything down yet.", "en"])
})

Deno.test("slept badly: one question, the answer, done; asked once a day, dropped when they go on", async () => {
  const said = "Oh là là, j'ai mal dormi", asleep = { type: "note", words: "mal dormi" }
  const first = await talk(said, { say: "Mince.", ask: { text: "Un écran tard hier soir, ou la tête pleine ?", choices: [{ key: "screen", label: "Un écran" }, { key: "head", label: "La tête pleine" }] }, acts: [asleep, ...EAGER] })
  assert.deepEqual([types(first.body), first.body.topic, first.body.ask.choices.map((c: { key: string }) => c.key), first.body.ask.step, first.body.ask.of], [["note"], "slept_badly", ["screen", "head", "skip"], 1, 2])
  assert.ok(first.sent[0].user.includes("BE CURIOUS ABOUT: slept badly"))
  // The model forgot to ask, or asked about a symptom: the fixed one.
  for (const ask of [null, { text: "Depuis quand dormez-vous mal ?", choices: [{ label: "Hier" }, { label: "Longtemps" }] }]) {
    const { body } = await talk(said, { say: "Mince.", ask, acts: [asleep] })
    assert.deepEqual([body.ask.text, body.ask.choices.map((c: { key: string }) => c.key)], ["Aïe. Qu'est-ce qui était différent hier soir ?", ["screen", "late_meal", "coffee", "head", "skip"]])
  }
  const thread = { topic: "slept_badly", step: 1, asking: true, said: [said], shown: [], key: "screen" }
  const answered = await talk("Un écran", { say: "Je le note.", acts: [{ type: "tips", ids: ["early_night", "breathe"] }] }, { thread })
  assert.deepEqual([answered.body.ask, answered.body.topic, answered.body.acts], [null, null, [{ type: "tips", ids: ["early_night"] }]])
  const third = await talk("Vers minuit", { say: "D'accord.", ask: { text: "Et le dîner ?", choices: [{ label: "Tard" }, { label: "Tôt" }] }, acts: [] }, { thread: { ...thread, step: 2 } })
  assert.equal(third.body.ask, null)
  const went = await talk("Sinon j'ai mangé un porridge", { say: "Noté.", acts: [{ type: "meal", slot: "breakfast", words: "porridge" }] }, { thread: { ...thread, key: undefined } })
  assert.deepEqual([types(went.body), went.body.ask, went.body.topic], [["meal"], null, null])
  const skipped = await talk("On laisse", {}, { thread: { ...thread, key: "skip" } })
  assert.deepEqual([skipped.sent.length, skipped.body.say, skipped.body.acts], [0, "Bien sûr. Je suis là.", []])
  const once = await talk(said, { say: "Mince.", acts: [asleep] }, { asked: ["slept_badly"] })
  assert.equal(once.body.ask, null)
  // An ache keeps its own form, and an old build gets the question in plain text.
  const ache = await talk("J'ai mal dormi, j'ai mal à la nuque", { say: "Aïe.", acts: [{ type: "discomfort", area: "neck", words: "mal à la nuque" }] })
  assert.deepEqual([types(ache.body), ache.body.ask], [["discomfort"], null])
})

Deno.test("what makes him curious, in four languages, and what does not", () => {
  const cases: [string, string | null][] = [["Ich habe kaum geschlafen", "slept_badly"], ["Ho dormito poco", "slept_badly"], ["Bin total erschöpft", "tired"], ["Sono stressato", "stressed"], ["Ich bin heute schlecht drauf", "low_mood"], ["Non ho pranzato", "skipped_meal"],
    ["J'ai bien dormi", null], ["Warum bin ich so müde?", null], ["Je suis fatigué mais ça va", null], ["I slept well", null], ["Ich habe gut geschlafen", null]]
  for (const [text, trigger] of cases) assert.equal(triggerOf(text, []), trigger, text)
  assert.equal(triggerOf("Two hours of football", [{ type: "workout", kind: "match", minutes: 120, effort: "hard" }]), "hard_workout")
  assert.equal(triggerOf("Bof", [{ type: "checkin", sliders: [{ path: "sleep.rested", index: 0 }], pills: [] }]), "slept_badly")
  assert.equal(TRIGGERS.length, 7)
  for (const text of ["Das war's", "È tutto", "That's all", "Voilà, c'est tout"]) assert.ok(isEnough(text), text)
  for (const text of ["Ich brauche eine Idee", "Mi consigli qualcosa", "Montre-moi mes courses"]) assert.ok(asksForSomething(text), text)
  assert.equal(shortSay("Schöner Morgen. Ich kann Ihnen auch ein Rezept zeigen.", { telling: true, over: false }), "Schöner Morgen.")
})

// ---- a workout with its exercises ---------------------------------------------------------------------------------------------------

const LIBRARY = {
  exercises: [{ id: "ex-bench", name: "Bench press", name_fr: "Développé couché", status: "published" }, { id: "ex-squat", name: "Back squat", name_fr: "Squat", status: "published" }, { id: "ex-front", name: "Front squat", name_fr: "Squat avant", status: "published" }, { id: "ex-old", name: "Row", status: "retired" }],
  exercise_variations: [{ id: "v-close", exercise_id: "ex-bench", name: "Close-grip bench press", name_fr: "Développé couché prise serrée" }],
}
const times = [{ on: "2026-12-17", sets: 5, reps: 5, weight_kg: 80 }, { on: "2026-12-10", sets: 5, reps: 5, weight_kg: 77.5 }]
const gym = { tables: LIBRARY, rpcs: { member_exercise_history: (a: { p_exercise: string | null }) => (a.p_exercise === "ex-squat" ? { count: 2, name: "Squat", times, best: times[0] } : { count: 0, times: [] }) } }

Deno.test("bench press 3x8 at 60, then rowing: a card with its exercises, found in the library only when it is surely the same", async () => {
  const { body } = await talk("J'ai fait du développé couché, trois fois huit à 60 kilos, puis vingt minutes de rameur", {
    say: "Belle séance.", ask: { text: "C'était dur ?" }, acts: [{ type: "workout", kind: "strength" }, { type: "workout_log", kind: "strength", exercises: [{ name: "développé couché", en: "bench press", sets: 3, reps: 8, weight_kg: 60 }, { name: "rameur", en: "rower", seconds: 1200 }, { name: "x", sets: 999 }] }, ...EAGER],
  }, {}, gym)
  assert.deepEqual(body.acts, [{ type: "workout_log", title: "Renforcement", kind: "strength", date: TODAY, exercises: [{ name: "Développé couché", sets: 3, reps: 8, weight_kg: 60, exercise_id: "ex-bench" }, { name: "rameur", seconds: 1200 }] }])
  assert.equal(body.ask.text, "C'était dur ?")
  const { body: loose } = await talk("Des squats bulgares et du rowing", { say: "Bien.", acts: [{ type: "workout_log", exercises: [{ name: "squats bulgares", en: "bulgarian squats" }, { name: "rowing", en: "row" }] }] }, {}, gym)
  assert.ok(loose.acts[0].exercises.every((e: Record<string, unknown>) => !e.exercise_id))
  assert.deepEqual([loose.acts[0].missing, loose.ask.text], [["sets", "reps"], "Combien de séries et de répétitions ?"])
  const old = await run({ text: "Bench press 3x8 at 60", acts_version: 3 }, [{ say: "Nice.", acts: [{ type: "workout_log", minutes: 40, exercises: [{ name: "Bench press", sets: 3, reps: 8, weight_kg: 60 }] }] }], {}, gym)
  assert.deepEqual(old.body.acts, [{ type: "workout", kind: "strength", name: "Bench press", minutes: 40 }])
})

Deno.test("as last time but five kilos more; then 'no, 70 kilos'; nothing is filled that is not written down", async () => {
  const more = await talk("Squats, comme la dernière fois mais cinq kilos de plus", { say: "Bravo.", acts: [{ type: "workout_log", exercises: [{ name: "squats", en: "squats", same: true, more_kg: 5 }] }] }, {}, gym)
  const card = more.body.acts[0]
  assert.deepEqual([card.exercises, card.missing, more.body.ask], [[{ name: "Squat", sets: 5, reps: 5, weight_kg: 85, exercise_id: "ex-squat", last: times[0] }], undefined, null])
  const recent = [{ ref: "w9", type: "workout_log", about: "Squat" }], workout = { ref: "w9", draft: card }
  const fixed = await talk("Non, 70 kilos, et j'ai fait des pompes, 3 fois 12", { say: "Corrigé.", acts: [{ type: "workout_log", ref: "w9", exercises: [{ name: "Squat", weight_kg: 70 }, { name: "pompes", en: "push-ups", sets: 3, reps: 12 }] }] }, { recent, workout }, gym)
  assert.deepEqual([fixed.body.acts[0].ref, fixed.body.acts[0].exercises.map((e: Record<string, unknown>) => [e.name, e.sets, e.reps, e.weight_kg])], ["w9", [["Squat", 5, 5, 70], ["pompes", 3, 12, undefined]]])
  const gone = await talk("Enlève les squats", { say: "Enlevé.", acts: [{ type: "workout_log", ref: "w9", remove: ["squats"] }] }, { recent, workout: { ref: "w9", draft: fixed.body.acts[0] } }, gym)
  assert.deepEqual(gone.body.acts[0].exercises.map((e: { name: string }) => e.name), ["pompes"])
  const new_ = await talk("Bench comme la dernière fois", { say: "Ok.", acts: [{ type: "workout_log", exercises: [{ name: "bench press", same: true }] }] }, {}, gym)
  assert.deepEqual([new_.body.acts[0].missing, new_.body.acts[0].exercises[0].weight_kg], [["sets", "reps"], undefined])
  // A card the phone did not send along is not made up.
  const lost = await talk("Non, 70 kilos", { say: "Corrigé.", acts: [{ type: "workout_log", ref: "w9", exercises: [{ name: "Squat", weight_kg: 70 }] }] }, { recent }, gym)
  assert.deepEqual(types(lost.body), [])
})

Deno.test("how much did I squat last time: the figures are said by code", async () => {
  const answer = { say: "You did 100 kg!", acts: [{ type: "exercise_history", name: "squat", en: "squat" }] }
  const { body } = await talk("How much did I squat last time?", answer, { locale: "fr" }, gym)
  assert.deepEqual([body.say, body.acts], ["Squat, last time on 17 December: 5 × 5, 80 kg.", [{ type: "exercise_history", name: "Squat", exercise_id: "ex-squat", count: 2, times, best: times[0] }]])
  const none = await talk("Wie viel habe ich beim Kreuzheben geschafft?", { say: "x", acts: [{ type: "exercise_history", name: "Kreuzheben", en: "deadlift" }] }, {}, gym)
  assert.deepEqual([none.body.say, none.body.acts, none.body.language], ["Zu Kreuzheben habe ich noch nichts notiert.", [], "de"])
})
