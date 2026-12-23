// The switch of the web research, read by both functions: supplement-identify offers it, supplement-research does it.
export const researchOpen = (): boolean => Deno.env.get("SUPPLEMENT_RESEARCH_ENABLED") === "true" && !!Deno.env.get("ANTHROPIC_API_KEY")

/** The check digit of an EAN, UPC or GTIN: tells a typed barcode from any other long number. */
export function isBarcode(text: string): boolean {
  if (!/^(?:\d{8}|\d{12,14})$/.test(text)) return false
  const digits = [...text].map(Number)
  const check = digits.pop()!
  const sum = digits.reverse().reduce((total, d, i) => total + d * (i % 2 === 0 ? 3 : 1), 0)
  return (10 - (sum % 10)) % 10 === check
}
