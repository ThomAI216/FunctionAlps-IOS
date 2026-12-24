// Curious first, then one thing: whole small dialogues, with the model's answers written here, good ones and bad ones. No model is called.
import assert from "node:assert/strict"
import { dislikesIn, limitsIn, named, openWish } from "../explore.ts"
import { run } from "./fixtures.ts"

const PLAY = [
  { id: "wd#0", name: "10-minute NSDR", kind: "nsdr", minutes: 10 }, { id: "nsdr30#0", name: "Long yoga nidra", kind: "nsdr", minutes: 30 },
  { id: "box", name: "Box breathing", kind: "breath", minutes: 5 }, { id: "v1#0", name: "Evening stretching", kind: "video", minutes: 8 },
]
const LISTS = {
  play: PLAY, bank: [{ id: "book", name: "A book instead of a screen" }, { id: "wd", name: "10 minutes to wind down: box breathing or NSDR" }, { id: "stretch", name: "2 minutes of gentle stretching before bed" }],
  workouts: [{ id: "t1", name: "Morning mobility, 10 min, beginner" }, { id: "t2", name: "Full body with dumbbells, 40 min" }],
}
type Thread = { topic: string; step: number; asking: boolean; said: string[]; shown: string[]; key?: string }
const talk = (text: string, answer: unknown, more: Record<string, unknown> = {}) => run({ text, locale: "fr", acts_version: 3, ...LISTS, ...more }, [answer])
/** Everything thrown at them, as on 2026-12-24. */
const PILE = { say: "Voici de quoi vous détendre.", ask: null, acts: [
  { type: "show_workouts", ids: ["t1", "t2"] }, { type: "play", kind: "nsdr", id: "wd#0" }, { type: "suggest_actions", ids: ["book", "wd", "stretch"] }, { type: "show_articles", ids: ["light-sets-your-clock"] }, { type: "tips", ids: ["light_dinner", "breathe", "walk_after_meal"] },
] }
const keys = (ask: { choices: { key: string }[] }) => ask.choices.map((c) => c.key)

Deno.test("a routine to wind down: a question, then 'already in bed', then one thing that is done lying down", async () => {
  const wish = "Donne-moi une routine pour me détendre."
  const first = await talk(wish, { say: "Avec plaisir.", ask: { text: "Une relaxation guidée, une NSDR, vous avez déjà essayé ?", choices: [{ key: "yes", label: "Oui, j'aime bien" }, { key: "no", label: "Jamais" }] }, acts: [{ type: "play", kind: "nsdr", id: "wd#0" }] })
  assert.deepEqual([first.body.acts, keys(first.body.ask), first.body.ask.step, first.body.ask.of, first.body.topic, first.body.say], [[], ["yes", "no", "pick"], 1, 3, "wind_down", "Avec plaisir."])
  assert.equal(first.body.ask.choices[2].label, "Choisissez pour moi")
  const thread: Thread = { topic: "wind_down", step: 1, asking: true, said: [wish], shown: [] }
  const second = await talk("Je suis déjà au lit", PILE, { thread })
  assert.deepEqual(second.body.acts.map((a: { type: string; id?: string; ids?: string[] }) => a.id ?? a.ids), ["wd#0", ["wd"]])
  assert.deepEqual([second.body.ask, second.body.acts[0]], [null, { type: "play", kind: "nsdr", id: "wd#0", title: "10-minute NSDR", minutes: 10, start: false }])
  assert.ok(second.sent[0].user.includes("they are in bed") && second.sent[0].user.includes("Questions asked so far: 1 of 3") && second.sent[0].user.includes(wish))
  const other = await talk("Autre chose ?", { say: "x", acts: [] }, { thread: { ...thread, asking: false, said: [wish, "Je suis déjà au lit"], shown: ["wd#0", "wd"] } })
  assert.deepEqual([other.body.acts.map((a: { id: string }) => a.id), other.body.topic], [["nsdr30#0"], "wind_down"])
})

Deno.test("whatever the model piles up, the first answer to an open wish is a question", async () => {
  const fr = await talk("Donne-moi une routine pour me détendre.", PILE)
  assert.deepEqual([fr.body.acts, fr.body.ask.text, keys(fr.body.ask), fr.body.say], [[], "Vous êtes où, là ?", ["bed", "sofa", "work", "up", "pick"], null])
  const en = await talk("I'm so stressed, help me relax", { say: "Sure", acts: PILE.acts }, { locale: "en" })
  assert.deepEqual([en.body.acts, en.body.ask.text], [[], "Where are you right now?"])
})

Deno.test("what they said already is not asked: in bed and ten minutes settle it at once", async () => {
  const { body, sent } = await talk("Je suis au lit, j'ai 10 minutes, je veux me détendre", PILE)
  assert.deepEqual([body.ask, body.acts.map((a: { type: string }) => a.type)], [null, ["play", "suggest_actions"]])
  assert.ok(sent[0].user.includes("10 minutes at most"))
  // He may still ask one that is worth it, but never offers against what they said in the answers to tap.
  const asks = await talk("Je suis au lit, je veux me détendre", { say: "D'accord.", ask: { text: "Plutôt une voix, ou juste votre souffle ?", choices: [{ key: "voice", label: "Une voix" }, { key: "breath", label: "Mon souffle" }, { key: "book", label: "Un livre" }] }, acts: [] })
  assert.deepEqual(keys(asks.body.ask), ["voice", "breath", "pick"])
})

Deno.test("three questions at most, and 'just pick for me' ends them", async () => {
  const again = { say: "Et…", ask: { text: "Et votre journée ?", choices: [{ label: "Bien" }, { label: "Longue" }] }, acts: [] }
  const thread: Thread = { topic: "stress", step: 3, asking: true, said: ["Je suis stressé", "Canapé", "Jamais essayé"], shown: [] }
  const fourth = await talk("Dix minutes", again, { thread })
  assert.deepEqual([fourth.body.ask, fourth.body.acts.map((a: { id: string }) => a.id), fourth.body.say], [null, ["wd#0"], "Une seule chose, pour maintenant."])
  const pick = await talk("Choisissez pour moi", again, { thread: { ...thread, step: 1, key: "pick" } })
  assert.deepEqual([pick.body.ask, pick.body.acts.length], [null, 1])
  const third = await talk("Canapé", again, { thread: { ...thread, step: 2 } })
  assert.deepEqual([third.body.ask.step, third.body.ask.text], [3, "Et votre journée ?"])
})

Deno.test("no question about a symptom, and none twice", async () => {
  const thread: Thread = { topic: "stress", step: 1, asking: true, said: ["Je suis stressé"], shown: [] }
  for (const text of ["Avez-vous des palpitations ?", "Depuis quand dormez-vous mal ?", "Avez-vous mal au dos ?"]) {
    const { body } = await talk("Je suis stressé, aide-moi à me détendre", { say: "Je vois.", ask: { text, choices: [{ label: "Oui" }, { label: "Non" }] }, acts: [] })
    assert.equal(body.ask.text, "Vous êtes où, là ?", text)
  }
  const twice = await talk("Bof", { say: "", ask: { text: "Vous avez combien de temps ?", choices: [{ label: "5 minutes" }, { label: "10 minutes" }] }, acts: [] }, { thread, history: [{ role: "orbi", text: "D'accord. Vous avez combien de temps ?" }] })
  assert.deepEqual([twice.body.ask, twice.body.acts.length], [null, 1])
})

Deno.test("a clear wish starts at once; two coffees in the middle of it are written down", async () => {
  const nsdr = await talk("Une NSDR de 10 minutes", { say: "C'est parti.", acts: [{ type: "play", kind: "nsdr", id: "wd#0" }] })
  assert.deepEqual([nsdr.body.ask, nsdr.body.acts[0].start, nsdr.body.topic, nsdr.body.say], [null, true, null, "C'est parti."])
  const coffee = await talk("Au fait, j'ai bu deux cafés", { say: "Noté.", acts: [{ type: "drink", id: "espresso", count: 2 }] }, { thread: { topic: "stress", step: 1, asking: true, said: ["Je suis stressé"], shown: [] } })
  assert.deepEqual([coffee.body.acts, coffee.body.ask, coffee.body.topic], [[{ type: "drink", id: "espresso", count: 2 }], null, null])
  const told = await talk("Grosse journée stressante", { say: "C'est noté.", acts: [{ type: "checkin", sliders: { "feeling.energy": 1 } }] })
  assert.deepEqual([told.body.acts.length, told.body.ask.text, told.body.topic], [1, "Qu'est-ce qui pèse le plus aujourd'hui ?", "stressed"])
  const fine = await talk("Grosse journée stressante, mais ça va", { say: "C'est noté.", acts: [{ type: "checkin", sliders: { "feeling.energy": 1 } }] })
  assert.deepEqual([fine.body.acts.length, fine.body.ask], [1, null])
})

Deno.test("two things at most in every reply, more only when they ask for several; a made-up thing never plays", async () => {
  const pile = { say: "Voilà.", acts: [{ type: "show_articles", ids: ["a1", "a2", "a3"] }, { type: "tips", ids: ["water", "daylight"] }] }, articles = ["a1", "a2", "a3"].map((id) => ({ id, name: `Read ${id}` }))
  const count = (acts: { ids: string[] }[]) => acts.reduce((n, a) => n + a.ids.length, 0)
  assert.equal(count((await talk("Je voudrais comprendre la lumière", pile, { articles })).body.acts), 2)
  assert.equal(count((await talk("Je voudrais plusieurs choses sur la lumière", pile, { articles })).body.acts), 4)
  const fake = await talk("Une NSDR", { say: "Voilà.", acts: [{ type: "play", kind: "nsdr", id: "made-up" }] })
  assert.deepEqual(fake.body.acts, [])
})

Deno.test("what they do not like holds for the day, and 'not for me' after it too", async () => {
  const day_said = ["Deux cafés ce matin", "Je n'ai pas aimé la respiration."], thread: Thread = { topic: "stress", step: 1, asking: true, said: ["Je suis stressé"], shown: [] }
  const { body, sent } = await talk("Au bureau", { say: "Respirez.", acts: [{ type: "play", kind: "breath", id: "box" }] }, { thread, day_said })
  assert.ok(sent[0].user.includes("THEY DO NOT LIKE: breath"))
  assert.ok(!body.acts.some((a: { id?: string; ids?: string[] }) => a.id === "box" || a.ids?.includes("breathe")))
  assert.ok(!sent[0].user.includes("Deux cafés ce matin"), "their day is read by code, not shown whole")
  assert.deepEqual([...dislikesIn(["J'aime marcher mais je n'aime pas le yoga", "I hate reading"])].sort(), ["article", "stretch"])
})

Deno.test("an ache keeps its form and a dose its referral, in the middle of an exploration too", async () => {
  const thread: Thread = { topic: "stress", step: 1, asking: true, said: ["Je suis stressé"], shown: [] }
  const ache = await talk("J'ai un peu mal à la nuque", { say: "Je suis désolé.", ask: { text: "Où ?", choices: [{ label: "Ici" }, { label: "Là" }] }, acts: [{ type: "discomfort", area: "neck", words: "nuque" }, { type: "play", kind: "nsdr", id: "wd#0" }] }, { thread })
  assert.deepEqual([ache.body.acts.map((a: { type: string }) => a.type), ache.body.ask, ache.body.topic], [["discomfort"], null, null])
  const dose = await talk("Combien de magnésium dois-je prendre pour me détendre ?", { say: "x", ask: "y", acts: [{ type: "play", kind: "nsdr", id: "wd#0" }] })
  assert.deepEqual([dose.body.referral, dose.body.ask, dose.body.acts], [true, null, []])
})

Deno.test("the build on the phones today gets plain text and the cards it has, and is not asked for ever", async () => {
  const old = { acts_version: 2, play: undefined }
  const first = await talk("Donne-moi une routine pour me détendre.", PILE, old)
  assert.deepEqual([first.body.ask, first.body.acts], ["Vous êtes où, là ?", []])
  const history = [{ role: "member", text: "Donne-moi une routine pour me détendre." }, { role: "orbi", text: "Vous êtes où, là ?" }]
  const second = await talk("Je suis déjà au lit", PILE, { ...old, history })
  assert.deepEqual(second.body.acts, [{ type: "suggest_actions", ids: ["wd"] }, { type: "tips", ids: ["breathe"] }])
  const none = await talk("Je suis déjà au lit", { say: "Bien.", acts: [] }, { ...old, history })
  assert.deepEqual(none.body.acts, [{ type: "suggest_actions", ids: ["wd"] }])
})

Deno.test("what the phone keeps of 'not for me' is understood, in both languages", () => {
  // The sentences of OrbiRating (Localizable.xcstrings, orbi.rate.no.*).
  const kept: [string, string, string][] = [["breath", "I didn't like the breathing.", "Je n'ai pas aimé la respiration."], ["nsdr", "I didn't like the guided relaxation.", "Je n'ai pas aimé la relaxation guidée."], ["video", "I didn't like the video.", "Je n'ai pas aimé la vidéo."],
    ["workout", "I didn't like the workout.", "Je n'ai pas aimé l'entraînement."], ["article", "I didn't like the article.", "Je n'ai pas aimé l'article."]]
  for (const [kind, en, fr] of kept) assert.deepEqual([[...dislikesIn([en])], [...dislikesIn([fr])]], [[kind], [kind]])
})

Deno.test("words: wishes, names, places, minutes", () => {
  assert.deepEqual(["Pourquoi je suis fatigué ?", "J'ai mangé du riz", "How can I sleep better?", "Trouve une recette légère"].map(openWish), [null, null, "sleep", null])
  assert.deepEqual(["Une NSDR", "Cohérence cardiaque 5 minutes", "Me détendre"].map(named), ["nsdr", "breath", null])
  assert.deepEqual(limitsIn(["Je vais aller au lit", "sans matériel, 15 min"]), { bed: false, work: false, bare: true, dark: false, minutes: 15 })
  assert.deepEqual([limitsIn(["I'm already in bed"]).bed, limitsIn(["J'ai 5 minutes au bureau"]).work, limitsIn(["x"], ["min10"]).minutes], [true, true, 10])
})
