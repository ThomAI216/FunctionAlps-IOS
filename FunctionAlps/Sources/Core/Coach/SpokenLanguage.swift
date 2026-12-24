import Foundation

/// Which of the four languages words are in, by the small ones people use without thinking. The lists are the server's (`supabase/functions/orbi/tongues.ts`); a server test compares them.
enum SpokenLanguage: String, CaseIterable, Sendable {
    case french = "fr", english = "en", german = "de", italian = "it"

    /// Nil = too little to tell.
    static func of(_ text: String) -> SpokenLanguage? {
        let said = CoachGuard.normalise(text).split { !($0.isASCII && $0.isLetter) && $0 != "ß" }.map(String.init)
        let ranked = allCases.map { language in (language, said.filter { language.small.contains($0) }.count) }.sorted { $0.1 > $1.1 }
        guard ranked[0].1 > 0, ranked[0].1 > ranked[1].1, ranked[0].1 >= 2 || said.count <= 4 else { return nil }
        return ranked[0].0
    }

    private var small: Set<String> { Self.lists[self] ?? [] }
    private static let lists: [SpokenLanguage: Set<String>] = [.french: words(fr), .english: words(en), .german: words(de), .italian: words(it)]
    private static func words(_ list: String) -> Set<String> { Set(list.split(separator: " ").map(String.init)) }

    private static let fr: String = "je j ai mon ma mes et est c les des du une pas que qu qui pour avec dans sur au aux ce cette suis etait ete fait bu mange dormi bien tres plus moins aujourd hui demain hier matin soir midi oui merci il y elle nous vous tu toi moi peux veux voudrais aimerais faut quoi comment pourquoi ou deux trois encore deja puis ensuite apres avant peu beaucoup rien le la de un en ne n l d s t m a se sans me te chez vers quand aussi mais bon tout on sais ton ta tes"
    private static let en: String = "i my the and is was were it s to of for with have had did do not don t this that what how why you your can could would like want need please today tomorrow yesterday morning evening then after before some any more less just already slept drank ate went good bad very yes thanks me am been a in on at by an he we they m re ve ll but so if got took no nothing there"
    private static let de: String = "ich mein meine meinen meiner und ist war das der die den dem ein eine einen nicht mit fur auf im zu zum zur habe hatte hab bin wie was warum heute morgen gestern abend mittag dann nach vor noch schon sehr gut schlecht geschlafen getrunken gegessen gemacht ja danke bitte mir mich du sie es kann mochte will brauche paar mehr weniger auch aber nur am um uhr kein keine an aus bei des wir ihr dein wenn oder weil wieder gar so total in sind haben soll"
    private static let it: String = "io mio mia miei mie e sono era il lo gli le un uno una non che per con nel nella al alla di del della ho hai avevo ieri oggi domani mattina sera pranzo poi dopo prima ancora gia molto bene male dormito bevuto mangiato fatto si grazie mi ti cosa come perche posso vorrei voglio bisogno piu meno anche ma solo qualche alle dalle sto stato stata la da in a dei degli delle nei sul sulla se ci mai ogni tutto questo quello fa riesco devo quanto quanta l d"
}
