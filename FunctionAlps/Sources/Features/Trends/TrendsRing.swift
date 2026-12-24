import SwiftUI

/// How high things stand at the top of Trends, in points: the ring, then the days and the curve close under it.
enum TrendsTop {
    /// The ring's own room, its middle at half of it: no more than the names around it take, right under the title (owner, 2026-12-24).
    static let room: CGFloat = 268
    static let ring: CGFloat = 224
    static let curve: CGFloat = 164
    /// The tide lies behind the curve, from its first points on (owner, 2026-12-24), and goes out behind the way to the explanation. The
    /// ring stays free of it.
    static let tide: CGFloat = 250
    /// It begins softly: its frame starts this much above the curve's.
    static let shore: CGFloat = 16
    /// A little fainter than on a free ground, so that the line and its figures stay in front.
    static let behind: Double = 0.75
}

/// The top of Trends, all of it straight on the page's ground: Home's ring, large, with the number alone in it, each signal named around
/// it; right under it the days to look at, the curve with the tide behind it, and a thin line to the explanation. A tap on a name puts
/// that signal in the ring, in the curve and in the page's title; a tap in the middle brings the score back.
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
            GeometryReader { geo in ring(width: geo.size.width) }
                .frame(height: TrendsTop.room)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            curve(line)
            let key: SignalAboutKey = signal.flatMap { SignalAboutKey(rawValue: $0.rawValue) } ?? .score
            if let learn = onLearn(key) {
                TrendsLearnCard(title: key.linkTitle, action: learn)
                    .padding(.horizontal, 12).padding(.top, 6)
            }
        }
        // As wide as the page: the card brings its own margin.
        .padding(.horizontal, -12)
    }

    /// The days are 44 points high to the finger and look half of that: the curve comes up under them.
    private func curve(_ line: TrendLine) -> some View {
        VStack(alignment: .leading, spacing: -8) {
            TrendWindowPicker(selection: window, onSelect: onWindow).padding(.leading, 26)
            TrendLineChart(line: line, kind: picked, height: TrendsTop.curve, top: 30, dated: false)
                .background(alignment: .top) { LivingTide(height: TrendsTop.tide).opacity(TrendsTop.behind).offset(y: -TrendsTop.shore) }
                .allowsHitTesting(false)
                .overlay { spoken(line) }
        }
    }

    /// No day is written under the curve: VoiceOver still reads them, each with its figure.
    private func spoken(_ line: TrendLine) -> some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(picked.map(SignalText.title) ?? Self.scoreName)
            .accessibilityValue(line.spoken)
    }

    private static var scoreName: String { String(localized: "trends.score.name", defaultValue: "Functional Score") }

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
            title = Self.scoreName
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

/// "Learn about your functional score": one thin line on the glass that Food's "Describe" stands on (owner, 2026-12-24).
private struct TrendsLearnCard: View {
    let title: String
    let action: () -> Void
    @Environment(\.groundInk) private var ground
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title).font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                    .multilineTextAlignment(.leading)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1).minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(ground.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .groundPane(radius: 20)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
