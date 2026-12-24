import Foundation

// While the member talks about how they feel, the squares of the check-in fill in at each breath, as they do on the check-in's own page and with the same
// reading (`checkin-extract`). It is a preview: nothing is written before Orbi's answer, which reads the whole of it again.
extension OrbiModel {
    /// One signal alone needs no squares.
    static let fewest = 2
    static let mostReads = 3

    func startHearing() {
        hearing = [:]
        hearingRead = ""
        hearingReads = 0
    }

    /// The member took a breath.
    func hear(_ words: String) async {
        let signals = OrbiEar.signals(OrbiEar.marks(in: words, french: french))
        guard signals.count >= Self.fewest, hearingReads < Self.mostReads, words != hearingRead else { return }
        // Words that need a person go nowhere; the talk stops them when it ends.
        let screened = SpokenGuard.screen(words)
        guard Self.stops(words) == nil, screened.reason == nil else { return }
        hearingRead = words
        hearingReads += 1
        let kind: CheckinSheet.Kind = MomentSlot.current(hour: HomeClock.hour()) == .morning ? .morning : .daily
        guard let said = try? await dependencies.checkins.extractFromNote(screened.words, menu: CheckinSheet.menu(kind)), hearingRead == words else { return }
        var sheet = CheckinSheet(kind: kind)
        _ = sheet.fill(from: said)
        for signal in OrbiTone.signals { if let step = sheet.step(signal) { hearing[signal] = step } }
    }
}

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

    /// Folded to its one line: what he offered in an earlier turn, or a menu whose dish was taken.
    func folds(_ card: OrbiCard) -> Bool {
        if unfolded.contains(card.ref) { return false }
        if card.state == .undone { return true }
        // What they told him stays whole.
        guard !card.isKept, card.state != .asks, card.state != .working else { return false }
        return conversation.earlierCards.contains(card.ref) || conversation.gaveWay(card)
    }
}
