import SwiftUI

/// The top of Trends: Home's ring, large, with the functional score in it, each signal named around it, and the curve under it.
/// A tap on a name puts that signal in the ring and in the curve; a tap in the middle brings the score back.
struct TrendsRing: View {
    let page: TrendsEngine.Page
    let onLearn: (SignalAboutKey) -> (() -> Void)?
    @State private var picked: SignalKind?

    private var values: FeelingValues { page.ringValues }
    private var signal: TrendSignal? { picked.flatMap(TrendSignal.init) }

    var body: some View {
        let line = page.line(signal)
        VStack(spacing: 0) {
            GeometryReader { geo in ring(width: geo.size.width) }
                .frame(height: 310)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            Text(line.averageLine)
                .font(FATypography.sans(14, relativeTo: .callout))
                .foregroundStyle(HomeTheme.day.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            TrendLineChart(line: line, kind: picked, height: 132, top: 30)
            let key: SignalAboutKey = signal.flatMap { SignalAboutKey(rawValue: $0.rawValue) } ?? .score
            if let learn = onLearn(key) { TrendTextLink(title: key.linkTitle, action: learn) }
        }
        .padding(.horizontal, -20)
    }

    // MARK: The ring

    /// Drawn for a 390-point page; it comes closer together on a narrower one.
    private func ring(width: CGFloat) -> some View {
        let scale = min(1, width / 390)
        return ZStack {
            FeelingRing(values: values, theme: .day, size: 224, picked: picked, tracks: false)
                .blur(radius: 10).opacity(0.42).offset(y: 6)
            FeelingRing(values: values, theme: .day, size: 224, picked: picked)
            middle
            ForEach(FeelingValues.order) { name($0) }
        }
        .frame(width: 390, height: 310)
        .scaleEffect(scale)
        .frame(width: width, height: 310)
    }

    private var middle: some View {
        let score = page.score
        let value: String, word: String, unit: String, title: String
        if let kind = picked, let signal {
            title = SignalText.title(kind)
            value = values[kind].map { TrendsFormat.whole(TrendsEngine.reading(signal, marker: Double(FeelingValues.stored($0)))) } ?? "–"
            word = values[kind].map { SignalText.word(kind, $0) } ?? ""
            unit = kind == .digestion ? Self.hundred : String(localized: "trends.score.outOfTen", defaultValue: "out of 10")
        } else {
            title = Self.scoreTitle
            value = score.value.map(String.init) ?? "–"
            word = score.value.map { SignalText.feeling(Double($0) / 10) } ?? ""
            // The score belongs to the newest day with an answer: said when that is not today.
            unit = score.day.map { $0 == page.today ? Self.hundred : TrendsFormat.relativeDay($0, today: page.today) } ?? Self.hundred
        }
        return Button { pick(nil) } label: {
            VStack(spacing: 0) {
                Text(title).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                Text(value).font(.system(size: 66, weight: .light)).tracking(-3).monospacedDigit().frame(height: 66)
                    .contentTransition(.numericText())
                Text(word).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                Text(unit).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            .foregroundStyle(HomeTheme.day.ink)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: 150, height: 150)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(picked != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(value) \(unit), \(word)")
        .accessibilityHint(picked == nil ? "" : String(localized: "trends.ring.back", defaultValue: "Back to your functional score"))
    }

    private static var hundred: String { String(localized: "trends.score.outOf", defaultValue: "out of 100") }
    private static var scoreTitle: String { String(localized: "trends.score.name", defaultValue: "Functional score") }

    private func name(_ kind: SignalKind) -> some View {
        let place = Self.place(kind)
        let on = picked == kind
        let word = values[kind].map { SignalText.word(kind, $0) } ?? "–"
        return Button { pick(on ? nil : kind) } label: {
            VStack(alignment: place.right ? .leading : .trailing, spacing: 0) {
                Text(SignalText.title(kind)).font(FATypography.sans(14, .semibold, relativeTo: .callout))
                    .underline(on)
                    .foregroundStyle(HomeTheme.day.ink)
                Text(word).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(width: 84, height: 48, alignment: place.right ? .leading : .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(picked == nil || on ? 1 : 0.55)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(SignalText.title(kind)), \(word)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .offset(x: place.x, y: place.y)
    }

    /// From the ring's middle, the mockup's own places.
    private static func place(_ kind: SignalKind) -> (x: CGFloat, y: CGFloat, right: Bool) {
        switch kind {
        case .sleep: (109, -109, true)
        case .mood: (167, 0, true)
        case .energy, .motivation: (109, 109, true)
        case .focus: (-109, 109, false)
        case .digestion: (-165, 0, false)
        case .stress: (-109, -109, false)
        }
    }

    private func pick(_ kind: SignalKind?) {
        withAnimation(.easeOut(duration: 0.3)) { picked = kind }
    }
}
