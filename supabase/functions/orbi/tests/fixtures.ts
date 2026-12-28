// The member of Orbi's tests: a kitchen, a plan, a session, a day. Nobody's real data. NOW is Monday 2026-12-21, 17:20 in Zurich.
import { AI_ON, fakeDb, life, training, withEnv, workout, type World, world } from "../../food-day/tests/fixtures.ts"
import { type OrbiOptions, runOrbi } from "../orbi.ts"

export const NOW = new Date("2026-12-21T16:20:00Z"), TODAY = "2026-12-21"
export const menu = { sliders: [{ path: "feeling.energy", label: "Energy", words: ["Very low", "Low", "Okay", "Good", "High"] }], modules: [{ path: "sleep.wakes", title: "Woke up", single: true, options: [{ key: "once", label: "Once" }, { key: "often", label: "Often" }] }] }
export const body = (more: Record<string, unknown> = {}) => ({
  text: "I had eggs and a coffee, then a small workout", locale: "en", time_zone: "Europe/Zurich", page: "home", menu, history: [],
  drinks: [{ id: "espresso", name: "Espresso" }], actions: [{ id: "a1", name: "Walk after lunch" }], supplements: [{ id: "s1", name: "Magnesium" }],
  workouts: [{ id: "t1", name: "Morning mobility, 10 min" }, { id: "t2", name: "Full body, 40 min" }], exercises: [{ id: "e1", name: "Chin tuck" }],
  articles: [{ id: "light-sets-your-clock", name: "Light sets your clock" }], bank: [{ id: "b1", name: "Three slow breaths" }], recent: [{ ref: "w1", type: "workout", about: "Strength, 30 min" }], acts_version: 2, ...more,
})
export const photo = btoa(String.fromCharCode(0xff, 0xd8, 0xff, 0xe0) + "a".repeat(296))

export const recipe = (id: string, title: string, more: Record<string, unknown> = {}) => ({
  id, title, image_path: `${id}.jpg`, prep_minutes: 10, cook_minutes: 15, servings: 2, tags: ["dinner"], kcal: 520, protein_g: 35, carbs_g: 45, fat_g: 18, fiber_g: 8,
  at_home: 4, needed: 6, missing: ["Zucchini", "Coconut milk"], chf_per_portion: 4.2, favourite: false, ...more,
})
export const RECIPES = [
  recipe("r-chili", "Bean chili", { at_home: 6, missing: [], chf_per_portion: 2.9 }), recipe("r-zuc", "Zucchini omelette", { cook_minutes: 5, at_home: 3, needed: 5, missing: ["Zucchini", "Feta"] }),
  recipe("r-salmon", "Salmon and rice", { at_home: 2, missing: ["Salmon", "Rice", "Peas", "Dill"], chf_per_portion: 9.8 }), recipe("r-slow", "Slow roast", { cook_minutes: 120 }),
]
const block = (position: number, name: string, sets: number, more: Record<string, unknown> = {}) => ({
  id: `b${position}`, position, level: "beginner", mode: "reps", reps: 8, work_sec: null, sets, rest_sec: 60, exercise: { id: `x${position}`, name, name_fr: `${name} (fr)`, pattern: `p${position}` }, ...more,
})
export const SESSION = {
  id: "sess1", title: "Knee rehab, block two", est_minutes: 45,
  blocks: [block(1, "Warm-up", 1, { mode: "time", reps: null, work_sec: 180, rest_sec: 0 }), block(2, "Squat", 4), block(3, "Press", 4), block(4, "Row", 4, { reps: 10 }), block(5, "Lunge", 4, { exercise: { id: "x5", name: "Lunge", name_fr: "Fente", pattern: "p2" } })],
}
const meals = (day: string) => ({ date: day, plan_id: "plan1", meals: [{ slot_id: "slot-dinner", meal_type: "dinner", recipe: { id: "r-planned", title: "Lentil soup" }, logged_meal_id: null }] })

export const RPCS: Record<string, unknown> = {
  member_recipes: (a: Record<string, unknown>) => RECIPES.filter((r) => !a.p_max_minutes || r.prep_minutes + r.cook_minutes <= Number(a.p_max_minutes)).filter((r) => !a.p_query || r.title.toLowerCase().includes(String(a.p_query).toLowerCase())),
  member_pantry: { items: [{ id: "i-egg", name: "Eggs", name_fr: "Œufs", place: "fridge", days_left: 2 }, { id: "i-milk", name: "Milk", place: "fridge" }, { id: "i-bean", name: "Kidney beans", place: "cupboard" }], cook_now: [] },
  member_meal_plan: { from: TODAY, plans: [{ id: "plan1", allow_swaps: true }], days: [meals(TODAY), meals("2026-12-22")] },
  member_swap_candidates: [{ recipe_id: "r-zuc", title: "Zucchini omelette" }, { recipe_id: "r-chili", title: "Bean chili" }],
  member_food_budget: { from: TODAY, to: "2026-12-27", weekly_chf: 140, estimate_chf: 120.4, spent_chf: 62 },
  member_drinks: { day: TODAY, drinks: [{ id: "d1", key: "espresso", name_en: "Espresso", ml: 30, caffeine_mg: 63, taken_at: "2026-12-21T07:40:00Z" }] },
  member_training_session: SESSION,
  member_supplement_day: { day: TODAY, taken: [{ id: "s1", name: "Magnesium", moment: "evening", ticked: false }] },
}
const log = (at: string, name: string, more: Record<string, unknown> = {}) => ({ patient_id: "p1", logged_at: at, name, meal_type: "lunch", analysis_status: "complete", total_protein_g: 38, total_carbs_g: 60, total_fat_g: 20, total_fiber_g: 7, ...more })
export const TABLES = {
  nb_meal_logs: [log("2026-12-21T11:35:00Z", "Salmon, rice and broccoli"), log("2026-12-21T11:40:00Z", "SOMEBODY ELSE'S LUNCH", { patient_id: "p2" })],
  patient_daily_checkins: [{ patient_id: "p1", checkin_date: TODAY, sleep_refreshed: 25, energy_overall: 50, mood_score: 75, stress_score: 60 }, { patient_id: "p2", checkin_date: TODAY, sleep_refreshed: 99 }],
  recipe_ingredients: [{ recipe_id: "r-zuc", raw_text: "4 eggs" }, { recipe_id: "r-zuc", raw_text: "2 zucchini, sliced" }, { recipe_id: "r-chili", raw_text: "400 g kidney beans" }, { recipe_id: "r-chili", raw_text: "1 tin tomatoes" }],
}
export const member = (more: Partial<World> = {}): World => world({
  life: life({ 1: { wake: "06:50", training: [training("18:30", 45)] } }, { household: { adults: 2, children: 0, portions: 2 }, cooking: { weekday_minutes: 30, weekend_minutes: 60 } }),
  calendar: [{ ...workout(TODAY, "Knee rehab, block two", "18:30", 45), id: "entry1", session_id: "sess1", block_count: 5 }], ...more, rpcs: { ...RPCS, ...more.rpcs }, tables: { ...TABLES, ...more.tables },
})

/** `body` = the request as it was sent. */
// deno-lint-ignore no-explicit-any
export type Sent = { host: string; system: string; user: string; image: boolean; body: any }
export const flat = (content: string | { text?: string }[]): string => (Array.isArray(content) ? content.map((p) => p.text ?? "").join("\n\n") : content)
/** What the two small looks answer: nobody in danger, and fit to be shown, unless the test says otherwise. */
export type Looks = { person?: unknown; ok?: unknown; seen?: string[] }
export function smallLook(body: string, looks: Looks = {}): Response | null {
  const value = body.includes("You sort ONE message a member") ? { person: "person" in looks ? looks.person : false } : body.includes("You check what the assistant") ? { ok: "ok" in looks ? looks.ok : true } : null
  if (!value) return null
  looks.seen?.push(body)
  const text = JSON.stringify(value)
  return new Response(JSON.stringify({ id: "m", type: "message", role: "assistant", model: "x", content: [{ type: "text", text }], stop_reason: "end_turn", usage: { input_tokens: 1, output_tokens: 1 }, choices: [{ message: { content: text } }] }), { status: 200, headers: { "content-type": "application/json" } })
}
/** Runs one request; `answers` = what the model says, call after call (the last one repeats). */
// deno-lint-ignore no-explicit-any
export async function run(input: Record<string, unknown>, answers: unknown[], options: OrbiOptions = {}, more: Partial<World> = {}, looks: Looks = {}): Promise<{ status: number; body: any; sent: Sent[]; log: string[] }> {
  const { db, log } = fakeDb(member(more)), sent: Sent[] = []
  const send = ((url: string, init: RequestInit) => {
    // The two small looks (second.ts) have their own answers and are not among `sent`.
    const look = smallLook(String(init.body), looks)
    if (look) return Promise.resolve(look)
    const anthropic = !url.includes("infomaniak"), said = JSON.parse(String(init.body)), last = said.messages.at(-1).content
    sent.push({
      host: new URL(url).hostname, system: anthropic ? flat(said.system) : said.messages[0].content, image: Array.isArray(last) && last.some((p: { type: string }) => p.type !== "text"),
      user: flat(last), body: said,
    })
    const text = JSON.stringify(answers[Math.min(sent.length, answers.length) - 1])
    const json = anthropic ? { id: "m", type: "message", role: "assistant", model: "x", content: [{ type: "text", text }], stop_reason: "end_turn", usage: { input_tokens: 1, output_tokens: 1 } } : { choices: [{ message: { content: text } }] }
    return Promise.resolve(new Response(JSON.stringify(json), { status: 200, headers: { "content-type": "application/json" } }))
  }) as typeof fetch
  let result: { status: number; body: unknown } = { status: 0, body: {} }
  await withEnv({ ...AI_ON, ANTHROPIC_API_KEY: "k", ORBI_OPEN: "true" }, async () => { result = await runOrbi(body(input), db, { claude: true, fetch: send, now: NOW, ...options }) })
  // deno-lint-ignore no-explicit-any
  return { status: result.status, body: result.body as any, sent, log }
}
/** The part of a prompt that was read for this request. */
export const readPart = (user: string): string => user.split("WHAT THE APP READ")[1]?.split("END OF WHAT WAS READ")[0] ?? ""
