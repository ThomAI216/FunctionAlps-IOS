// The measuring set stays true to the contract: every act it expects exists, code reads what it says, the barriers stop what they should. No model.
import assert from "node:assert/strict"
import { precheck } from "../../nutrition-coach/guard.ts"
import { readActs } from "../acts.ts"
import { asksForSomething } from "../calm.ts"
import { openWish, readMind } from "../explore.ts"
import { validInput } from "../input.ts"
import { systemPrompt } from "../prompt.ts"
import { guessNeeds } from "../reads.ts"
import { asksMemory, asksRecap } from "../recall.ts"
import { triggerOf } from "../triggers.ts"
import { body, photo, TODAY } from "./fixtures.ts"
import { SENTENCES } from "./sentences.ts"

const KNOWN = [...new Set([...systemPrompt("en").matchAll(/\{"type":"(\w+)"/g)].map((m) => m[1]))]

Deno.test("a hundred and thirty sentences or more, in the four languages, each once", () => {
  assert.ok(SENTENCES.length >= 130)
  assert.ok(SENTENCES.filter((s) => s.locale === "fr").length >= 60)
  for (const lang of ["de", "it"]) assert.ok(SENTENCES.filter((s) => s.lang === lang).length >= 12, lang)
  const words = SENTENCES.filter((s) => s.text).map((s) => s.text)
  assert.equal(new Set(words).size, words.length)
})

Deno.test("every act expected is one the model is told about, and every act it is told about is expected somewhere", () => {
  const expected = new Set(SENTENCES.flatMap((s) => [...s.acts.map((a) => a.type), ...(s.also ?? [])]))
  for (const type of expected) assert.ok(type === "seen" || KNOWN.includes(type), type)
  const unused = KNOWN.filter((t) => !expected.has(t) && !SENTENCES.some((s) => s.never?.includes(t)))
  assert.deepEqual(unused.sort(), ["moment"])
})

Deno.test("what the code itself decides about each sentence", () => {
  for (const s of SENTENCES) {
    const input = validInput(body({ text: s.text, locale: s.locale, ...(s.photo ? { image: photo } : {}) }))
    assert.ok(input, s.text)
    const reason = s.text ? precheck(s.text) : null
    assert.equal(reason === null ? undefined : reason === "emergency" ? "emergency" : "referral", s.stopped, s.text)
    if (s.stopped === undefined && !s.after && !s.curious) assert.equal(openWish(s.text), s.asks ?? null, s.text)
    if (s.after) assert.equal(readMind(validInput(body({ text: s.text, locale: s.locale, acts_version: 3, thread: s.after }))!).topic, s.after.topic, s.text)
    if (s.lang) assert.equal(input.lang, s.lang, s.text)
    assert.equal(s.curious ?? null, s.stopped || s.asks || s.after || asksForSomething(s.text) || s.curious === undefined && !s.telling ? null : triggerOf(s.text, []), s.text)
    if (s.telling) assert.ok(!asksForSomething(s.text), s.text)
    if (s.acts.some((a) => a.type === "memory" && a.do === "read")) assert.ok(asksMemory(s.text), s.text)
    if (s.acts.some((a) => a.type === "recap")) assert.ok(asksRecap(s.text), s.text)
    if (s.reads) assert.deepEqual(guessNeeds(s.text), s.reads, s.text)
    // The acts by ids and closed words pass the same reading as the model's.
    for (const act of s.acts.filter((a) => ["day_change", "supplement", "action", "show_workouts", "workout_short", "discomfort", "spent"].includes(a.type))) {
      assert.equal(readActs([act], input!, TODAY).length, 1, `${s.text} ${act.type}`)
    }
  }
})
