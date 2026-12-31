import { assert, assertEquals } from "jsr:@std/assert@1"
import { wordsFor } from "../words.ts"

Deno.test("the member's language; English when it is not known", () => {
  assertEquals(wordsFor("practitioner_message", "fr").title, "Un message pour vous")
  assertEquals(wordsFor("practitioner_message", "fr-CH").title, "Un message pour vous")
  for (const unknown of [null, undefined, "", "de", 3]) assertEquals(wordsFor("care_plan_update", unknown).title, "Your plan has changed")
})

Deno.test("a kind nobody wrote words for says nothing of itself", () => {
  for (const type of ["lab", "constructor", "__proto__", ""]) assertEquals(wordsFor(type, "fr").title, "Du nouveau pour vous")
})

Deno.test("the text of the row never leaves", async () => {
  const code = await Deno.readTextFile(new URL("../index.ts", import.meta.url))
  assert(!/n\.title|n\.body|type,title|title,body/.test(code))
})
