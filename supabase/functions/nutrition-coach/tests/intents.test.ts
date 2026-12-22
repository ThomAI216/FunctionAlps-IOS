// The obvious questions, English and French: the card they get when the model asks for none.
import { assertEquals } from "jsr:@std/assert@1"
import { validRequests } from "../cards.ts"
import { precheck } from "../guard.ts"
import { intentRequests } from "../intents.ts"

/** "recipes:dinner:20m:vegan:magnesium_mg:pantry:lentils" · "macro:protein" · "today" */
function short(question: string): string[] {
  return intentRequests(question).map((r) => {
    if (r.type !== "recipes") return "key" in r ? `${r.type}:${r.key}` : r.type
    return ["recipes", r.meal, r.max_minutes && `${r.max_minutes}m`, ...r.tags, r.nutrient, r.pantry_first && "pantry", r.query].filter(Boolean).join(":")
  })
}

const CASES: [string, string[]][] = [
  ["What can I cook with what I have?", ["recipes:pantry"]],
  ["Qu'est-ce que je peux cuisiner avec ce que j'ai ?", ["recipes:pantry"]],
  ["Que cuisiner avec ce que j’ai ?", ["recipes:pantry"]],
  ["What's in my fridge?", ["pantry"]],
  ["Dinner in 20 minutes?", ["recipes:dinner:20m"]],
  ["Un dîner en 20 minutes ?", ["recipes:dinner:20m"]],
  ["A quick lunch idea?", ["recipes:lunch:25m"]],
  ["Foods with more magnesium?", ["nutrient:magnesium", "recipes:magnesium_mg"]],
  ["More omega 3 in my dinner, any ideas?", ["recipes:dinner:omega3_g", "nutrient:omega3"]],
  ["Quels aliments apportent du fer ?", ["nutrient:iron", "recipes:iron_mg"]],
  ["Comment avoir plus de magnésium dans mes repas ?", ["nutrient:magnesium", "recipes:magnesium_mg"]],
  ["What should I eat before training?", ["around_training"]],
  ["Que manger après le sport ?", ["around_training"]],
  ["What is missing today?", ["today"]],
  ["Qu'est-ce qu'il me manque aujourd'hui ?", ["today"]],
  ["Swap tonight's dinner", ["swap_dinner"]],
  ["Changer le dîner de ce soir", ["swap_dinner"]],
  ["Something the whole family will like?", ["recipes"]],
  ["What should I take to work for lunch?", ["recipes:lunch:lunchbox"]],
  ["Une idée de gamelle pour le travail ?", ["recipes:lunchbox"]],
  ["How do I make this week cheaper?", ["budget"]],
  ["Une semaine moins chère ? Quelque chose de moins cher", ["budget"]],
  ["I'm at a restaurant, what do I pick?", ["menu_scan"]],
  ["Can you read this menu?", ["menu_scan"]],
  ["How much protein is in lentils?", ["recipes:protein_g:lentils"]],
  ["Combien de protéines dans les lentilles ?", ["recipes:protein_g:lentilles"]],
  ["A vegetarian day?", ["recipes:vegetarian"]],
  ["Une journée végétarienne ?", ["recipes:vegetarian"]],
  ["What do I need to buy?", ["groceries"]],
  ["Ma liste de courses ?", ["groceries"]],
  ["When should I eat today?", ["day"]],
  ["Can I cook ahead on Sunday?", ["prep"]],
  ["Log my lunch", ["log_meal"]],
  ["What's for dinner?", ["next_meal"]],
  ["A recipe with salmon?", ["recipes"]],
  // The questions the app itself offers (CoachTopics).
  ["How am I doing on protein today?", ["macro:protein"]],
  ["Which foods would add protein?", ["macro:protein", "recipes:protein_g"]],
  ["A simple breakfast with more protein?", ["recipes:breakfast:protein_g"]],
  ["How are my carbs today?", ["macro:carbs"]],
  ["Which carbs bring more fibre?", ["macro:fibre", "recipes:fiber_g"]],
  ["A simple swap for white bread?", []],
  ["How much fat did I log today?", ["macro:fat"]],
  ["A simple swap for a richer sauce?", []],
  ["How close am I to my energy target today?", ["macro:kcal"]],
  ["Which meal gave me the most energy?", []],
  ["A filling, simple snack idea?", ["recipes:snack"]],
  ["How does my day look so far?", ["today"]],
  ["What could I add to my next meal?", ["next_meal"]],
  ["How was my week?", []],
  ["How much magnesium have I logged?", ["nutrient:magnesium"]],
  ["Which foods bring magnesium?", ["nutrient:magnesium", "recipes:magnesium_mg"]],
  ["A meal idea with magnesium?", ["recipes:magnesium_mg", "nutrient:magnesium"]],
  // Nothing obvious: no card rather than a wrong one.
  ["What is protein?", []],
  ["Thank you!", []],
]

Deno.test("intents: the right card for the obvious questions", () => {
  for (const [question, want] of CASES) assertEquals(short(question), want, question)
})

Deno.test("intents: none is a question the barriers stop, and each request passes the same check as the model's", () => {
  for (const [question] of CASES) {
    assertEquals(precheck(question), null, question)
    assertEquals(validRequests(intentRequests(question)), intentRequests(question), question)
  }
})
