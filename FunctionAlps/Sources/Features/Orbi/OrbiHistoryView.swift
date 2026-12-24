import SwiftUI

/// The last 24 hours: by the hour, what was said and what it became, in the colour of its kind. All of it can be erased.
struct OrbiHistoryView: View {
    let model: OrbiModel
    let onBack: () -> Void
    @State private var erasing = false
    @Environment(\.orbiPaint) private var paint
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.groundInk) private var inks

    var body: some View {
        let entries = model.log.shown(now: Date())
        VStack(spacing: 0) {
            bar(entries.isEmpty)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    head
                    if entries.isEmpty {
                        Text(String(localized: "orbi.day.none", defaultValue: "Nothing yet. What you tell me shows here for a day."))
                            .font(FATypography.sans(17, relativeTo: .body)).fixedSize(horizontal: false, vertical: true).padding(.top, 16)
                    }
                    ForEach(OrbiDayPage.parts(entries, now: Date())) { part in
                        if let title = part.title {
                            Text(title).font(FATypography.sans(14, .medium, relativeTo: .footnote)).padding(.leading, 61).padding(.top, 26)
                                .accessibilityAddTraits(.isHeader)
                        }
                        ForEach(part.entries) { OrbiDayRow(entry: $0, dark: paint.dark) }
                    }
                    Text(String(localized: "orbi.day.kept", defaultValue: "Stays on your phone, erased after 24 h")).font(FATypography.sans(14, relativeTo: .footnote))
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.top, 28)
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .seatsOrbi(mood: .idle, tone: paint.orb, level: { 0 }, onTap: onBack)
        }
        .foregroundStyle(inks.ink)
        .confirmationDialog(String(localized: "orbi.day.erase.ask", defaultValue: "Erase your last 24 hours with Orbi?"), isPresented: $erasing, titleVisibility: .visible) {
            Button(String(localized: "orbi.day.erase", defaultValue: "Erase all"), role: .destructive) { model.clearLog() }
            Button(String(localized: "action.cancel", defaultValue: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "orbi.day.erase.note", defaultValue: "What was logged in the app stays."))
        }
    }

    private func bar(_ empty: Bool) -> some View {
        HStack {
            OrbiRound(symbol: "chevron.left", label: String(localized: "orbi.day.back", defaultValue: "Back to Orbi"), action: onBack)
            Spacer()
            if !empty { OrbiLink(title: String(localized: "orbi.day.erase", defaultValue: "Erase all")) { erasing = true } }
        }
        .padding(.horizontal, 16).padding(.top, 4)
    }

    private var head: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(String(localized: "orbi.day.title", defaultValue: "Your last 24 hours")).font(FATypography.display(32, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize { OrbiSeat(size: 112) }
        }
        .padding(.bottom, 6)
    }
}

private struct OrbiDayRow: View {
    let entry: OrbiLog.Entry
    let dark: Bool
    @Environment(\.orbiPaint) private var paint
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(entry.at.formatted(date: .omitted, time: .shortened)).font(FATypography.sans(14, relativeTo: .footnote)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: typeSize.isAccessibilitySize ? 74 : 46, alignment: .trailing)
            stroke
            VStack(alignment: .leading, spacing: 2) {
                Text(OrbiDayPage.said(entry)).font(FATypography.sans(14.5, relativeTo: .footnote)).lineLimit(2)
                Text(OrbiDayPage.became(entry)).font(FATypography.display(20, relativeTo: .title3)).lineLimit(3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .modifier(CheckinHush(paint: paint))
        .padding(.top, 16)
        .accessibilityElement(children: .combine)
    }

    private var stroke: some View {
        let marks = OrbiTone.marks(kinds: entry.done.map(\.kind), dark: dark)
        return VStack(spacing: 0) {
            ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in Color(mark) }
        }
        .frame(width: 5)
        .clipShape(Capsule())
        .shadow(color: Color(marks[0]).opacity(dark ? 0.5 : 0), radius: 7)
        .accessibilityHidden(true)
    }
}
