import SwiftUI

/// Where things stand at the top of Trends, in points: the tide rises from under the ring and only just reaches its foot, so that the
/// score stays free (owner, 2026-12-23).
enum TrendsTop {
    /// The ring's own room, its middle at half of it.
    static let room: CGFloat = 310
    static let ring: CGFloat = 224
    /// The lowest point of the ring: the outer edge of the arcs lies 4 of `FeelingRing`'s 112 points inside its frame.
    static var foot: CGFloat { room / 2 + ring / 2 - ring / 112 * 4 }
    /// Between the ring and the curve's pane.
    static let strip: CGFloat = 136
    /// From the ring's foot down to the highest crest.
    static let gap: CGFloat = 16
    static var tide: CGFloat { room + strip - foot - gap }
}

/// The top of Trends: Home's ring, large, with the number alone in it, each signal named around it, the tide under it; then the days to
/// look at and the curve in one glass pane, and a long thin card to the explanation. A tap on a name puts that signal in the ring, in the
/// curve and in the page's title; a tap in the middle brings the score back.
struct TrendsRing: View {
    let page: TrendsEngine.Page
    let window: TrendWindow
    @Binding var picked: SignalKind?
    let onWindow: (TrendWindow) -> Void
    let onLearn: (SignalAboutKey) -> (() -> Void)?

    private var values: FeelingValues { page.ringValues }
    private var signal: TrendSignal? { picked.flatMap(TrendSignal.init) }

    var body: some View {
        let line = page.line(signal)
        VStack(alignment: .leading, spacing: 0) {
            above
            curve(line)
            let key: SignalAboutKey = signal.flatMap { SignalAboutKey(rawValue: $0.rawValue) } ?? .score
            if let learn = onLearn(key) {
                TrendsLearnCard(title: key.linkTitle, kind: picked, action: learn)
                    .padding(.horizontal, 12).padding(.top, 12)
            }
        }
        // As wide as the page: the pane and the card bring their own margin.
        .padding(.horizontal, -12)
    }

    private var above: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in ring(width: geo.size.width) }
                .frame(height: TrendsTop.room)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            Color.clear.frame(height: TrendsTop.strip)
        }
        .background(alignment: .bottom) {
            LivingTide(height: TrendsTop.tide).frame(height: TrendsTop.tide).allowsHitTesting(false)
        }
    }

    private func curve(_ line: TrendLine) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            TrendWindowPicker(selection: window, onSelect: onWindow).padding(.leading, 28)
            TrendLineChart(line: line, kind: picked, height: 190, top: 34)
        }
        .padding(.top, 12).padding(.bottom, 10)
        .groundPane(depth: PaneDepth.clear)
        .padding(.horizontal, 12)
    }

    // MARK: The ring

    /// Drawn for a 390-point page; it comes closer together on a narrower one.
    private func ring(width: CGFloat) -> some View {
        let scale = min(1, width / 390)
        return ZStack {
            FeelingRing(values: values, theme: .night, size: TrendsTop.ring, picked: picked, tracks: false, ground: Self.navy)
                .blur(radius: 12).opacity(0.34)
            FeelingRing(values: values, theme: .night, size: TrendsTop.ring, picked: picked, ground: Self.navy)
            middle
            ForEach(FeelingValues.order) { name($0) }
        }
        .frame(width: 390, height: TrendsTop.room)
        .scaleEffect(scale)
        .frame(width: width, height: TrendsTop.room)
    }

    /// The ground at the ring's foot, the lightest place an arc stands on.
    private static let navy = SignalRGB(hex: 0x26457A)

    /// The number alone: its name is the page's title, the words stand around the ring (owner, 2026-12-23).
    private var middle: some View {
        let score = page.score
        let value: String, unit: String, title: String
        var day: String?
        if let kind = picked, let signal {
            title = SignalText.title(kind)
            value = values[kind].map { TrendsFormat.whole(TrendsEngine.reading(signal, marker: Double(FeelingValues.stored($0)))) } ?? "–"
            unit = kind == .digestion ? Self.hundred : String(localized: "trends.score.outOfTen", defaultValue: "out of 10")
        } else {
            title = String(localized: "trends.score.name", defaultValue: "Functional Score")
            value = score.value.map(String.init) ?? "–"
            unit = Self.hundred
            // The score belongs to the newest day with an answer: said when that is not today.
            day = score.day.flatMap { $0 == page.today ? nil : TrendsFormat.relativeDay($0, today: page.today) }
        }
        return Button { pick(nil) } label: {
            VStack(spacing: 0) {
                Text(value).font(.system(size: 76, weight: .light)).tracking(-3).monospacedDigit().frame(height: 76)
                    .contentTransition(.numericText())
                if let day { Text(day).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(LivingPage.trends.muted) }
            }
            .foregroundStyle(LivingPage.trends.ink)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: 150, height: 150)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(picked != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, "\(value) \(unit)", day ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityHint(picked == nil ? "" : String(localized: "trends.ring.back", defaultValue: "Back to your functional score"))
    }

    private static var hundred: String { String(localized: "trends.score.outOf", defaultValue: "out of 100") }

    private func name(_ kind: SignalKind) -> some View {
        let place = Self.place(kind)
        let on = picked == kind
        let word = values[kind].map { SignalText.word(kind, $0) } ?? "–"
        return Button { pick(on ? nil : kind) } label: {
            VStack(alignment: place.right ? .leading : .trailing, spacing: 0) {
                Text(SignalText.title(kind)).font(FATypography.sans(14, .semibold, relativeTo: .callout))
                    .underline(on)
                    .foregroundStyle(LivingPage.trends.ink)
                Text(word).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(LivingPage.trends.muted)
            }
            .groundShade()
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

/// "Learn about your functional score": long and thin, in the colours of the page it opens.
private struct TrendsLearnCard: View {
    let title: String
    /// The signal in the ring; nil = the functional score.
    let kind: SignalKind?
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title).font(FATypography.display(20, relativeTo: .title3)).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background { ground }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var ground: some View {
        if let kind { AboutSignalGround(kind: kind, score: 7) } else { AboutGround(theme: .other) }
    }
}
