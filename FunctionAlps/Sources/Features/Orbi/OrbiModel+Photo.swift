import Foundation

// The photo a card is about.
extension OrbiModel {
    func hasPhoto(_ ref: String) -> Bool { memory[ref]?.photo != nil }
    func photo(_ ref: String) -> Data? { memory[ref]?.photo }

    /// A photo from Orbi's camera or the library. A card that asked for a meal's photo gets it; else he says what he sees, or reads the menu he was told it is.
    func photographed(_ jpeg: Data, for aim: OrbiAim, words: String) async {
        self.aim = nil
        if aim.of == "meal", let ref = aim.ref { took(jpeg, ref: ref); return }
        if let ref = aim.ref { leaveIt(ref) }
        await show(jpeg, words: words, of: aim.of == "menu" ? "menu" : nil)
    }

}
