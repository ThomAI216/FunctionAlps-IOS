// What a notification from the clinic says on a locked screen, by its kind and in the member's language (owner, 2026-12-31). The words of the row are never
// sent: until then they left in English for everybody, and one could name a supplement or a result. The page it opens is the row's own route.
type Words = { title: string; body: string }

const WORDS: Record<string, { en: Words; fr: Words }> = {
  practitioner_message: { en: { title: "A message for you", body: "From your practitioner." }, fr: { title: "Un message pour vous", body: "De votre praticien·ne." } },
  report_ready: { en: { title: "Your report is ready", body: "Your practitioner shared it with you." }, fr: { title: "Votre rapport est prêt", body: "Votre praticien·ne l'a partagé avec vous." } },
  care_plan_update: { en: { title: "Your plan has changed", body: "Your practitioner updated it." }, fr: { title: "Votre plan a changé", body: "Votre praticien·ne l'a mis à jour." } },
  meal_needs_input: { en: { title: "One question about your meal", body: "One word is enough to finish." }, fr: { title: "Une question sur votre repas", body: "Un mot suffit pour finir." } },
}
const OTHER = { en: { title: "Something new for you", body: "It is in the app." }, fr: { title: "Du nouveau pour vous", body: "C'est dans l'app." } }

export function wordsFor(type: string, language: unknown): Words {
  const kind = Object.hasOwn(WORDS, type) ? WORDS[type] : OTHER
  return typeof language === "string" && /^fr/i.test(language.trim()) ? kind.fr : kind.en
}
