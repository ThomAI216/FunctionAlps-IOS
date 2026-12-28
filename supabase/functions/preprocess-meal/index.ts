// preprocess-meal — serves ./preprocess.ts (the request and the parse live there, unit-tested).
// verify_jwt is OFF in production (listed in NO_JWT in .github/workflows/deploy-edge-functions.yml), so the login is checked HERE: until
// 2026-12-28 nobody checked it, and anybody could have the model answer them on our key.
import { takeOne } from "../_shared/ai-count.ts"
import { memberDoor } from "../food-day/http.ts"
import { LIMITS, preprocessTranscript } from "./preprocess.ts"

Deno.serve(memberDoor("preprocess-meal", LIMITS.bodyChars, (body, db) => preprocessTranscript(body, () => takeOne(db, "meal_words"))))
