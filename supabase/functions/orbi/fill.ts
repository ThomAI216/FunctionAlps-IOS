// orbi — the asks of the model completed by code, from the member's own data. The model named what it wants; what is on the card is found here.
import { LIMITS, type Act, type Input, isObject, type Raw } from "./input.ts"
import { askFrom, type Food, isList, type Kitchen, mealOf, names, pickRecipes } from "./kitchen.ts"
import { label, type Reads, rows, uuid } from "./reads.ts"
import { liveList } from "./list.ts"
import type { Knowledge } from "./contexts.ts"
import { historyAct, workoutLogAct } from "./logbook.ts"
import { memoryAct, memorySay } from "./recall.ts"
import { invents, leftWords, readSay, WORDS } from "./say.ts"
import { makeList, ownLines, proposal, type ShopAsk, type Wanted } from "./shopping.ts"
import { shortSession } from "./workout.ts"

/** What was picked before the model was asked, and what it could read of it. */
export type Picked = { kitchen: Kitchen; facts: string }

/** `sayInstead`: the act came to nothing, so the model's sentence about it would be wrong. */
export type Filled = { acts: Act[]; sayInstead: string | null }

async function kitchenAct(act: Act, input: Input, reads: Reads, picked: Picked | null, seen: Food[]): Promise<Act | null> {
  const guess = askFrom(input.text, reads.now), have = [...seen, ...(act.have as Food[] ?? [])]
  const ask = {
    slot: (act.slot as typeof guess.slot | undefined) ?? guess.slot, date: (act.date as string | undefined) ?? guess.date,
    maxMinutes: (act.max_minutes as number | undefined) ?? guess.maxMinutes, people: (act.people as number | undefined) ?? guess.people, query: (act.query as string | undefined) ?? null, have,
  }
  // Nothing new in what it asks: the ones already picked, in the order the model chose. Only words about these may be its own.
  const same = picked !== null && picked.kitchen.slot === ask.slot && picked.kitchen.date === ask.date && !act.query && (act.have as Food[] ?? []).length === 0 && (act.max_minutes === undefined || act.max_minutes === guess.maxMinutes)
  const kitchen = same ? picked.kitchen : await pickRecipes(ask, reads)
  if (!kitchen) return null
  let recipes = kitchen.recipes
  if (same) {
    const ids = act.ids as string[] ?? [], chosen = ids.flatMap((id) => recipes.find((r) => r.id === id) ?? []), why = isObject(act.why) ? act.why : {}
    recipes = (chosen.length > 0 ? chosen : recipes).map((r) => {
      const said = readSay(why[r.id], LIMITS.why)
      return said && !invents(said, picked.facts) && !unknownNumber(said, picked.facts) ? { ...r, why: said } : r
    })
  }
  return { type: "kitchen", slot: kitchen.slot, date: kitchen.date, ...((ask.people ?? kitchen.portions) ? { portions: ask.people ?? kitchen.portions } : {}), ...(kitchen.budget ? { budget: kitchen.budget } : {}), recipes }
}
/** On a recipe's line every number is a fact: "4 of the 7 ingredients", "ready in 25 minutes". */
const unknownNumber = (text: string, facts: string) => { const known = new Set(facts.match(/\d+/g) ?? []); return (text.match(/\d+/g) ?? []).some((n) => !known.has(n)) }

/** What is finished, found among what they really have. A name that fits nothing, or two things, is left alone. */
async function pantryAct(act: Act, reads: Reads): Promise<Act | null> {
  const wanted = act.remove as Food[] ?? [], add = act.add as Raw[] ?? []
  const pantry = wanted.length > 0 ? await reads.pantry() : null
  const items = isObject(pantry) ? rows(pantry.items) : []
  const remove = wanted.flatMap((food) => {
    const fits = (name: string) => name !== "" && (names(food.en, name) || names(food.name, name))
    const found = items.filter((i) => fits(label(i.name)) || fits(label(i.name_fr)))
    const id = found.length === 1 ? uuid(found[0].id) : null
    return id ? [{ id, name: (reads.locale === "fr" && label(found[0].name_fr)) || label(found[0].name) }] : []
  })
  if (add.length + remove.length === 0) return null
  return { type: "pantry", ...(add.length > 0 ? { add: add.map((f) => Object.fromEntries(Object.entries(f).filter(([, v]) => v !== null))) } : {}), ...(remove.length > 0 ? { remove } : {}) }
}

/** Which of today's meals they correct: by its hour's name, then by what was in it, else the last one. */
async function mealFixAct(act: Act, reads: Reads): Promise<Act | null> {
  const meals = (await reads.eaten())?.meals.filter((m) => m.id) ?? [], { slot, name } = act as { slot?: string; name?: string }
  const fits = meals.filter((m) => (!slot || m.slot === slot) && (!name || names(name, m.name)))
  const meal = (fits.length > 0 || slot ? fits : meals).at(-1)
  return meal ? { type: "meal_fix", meal_id: meal.id, name: meal.name, at: meal.at, slot: meal.slot, words: act.words } : null
}

/** The recipe to follow step by step: the one named, else the planned meal. Its steps are the recipe's own, the phone reads them. */
async function cookAct(act: Act, input: Input, reads: Reads, picked: Picked | null): Promise<Act | null> {
  const slot = (act.slot as string | undefined) ?? askFrom(input.text, reads.now).slot, life = await reads.life()
  const portions = Math.ceil((act.people as number | undefined) ?? life?.life?.household?.portions ?? 1)
  const make = (r: Raw | undefined): Act | null => { const id = uuid(r?.id), title = label(r?.title, 120); return id && title ? { type: "cook", recipe_id: id, title, portions } : null }
  const seen = picked?.kitchen.recipes.find((r) => r.id === act.id)
  if (seen) return make(seen)
  if (act.query) return make(rows(await reads.recipes({ p_query: act.query, p_meal: null, p_tags: null, p_max_minutes: null, p_nutrient: null, p_pantry_first: true, p_limit: 60 })).find((r) => !isList(r.title)))
  const plan = await reads.plan(), day = isObject(plan) ? rows(plan.days).find((d) => d.date === reads.now.date) : undefined
  const dish = rows(day?.meals).find((m) => mealOf(m) === slot)?.recipe
  return make(isObject(dish) ? dish : undefined)
}

/** The list proposed, or what they do with the one that is there. A number of lines is said by code: the model does not see the list. */
export async function shoppingAct(act: Act, input: Input, reads: Reads): Promise<{ acts: Act[]; say: string | null }> {
  if (act.do === "yes") return { acts: [act], say: null }
  if (act.do === "make") {
    const ask = act.ask as ShopAsk, open = input.proposal && act.ref === input.proposal.ref ? input.proposal : null
    // The dishes stay, unless what changed is how they are chosen.
    const same = open !== null && (open.ask.cheap === true) === ask.cheap && (open.ask.max_minutes ?? null) === ask.max_minutes
    const list = await makeList(ask, same ? open.picks : [], reads)
    if (list) return { acts: [proposal(list, act.ref)], say: null }
    return { acts: [], say: (ask.dishes.length > 0 ? WORDS.noDish : WORDS.noList)[input.lang] }
  }
  const { act: done, nothing, left, pantry } = await liveList(act, reads)
  const acts = [...(done ? [done] : []), ...(pantry.length > 0 ? [{ type: "pantry", add: pantry } as Act] : [])]
  if (nothing && acts.length === 0) return { acts, say: { empty: WORDS.listEmpty, unread: WORDS.listUnread, not_there: WORDS.notOnList }[nothing][input.lang] }
  return { acts, say: act.do === "read" ? leftWords(left, input.lang) : null }
}

async function shortAct(act: Act, input: Input, reads: Reads): Promise<{ act: Act | null; say: string | null }> {
  const wanted = act.minutes as number, short = await shortSession(wanted, reads)
  if (short) return { act: { type: "workout_short", wanted, ...short }, say: null }
  // Nothing planned: a workout of the library that fits, by the length in the name the phone sent.
  const ids = input.workouts.map((w) => ({ id: w.id, minutes: Number(w.name.match(/(\d{1,3}) min/)?.[1] ?? 0) })).filter((w) => w.minutes > 0 && w.minutes <= wanted)
    .sort((a, b) => b.minutes - a.minutes).slice(0, 3).map((w) => w.id)
  return { act: ids.length > 0 ? { type: "show_workouts", ids } : null, say: WORDS.noSession[input.lang] }
}

/** The hours behind an answer: what they told or logged today, for the drawing beside it. */
async function dayMoments(reads: Reads): Promise<Raw[]> {
  const [eaten, drinks, day, life] = await Promise.all([reads.eaten(), reads.drinks(), reads.day(reads.now.date), reads.life()])
  const clock = new Intl.DateTimeFormat("en-GB", { timeZone: reads.timeZone, hour: "2-digit", minute: "2-digit", hourCycle: "h23" })
  const cups = (isObject(drinks) ? rows(drinks.drinks) : []).filter((d) => typeof d.taken_at === "string" && typeof d.caffeine_mg === "number" && d.caffeine_mg >= 20)
  return [
    ...(life?.saved && day ? [{ kind: "wake", at: day.wake }] : []),
    ...(eaten?.meals ?? []).map((m) => ({ kind: "meal", at: m.at, name: m.slot })),
    ...cups.map((d) => ({ kind: "caffeine", at: clock.format(new Date(d.taken_at as string)), name: label((reads.locale === "fr" && d.name_fr) || d.name_en || d.label) })),
    ...((life?.saved || day?.change?.kind === "custom") && day ? day.training.map((t) => ({ kind: "training", at: t.at, name: t.kind, minutes: t.minutes })) : []),
  ].sort((a, b) => a.at.localeCompare(b.at)).slice(0, 16)
}

export async function fillActs(acts: Act[], input: Input, reads: Reads, picked: Picked | null, seen: Food[] = [], known: Knowledge | null = null): Promise<Filled> {
  let sayInstead: string | null = null
  const filled = await Promise.all(acts.map(async (act): Promise<Act | Act[] | null> => {
    switch (act.type) {
      case "kitchen": {
        const done = await kitchenAct(act, input, reads, picked, seen)
        if (!done) sayInstead ??= WORDS.noRecipe[input.lang]
        return done
      }
      case "pantry": return await pantryAct(act, reads)
      case "groceries": return { type: "groceries", add: await ownLines(act.add as Wanted[], reads) }
      case "meal_fix": {
        const done = await mealFixAct(act, reads)
        if (!done) sayInstead ??= WORDS.noMeal[input.lang]
        return done
      }
      case "cook": {
        const done = await cookAct(act, input, reads, picked)
        if (!done) sayInstead ??= WORDS.noCook[input.lang]
        return done
      }
      case "shopping": {
        const { acts: done, say } = await shoppingAct(act, input, reads)
        sayInstead ??= say
        return done
      }
      case "workout_short": {
        const { act: done, say } = await shortAct(act, input, reads)
        sayInstead ??= say
        return done
      }
      case "workout_log": return await workoutLogAct(act, input, reads)
      case "exercise_history": {
        const { act: done, say } = await historyAct(act, input, reads)
        sayInstead ??= say
        return input.knows ? done : null
      }
      case "memory": {
        const { act: done, say } = input.knows ? memoryAct(act, input, known) : { act: null, say: memorySay(input, known) }
        sayInstead ??= say
        return done
      }
      case "answer": {
        const { show_day, ...rest } = act, moments = show_day ? await dayMoments(reads) : []
        return { ...rest, ...(moments.length > 0 ? { moments } : {}) } as Act
      }
      default: return act
    }
  }))
  return { acts: filled.flat().filter((a): a is Act => a !== null), sayInstead }
}
