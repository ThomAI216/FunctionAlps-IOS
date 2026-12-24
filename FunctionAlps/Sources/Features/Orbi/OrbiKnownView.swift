import SwiftUI

/// What Orbi knows: of today, this week, this month, and in general. What was worked out from the day is said; what they told him can be put right or forgotten,
/// line by line. The same on his page and in Profile.
struct OrbiKnownView: View {
    let parts: [OrbiKnown.Part]
    var busy: Set<String> = []
    let onCorrect: (OrbiKnown.Note, String) -> Void
    let onForget: (OrbiKnown.Note) -> Void
    @State private var edits: String?
    @State private var text = ""
    @Environment(\.groundInk) private var inks

    private var shown: [OrbiKnown.Part] {
        OrbiKnown.Scope.allCases.compactMap { scope in parts.first { $0.scope == scope && !($0.facts.isEmpty && $0.notes.isEmpty) } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            if shown.isEmpty {
                Text(String(localized: "orbi.knows.nothing", defaultValue: "Nothing yet. What you tell me that stays useful will stand here.")).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4)
            }
            ForEach(shown, id: \.scope) { part in section(part) }
        }
        .foregroundStyle(inks.ink)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func section(_ part: OrbiKnown.Part) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title(part.scope)).font(FATypography.display(25, relativeTo: .title2)).accessibilityAddTraits(.isHeader).padding(.bottom, 6)
            ForEach(part.facts, id: \.self) { fact in
                Text(fact).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).padding(.vertical, 6)
            }
            ForEach(part.notes) { note in
                OrbiRule()
                if edits == note.id { field(note) } else { line(note) }
            }
        }
    }

    private func title(_ scope: OrbiKnown.Scope) -> String {
        switch scope {
        case .day: String(localized: "orbi.knows.day", defaultValue: "Today")
        case .week: String(localized: "orbi.knows.week", defaultValue: "This week")
        case .month: String(localized: "orbi.knows.month", defaultValue: "This month")
        case .general: String(localized: "orbi.knows.general", defaultValue: "In general")
        case .habits: String(localized: "orbi.knows.habits", defaultValue: "As usual")
        }
    }

    private func line(_ note: OrbiKnown.Note) -> some View {
        HStack(spacing: 4) {
            // A habit is counted, not said: it is only forgotten.
            Button { if note.kind != OrbiKnown.Note.habit { text = note.text; edits = note.id } } label: {
                Text(note.text).font(FATypography.sans(16.5, relativeTo: .body)).lineSpacing(3).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(note.kind == OrbiKnown.Note.habit ? "" : String(localized: "orbi.letter.edit", defaultValue: "Change it"))
            if busy.contains(note.id) { ProgressView().tint(inks.ink).frame(width: 44, height: 44) } else { OrbiRemove(name: note.text) { onForget(note) } }
        }
    }

    private func field(_ note: OrbiKnown.Note) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("", text: $text, prompt: Text(note.text).foregroundStyle(inks.muted), axis: .vertical)
                .lineLimit(1...4)
                .font(FATypography.sans(16.5, relativeTo: .body)).tint(inks.ink)
                .padding(.vertical, 12)
                .accessibilityLabel(note.text)
            HStack(spacing: 24) {
                OrbiLink(title: String(localized: "action.done", defaultValue: "Done")) {
                    let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    edits = nil
                    if !words.isEmpty, words != note.text { onCorrect(note, words) }
                }
                OrbiLink(title: String(localized: "action.cancel", defaultValue: "Cancel")) { edits = nil }
            }
        }
    }
}
