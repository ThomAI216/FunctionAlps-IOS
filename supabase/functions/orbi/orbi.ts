// orbi — whatever the member says or shows, anywhere in the app → the list of things to do, one card each. Contract: docs/orbi.md.
//
// The model only sorts, chooses and words. It picks from a CLOSED list of acts and asks for a CLOSED list of reads; code reads for it, as the member, checks
// every value and drops what the phone did not offer (a drink, an action, a supplement, a check-in answer). Nothing is written here: the phone does each act
// through its own services, as the member, with an Undo or after a yes. The one exception is what he knows of them (contexts.ts), kept in their own rows. There is no act for a dose, a treatment, a diagnosis, the practitioner's plan or a deletion.
// Words that need a person (emergency, self-harm, eating disorder) get the fixed answer, before any model. A request for a diagnosis, a
// treatment, a dose or a lab reading gets the fixed referral instead of a sentence of the model's, whatever else was said.
// CLOSED IN: the model has no tool, no database and no address to call. It sees this member's own lists and reads and nothing else, so there is
// nobody else's data to give away, and an instruction hidden in the words, a recipe or a photo can at most pick a wrong item of a list (FAILS SAFE).
import { orbiOpen } from "../_shared/orbi-anthropic.ts"
import { type AiOptions, askModel, memberMayUseAi, passGates } from "../food-day/ai.ts"
import type { Result } from "../food-day/day.ts"
import { localNow, safeTimeZone } from "../food-day/life.ts"
import { type Db, must } from "../food-day/member.ts"
import { fixedAnswer, precheck } from "../nutrition-coach/guard.ts"
import { forBuild, NOT_UNDER_A_REFERRAL, readActs } from "./acts.ts"
import { type Around, coachActions, coachAsk, coachText, coachThread, goalOf, later, move, opening, pushes, SAYS, situation, type Thread, wantsElse } from "./coach.ts"
import { asksForSomething, isEnough, isOffer, oneOffer, paceOf, quiet, shortSay } from "./calm.ts"
import { Knowledge, knownPackage, shownNotes } from "./contexts.ts"
import { asUsual, holds } from "./habits.ts"
import { fillActs, type Picked, shoppingAct } from "./fill.ts"
import { type Act, type Ask, type Card, type Input, isObject, LIMITS, type Raw, validInput } from "./input.ts"
import { type Mind, mindText, readAsk, readMind, type Shaped, shape } from "./explore.ts"
import { inside, sendsAway } from "./inside.ts"
import { askFrom, type Food, pickRecipes, recipesText, seenFoods } from "./kitchen.ts"
import { bySubject, goneOf, onCard, runLive, standing, toldText } from "./live.ts"
import { missingAsk, toldLog } from "./logbook.ts"
import { type Look, lookingWords, lookText, MOST_ROUNDS, readLooks } from "./look.ts"
import type { Night } from "./night.ts"
import { type Note, readNotes } from "./notes.ts"
import { checkImage, look, readMenu, seenAct, seenWords } from "./photo.ts"
import { SIMPLER, stableParts, systemPrompt, userMessage } from "./prompt.ts"
import { factsText, guessNeeds, type Need, Reads, validNeeds } from "./reads.ts"
import { asksMemory, asksRecap, memoryAct, recapAct } from "./recall.ts"
import { invents, readAnswer, readSay, WORDS } from "./say.ts"
import { fixedFollowUp, followUp, isTrigger, knownOf, MOST_FOLLOW_UPS, SKIP, type Trigger, triggerOf, triggerText } from "./triggers.ts"

export { AREAS, LIMITS, PAGES, PHOTOS, TIPS, validInput } from "./input.ts"
export { readActs } from "./acts.ts"
export { readSay } from "./say.ts"

/** For one message: the first call, then at most two more, each after a reading or for a simpler answer. */
export const MAX_CALLS = 3
/** The phone gives up after 30 s. */
const TOTAL_MS = 26_000
/** Less than this left: no further call. */
const CALL_NEEDS_MS = 8_000

/** `kitchen`: the accepted text names the kitchen, so the model may see it (mayShowKitchen). `counted: false` = an account without a daily count. `memory`: he may keep what he learns of them (mayRemember). */
export type OrbiOptions = AiOptions & { counted?: boolean; kitchen?: boolean; memory?: boolean; /** He is their coach (coach.ts), and may open with how they said they felt. */ coach?: boolean; signals?: boolean }
type Turn = { say: string | null; ask: Ask | null; acts: Act[]; looked: Need[]; topic: string | null; remembered: Note[]; gone: string[] }

const reply = (body: Partial<Record<"say" | "ask" | "acts" | "fixed" | "referral" | "looked" | "topic" | "remembered" | "mode" | "talk" | "gone" | "coach" | "later", unknown>>): Result =>
  ({ status: 200, body: { say: null, ask: null, acts: [], fixed: null, referral: false, topic: null, ...body } })
const refused = (status: number, error: string): Result => ({ status, body: { error } })

/** One more call against the member's day. False = the day is used up. */
async function mayCall(db: Db, options: OrbiOptions): Promise<boolean> {
  return options.counted === false || (await must(db.rpc("member_ai_take", { p_feature: "orbi" }))) === true
}

/** The first call of a message. The gates of the member were passed before. */
async function counted(db: Db, input: Input, options: OrbiOptions): Promise<boolean> {
  return options.counted === false || (await passGates(db, Array.isArray(input.look) && input.look.length > 0 ? "orbi_look" : "orbi", input.locale, () => null, () => true)).refusal === null
}

/** The words → what to do. At most MAX_CALLS calls, the reads between them. A Result = no answer. */
async function think(input: Input, reads: Reads, seen: Food[], options: OrbiOptions, until: number, medical: boolean, known: Knowledge | null, coached: { text: string; answers: boolean } | null = null): Promise<Turn | Result> {
  const shown = options.kitchen === true, looked = new Set<Need>()
  const left = () => until - Date.now(), read = readMind(input), evening = knownOf(known?.before()), notes = known ? shownNotes(known) : []
  // Something he may be curious about (triggers.ts): a question of his under way, or what they just told without asking for anything.
  const asks = asksForSomething(input.text), under = input.talks && !asks && input.thread?.asking && isTrigger(input.thread.topic) ? { trigger: input.thread.topic as Trigger, step: input.thread.step } : null
  const curious = (acts: Act[], over = false): Trigger | null => {
    if (medical || asks || under || coached?.answers || !input.talks || read.step > 0 || read.wants !== null || read.pick || read.more) return null
    const found = triggerOf(input.text, acts, over ? known?.missed ?? null : null)
    return found && !input.asked.includes(found) ? found : null
  }
  const heard = curious([]), mind: Mind = heard || under || coached?.answers ? { ...read, topic: null } : read
  const about = medical ? "" : [coached?.text ?? "", mindText(mind, input), heard ? triggerText(heard, 0, evening) : under ? triggerText(under.trigger, under.step, evening) : ""].filter(Boolean).join("\n")
  const memory = known ? knownPackage(known) : "", stable = stableParts(input, memory), told = input.mode === "end" && input.cards.length > 0 ? toldText(input.cards) : ""
  // Looked up on the round before (look.ts): read again here, as the member. A build that cannot show it gets it done in one go.
  const looks: Look[] = medical ? [] : readLooks(input.look, reads.now.date)
  let rounds = Math.max(0, ...looks.map((l) => l.round))
  let picked: Picked | null = null, note: string | undefined, kept: Raw | null = null
  // A question for the practitioner gets no answer here: nothing is read for it.
  let wanted = medical ? [] : [...new Set([...guessNeeds(input.text), ...(mind.topic && mind.step === 0 ? ["day" as const, "checkins" as const] : [])])]
  if (seen.length > 0 && !medical && !wanted.includes("recipes")) wanted = [...wanted, "recipes"]
  let facts = seen.length === 0 ? "" : shown ? `SEEN ON A PHOTO OF THEIR KITCHEN: ${seen.map((f) => f.name).join(", ")}` : "A PHOTO OF THEIR KITCHEN was read by the app. The cards use its foods; you were not shown them."

  if (looks.length > 0) facts = [facts, await lookText(looks, reads, known)].filter(Boolean).join("\n\n")

  for (let call = 1; ; call++) {
    const fresh = wanted.filter((n) => !looked.has(n))
    if (fresh.length > 0) {
      const [text, kitchen] = await Promise.all([factsText(fresh, reads, shown), fresh.includes("recipes") ? pickRecipes(askFrom(input.text, reads.now, seen), reads) : null])
      const recipes = fresh.includes("recipes") ? recipesText(kitchen, shown) : ""
      if (kitchen) picked = { kitchen, facts: recipes }
      facts = [facts, text, recipes].filter(Boolean).join("\n\n")
      fresh.forEach((n) => looked.add(n))
    }
    const last = call === MAX_CALLS || left() < CALL_NEEDS_MS * 2
    const answer = await askModel({ name: "orbi", system: systemPrompt(input.lang), stable, user: userMessage(input, reads.now, facts, { last, note, about, told, remembers: known !== null && !medical && !coached?.answers, looks: !medical && !last && rounds < MOST_ROUNDS }), maxTokens: 1800 }, { ...options, budgetMs: Math.max(1_000, left()) })
    if (answer.kind !== "json" || !isObject(answer.value)) {
      // The acts of an earlier call stand; only the answer they were asked again for is missing.
      if (kept) return finish(kept, null)
      return answer.kind === "failed" ? refused(503, "unavailable") : refused(422, "unreadable")
    }
    const value: Raw = kept ? { ...kept, acts: withAnswer(kept, answer.value) } : answer.value
    const again = left() >= CALL_NEEDS_MS && call < MAX_CALLS && !medical
    const further = kept || medical || rounds >= MOST_ROUNDS ? [] : readLooks(value.look, reads.now.date, rounds + 1)
    if (further.length > 0) {
      looks.push(...further)
      rounds++
      if (input.waits) return { status: 200, body: { looking: { text: lookingWords(looks, input.lang), look: looks } } }
      if (again && await mayCall(reads.db, options)) {
        facts = [facts, await lookText(further, reads, known)].filter(Boolean).join("\n\n")
        continue
      }
      if (rawActs(value).length === 0 && !value.say) return refused(503, "unavailable")
    }
    const needs = kept || medical ? [] : validNeeds(value.needs).filter((n) => !looked.has(n))
    if (needs.length > 0) {
      const may = again && await mayCall(reads.db, options)
      if (may) {
        wanted = needs
        continue
      }
      // Nothing but the question itself: the day is used up, or the time is. Recipes already picked are shown all the same.
      if (rawActs(value).length === 0 && picked) value.acts = [{ type: "kitchen" }]
      else if (rawActs(value).length === 0 && !value.say) return again ? refused(429, "daily_limit") : refused(503, "unavailable")
    }
    const words = answerWords(value), spoken = words === null ? null : readAnswer(words, given(), LIMITS.answer)
    // Refused: asked once more in simpler words, before anything fixed is said.
    if (words !== null && spoken === null && !kept && again && await mayCall(reads.db, options)) {
      kept = value
      note = SIMPLER
      continue
    }
    return finish(value, spoken)
  }

  /** What a sentence may take its hours and amounts from: what was read, what was said, and the clock. */
  function given(): string {
    const { minute } = reads.now
    return [facts, memory, told, input.text, ...input.history.map((t) => t.text), `${Math.floor(minute / 60)}:${String(minute % 60).padStart(2, "0")}`].join("\n")
  }
  async function finish(value: Raw, spoken: string | null): Promise<Turn | Result> {
    const asked0 = [...rawActs(value), ...(asksMemory(input.text) && !medical ? [{ type: "memory", do: "read" }] : []), ...(asksRecap(input.text) ? [{ type: "recap" }] : [])]
    // What they said over the cards made while they talked; a habit fills what they left open.
    const gone = input.mode === "end" ? goneOf(value.gone, input.cards) : [], cards = input.mode === "end" ? input.cards.filter((c) => !gone.includes(c.ref)) : []
    const heardAs = { ...input, recent: [...input.recent, ...cards.map((c) => ({ ref: c.ref, type: c.act.type, about: "" }))] }
    const told = readActs(inside(asked0 as Act[], input, reads.now), heardAs, reads.now.date, reads.now.minute).map((a) => asUsual(a, known?.habits ?? [], input, reads.now.minute)).filter(holds)
      .flatMap((a) => (input.waits ? bySubject(a) : [a])).map((a) => { const card = cards.find((c) => c.ref === a.ref) ?? (a.ref ? undefined : standing(a, cards)); return card ? onCard(card, a) : a }).filter((a) => !medical || !NOT_UNDER_A_REFERRAL.includes(a.type))
    // While they tell, he writes it down and offers nothing; an offer nobody asked for is one (calm.ts).
    const pace = input.mode === "end" && cards.length + told.length > 0 ? { telling: !asks, over: true } : paceOf(input.text, told), free = mind.topic !== null || mind.wants !== null || mind.more || mind.pick || asks
    const all = medical || free && !pace.telling ? told : oneOffer(quiet(told, pace))
    // A question or one thing, never both and never a pile (explore.ts). An ache keeps its own form, a referral its own sentence.
    const own = medical || all.some((a) => a.type === "discomfort")
    const shaped = own ? { acts: all, ask: null, topic: null, unsaid: false } : wonder(all, value.ask, pace, cards.map((c) => c.act)) ?? calmly(shape(all, value.ask, mind, input), pace, isObject(value.ask) && cards.some((c) => c.ref === (value.ask as Raw).for))
    const asked = shaped.acts.flatMap((a) => (a.type === "play" ? [{ ...a, start: mind.topic === null && mind.wants !== null }] : [a])).flatMap((a) => (input.talks ? [a] : withoutPlay(a, input)))
    const unsaid = asked.some((a) => a.type === "answer") && spoken === null
    const whole = asked.flatMap((a) => (a.type !== "answer" ? [a] : spoken ? [{ ...a, words: spoken }] : []))
    // The workouts told on the way: now with the library, the last times and what is missing.
    const onTheWay = (a: Act) => a.type === "workout_log" && cards.some((c) => c.ref === a.ref)
    const logs = medical ? [] : [...whole.filter(onTheWay), ...cards.map((c) => c.act).filter((a) => a.type === "workout_log" && !whole.some((w) => w.ref === a.ref))]
    const [{ acts: filled, sayInstead }, looked2] = await Promise.all([fillActs(whole.filter((a) => a.type !== "recap" && !onTheWay(a)).flatMap((a) => forBuild(a, input)), input, reads, picked, seen, known), Promise.all(logs.map((a) => toldLog(a, input, reads)))])
    const done = [...filled, ...looked2.filter((a): a is Act => a !== null)]
    const recap = medical || own ? null : recapAct(input, input.mode === "end" ? whole.filter((a) => a.type === "recap") : whole, { ...pace, over: isEnough(input.text) }), acts = recap ? [...done, recap] : done
    const fixed = sayInstead ?? (asksRecap(input.text) && !recap && !medical && input.knows ? WORDS.nothingNoted[input.lang] : null) ?? (unsaid ? WORDS.unsaid[input.lang] : null)
    const whole0 = readSay(value.say, LIMITS.say), first = whole0 && pushes(whole0) ? null : whole0, said = [medical || asks ? first : shortSay(first, pace), input.newer ? null : spoken].filter(Boolean).join(" ")
    const say = fixed ?? (said && !invents(said, given()) && (!sendsAway(said) || acts.some((a) => a.type === "open")) && !shaped.unsaid ? said : shaped.unsaid && !shaped.ask && acts.length > 0 ? WORDS.one[input.lang] : null)
    const log = acts.find((a) => a.type === "workout_log"), missing = log ? missingAsk(cards.some((c) => c.ref === log.ref) ? { ...log, ref: undefined } : log, input) : null
    const question0 = fixed ? null : isTrigger(shaped.topic) ? shaped.ask : missing ?? effortChoices(shaped.ask, [...acts, ...cards.map((c) => c.act)], input), question = question0 && pushes(question0.text) ? null : question0
    const ask = question && input.waits ? placed(question, isTrigger(shaped.topic) ? TOUCHES[shaped.topic] : question === missing ? (a) => a === log : null, isObject(value.ask) ? value.ask.for : null, acts, cards) : question
    const remembered = known && !medical && !own && !coached?.answers ? await known.keep(readNotes(value.remember, input, reads.now.date, notes)) : []
    const slept = nightIn([...acts, ...cards.map((c) => c.act)])
    if (known && slept) await known.tellNight(slept, reads.now.date)
    // Not a word and nothing to do: the phone asks them to say it another way.
    if (!medical && !coached?.answers && say === null && ask === null && acts.length === 0 && input.cards.length === 0) return refused(422, "unreadable")
    return { say, ask, acts, looked: [...looked], topic: ask || acts.length > 0 ? shaped.topic : null, remembered, gone }
  }
  /** His question about what they told, the model's or the fixed one, and nothing offered beside it. Null = there is nothing to wonder about. */
  function wonder(acts: Act[], raw: unknown, pace: { over: boolean }, before: Act[]): Shaped | null {
    const trigger = under?.trigger ?? heard ?? curious([...acts, ...before], pace.over), step = under?.step ?? 0
    if (!trigger) return null
    const own = step < MOST_FOLLOW_UPS ? readAsk(raw, { ...mind, topic: null }, input) : null
    const again = own && input.history.some((h) => h.role === "orbi" && h.text.includes(own.text)), choices = own?.choices.filter((c) => c.key !== SKIP) ?? []
    const ask = own && !again && choices.length >= 2 ? followUp(own.text, choices, step + 1, input.lang) : under ? null : fixedFollowUp(trigger, 1, { ...evening, bed: nightIn([...acts, ...before])?.bed ?? evening.bed }, input, known?.missed ?? "")
    // Answered, or they went on: he leaves it there.
    if (!ask) return under ? { ask: null, acts, topic: null, unsaid: false } : null
    return { ask, acts: acts.filter((a) => !isOffer(a)), topic: trigger, unsaid: false }
  }
}
/** The hours of last night, when they told them. */
const nightIn = (acts: Act[]) => acts.find((a) => a.type === "checkin" && a.night && a.day !== "yesterday")?.night as Night | undefined
/** The card a question about their day belongs to. */
const TOUCHES: Record<Trigger, ((a: Act) => boolean) | null> = {
  slept_badly: (a) => a.type === "checkin" && a.about === "sleep", stressed: (a) => a.type === "checkin" && a.about === "stress", tired: (a) => a.type === "checkin" && a.about === "energy", low_mood: (a) => a.type === "checkin" && a.about === "mood",
  hard_workout: (a) => a.type === "workout" || a.type === "workout_log", skipped_meal: null, action_missed: null,
}
/** The question on its card, or just below it: by the card's ref, or by its place among the new acts. */
function placed(ask: Ask, on: ((a: Act) => boolean) | null, named: unknown, acts: Act[], cards: Card[]): Ask {
  if (typeof named === "string" && cards.some((c) => c.ref === named)) return { ...ask, for_ref: named }
  const at = on ? acts.findIndex(on) : -1, ref = (at >= 0 ? acts[at].ref : undefined) ?? (on ? cards.find((c) => on(c.act))?.ref : undefined)
  return ref ? { ...ask, for_ref: ref } : at >= 0 ? { ...ask, for_act: at } : ask
}
/** Somebody who tells gets no question that helps nothing they told: only one that completes a workout or belongs to a card. */
function calmly(shaped: Shaped, pace: { telling: boolean }, onCard: boolean): Shaped {
  const useful = onCard || shaped.topic !== null || shaped.acts.some((a) => a.type === "workout" && !a.effort || a.type === "workout_log")
  return pace.telling && !useful ? { ...shaped, ask: null } : shaped
}
/** A build that cannot play inside: the nearest card it has. */
function withoutPlay(a: Act, input: Input): Act[] {
  if (a.type !== "play") return [a]
  if (a.kind === "workout") return [{ type: "show_workouts", ids: [a.id] }]
  if (a.kind === "article") return [{ type: "show_articles", ids: [a.id] }]
  const card = String(a.id).split("#")[0]
  return input.bank.some((b) => b.id === card) ? [{ type: "suggest_actions", ids: [card] }] : []
}
/** "How hard was it?" after a workout: the three answers, when the model gave none. */
function effortChoices(ask: Ask | null, acts: Act[], input: Input): Ask | null {
  if (!ask || ask.choices.length > 0 || !acts.some((a) => a.type === "workout" && !a.effort)) return ask
  const [easy, medium, hard] = { fr: ["Facile", "Moyen", "Dur"], en: ["Easy", "Medium", "Hard"], de: ["Leicht", "Mittel", "Hart"], it: ["Facile", "Medio", "Duro"] }[input.lang]
  return { ...ask, choices: [{ key: "easy", label: easy }, { key: "medium", label: medium }, { key: "hard", label: hard }] }
}
const rawActs = (value: Raw): Raw[] => (Array.isArray(value.acts) ? value.acts.filter(isObject) : [])
function answerWords(value: Raw): string | null {
  const act = rawActs(value).find((a) => a.type === "answer")
  return act ? String(act.words ?? "") : null
}
/** The first acts with the second try's answer in the place of the refused one. */
function withAnswer(first: Raw, second: Raw): Raw[] {
  const better = rawActs(second).find((a) => a.type === "answer")
  return rawActs(first).map((a) => (a.type === "answer" && better ? { ...a, words: better.words } : a))
}

export async function runOrbi(raw: unknown, db: Db, options: OrbiOptions = {}): Promise<Result> {
  const input = validInput(raw), result = await turn(input, db, options)
  return input && result.status === 200 ? { ...result, body: { ...(result.body as Raw), language: input.lang } } : result
}
async function turn(input: Input | null, db: Db, options: OrbiOptions): Promise<Result> {
  if (!options.claude) return orbiOpen() ? refused(403, "choice_required") : refused(503, "unavailable")
  if (input?.mode === "live") {
    const at = options.now ?? new Date(), timeZone = safeTimeZone(input.timeZone)
    return await runLive(input, db, new Reads(db, localNow(at, timeZone), at, timeZone, input.locale), options)
  }
  if (!input) return refused(400, "bad_request")
  const until = Date.now() + (options.budgetMs ?? TOTAL_MS)
  // The words that need a person are answered even when the day's count is reached.
  const reason = input.text ? precheck(input.text) : null
  const stop = await memberMayUseAi(db, input.locale)
  if (stop) return stop
  if (reason === "emergency" || reason === "self_harm" || reason === "eating_disorder") {
    const fixed = fixedAnswer(reason, input.lang)
    return reply({ fixed: { kind: fixed.kind, answer: fixed.answer } })
  }
  const at = options.now ?? new Date(), timeZone = safeTimeZone(input.timeZone)
  const reads = new Reads(db, localNow(at, timeZone), at, timeZone, input.locale)

  if (input.known) {
    const known = options.memory ? await Knowledge.load(reads) : null
    if (known?.due) await known.refresh()
    const { act, say } = memoryAct({ type: "memory", do: "read" }, input, known)
    return reply({ say, acts: act ? [act] : [] })
  }
  const coaching = options.coach && input.thread?.asking ? coachThread(input.thread.topic) : null
  if (input.mode === "coach") {
    if (!options.coach) return reply({ mode: "coach", coach: null })
    const known = options.memory ? await Knowledge.load(reads) : null
    if (known?.due) await known.refresh()
    const now = await situation(reads, known, input.lang, coachAsk(input.coach), options.signals === true)
    return reply({ mode: "coach", coach: opening(now), later: later(now) })
  }
  // An answer tapped: worked out by code, no model, nothing counted.
  if (coaching && input.thread?.key && input.thread.key !== SKIP && !reason) return await coached(coaching, input.thread.key, input, reads, options)
  // "Never mind": nothing to think about.
  if (input.thread?.key === SKIP && (coaching || isTrigger(input.thread.topic))) return reply({ say: WORDS.skipped[input.lang] })
  // A list changed by touch is worked out again: no model, so nothing is counted.
  if (input.recount) {
    const act = readActs([{ type: "shopping", do: "make", ref: input.proposal?.ref }], input, reads.now.date, reads.now.minute)[0]
    if (!input.proposal || !act) return refused(400, "bad_request")
    const { acts, say } = await shoppingAct(act, input, reads)
    return reply({ say, acts })
  }
  if (input.image !== null) {
    const photo = checkImage(input.image)
    if ("status" in photo) return refused(photo.status, photo.status === 413 ? "too_large" : "bad_request")
    // Counted as a menu (its own daily limit), by its own gate.
    if (input.photoOf === "menu") return await readMenu(photo.image, input.locale, input.lang, input.timeZone, db, options)
    if (!(await counted(db, input, options))) return refused(429, "daily_limit")
    // Nobody has said yet that it is a meal or a menu: see photo.ts for where it goes. The words that came with it wait on the phone for the member's yes.
    const seen = await look(photo.image, { ...options, claude: options.kitchen === true, budgetMs: until - Date.now() })
    if (seen === null) return refused(503, "unavailable")
    return reply({ say: reason ? fixedAnswer(reason, input.lang).answer : seenWords(seen, input.lang), acts: [seenAct(seen)], referral: reason !== null })
  }
  if (!(await counted(db, input, options))) return refused(429, "daily_limit")

  const [foods, known] = await Promise.all([seenFoods(input.seen, reads), options.memory ? Knowledge.load(reads) : null])
  const actions = options.coach && !reason ? await coachActions(reads).catch(() => []) : [], goal = goalOf(known)
  const asking = coaching ? input.history.findLast((h) => h.role === "orbi")?.text ?? "" : null
  // Counted anew the first time each day: before the answer when there is nothing yet, else beside it.
  const counting = known?.due ? known.refresh().catch(() => console.error("[orbi] not counted")) : null
  if (known?.empty) await counting
  const thought = await think(input, reads, foods, options, until, reason !== null, known, options.coach && !reason ? { text: coachText(goal, actions, asking), answers: coaching !== null } : null)
  await counting
  // His question does not depend on the model: an answer to it is taken in all the same.
  if ("status" in thought && !(coaching && !reason && !wantsElse(input.text))) return thought
  const done: Turn = "status" in thought ? { say: null, ask: null, acts: [], looked: [], topic: null, remembered: [], gone: [] } : thought
  // Their own words to his question: the next one is the coach's, not the model's. They told their day or wanted something instead: that comes first, and his question is dropped.
  if (coaching && !reason && !wantsElse(input.text) && input.cards.length === 0 && done.acts.every(isOffer)) {
    const next = move(coaching, input.thread!.step, null, { input, date: reads.now.date, goal, actions })
    if (known && next.keep.length > 0) done.remembered.push(...await known.keep(next.keep))
    const own = next.say === SAYS.unkept[input.lang] || next.acts.length > 0 ? null : done.say
    Object.assign(done, { say: own ?? next.say ?? WORDS.skipped[input.lang], ask: next.ask, topic: next.topic, acts: next.acts })
  }
  const { acts } = done
  // Asked for what only a practitioner may answer: what they DID is still written down, the sentence is the fixed one, and no answer follows.
  if (reason) return reply({ say: fixedAnswer(reason, input.lang).answer, acts, referral: true, looked: done.looked, ...(input.mode === "end" ? { mode: "end", talk: input.talk, gone: done.gone } : {}) })
  // The app's script asks its own questions about an ache.
  const aches = acts.some((a) => a.type === "discomfort")
  return reply({ say: done.say, ask: aches || !done.ask ? null : input.talks ? done.ask : done.ask.text, acts, looked: done.looked, topic: done.topic, ...(input.mode === "end" ? { mode: "end", talk: input.talk, gone: done.gone } : {}), ...(done.remembered.length > 0 ? { remembered: done.remembered } : {}) })
}

/** A tap on one of his own answers. */
async function coached(thread: Thread, key: string, input: Input, reads: Reads, options: OrbiOptions): Promise<Result> {
  const [known, actions] = await Promise.all([options.memory ? Knowledge.load(reads) : null, coachActions(reads).catch(() => [])])
  const at: Around = { input, date: reads.now.date, goal: goalOf(known), actions }, next = move(thread, input.thread!.step, key, at)
  const remembered = known && next.keep.length > 0 ? await known.keep(next.keep) : []
  return reply({ say: next.say ?? (next.ask || next.acts.length > 0 ? null : WORDS.skipped[input.lang]), ask: next.ask, topic: next.topic, acts: next.acts, ...(remembered.length > 0 ? { remembered } : {}) })
}
