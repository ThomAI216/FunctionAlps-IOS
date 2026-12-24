// orbi — what the app may read for one request, and how much of it the model sees. A CLOSED list: the model asks by name, code reads, always as
// the signed-in member (row level security, or an RPC that answers their own rows only), never with a service key. Nothing is written.
//
// Two members differ. What the accepted consent text names (what they say, check-in answers, meals, drinks, supplements, actions, their day)
// may be shown to the model. The kitchen (what is at home, money, the plan's dishes, the household) is not in that text: until a text that
// names it is accepted, code uses it for the cards and the model is only told that it was read. See mayShowKitchen().
import { addDays, type Life, validLife, weekdayOf } from "../food-day/life.ts"
import { memberDays } from "../food-day/day.ts"
import { type Db, must, patientId, type Profile, readProfile } from "../food-day/member.ts"
import type { FoodDay, FoodDays } from "../food-day/rhythm.ts"
import { within } from "../nutrition-coach/cards.ts"
import { clockOf, dayOf, num, round, sumOf } from "../nutrition-coach/food.ts"
import { normalise } from "../nutrition-coach/guard.ts"
import { isObject, type Raw } from "./input.ts"
import { line } from "./say.ts"
import { four } from "./tongues.ts"

export const NEEDS = ["day", "week", "meals", "targets", "drinks", "checkins", "workouts", "supplements", "pantry", "budget", "plan", "household", "recipes"] as const
export type Need = typeof NEEDS[number]
/** What the consent text v1 does not name. */
const KITCHEN = new Set<Need>(["pantry", "budget", "plan", "household"])
const READ_MS = 3_500
const DAYS = 7

export const rows = (v: unknown): Raw[] => (Array.isArray(v) ? v.filter(isObject) : [])
export const uuid = (v: unknown): string | null => (typeof v === "string" && /^[\w-]{1,80}$/.test(v) ? v : null)
/** A name out of the database is somebody's words: one short line, no marks of ours, no address. */
export const label = (v: unknown, max = 60): string => line(v, 200).replace(/["`<>{}\[\]=|]|https?:\/\/\S+/g, " ").replace(/ {2,}/g, " ").trim().slice(0, max).trim()

export type Moment = { date: string; minute: number }
export type Eaten = { id: string; at: string; slot: string; name: string; protein_g: number | null; carbs_g: number | null; fat_g: number | null; fibre_g: number | null }

/** One request's reads: each at most once, each failing soft (null = not read, and then nothing is said about it). */
export class Reads {
  private kept = new Map<string, Promise<unknown>>()
  readonly failed = new Set<string>()
  constructor(readonly db: Db, readonly now: Moment, readonly at: Date, readonly timeZone: string, readonly locale: "en" | "fr") {}

  private once<T>(key: string, load: () => Promise<T>): Promise<T | null> {
    const running = this.kept.get(key) as Promise<T | null> | undefined
    if (running) return running
    const started = within(READ_MS, load()).catch(() => {
      // The name of the read only: never a value.
      console.error("[orbi] not read:", key.split(" ")[0])
      this.failed.add(key)
      return null
    })
    this.kept.set(key, started)
    return started
  }
  private rpc(name: string, args?: Raw): Promise<unknown> { return this.once(`${name} ${JSON.stringify(args ?? {})}`, () => must(this.db.rpc(name, args))) }

  private member: Promise<string> | undefined
  /** Throws when there is none: the read that asked for it is then not made. */
  private patient(): Promise<string> {
    return this.member ??= patientId(this.db).then((id) => { if (!id) throw new Error("no member"); return id })
  }
  profile(): Promise<Profile | null> { return this.once("profile", async () => readProfile(this.db, await this.patient())) }

  /** Today and the six days after it, as the app shows them. */
  days(): Promise<{ life: Life; answer: FoodDays } | null> {
    return this.once("days", async () => {
      const dates = Array.from({ length: DAYS }, (_, i) => addDays(this.now.date, i))
      return memberDays(this.db, await this.patient(), { dates, today: this.now.date, profile: await this.profile() })
    })
  }
  async day(date: string): Promise<FoodDay | null> { return (await this.days())?.answer.days.find((d) => d.date === date) ?? null }
  /** The week is theirs only when they saved it: otherwise its hours are the app's guesses. */
  async life(): Promise<{ life: Life | null; saved: boolean } | null> {
    const read = await this.rpc("member_food_life")
    return isObject(read) ? { life: validLife(read.life), saved: read.saved === true } : null
  }

  eaten(): Promise<{ meals: Eaten[]; waiting: number } | null> {
    return this.once("meals", async () => {
      const since = new Date(this.at.getTime() - 36 * 3_600_000).toISOString()
      const found = rows(await must(this.db.from("nb_meal_logs")
        .select("id,name,logged_at,meal_type,analysis_status,total_protein_g,total_carbs_g,total_fat_g,total_fiber_g").eq("patient_id", await this.patient()).gte("logged_at", since)))
        .filter((m) => typeof m.logged_at === "string" && dayOf(m.logged_at, this.timeZone) === this.now.date)
      const done = found.filter((m) => m.analysis_status == null || m.analysis_status === "complete")
      const meals = done.map((m) => ({
        id: uuid(m.id) ?? "", at: clockOf(new Date(m.logged_at as string), this.timeZone), slot: label(m.meal_type, 20) || "meal", name: label(m.name, 80),
        protein_g: num(m.total_protein_g), carbs_g: num(m.total_carbs_g), fat_g: num(m.total_fat_g), fibre_g: num(m.total_fiber_g),
      })).sort((a, b) => a.at.localeCompare(b.at))
      return { meals, waiting: found.length - done.length }
    })
  }
  drinks(): Promise<unknown> { return this.rpc("member_drinks", { p_day: this.now.date }) }
  /** How they said they felt, never what a watch measured (a night's hours can come from one, so they are not read). */
  checkins(): Promise<Raw[] | null> {
    return this.once("checkins", async () => rows(await must(this.db.from("patient_daily_checkins")
      .select("checkin_date,sleep_refreshed,energy_overall,mood_score,stress_score").eq("patient_id", await this.patient()).gte("checkin_date", addDays(this.now.date, -6)))))
  }
  scheduled(): Promise<unknown> { return this.rpc("member_scheduled_workouts", { p_from: this.now.date, p_to: this.now.date }) }
  session(id: string): Promise<unknown> { return this.rpc("member_training_session", { p_session_id: id }) }
  supplements(): Promise<unknown> { return this.rpc("member_supplement_day", { p_day: this.now.date }) }
  pantry(): Promise<unknown> { return this.rpc("member_pantry") }
  budget(): Promise<unknown> { return this.rpc("member_food_budget") }
  plan(): Promise<unknown> { return this.rpc("member_meal_plan", { p_from: null, p_to: null }) }
  recipes(args: Raw): Promise<unknown> { return this.rpc("member_recipes", args) }
  swaps(slot: string, date: string): Promise<unknown> { return this.rpc("member_swap_candidates", { p_slot: slot, p_plan_date: date, p_any_meal: false, p_limit: 200 }) }
  /** Our foods, English name → id: what a food seen on a photo is called in the recipes. */
  foodNames(): Promise<unknown> { return this.rpc("member_food_names") }
  /** The lines of recipes this member may read. Grams are for the whole recipe. */
  ingredients(ids: string[]): Promise<Raw[] | null> { return this.table("recipe_ingredients", "id,recipe_id,raw_text,food_item_id,grams,is_to_taste", "recipe_id", ids) }
  /** Recipes themselves, those on the list or in the plan that no card came with. */
  recipesById(ids: string[]): Promise<Raw[] | null> { return this.table("recipes", "id,title,servings,prep_minutes,cook_minutes,generated_image_path,image_paths", "id", ids) }
  /** The groceries of this home: the plan's week, the recipes added to it, the member's own lines. */
  groceries(): Promise<unknown> { return this.rpc("member_home_groceries") }
  /** What he knows of them, their own rows (contexts.ts). */
  contexts(): Promise<unknown> { return this.rpc("member_orbi_contexts") }
  /** One exercise over time, from their own workouts. */
  exercise(id: string | null, name: string, most = 12): Promise<unknown> { return this.rpc("member_exercise_history", { p_exercise: id, p_name: name, p_limit: most }) }
  /** Their rows of a table since a day or a moment. */
  since(name: string, columns: string, column?: string, from?: string): Promise<Raw[] | null> {
    return this.once(`${name} ${columns} ${from ?? ""}`, async () => { const own = this.db.from(name).select(columns).eq("patient_id", await this.patient()); return rows(await must(column ? own.gte(column, from) : own)) })
  }
  /** Rows of a table by a list of ids, under row level security like everything here. */
  table(name: string, columns: string, by?: string, ids: string[] = []): Promise<Raw[] | null> {
    if (by && ids.length === 0) return Promise.resolve([])
    return this.once(`${name} ${columns} ${ids.join(",")}`, async () => { const all = this.db.from(name).select(columns); return rows(await must(by ? all.in(by, ids) : all)) })
  }
}

// ---- what the model reads ------------------------------------------------------------------------------------------

const list = (parts: (string | null | false | undefined)[], glue = ", ") => parts.filter(Boolean).join(glue)
const g = (v: number | null, what: string) => (v === null ? null : `${what} ${round(v)} g`)
const macros = (m: Pick<Eaten, "protein_g" | "carbs_g" | "fat_g" | "fibre_g">) => list([g(m.protein_g, "protein"), g(m.carbs_g, "carbs"), g(m.fat_g, "fat"), g(m.fibre_g, "fibre")]) || "not measured"
const WEEKDAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
export const weekdayName = (date: string) => WEEKDAYS[weekdayOf(date) - 1]

/** Kind, hour and minutes. Never a workout's title (it can name a complaint), nor who set it. */
const trainings = (day: FoodDay) => day.training.map((t) => `${t.kind} ${t.at} for ${t.minutes} min`).join(", ")
const change = (day: FoodDay) => (day.change && day.change.kind !== "custom" ? `changed: ${day.change.kind.replace(/_/g, " ")}` : null)

const FACTS: Record<Exclude<Need, "recipes">, (r: Reads) => Promise<string | null>> = {
  async day(r) {
    const [day, life, all] = await Promise.all([r.day(r.now.date), r.life(), r.days()])
    if (!day || !life) return null
    const known = life.saved ? "" : " (a standard day: they never told the app their hours, so do not say they are theirs)"
    return `TODAY AS PLANNED${known}: ${list([`up ${day.wake}`, `bed ${day.sleep}`, `meals ${day.meals.map((m) => `${m.slot} ${m.at}`).join(", ")}`,
      all?.answer.calendar_unread ? "training not known" : `training ${trainings(day) || "none"}`, `last coffee by ${day.limits.last_coffee}`, `dinner done by ${day.limits.dinner_by}`, change(day)], "; ")}`
  },
  async week(r) {
    const days = (await r.days())?.answer.days
    return days ? `THE NEXT DAYS:\n${days.map((d) => `- ${d.date} ${weekdayName(d.date)}: ${list([trainings(d) || "no training", d.work && d.work.kind !== "off" ? `work ${d.work.kind}` : null, change(d)], "; ")}`).join("\n")}` : null
  },
  async meals(r) {
    const eaten = await r.eaten()
    if (!eaten) return null
    const lines = eaten.meals.map((m) => `- ${m.at} ${m.slot}: ${list([m.name, macros(m)], " · ")}`)
    return `EATEN TODAY (only what was logged)${eaten.waiting > 0 ? `, ${eaten.waiting} more not analysed yet` : ""}:\n${lines.join("\n") || "- nothing logged"}`
  },
  async targets(r) {
    const left = await leftToday(r)
    return left ? `TODAY'S TARGETS: ${macros({ ...left.target, fibre_g: null })}. STILL TO COME: ${macros({ ...left.left, fibre_g: null })}` : "TODAY'S TARGETS: none saved"
  },
  async drinks(r) {
    const day = await r.drinks()
    if (!isObject(day)) return null
    const lines = rows(day.drinks).map((d) => `- ${typeof d.taken_at === "string" ? clockOf(new Date(d.taken_at), r.timeZone) : ""} ${label(d.name_en) || label(d.label) || "drink"}, ${num(d.ml) ?? "?"} ml`)
    return `DRUNK TODAY:\n${lines.join("\n") || "- nothing logged"}`
  },
  async checkins(r) {
    const found = await r.checkins()
    if (!found) return null
    const word = (v: unknown) => { const n = num(v); return n === null ? null : n < 40 ? "low" : n <= 60 ? "medium" : "good" }
    const lines = found.sort((a, b) => String(a.checkin_date).localeCompare(String(b.checkin_date))).map((c) =>
      `- ${label(c.checkin_date, 10)}: ${list([["rested", c.sleep_refreshed], ["energy", c.energy_overall], ["mood", c.mood_score], ["calm", c.stress_score]].map(([k, v]) => (word(v) ? `${k} ${word(v)}` : null))) || "no answers"}`)
    return `HOW THEY SAID THEY FELT:\n${lines.join("\n") || "- no check-in in the last 7 days"}`
  },
  async workouts(r) {
    const today = rows(await r.scheduled()).filter((e) => e.status === "sent")
    if (r.failed.size > 0 && today.length === 0 && [...r.failed].some((k) => k.startsWith("member_scheduled"))) return null
    return `TODAY'S PLANNED SESSION: ${today.map((e) => list([typeof e.start_time === "string" ? `at ${e.start_time.slice(0, 5)}` : "no set time", `${num(e.est_minutes) ?? "?"} min`, `${num(e.block_count) ?? 0} exercises`])).join("; ") || "none"}`
  },
  async supplements(r) {
    const day = await r.supplements()
    return isObject(day) ? `SUPPLEMENTS TODAY:\n${rows(day.taken).map((s) => `- ${label(s.name)}: ${label(s.moment, 20)}, ${s.ticked === true ? "taken" : "not ticked"}`).join("\n") || "- none"}` : null
  },
  async pantry(r) {
    const pantry = await r.pantry()
    if (!isObject(pantry)) return null
    const lines = rows(pantry.items).slice(0, 60).map((i) => `- ${list([label(i.name), label(i.place, 10), typeof i.days_left === "number" ? `${i.days_left} days left` : null])}`)
    return `AT HOME:\n${lines.join("\n") || "- nothing noted"}`
  },
  async budget(r) {
    const week = await r.budget()
    return isObject(week) ? `FOOD MONEY THIS WEEK: ${list([num(week.weekly_chf) !== null ? `they set ${week.weekly_chf} CHF` : "no amount set", num(week.estimate_chf) !== null ? `the plan costs about ${round(num(week.estimate_chf)!)} CHF` : null, `paid so far ${round(num(week.spent_chf) ?? 0)} CHF`])}` : null
  },
  async plan(r) {
    const plan = await r.plan()
    if (!isObject(plan)) return null
    const lines = rows(plan.days).map((d) => `- ${label(d.date, 10)}: ${rows(d.meals).map((m) => `${label(m.meal_type, 12)} ${label(isObject(m.recipe) ? m.recipe.title : "")}${m.logged_meal_id ? " (eaten)" : ""}`).join(", ")}`)
    return `THEIR MEAL PLAN:\n${lines.join("\n") || "- no plan"}`
  },
  async household(r) {
    const life = (await r.life())?.life
    if (!life) return null
    const h = life.household, c = life.cooking
    return `AT THE TABLE: ${list([h ? `${h.adults} adults, ${h.children} children, ${h.portions} portions` : "not told", c ? `time to cook ${c.weekday_minutes} min on weekdays, ${c.weekend_minutes} min at the weekend` : null], "; ")}`
  },
}

/** Today's own targets less what was logged. Null without targets. Never a number of calories: the plan may hide them. */
export async function leftToday(r: Reads) {
  const [day, eaten] = await Promise.all([r.day(r.now.date), r.eaten()])
  if (!day?.target || !eaten) return null
  const left = (target: number, column: "protein_g" | "carbs_g" | "fat_g") => Math.max(0, target - (sumOf(eaten.meals.map((m) => m[column])) ?? 0))
  const { protein_g, carbs_g, fat_g } = day.target
  return { target: { protein_g, carbs_g, fat_g }, left: { protein_g: left(protein_g, "protein_g"), carbs_g: left(carbs_g, "carbs_g"), fat_g: left(fat_g, "fat_g") } }
}

/** The names the model may ask with; anything else is not read. */
export function validNeeds(raw: unknown): Need[] {
  return [...new Set((Array.isArray(raw) ? raw : []).filter((n): n is Need => (NEEDS as readonly unknown[]).includes(n)))].slice(0, 6)
}

/** What was read, written out. `kitchen` = the model may see the kitchen. `recipes` is written by kitchen.ts. */
export async function factsText(needs: Need[], reads: Reads, kitchen: boolean): Promise<string> {
  const shown = needs.filter((n) => n !== "recipes" && (kitchen || !KITCHEN.has(n))) as Exclude<Need, "recipes">[]
  const hidden = needs.filter((n) => !kitchen && KITCHEN.has(n))
  const parts = await Promise.all(shown.map(async (n) => {
    try {
      return { n, text: await FACTS[n](reads) }
    } catch {
      console.error("[orbi] not written:", n)
      return { n, text: null }
    }
  }))
  const unread = parts.filter((p) => p.text === null).map((p) => p.n)
  return [
    ...parts.flatMap((p) => (p.text === null ? [] : [p.text])),
    ...(hidden.length > 0 ? [`READ FOR THE CARDS, NOT SHOWN TO YOU: ${hidden.join(", ")}. The cards use it; never speak of what is in it.`] : []),
    ...(unread.length > 0 ? [`COULD NOT BE READ: ${unread.join(", ")}. If it matters, say so; never guess it.`] : []),
  ].join("\n\n")
}

// ---- the obvious requests ------------------------------------------------------------------------------------------

const RX = {
  kitchen: four(/\b(frigo|frigidaire|fridge|freezer|congel\w*|placards?|cupboards?|pantry|recettes?|recipes?|cuisin\w+|cook\w*|restes|leftovers?)\b|\b(rien (?:a|de)|nothing to) (?:manger|eat)\b|\b(quoi|que|what)\b.{0,24}\b(manger|eat|dinner|supper|diner|souper|prepar\w*|cuisine\w*|make)\b/,
    /\b(kuhlschrank|gefrier\w*|vorrat\w*|rezept\w*|koch\w*|essensreste|resten|frigorifero|congelatore|dispensa|ricett\w*|cucin\w*|avanzi)\b|\b(nichts zu essen|niente da mangiare)\b|\b(was|cosa)\b.{0,24}\b(essen|kochen|mangi\w*|cucin\w*|prepar\w*|abendessen|cena)\b/),
  budget: four(/\b(budgets?|cher|cheap\w*|expensive|francs?|chf|economi\w+|moins cher|afford)\b/,
    /\b(teuer|gunstig\w*|billig\w*|franken|sparen|car[oai]|economic[oai]|franchi|risparmi\w*)\b/),
  paid: four(/\b(j'ai (paye|depense)|i (paid|spent))\b/,
    /\b((?:habe|hab) .{0,40}(?:bezahlt|ausgegeben)|ho (?:pagato|speso))\b/),
  plan: four(/\b(meal plan|plan de repas|plan repas|mon plan|my plan|menu de la semaine|prevu a (manger|diner|midi))\b/,
    /\b(essensplan|ernahrungsplan|mein plan|piano alimentare|il mio piano)\b/),
  why: four(/\b(pourquoi|why|coup de (barre|mou)|slump|fatigue\w*|tired|energie|energy|concentr\w+|creve\w*|exhausted|sleepy|somnole\w*)\b/,
    /\b(warum|wieso|mude\w*|mudigkeit|erschopf\w*|konzentr\w*|perche|stanc[oa]|stanchezza)\b/),
  today: four(/\b(manque|missing|ma journee|my day|ou j'en suis|how am i doing|so far today|jusqu'ici)\b/,
    /\b(fehlt|mein tag|bisher|bis jetzt|manca|la mia giornata|finora)\b/),
  short: four(/\b(que|only|just|seulement|en|in)\b.{0,14}\b\d{1,3} ?min|\b(seance|session|workout|entrainement|training)\b.{0,30}\b(court\w*|short\w*|raccourci\w*|quick|rapide)\b|\b(court\w*|short\w*|raccourci\w*|quick|rapide)\b.{0,20}\b(seance|session|workout|entrainement|training)\b/,
    /\b(nur|bloss|solo|soltanto|in)\b.{0,14}\b\d{1,3} ?min|\b(training|einheit|allenamento|sessione)\b.{0,30}\b(kurz\w*|schnell\w*|cort\w*|brev\w*|rapid\w*)\b|\b(kurz\w*|schnell\w*|cort\w*|brev\w*)\b.{0,20}\b(training|einheit|allenamento|sessione)\b/),
  ask: four(/\b(demander|ask|parler|bring up)\b.{0,40}\b(praticien\w*|practitioner|therapeute|dietet\w+|equipe|team|coach|nutritionist\w*)\b/,
    /\b(fragen|sprechen|chiedere|parlare)\b.{0,40}\b(fachperson|therapeut\w*|ernahrungsberat\w*|team|professionista|nutrizionista|dietista|terapista)\b/),
  week: four(/\b(semaine|week|voyage\w*|travel\w*|deplacement|invites?|guests?|vacances|holidays?)\b/,
    /\b(woche|reise\w*|verreis\w*|gaste?|ferien|urlaub|settimana|viaggi\w*|ospit[ei]|vacanz[ae])\b/),
}
/** Read before the first call, so that the usual requests need only one. */
export function guessNeeds(text: string): Need[] {
  const t = normalise(text), out = new Set<Need>()
  const add = (...needs: Need[]) => needs.forEach((n) => out.add(n))
  if (RX.kitchen.test(t)) add("recipes")
  if (RX.budget.test(t) && !RX.paid.test(t)) add("budget")
  if (RX.plan.test(t)) add("plan")
  if (RX.why.test(t)) add("day", "meals", "drinks", "checkins")
  if (RX.today.test(t)) add("day", "meals", "targets")
  if (RX.short.test(t)) add("day", "workouts")
  if (RX.ask.test(t)) add("checkins", "week")
  if (RX.week.test(t)) add("week")
  return [...out]
}
