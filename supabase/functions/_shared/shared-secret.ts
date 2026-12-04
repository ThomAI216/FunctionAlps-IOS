// Server-to-server authentication by a shared secret header (pg_cron / pg_net callers).
//
// PURE LEAF: no imports, so every function can use it without pulling a client in.
// Fail-closed: an unset or empty secret refuses every request, it never opens the door.

/** Constant-time comparison of a presented secret with the expected one. */
export function secretEquals(provided: string | null | undefined, expected: string | null | undefined): boolean {
  if (!expected || !provided) return false
  const a = new TextEncoder().encode(expected)
  const b = new TextEncoder().encode(provided)
  // Length leaks, which is immaterial for a fixed-length shared secret.
  if (a.length !== b.length) return false
  let diff = 0
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i]
  return diff === 0
}

/** True only when `header` carries the value of the env secret `envName`, and that secret is set. */
export function hasSharedSecret(req: Request, envName = "REPORT_SECRET", header = "x-report-secret"): boolean {
  return secretEquals(req.headers.get(header), Deno.env.get(envName))
}
