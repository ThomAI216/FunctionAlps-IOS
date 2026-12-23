/**
 * "Any JSON object" as a response format for Infomaniak.
 *
 * Infomaniak refuses `{ type: "json_object" }` with a 400 on every call since 2026-12 ("no longer supported for
 * 'response_format.type', please use 'json_schema'"): that is what stopped "tell me" in the check-in on 2026-12-23.
 * The model is still held to one JSON object; each caller checks the fields itself, as before.
 * OpenAI still takes json_object (_shared/meals/meal-analysis.ts, ai-pricing.ts): those calls keep it.
 */
export const JSON_OBJECT_FORMAT = {
  type: "json_schema",
  json_schema: { name: "answer", strict: false, schema: { type: "object", additionalProperties: true } },
} as const
