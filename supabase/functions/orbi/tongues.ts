// orbi — which of the four languages was spoken. Small words decide, the ones people use without thinking: names of foods, exercises and times travel between languages.
import { normalise, type Speech } from "../nutrition-coach/guard.ts"

export const SPEECH = ["fr", "en", "de", "it"] as const
export type { Speech }

const words = (list: string) => new Set(list.split(" "))
/** The small words of each; what two share ("la", "in", "a") counts for each. */
const TELL: Record<Speech, Set<string>> = {
  fr: words("je j ai mon ma mes et est c les des du une pas que qu qui pour avec dans sur au aux ce cette suis etait ete fait bu mange dormi bien tres plus moins aujourd hui demain hier matin soir midi oui merci il y elle nous vous tu toi moi peux veux voudrais aimerais faut quoi comment pourquoi ou deux trois encore deja puis ensuite apres avant peu beaucoup rien le la de un en ne n l d s t m a se sans me te chez vers quand aussi mais bon tout on sais ton ta tes"),
  en: words("i my the and is was were it s to of for with have had did do not don t this that what how why you your can could would like want need please today tomorrow yesterday morning evening then after before some any more less just already slept drank ate went good bad very yes thanks me am been a in on at by an he we they m re ve ll but so if got took no nothing there"),
  de: words("ich mein meine meinen meiner und ist war das der die den dem ein eine einen nicht mit fur auf im zu zum zur habe hatte hab bin wie was warum heute morgen gestern abend mittag dann nach vor noch schon sehr gut schlecht geschlafen getrunken gegessen gemacht ja danke bitte mir mich du sie es kann mochte will brauche paar mehr weniger auch aber nur am um uhr kein keine an aus bei des wir ihr dein wenn oder weil wieder gar so total in sind haben soll"),
  it: words("io mio mia miei mie e sono era il lo gli le un uno una non che per con nel nella al alla di del della ho hai avevo ieri oggi domani mattina sera pranzo poi dopo prima ancora gia molto bene male dormito bevuto mangiato fatto si grazie mi ti cosa come perche posso vorrei voglio bisogno piu meno anche ma solo qualche alle dalle sto stato stata la da in a dei degli delle nei sul sulla se ci mai ogni tutto questo quello fa riesco devo quanto quanta l d"),
}

/** Null = too little to tell. A sentence in two languages is of the one with most of the small words. */
export function languageOf(text: string): Speech | null {
  // A letter on its own is a word only as people write them ("j'ai", "I", "y"): "m g", "a, b, c" are none.
  const said = (normalise(text).match(/[a-zß]+'?/g) ?? []).filter((w) => w.length > 1 || ["i", "a", "y", "e", "o"].includes(w)).map((w) => w.replace("'", ""))
  const score = (l: Speech) => said.filter((w) => TELL[l].has(w)).length
  const ranked = SPEECH.map((l) => ({ l, n: score(l) })).sort((a, b) => b.n - a.n)
  if (ranked[0].n === 0 || ranked[0].n === ranked[1].n) return null
  // One small word among many others is a name, not a language.
  return ranked[0].n >= 2 || said.length <= 4 ? ranked[0].l : null
}

/** The language of these words, else what the ear says, else the one spoken so far, else the app's. */
export function speechOf(text: string, heard: unknown, earlier: string[], app: Speech): Speech {
  const now = languageOf(text)
  if (now) return now
  if ((SPEECH as readonly unknown[]).includes(heard)) return heard as Speech
  for (const said of [...earlier].reverse()) { const l = languageOf(said); if (l) return l }
  return app
}

/** One rule in the four languages: the French and English of `base`, the German and Italian of the rest. */
export const four = (base: RegExp, ...others: RegExp[]): RegExp => new RegExp([base, ...others].map((r) => `(?:${r.source})`).join("|"))
