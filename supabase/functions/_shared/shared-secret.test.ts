// The shared-secret check used by every pg_cron / pg_net caller: refuses when the secret is unset,
// compares in constant time, and reads the same header name as before.
import { assertEquals } from "jsr:@std/assert@1"
import { hasSharedSecret, secretEquals } from "./shared-secret.ts"

const req = (value?: string) => new Request("https://example.test/", { method: "POST", headers: value === undefined ? {} : { "x-report-secret": value } })

Deno.test("an unset or empty secret refuses everything, including an empty header", () => {
  Deno.env.delete("REPORT_SECRET")
  assertEquals(hasSharedSecret(req("")), false)
  assertEquals(hasSharedSecret(req("undefined")), false)
  assertEquals(hasSharedSecret(req()), false)
  Deno.env.set("REPORT_SECRET", "")
  assertEquals(hasSharedSecret(req("")), false)
})

Deno.test("only the exact secret in x-report-secret passes", () => {
  Deno.env.set("REPORT_SECRET", "s3cret-value")
  assertEquals(hasSharedSecret(req("s3cret-value")), true)
  assertEquals(hasSharedSecret(req("s3cret-valuE")), false)
  assertEquals(hasSharedSecret(req("s3cret")), false)
  assertEquals(hasSharedSecret(req()), false)
  assertEquals(hasSharedSecret(new Request("https://example.test/", { headers: { authorization: "s3cret-value" } })), false)
  Deno.env.delete("REPORT_SECRET")
})

Deno.test("secretEquals handles missing values and non-ASCII", () => {
  assertEquals(secretEquals(null, "a"), false)
  assertEquals(secretEquals("a", undefined), false)
  assertEquals(secretEquals("é", "é"), true)
  assertEquals(secretEquals("é", "e"), false)
})
