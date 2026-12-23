import SwiftUI

// The other parts of an "About <signal>" page. Every sentence is the content's; the app adds only the headings.

/// "What it feels like": the signal's own instrument twice, high and low, each in the colours and the movement Home gives that
/// level. The content's own words name the two ends (on Stress the good end is "Calm"); the drawings are examples, not the member's.
struct SignalFeels: View {
    let about: SignalAboutKey
    let content: SignalExplanation.Content

    var body: some View {
        VStack(spacing: 12) {
            if !content.feelsHigh.isEmpty {
                card(content.feelsHighLabel ?? String(localized: "signal.about.high", defaultValue: "High"), content.feelsHigh, level: 9)
            }
            if !content.feelsLow.isEmpty {
                card(content.feelsLowLabel ?? String(localized: "signal.about.low", defaultValue: "Low"), content.feelsLow, level: 2)
            }
        }
    }

    private func card(_ word: String, _ text: String, level: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(word).font(FATypography.display(25, relativeTo: .title2))
            Text(text).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(3)
            drawing(level).padding(.top, 10)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .foregroundStyle(Color.white)
        .background {
            if let kind = about.trendSignal?.kind {
                AboutSignalGround(kind: kind, score: Double(level), clearFrom: 0.55)
            } else {
                AboutGround(theme: level > 5 ? .other : .low)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func drawing(_ level: Int) -> some View {
        if let kind = about.trendSignal?.kind {
            AboutInstrument(kind: kind, score: Double(level))
        } else {
            FeelingRing(values: FeelingValues(values: Dictionary(uniqueKeysWithValues: FeelingValues.order.map { ($0, level) })), theme: .day, onPhoto: true, size: 124)
                .frame(maxWidth: .infinity)
        }
    }
}

/// "On your plate" (Energy): what each part does, in the colours the macros have everywhere, then the one rule to keep.
struct SignalPlate: View {
    let content: SignalExplanation.Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let intro = content.plateIntro {
                Text(intro).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            }
            let columns = typeSize.isAccessibilitySize ? 1 : 2
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(Array(stride(from: 0, to: content.plate.count, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(start..<min(start + columns, content.plate.count), id: \.self) { card(content.plate[$0]) }
                    }
                }
            }
            if let rule = content.plateRule { self.rule(rule).padding(.top, 8) }
        }
    }

    private func card(_ item: SignalExplanation.PlateItem) -> some View {
        let look = Self.look(item.key)
        return VStack(alignment: .leading, spacing: 10) {
            Text(item.title).font(FATypography.display(23, relativeTo: .title2)).lineLimit(1).minimumScaleFactor(0.7)
            FuelInstrument(kind: look.drawing, value: 0.7).frame(height: 42)
            Text(item.line).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(2)
            Spacer(minLength: 4)
            if !item.evidence.isEmpty {
                Text(SignalEvidence(raw: item.evidence).phrase).font(FATypography.sans(13, .medium, relativeTo: .footnote))
            }
        }
        .fixedSize(horizontal: false, vertical: typeSize.isAccessibilitySize)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Color.white)
        .background { FuelGround(look.ground) }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private static func look(_ key: String) -> (ground: FuelGround.Look, drawing: FuelInstrument.Kind) {
        switch key {
        case "carbs": (.carbs, .grain)
        case "protein": (.protein, .beads)
        case "fat": (.fat, .oil)
        case "fibre": (.fibre, .strands)
        default: (.green, .oil)
        }
    }

    private func rule(_ rule: SignalExplanation.PlateRule) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !rule.title.isEmpty { Text(rule.title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)) }
            Text(rule.line).font(FATypography.display(rule.line.count > 130 ? 21 : 25, relativeTo: .title2)).lineSpacing(3)
            if !rule.evidence.isEmpty {
                Text(SignalEvidence(raw: rule.evidence).phrase).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// One small gesture: a bar in the colour of what it touches, the words, then + (or, once in the plan, how often it was done).
struct SignalActionRow: View {
    let text: String
    let theme: SignalTheme
    let added: Bool
    let days: SignalActionDays?
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: open) {
            HStack(spacing: 16) {
                Capsule()
                    .fill(LinearGradient(colors: [Color(hex: theme.bar.from), Color(hex: theme.bar.to)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 8, height: 44)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(text).font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                    if added, typeSize.isAccessibilitySize { inPlan }
                    if let days {
                        Text(String(localized: "signal.about.done", defaultValue: "Done \(days.count) of the last \(days.done.count) days"))
                            .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !added {
                    Image(systemName: "plus").font(.system(size: 19, weight: .medium)).foregroundStyle(Color.white)
                        .frame(width: 48, height: 48)
                        .background(HomeTheme.day.button, in: Circle())
                } else if !typeSize.isAccessibilitySize {
                    inPlan.frame(maxWidth: 104, alignment: .trailing).multilineTextAlignment(.trailing)
                }
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityHint(String(localized: "signal.about.add.hint", defaultValue: "Opens the action"))
    }

    private var inPlan: some View {
        Text(String(localized: "signal.about.added", defaultValue: "In your day"))
            .font(FATypography.sans(14, .semibold, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.green)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var spoken: String {
        var parts = [text]
        if added { parts.append(String(localized: "signal.about.added", defaultValue: "In your day")) }
        if let days { parts.append(String(localized: "signal.about.done", defaultValue: "Done \(days.count) of the last \(days.done.count) days")) }
        return parts.joined(separator: ", ")
    }
}

/// A read of the library on its own cover (owner, 2026-12-23): the coloured ground of what it is about, a soft light and one
/// of the app's fine drawings, then its title and reading time.
struct SignalRelatedCard: View {
    let article: LibraryArticle
    let cover: RelatedCover

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        VStack(alignment: .leading, spacing: 4) {
            FineArt(cover.art)
                .frame(maxWidth: .infinity)
                .frame(height: 112)
                .padding(.bottom, 8)
            Text(article.title).font(FATypography.display(22, relativeTo: .title2))
            Text(meta).font(FATypography.sans(14, relativeTo: .footnote))
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                AboutGround(theme: cover.theme)
                RadialGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0)], center: UnitPoint(x: 0.72, y: 0.08), startRadius: 0, endRadius: 190)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .clipShape(shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private var meta: String {
        let minutes = article.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") }
        return [String(localized: "signal.about.fromLibrary", defaultValue: "From your library"), minutes].compactMap { $0 }.joined(separator: " · ")
    }
}

/// The sources, folded under one line.
struct SignalSources: View {
    let sources: [String]
    @State private var open = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { open.toggle() }
            } label: {
                HStack {
                    Text(String(localized: "signal.about.sources.count", defaultValue: "Sources (\(sources.count))")).font(FATypography.sans(17, relativeTo: .body))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? String(localized: "signal.about.why.open", defaultValue: "Expanded")
                                     : String(localized: "signal.about.why.closed", defaultValue: "Collapsed"))
            if open {
                ForEach(Array(sources.enumerated()), id: \.offset) { _, source in
                    Text(source).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
