import SwiftUI

/// The score's page: its six signals, each on Home's colour of the member's level with the number the ring of Trends shows and
/// its own small instrument; without an answer it waits, as on Home. A tap opens that signal.
struct SignalSixGrid: View {
    let page: TrendsEngine.Page?
    /// The signals the practice has an explanation for.
    let published: Set<TrendSignal>
    let open: (Route) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let signals = FeelingValues.order.compactMap(TrendSignal.init)
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: signals.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(signals[start..<min(start + columns, signals.count)], id: \.self) { card($0) }
                }
            }
        }
    }

    private func card(_ signal: TrendSignal) -> some View {
        let kind = signal.kind
        let level = page?.ringValues[kind]
        // The same reading as the ring of Trends.
        let number = level.map { TrendsFormat.whole(TrendsEngine.reading(signal, marker: Double(FeelingValues.stored($0)))) }
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        return Button { open(SignalAboutLinks.route(to: signal, published: published.contains(signal))) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text(SignalText.title(kind)).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    .lineLimit(1).minimumScaleFactor(0.7)
                instrument(kind, level: level)
                Text(number ?? "–").font(.system(size: 40, weight: .light)).tracking(-1.5).monospacedDigit()
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(level == nil ? Color(hex: 0x2A3B34) : Color.white)
            .background {
                if let level {
                    AboutSignalGround(kind: kind, score: Double(level))
                } else {
                    SignalWaitingGround(kind: kind)
                }
            }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(signal, number: number))
        .accessibilityAddTraits(.isButton)
    }

    /// Home's drawing at its own size, made smaller where the card is narrower or lower than it.
    private func instrument(_ kind: SignalKind, level: Int?) -> some View {
        let size = SignalInstrument.size(for: kind)
        return GeometryReader { geo in
            let scale: CGFloat = min(1, geo.size.width / size.width, geo.size.height / size.height)
            SignalInstrument(kind: kind, score: Double(level ?? 7), waiting: level == nil)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: 64)
    }

    private func spoken(_ signal: TrendSignal, number: String?) -> String {
        guard let number else { return "\(SignalText.title(signal.kind)), \(SignalText.question(signal.kind))" }
        let unit = signal == .digestion
            ? String(localized: "trends.score.outOf", defaultValue: "out of 100")
            : String(localized: "trends.score.outOfTen", defaultValue: "out of 10")
        return "\(SignalText.title(signal.kind)), \(number) \(unit)"
    }
}

/// The end of a signal's page: the other five, by name.
struct SignalOthersRow: View {
    let about: SignalAboutKey
    /// The signals the practice has an explanation for.
    let published: Set<TrendSignal>
    let open: (Route) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "signal.about.others", defaultValue: "The other signals"))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            FlowLayout(spacing: 18) {
                ForEach(SignalAboutLinks.others(than: about), id: \.self) { signal in
                    Button { open(SignalAboutLinks.route(to: signal, published: published.contains(signal))) } label: {
                        Text(SignalText.title(signal.kind))
                            .font(FATypography.sans(16, .semibold, relativeTo: .callout))
                            .foregroundStyle(HomeTheme.day.green)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
