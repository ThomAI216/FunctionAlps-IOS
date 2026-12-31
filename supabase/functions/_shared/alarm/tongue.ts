/** Which of six languages a sentence is in, by its small words. For the language of an answer, and for what may be read at all. */
export type Tongue = 'en' | 'fr' | 'de' | 'it' | 'es' | 'pt'
/** First the words only one of them has (two points), then the shared ones (one). Folded: no accents, lower case. */
const SMALL: Readonly<Record<Tongue, readonly [own: string, shared: string]>> = {
  en: ["i i'm i've i'd my the and of is was am are had have it with not this that you your don't didn't can't haven't from at after before since just feel felt slept woke want would like today been but too more my work she they his her him what how", 'to for no in on a me so all he'],
  fr: ["je j'ai j' c'est moi mon ma mes les une des du et est suis pas ne pour dans sur avec ca cela elle qu' d'un d'une n'ai n'est mal tres mais aujourd'hui depuis j'aimerais voudrais veux ai etre sans", 'le la un plus que il me tout de en a si y'],
  de: ['ich bin habe und der das ein eine mein meine meiner mir mich nicht mehr ist mit zu auf von seit will kann es war bis uhr zwei drei einen einer sehr gut heute morgen hatte mochte wie dem den im', 'die in am'],
  it: ['io sono ho il lo gli di che mi mia mio per del della piu al ha sto alle dalle non dei delle bene oggi questo sul due nel ma anche vorrei voglio', 'la un una con e da a'],
  es: ['yo estoy el los las y muy desde quiero tengo esta ha mi hoy pero dos bien mas del se por hace cinco siento soy dia siempre sin comido nada', 'he la un una con que no me de en al ya'],
  pt: ['eu estou tenho os um uma nao meu minha com do da dos das ha sou foi quero consigo muito hoje mas isto ao pelo dois bem as minhas em sem sempre tomei comi bebi nada', 'o a e que no na me de para se mais'],
}
const POINTS = Object.fromEntries(Object.entries(SMALL).map(([tongue, [own, shared]]) => [tongue, new Map([...shared.split(' ').map((w) => [w, 1] as const), ...own.split(' ').map((w) => [w, 2] as const)])])) as Record<Tongue, Map<string, number>>

/** `text` is folded (alarm.ts, `plain`). Null when it says too little, or two are level. */
export function tongueOf(text: string): Tongue | null {
  const words = text.match(/[a-z]+(?:'[a-z]+)?/g) ?? []
  const score = (tongue: Tongue) => words.reduce((sum, word) => sum + (POINTS[tongue].get(word) ?? (/^(?:j|l|d|n|qu|c|m|s)'[a-z]/.test(word) && tongue === 'fr' ? 2 : 0)), 0)
  const [first, second] = (Object.keys(POINTS) as Tongue[]).map((tongue) => ({ tongue, points: score(tongue) })).sort((a, b) => b.points - a.points)
  return first.points > 0 && first.points > second.points ? first.tongue : null
}
/** Mostly letters of another script: Cyrillic, Arabic, Chinese… */
export const isOtherScript = (said: string): boolean => {
  const letters = said.match(/\p{L}/gu) ?? []
  return letters.length > 1 && letters.filter((c) => !/\p{Script=Latin}/u.test(c)).length > letters.length / 2
}
