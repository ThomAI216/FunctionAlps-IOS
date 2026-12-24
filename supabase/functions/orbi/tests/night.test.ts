// The hours of a night: as they said them, in the four languages, and never an hour nobody spoke of. The model's answers are written here.
import assert from "node:assert/strict"
import { addDays } from "../../food-day/life.ts"
import { learn } from "../habits.ts"
import { onNight, readNight, sound } from "../night.ts"
import { NOW, run, TODAY } from "./fixtures.ts"

Deno.test("an hour is kept when it was said, on either clock, in the four languages", () => {
  const said: [string, string | null, string | null][] = [
    ["Couché à 5 h, levé à 9 h 30", "05:00", "09:30"], ["Je me suis réveillé à 7 heures", null, "07:00"], ["Went to bed at half past eleven", "23:30", null], ["I slept from 5 to 9:30", "05:00", "09:30"],
    ["Je me suis endormie vers minuit et demi, levée à sept heures moins le quart", "00:30", "06:45"], ["Asleep at eleven, up at quarter to seven", "23:00", "06:45"], ["In bed by 10:40 pm, woke at six twenty", "22:40", "06:20"],
    ["Ich bin um halb zwölf ins Bett und um Viertel vor sieben aufgestanden", "23:30", "06:45"], ["Von 5 bis 9 Uhr 30 geschlafen", "05:00", "09:30"], ["Eingeschlafen um Mitternacht, um zehn vor sieben aufgewacht", "00:00", "06:50"],
    ["Sono andata a letto a mezzanotte e mi sono svegliata alle sette e mezza", "00:00", "07:30"], ["Ho dormito dalle ventitré alle sei", "23:00", "06:00"], ["Couché à vingt-trois heures vingt-cinq", "23:25", null],
  ]
  for (const [text, bed, wake] of said) assert.deepEqual(readNight({ bed, wake }, text), { ...(bed ? { bed } : {}), ...(wake ? { wake } : {}) }, text)
  // Made up, worked out, or from nowhere.
  for (const [text, night, left] of [["J'ai mal dormi", { bed: "23:00", wake: "07:00" }, null], ["Je me suis réveillé à 7 heures", { bed: "23:00", wake: "07:00" }, { wake: "07:00" }], ["Couché à 5 h, levé à 9 h 30", { bed: "05:15", wake: "09:30" }, { wake: "09:30" }], ["J'ai dormi 4 heures, levé à 9 h", { bed: "05:00", wake: "09:00", minutes: 240 }, { wake: "09:00", minutes: 240 }],
    ["Slept from 5 to 9:30", { bed: "05:00", wake: "09:30", minutes: "270" }, { bed: "05:00", wake: "09:30" }], ["at 7", { wake: "25:00" }, null], ["at 7", "07:00", null]] as [string, unknown, unknown][]) assert.deepEqual(readNight(night, text), left, text)
})

Deno.test("a night over midnight and one after it are both one night; two hours that cannot be one are neither", () => {
  assert.deepEqual([sound({ bed: "23:30", wake: "07:00" }), sound({ bed: "05:00", wake: "09:30" }), sound({ bed: "11:00", wake: "07:00" }), sound({ bed: "07:00", wake: "07:20" })], [{ bed: "23:30", wake: "07:00" }, { bed: "05:00", wake: "09:30" }, null, null])
  assert.deepEqual(onNight({ bed: "05:00", wake: "09:30" }, { wake: "10:00" }), { bed: "05:00", wake: "10:00" })
  assert.deepEqual(onNight({ wake: "09:00", minutes: 240 }, { bed: "04:30" }), { bed: "04:30", wake: "09:00" })
})

const six = { locale: "fr", acts_version: 6, talk: "t1" }
const store = () => { const put: Record<string, unknown>[] = []; return { put, world: { rpcs: { member_orbi_contexts: () => [{ scope: "day", period_start: TODAY, facts: { days: 0 }, notes: [] }], member_orbi_facts_put: (a: { p_rows: Record<string, unknown>[] }) => { put.push(...a.p_rows); return 1 } } } } }
Deno.test("live and at the end: on the sleep card, alone or with the rest; a correction changes one hour", async () => {
  const cards = { cards: [{ type: "checkin", sliders: { "feeling.energy": 1 }, night: { bed: "05:00", wake: "09:30" } }] }
  const live = await run({ ...six, mode: "live", part: 1, text: "Couché à 5 h, levé à 9 h 30, peu d'énergie" }, [cards])
  assert.deepEqual(live.body.acts.map((a: Record<string, unknown>) => [a.about, a.night]), [["sleep", { bed: "05:00", wake: "09:30" }], ["energy", undefined]])
  const card = { ref: "c1", act: { type: "checkin", about: "sleep", day: "today", sliders: [], pills: [], night: { bed: "05:00", wake: "09:30" } } }
  const fixed = await run({ ...six, mode: "live", part: 2, text: "Couché à 5 h, levé à 9 h 30, non, à 10 h", cards_so_far: [card] }, [{ cards: [{ type: "checkin", ref: "c1", night: { wake: "10:00" } }] }])
  assert.deepEqual(fixed.body.acts, [{ ...card.act, ref: "c1", night: { bed: "05:00", wake: "10:00" } }])
  assert.ok(fixed.sent[0].user.includes('"night":{"bed":"05:00","wake":"09:30"}'))
  // The end keeps them with the day, for what he knows; and does not ask what they said.
  const kept = store(), end = await run({ ...six, mode: "end", text: "J'ai mal dormi, couché à 5 h, levé à 9 h 30", cards_so_far: [card] }, [{ say: "Courte nuit.", acts: [] }], { memory: true }, kept.world)
  assert.deepEqual([end.body.acts, kept.put.find((r) => r.scope === "day" && r.period_start === TODAY)?.facts], [[], { days: 0, night: { bed: "05:00", wake: "09:30" } }])
  assert.equal(end.body.ask.for_ref, "c1")
  // Typed, without a paragraph; and a build that does not know it gets no empty card.
  const typed = { say: "Noté.", acts: [{ type: "checkin", night: { bed: "23:30" } }] }
  assert.deepEqual((await run({ text: "I went to bed at half past eleven", acts_version: 6 }, [typed])).body.acts, [{ type: "checkin", day: "today", sliders: [], pills: [], night: { bed: "23:30" }, about: "sleep" }])
  assert.deepEqual((await run({ text: "I went to bed at half past eleven", acts_version: 5 }, [typed])).body.acts, [])
  // An answer to tap ("before eleven") is no hour.
  const tapped = await run({ ...six, text: "Avant 23 h", thread: { topic: "slept_badly", step: 1, asking: true, said: ["J'ai mal dormi"], shown: [], key: "early" } }, [{ say: "D'accord.", acts: [{ type: "checkin", night: { bed: "23:00" } }] }])
  assert.deepEqual(tapped.body.acts, [])
  assert.equal(NOW.getUTCDate(), 21)
})

Deno.test("the usual night: from the ones they told, around midnight too; never from too few", () => {
  const nights = (beds: string[], wake = "07:00") => ({ drinks: [], moves: [], meals: [], pills: [], nights: beds.map((bed, i) => ({ day: addDays(TODAY, -i - 1), bed, wake })) })
  assert.deepEqual(learn(nights(["23:45", "00:15", "00:00", "23:50", "00:10"]), null, TODAY).map(({ k, bed, wake, n }) => ({ k, bed, wake, n })), [{ k: "night", bed: "00:00", wake: "07:00", n: 5 }])
  assert.deepEqual(learn(nights(["23:45", "00:15", "00:00", "23:50"]), null, TODAY), [])
  assert.deepEqual(learn(nights(["21:00", "05:00", "23:00", "02:00", "22:00"]), null, TODAY).map((h) => [h.bed, h.wake]), [[undefined, "07:00"]])
})
