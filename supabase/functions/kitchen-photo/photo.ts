// kitchen-photo — one to three photos of a kitchen or of a recipe → a list the member checks. Contract: docs/FOOD_LIFE.md.
//
// A recipient of its own: these pictures go to OpenAI, in the United States. So the member has a consent of its own for it
// (`kitchen_photo_ai`), read under their session at every request: without it, or once it is withdrawn, nothing is sent. What is sent: the pictures, the
// language and our own list of food names. No id, no name, nothing about the member. Nothing is stored or logged.
import { lang, passGates } from "../food-day/ai.ts"
import type { Result } from "../food-day/day.ts"
import { type Db, must } from "../food-day/member.ts"
import { checkImage } from "../menu-scan/scan.ts"
import { askPhotos, type PhotoOptions } from "./openai.ts"
import { type Foods, kitchenPrompt, readKitchen, readRecipe, recipePrompt } from "./read.ts"

export const LIMITS = { images: 3, bodyChars: 12_000_000 }

const on = () => Deno.env.get("KITCHEN_PHOTO_ENABLED") === "true" && Boolean(Deno.env.get("OPENAI_API_KEY"))
const refuse = (status: number, error: string): Result => ({ status, body: { error } })

/** Our foods by name. Something else than names and ids: no food is matched, the photo is still read. */
export function readFoods(raw: unknown): Foods {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return {}
  return Object.fromEntries(Object.entries(raw).filter((e): e is [string, string] => typeof e[1] === "string" && !/[\r\n]/.test(e[0])))
}

export async function runKitchenPhoto(raw: unknown, db: Db, options: PhotoOptions = {}): Promise<Result> {
  if (!raw || typeof raw !== "object") return refuse(400, "bad_request")
  const input = raw as { kind?: unknown; images_base64?: unknown; locale?: unknown }
  // Asked by the app before it offers a photo: this switch, and nothing of the member's is read or counted.
  if (input.kind === "status") return { status: 200, body: { on: on() } }
  if (input.kind !== "fridge" && input.kind !== "recipe") return refuse(400, "bad_request")
  if (!Array.isArray(input.images_base64) || input.images_base64.length < 1 || input.images_base64.length > LIMITS.images) return refuse(400, "bad_request")
  const images: string[] = []
  for (const one of input.images_base64) {
    const photo = checkImage(one)
    if ("status" in photo) return refuse(photo.status, photo.status === 413 ? "too_large" : "bad_request")
    images.push(photo.image)
  }

  const language = lang(input.locale), fridge = input.kind === "fridge"
  let foods: Foods = {}
  const gate = await passGates(db, fridge ? "kitchen" : "recipe", language, async () => {
    if (await must(db.rpc("member_has_kitchen_photo_consent")) !== true) return refuse(403, "choice_required")
    foods = readFoods(await must(db.rpc("member_food_names")))
    return null
  }, on)
  if (gate.refusal) return gate.refusal

  const reply = await askPhotos({
    system: fridge ? kitchenPrompt(language, foods) : recipePrompt(language, foods),
    user: fridge ? "List the food in these photos." : "Write down the recipe in these photos.",
    images, maxTokens: 3500, list: fridge,
  }, options)
  if (reply.kind === "failed") return refuse(503, "unavailable")
  if (reply.kind === "malformed") return refuse(422, "unreadable")
  if (fridge) {
    const items = readKitchen(reply.value, foods)
    return items.length === 0 ? refuse(422, "unreadable") : { status: 200, body: { items } }
  }
  const recipe = readRecipe(reply.value, foods)
  return recipe === null ? refuse(422, "unreadable") : { status: 200, body: recipe }
}
