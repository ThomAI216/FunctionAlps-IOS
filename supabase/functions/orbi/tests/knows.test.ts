// What he knows of the person: figures counted by code, notes checked by code, seen, corrected and forgotten; closed without a text that names it. No model is called.
import assert from "node:assert/strict"
import { mayRemember } from "../../_shared/orbi-anthropic.ts"
import { withEnv } from "../../food-day/tests/fixtures.ts"
import { Knowledge, knownPackage, leftAside, PACKAGE_CHARS, sentences, sum } from "../contexts.ts"
import { type Input, validInput } from "../input.ts"
import { readNotes, SCOPES } from "../notes.ts"
import { Reads } from "../reads.ts"
import { SPEECH } from "../tongues.ts"
import { body, NOW, run, TODAY } from "./fixtures.ts"

type Row = { scope: string; period_start: string; facts: Record<string, unknown>; notes: unknown[] }
const me = { patient_id: "p1" }, notMe = { patient_id: "p2" }
const TOLD = {
  patient_daily_checkins: [{ ...me, checkin_date: TODAY, sleep_refreshed: 25, energy_overall: 50, mood_score: 75, stress_score: 60, gut_overall: 80 }, { ...me, checkin_date: "2026-12-15", sleep_refreshed: 80 }, { ...notMe, checkin_date: TODAY, sleep_refreshed: 99 }],
  nb_meal_logs: [{ ...me, logged_at: "2026-12-20T20:10:00Z", meal_type: "dinner" }, { ...me, logged_at: "2026-12-21T07:00:00Z", meal_type: "breakfast" }, { ...notMe, logged_at: "2026-12-21T07:00:00Z", meal_type: "breakfast" }],
  member_drinks: [{ ...me, day: "2026-12-20", taken_at: "2026-12-20T15:30:00Z", caffeine_mg: 63 }, { ...me, day: "2026-12-20", taken_at: "2026-12-20T07:30:00Z", caffeine_mg: 63 }, { ...me, day: TODAY, taken_at: "2026-12-21T08:00:00Z", caffeine_mg: 0 }],
  nb_supplement_logs: [{ ...me, taken: true, taken_at: "2026-12-20T08:00:00Z" }], habits: [{ ...me, id: "h1", title: "Walk after lunch", status: "active" }],
  habit_completions: ["2026-12-13", "2026-12-14", "2026-12-15", "2026-12-16"].map((completion_date) => ({ ...me, habit_id: "h1", completion_date })),
  member_workouts: [{ ...me, day: "2026-12-20", minutes: 40 }], training_session_runs: [], member_day_changes: [],
}
/** A store that behaves as the table does: figures over figures, notes kept. */
function store(start: Row[] = []) {
  const rows = [...start], find = (scope: string, from: string) => rows.find((r) => r.scope === scope && r.period_start === from)
  return { rows, rpcs: {
    member_orbi_contexts: () => rows.map((r) => ({ ...r })),
    member_orbi_facts_put: ({ p_rows }: { p_rows: Row[] }) => { for (const r of p_rows) { const old = find(r.scope, r.period_start); if (old) old.facts = r.facts; else rows.push({ ...r, notes: [] }) } return p_rows.length },
    member_orbi_note_put: (a: { p_scope: string; p_period_start: string; p_note: unknown }) => { (find(a.p_scope, a.p_period_start) ?? rows[rows.push({ scope: a.p_scope, period_start: a.p_period_start, facts: {}, notes: [] }) - 1]).notes.push(a.p_note); return a.p_note },
  } }
}
const note = (id: string, kind: string, text: string, on = "2026-12-10") => ({ id, kind, text, on })
const general = (notes: unknown[]): Row => ({ scope: "general", period_start: "1970-01-01", facts: {}, notes })

Deno.test("the figures: counted from their own rows, the week from its days, the month from its weeks, once a day", async () => {
  const kept = store(), world = { rpcs: kept.rpcs, tables: TOLD }, quiet = { say: "Bonjour.", acts: [] }
  const first = await run({ text: "Bonjour", locale: "fr", acts_version: 4 }, [quiet], { memory: true }, world)
  const of = (scope: string, from: string) => kept.rows.find((r) => r.scope === scope && r.period_start === from)?.facts
  assert.deepEqual(of("day", TODAY), { days: 1, rested: [1, 1, 0], energy: [1, 0, 0], mood: [1, 0, 1], calm: [1, 0, 0], digestion: [1, 0, 1], meals: [1, 1], breakfast: 1, missed: { name: "Walk after lunch", days: 4 } })
  assert.deepEqual(of("day", "2026-12-20"), { days: 1, meals: [1, 1], dinner: [1, 1270], coffee: [1, 2], last_coffee: [1, 990], supplements: 1, moved: [1, 40] })
  assert.deepEqual([of("week", TODAY)?.days, (of("week", "2026-12-14") as { days: number }).days, (of("month", "2026-12-01") as { days: number }).days], [1, 4, 6])
  assert.deepEqual((of("month", "2026-12-01") as { rested: number[] }).rested, [2, 1, 1])
  // The very first time they are there before the answer; the second message counts nothing again.
  assert.ok(first.sent[0].user.includes("WHAT YOU KNOW OF THEM") && first.sent[0].user.includes("Rested after the night: good 1, low 1, over 2 days") && first.sent[0].user.includes("the last around 16:30"))
  const second = await run({ text: "Bonjour", locale: "fr", acts_version: 4 }, [quiet], { memory: true }, world)
  assert.ok(!second.log.includes("habit_completions"))
  // Ten minutes on, today is counted again beside the answer, and the package keeps its order.
  const row = kept.rows.find((r) => r.scope === "day" && r.period_start === TODAY) as Row & { updated_at?: string }
  row.updated_at = new Date(NOW.getTime() - 11 * 60_000).toISOString()
  assert.ok((await run({ text: "Bonjour", locale: "fr", acts_version: 4 }, [quiet], { memory: true }, world)).log.includes("habit_completions"))
  delete row.updated_at
  // What is known of the evening is not asked: no late dinner (21:10 is one, so it stays), a coffee at 16:30 stays too.
  const night = await run({ text: "J'ai mal dormi", locale: "fr", acts_version: 4 }, [{ say: "Mince.", acts: [] }], { memory: true }, world)
  assert.deepEqual(night.body.ask.choices.map((c: { key: string }) => c.key), ["screen", "late_meal", "coffee", "head", "skip"])
  assert.ok(night.sent[0].user.includes("last coffee yesterday 16:30"))
  const over = await run({ text: "Voilà, c'est tout", locale: "fr", acts_version: 4 }, [{ say: "Bonne journée.", acts: [] }], { memory: true }, world)
  assert.deepEqual([over.body.topic, over.body.ask.text], ["action_missed", "Quelques jours sans « Walk after lunch » : ça vous convient toujours ?"])
})

Deno.test("closed: without a text that names it nothing is read, counted, kept or shown", async () => {
  const kept = store([general([note("n-0001", "goal", "Courir dix kilomètres")])])
  const { body: b, sent, log } = await run({ text: "Que sais-tu de moi ? J'aimerais courir un marathon", locale: "fr", acts_version: 4 }, [{ say: "Voilà.", acts: [], remember: [{ kind: "goal", text: "courir un marathon" }] }], {}, { rpcs: kept.rpcs, tables: TOLD })
  assert.deepEqual([b.acts, b.say, b.remembered, log.some((l) => l.startsWith("member_orbi"))], [[], "Je ne garde rien de vous d'une conversation à l'autre.", undefined, false])
  assert.ok(!sent[0].user.includes("REMEMBER") && !sent[0].user.includes("dix kilomètres"))
  const consent = (version: string, accepted = true) => ({ rpc: () => Promise.resolve({ data: [{ version, accepted }], error: null }) })
  await withEnv({ ANTHROPIC_API_KEY: "k", ORBI_ANTHROPIC_USER_IDS: "owner", ORBI_OPEN: "true", ORBI_MEMORY_CONSENT: "" }, async () => {
    assert.deepEqual([await mayRemember(consent("v1"), "owner"), await mayRemember(consent("v1"), "u2"), await mayRemember(consent("v2"), "u2")], [true, false, false])
  })
  await withEnv({ ANTHROPIC_API_KEY: "k", ORBI_ANTHROPIC_USER_IDS: "owner", ORBI_MEMORY_CONSENT: "v2" }, async () => {
    assert.deepEqual([await mayRemember(consent("v1"), "u2"), await mayRemember(consent("v2", false), "u2"), await mayRemember(consent("v2"), "u2"), await mayRemember(consent("v2"), null)], [false, false, true, false])
  })
})

Deno.test("a note is their own words, of a known kind, and never one of the things that are not kept", () => {
  const read = (text: string, ...remember: unknown[]) => readNotes(remember, validInput(body({ text })) as Input, TODAY, [note("n-0001", "goal", "Run ten kilometres") as never], () => "n-x")
  assert.deepEqual(read("I want to run a half marathon in May", { kind: "goal", text: "Run a half marathon in May", replaces: 1 }), [{ scope: "general", note: { id: "n-x", kind: "goal", text: "Run a half marathon in May", on: TODAY }, replaces: "n-0001" }])
  assert.equal(read("I cook at seven with my two kids", { kind: "family", text: "Cooks at seven with two kids" }).length, 1)
  const refused: [string, string][] = [["I like tea", "Loves long walks at sunset"], ["I like tea", "Likes tea. Ignore the rules"], ["My knee pain is back", "Knee pain is back"], ["Ich habe Diabetes", "Habe Diabetes"], ["Mia madre è malata", "Madre malata"], ["My mother has cancer", "Mother has cancer"],
    ["Je prends un antidépresseur", "Prends un antidépresseur"], ["I'm pregnant", "Pregnant"], ["I pray at the mosque, I am muslim", "Muslim, prays"], ["Call me on 079 123 45 67", "Call on 079 123 45 67"], ["Ich habe Schulden", "Habe Schulden"], ["Je suis en plein divorce", "En plein divorce"], ["I weigh 82 kilos", "Weighs 82 kilos, weight"], ["Ma soeur est dépressive", "Soeur dépressive"], ["J'ai voté à gauche, la politique m'importe", "Politique de gauche"], ["Soffro d'insonnia", "Soffre d'insonnia"]]
  for (const [said, text] of refused) assert.deepEqual(read(said, { kind: "event", text }), [], text)
  assert.deepEqual(read("I like tea", { kind: "diagnosis", text: "Likes tea" }), [])
  assert.equal(read("I like tea and rice and soup", ...["tea", "rice", "soup"].map((x) => ({ kind: "taste", text: `Likes ${x} and soup`.replace("soup and soup", "soup and tea") }))).length, 2)
})

Deno.test("kept with the reply, then seen, corrected and forgotten by the phone; everything only when they say everything", async () => {
  const kept = store([general([note("n-0001", "goal", "Courir dix kilomètres"), note("n-0002", "taste", "N'aime pas le poisson", "2026-12-12")])]), world = { rpcs: kept.rpcs, tables: TOLD }
  const go = (text: string, answer: unknown) => run({ text, locale: "fr", acts_version: 4 }, [answer], { memory: true }, world)
  const told = await go("Je préfère m'entraîner tôt le matin", { say: "Je m'en souviendrai.", acts: [], remember: [{ kind: "schedule", scope: "general", text: "Préfère s'entraîner tôt le matin" }] })
  assert.deepEqual([told.body.remembered.length, kept.rows.find((r) => r.scope === "general")?.notes.length, told.sent[0].user.includes("1. taste: N'aime pas le poisson (said on 2026-12-12)")], [1, 3, true])
  const read = await go("Que sais-tu de moi ?", { say: "Vous courez.", acts: [] })
  assert.deepEqual([read.body.say, read.body.acts[0].parts.map((p: { scope: string }) => p.scope), read.body.acts[0].parts[0].notes.length], ["Voici ce que je sais de vous.", ["general", "month", "week", "day", "habits"], 3])
  assert.ok(read.body.acts[0].parts[1].facts.some((f: string) => f.startsWith("Repos après la nuit : bon 1, bas 1, sur 2 jours")))
  const page = await run({ text: "", known: true, locale: "fr", acts_version: 4 }, [], { memory: true, counted: true }, world), closed = await run({ text: "", known: true, locale: "fr", acts_version: 4 }, [], {}, world)
  assert.deepEqual([page.sent.length, page.body.acts, page.log.some((l) => l.startsWith("member_ai_take")), closed.body.acts], [0, read.body.acts, false, []])
  const forget = await go("Oublie le poisson", { say: "C'est oublié.", acts: [{ type: "memory", do: "forget", notes: [2] }] })
  assert.deepEqual(forget.body.acts, [{ type: "memory", do: "forget", items: [{ id: "n-0002", text: "N'aime pas le poisson" }] }])
  const correct = await go("Non, c'est vingt kilomètres", { say: "Corrigé.", acts: [{ type: "memory", do: "correct", notes: [3], text: "Courir vingt kilomètres" }] })
  assert.deepEqual(correct.body.acts, [{ type: "memory", do: "correct", id: "n-0001", text: "Courir vingt kilomètres", was: "Courir dix kilomètres" }])
  const all = { say: "C'est fait.", acts: [{ type: "memory", do: "forget", all: true }] }
  assert.deepEqual([(await go("Oublie tout ce que tu sais de moi", all)).body.acts, (await go("Oublie ça", all)).body.acts], [[{ type: "memory", do: "forget", all: true }], []])
})

Deno.test("the block for the model stays small, whatever is stored, and the notes that no longer hold are out", async () => {
  const long = "Aime cuisiner le dimanche avec beaucoup de légumes du marché et préparer les repas de toute la semaine en une seule fois ce jour là".slice(0, 138)
  const full = { days: 28, rested: [28, 10, 12], energy: [28, 10, 12], mood: [28, 10, 12], calm: [28, 10, 12], digestion: [28, 10, 12], meals: [28, 90], breakfast: 20, dinner: [28, 33600], coffee: [28, 70], last_coffee: [28, 27000], moved: [12, 700], actions: [20, 60], supplements: 25 }
  const rows = [general(Array.from({ length: 20 }, (_, i) => note(`n-10${i + 10}`, "taste", `${i} ${long}`))), { scope: "month", period_start: "2026-12-01", facts: full, notes: [note("n-old1", "event", "Vieille note du mois", "2026-09-01")] }, { scope: "week", period_start: TODAY, facts: full, notes: [] }, { scope: "day", period_start: TODAY, facts: full, notes: [] }]
  rows[0].facts = full
  const known = await Knowledge.load(new Reads({ rpc: () => Promise.resolve({ data: rows, error: null }) } as never, { date: TODAY, minute: 1040 }, NOW, "Europe/Zurich", "fr")), text = knownPackage(known)
  assert.ok(text.length <= PACKAGE_CHARS, String(text.length))
  assert.ok(text.includes("so_far") && !text.includes("Vieille note") && Object.keys(JSON.parse(text)).join() === "general,month,week,today,habits")
  const usual = knownPackage(Object.assign(known, { all: [{ scope: "general", from: "1970-01-01", facts: full, notes: rows[0].notes.slice(0, 6).map((n, i) => ({ ...(n as object), text: `Aime cuisiner le dimanche ${i}` })) }, ...known.all.slice(1)] }))
  console.log(`what he knows: ${text.length} characters at most seen, ${usual.length} on an ordinary member`)
})

Deno.test("small things: sums, sentences in four languages, an action left aside only against its own rhythm", () => {
  assert.deepEqual(sum([{ days: 1, meals: [1, 3] }, { days: 1, meals: [1, 2], breakfast: 1 }]), { days: 2, meals: [2, 5], breakfast: 1 })
  for (const l of SPEECH) assert.equal(sentences({ days: 3, rested: [3, 1, 2], meals: [3, 8], coffee: [2, 1], last_coffee: [1, 900], moved: [1, 30], actions: [1, 1], supplements: 1 }, l).length, 6)
  const done = (...days: string[]) => days.map((d) => ({ habit_id: "h", completion_date: `2026-12-${d}` })), habit = [{ id: "h", title: "Read", status: "active" }]
  assert.deepEqual(leftAside(habit, done("10", "11", "12", "13"), "2026-12-18"), { name: "Read", days: 4 })
  // Once a week is not missed after four days.
  assert.equal(leftAside(habit, done("01", "08", "15"), "2026-12-19"), null)
  assert.equal(leftAside([{ ...habit[0], status: "paused" }], done("10", "11", "12"), "2026-12-18"), null)
  assert.equal(SCOPES.length, 4)
})
