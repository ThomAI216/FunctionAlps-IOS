// checkin-extract — serves ./extract.ts (the request, the menu check and the parse live there, unit-tested).
// verify_jwt stays ON (not in NO_JWT), and the caller must also be a signed-in member: the anon key is a valid
// JWT too, and this function spends AI credit on whatever it is sent.
// Before the model: the member's yes to health data, "AI off" (the two questions Orbi asks), then the day's count.
import { takeOne } from "../_shared/ai-count.ts"
import { claudeFor } from "../_shared/orbi-anthropic.ts"
import { lang, memberMayUseAi } from "../food-day/ai.ts"
import { memberDoor } from "../food-day/http.ts"
import { extractFromNote, LIMITS } from "./extract.ts"

Deno.serve(memberDoor("checkin-extract", LIMITS.bodyChars, (body, db, userId) =>
  extractFromNote(body, {
    gate: async () => (await memberMayUseAi(db, lang((body as { locale?: unknown }).locale))) ?? (await takeOne(db, "checkin_words")),
    claude: () => claudeFor(db, userId),
  })))
