import SwiftUI

/// The last 24 hours: by the hour, what was said and what it became, each on a large card. All of it can be erased.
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
                            Text(title).font(FATypography.sans(14, .medium, relativeTo: .footnote)).padding(.top, 26)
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

/// One entry of the day: the hour and their words, then each thing it became on the large ground of its kind.
private struct OrbiDayRow: View {
    let entry: OrbiLog.Entry
    let dark: Bool
    @Environment(\.orbiPaint) private var paint

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.at.formatted(date: .omitted, time: .shortened)).font(FATypography.sans(14, .medium, relativeTo: .footnote)).monospacedDigit()
                Text(OrbiDayPage.said(entry)).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).lineLimit(6)
            }
            .fixedSize(horizontal: false, vertical: true)
            .modifier(CheckinHush(paint: paint))
            if entry.done.isEmpty {
                Text(OrbiDayPage.became(entry)).font(FATypography.display(18, relativeTo: .headline)).lineLimit(4).fixedSize(horizontal: false, vertical: true).modifier(CheckinHush(paint: paint))
            }
            ForEach(Array(entry.done.enumerated()), id: \.offset) { _, done in thing(done) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 22)
        .accessibilityElement(children: .combine)
    }

    private func thing(_ done: OrbiLog.Done) -> some View {
        let kind = OrbiAct.Kind(rawValue: done.kind)
        return OrbiDeepCard(tone: kind.map(OrbiTone.init) ?? .plan) {
            VStack(alignment: .leading, spacing: 4) {
                Text(done.title).font(FATypography.display(28, relativeTo: .title))
                if done.undone == true { Text(String(localized: "orbi.undone", defaultValue: "Taken back.")).font(FATypography.sans(16, relativeTo: .body)) }
            }
            .padding(.trailing, 110)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .overlay(alignment: .topTrailing) { if let kind { OrbiFigureView(figure: OrbiCardWords.figure(kind)).frame(width: 110, height: 92) } }
        }
    }
}
