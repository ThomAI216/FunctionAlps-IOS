import Foundation

/// One answer Orbi set, with what stood there before: enough to take it back.
struct OrbiFill: Sendable, Equatable {
    let path: String
    let before: Double?
    let after: Double?
    let pickedBefore: [String]
    let pickedAfter: [String]
}

/// Orbi everywhere (docs/orbi.md) fills this same check-in: what the member says now replaces an earlier answer, also one they moved
/// with a finger: "no, that was a seven" has to be able to change it (owner, 2026-12-24).
extension CheckinPageModel {
    /// `score`: the figure they said themselves, one to ten, for the first of these answers; it is kept as it was said.
    func orbiFill(_ proposal: NoteExtraction.Proposal, score: Int? = nil) -> [OrbiFill] {
        var said = proposal
        // The morning's words for mood and energy, told about yesterday, go to the daily sliders.
        if sheet.kind == .daily {
            for (morning, daily) in [("feeling.mood", "mood.mood"), ("feeling.energy", "energy.body")] {
                if let index = said.sliders.removeValue(forKey: morning) { said.sliders[daily] = index }
            }
        }
        let before = sheet
        var next = sheet
        let chosen: [String] = said.pills.filter { !$0.value.isEmpty }.map(\.key)
        let spoken: [String] = Array(said.sliders.keys) + chosen
        let again = spoken.filter { next.slider($0) != nil || !next.picked($0).isEmpty }
        next.clear(again)
        let filled = next.fill(from: said)
        if let score, let path = said.sliders.keys.sorted().first, filled.contains(path) {
            next.setSlider(path, Double(FeelingValues.stored(CheckinSheet.card(of: path).shown(score))))
        }
        // What could not be filled again keeps the answer it had.
        for path in again where !filled.contains(path) {
            if before.slider(path) != nil { next.setSlider(path, before.slider(path)) } else { next.setPicked(path, before.picked(path)) }
        }
        let fills = filled.map {
            OrbiFill(path: $0, before: before.slider($0), after: next.slider($0), pickedBefore: before.picked($0), pickedAfter: next.picked($0))
        }.filter { $0.before != $0.after || $0.pickedBefore != $0.pickedAfter }
        if next != sheet { edit { $0 = next } }
        return fills
    }

    /// Takes back what is still exactly as Orbi left it.
    func orbiUndo(_ fills: [OrbiFill]) {
        edit { sheet in
            // Choices first: once its slider is gone, some choices no longer know whose they were.
            for fill in fills.reversed() where fill.after == nil && sheet.picked(fill.path) == fill.pickedAfter { sheet.setPicked(fill.path, fill.pickedBefore) }
            for fill in fills.reversed() where fill.after != nil && sheet.slider(fill.path) == fill.after { sheet.setSlider(fill.path, fill.before) }
        }
    }

    /// The hours they told. An end they did not name keeps what it had. Returns what stood there before.
    func orbiNight(_ told: OrbiNight) -> SleepSpecials {
        let before = sheet.night.specials
        edit { $0.night.specials = told.into(before) }
        return before
    }

    /// As it was, when nobody has changed it since.
    func orbiNight(undo told: OrbiNight, before: SleepSpecials) {
        let left = told.into(before), now = sheet.night.specials
        guard now.bedTime == left.bedTime, now.wakeTime == left.wakeTime else { return }
        edit { sheet in
            sheet.night.specials.bedTime = before.bedTime
            sheet.night.specials.wakeTime = before.wakeTime
            sheet.night.specials.durationMin = before.durationMin
        }
    }

    /// Today's note, with a sentence added.
    func orbiNote(add words: String) {
        edit { $0.note = $0.note.isEmpty ? words : $0.note + "\n\n" + words }
    }

    func orbiNote(remove words: String) {
        edit { sheet in
            guard let range = sheet.note.range(of: words, options: .backwards) else { return }
            sheet.note.removeSubrange(range)
            sheet.note = sheet.note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
