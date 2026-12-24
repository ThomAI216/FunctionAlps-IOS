import SwiftUI

/// One subject of the check-in, whole: how it was from one to ten, its word, what is ticked, and the scale to move it by. The same while they talk, once it is
/// saved, and in a recap.
struct OrbiSignalCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let signal: SignalKind
    @Environment(\.dynamicTypeSize) private var typeSize

    private var step: Int? { model.step(card, signal) }
    private var tone: OrbiTone { OrbiTone(signal) }

    var body: some View {
        let step = self.step
        OrbiDeepCard(tone: tone) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(SignalText.title(signal)).font(FATypography.display(30, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                        if let step { Text(SignalText.word(signal, step)).font(FATypography.sans(17, relativeTo: .body)) }
                    }
                    Spacer(minLength: 8)
                    if let step { FuelNumber(value: String(signal.shown(step)), unit: "/10", size: 54).accessibilityHidden(true) }
                }
                .background(alignment: .topTrailing) {
                    if !typeSize.isAccessibilitySize { OrbiFigureView(figure: OrbiCardWords.figure(signal)).opacity(0.5).frame(width: 150, height: 110).offset(x: -84, y: -16) }
                }
                OrbiScale(label: SignalText.title(signal), step: step, spoken: step.map { "\(signal.shown($0)), \(SignalText.word(signal, $0))" } ?? "", ink: Color(tone.mark), flips: signal == .stress) {
                    model.setStep(card, signal, $0)
                }
                .padding(.top, 8)
                if signal == .sleep, let night = model.night(card) { OrbiNightTools(night: night) { model.setNight(card, $0) }.padding(.top, 2) }
                ticks
                OrbiCardFoot(model: model, card: card, says: true).padding(.top, 8)
                OrbiOfferError(model: model, key: card.ref)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var ticks: some View {
        let own = card.act.about == nil || card.act.about == signal.rawValue ? card.act.ticks : []
        if let answers = model.answers(card, signal) { OrbiTick(words: answers) }
        ForEach(own, id: \.self) { tick in OrbiTick(words: tick) { model.dropTick(card, tick) } }
    }
}

/// The two hours of the night, each to be moved, and how long it was. An end they have not told is a dash until it is touched.
struct OrbiNightTools: View {
    let night: OrbiNight
    let onSet: (OrbiNight) -> Void

    var body: some View {
        VStack(spacing: 0) {
            OrbiRule()
            time(String(localized: "orbi.night.bed", defaultValue: "To bed"), night.bed, start: night.start(bed: true)) { bed in onSet(night.moved(bed: bed)) }
            OrbiRule()
            time(String(localized: "orbi.night.wake", defaultValue: "Up"), night.wake, start: night.start(bed: false)) { wake in onSet(night.moved(wake: wake)) }
            if let minutes = night.length {
                OrbiRule()
                HStack {
                    Text(String(localized: "orbi.night.slept", defaultValue: "The night")).font(FATypography.sans(15.5, relativeTo: .callout))
                    Spacer(minLength: 8)
                    Text(DialWords.duration(minutes)).font(FATypography.sans(16.5, .semibold, relativeTo: .body)).monospacedDigit()
                }
                .frame(minHeight: 44)
                .accessibilityElement(children: .combine)
            }
            OrbiRule()
        }
    }

    /// Quarter hours: what they said to the minute stays until it is moved.
    private func time(_ label: String, _ at: String?, start: String, _ put: @escaping (String) -> Void) -> some View {
        OrbiStepper(label: label, value: at ?? "–", less: { put(OrbiNight.step(at ?? start, -15)) }, more: { put(OrbiNight.step(at ?? start, 15)) })
    }
}

/// One ticked line; it may be taken off.
struct OrbiTick: View {
    let words: String
    var onOff: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 14, weight: .semibold)).frame(width: 20).accessibilityHidden(true)
            Text(words).font(FATypography.sans(16.5, relativeTo: .body)).frame(maxWidth: .infinity, alignment: .leading)
            if let onOff { OrbiRemove(name: words, action: onOff).padding(.trailing, -12) }
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: onOff == nil ? .combine : .contain)
    }
}

/// One to ten, moved with a finger or tapped anywhere.
struct OrbiScale: View {
    let label: String
    let step: Int?
    let spoken: String
    let ink: Color
    /// Tension reads the other way round: more to the right is more of it.
    var flips = false
    let onSet: (Int) -> Void
    /// Where the finger is, before it is let go.
    @State private var held: Int?

    private var place: Int? { held ?? step.map { flips ? 11 - $0 : $0 } }

    var body: some View {
        GeometryReader { geo in
            let wide: CGFloat = max(1, geo.size.width - 28)
            let x: CGFloat = CGFloat((place ?? 1) - 1) / 9 * wide
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.28)).frame(height: 7)
                if place != nil {
                    Capsule().fill(ink).frame(width: x + 14, height: 7)
                    Circle().fill(Color.white).frame(width: 28, height: 28).offset(x: x)
                }
            }
            .frame(height: 52)
            .contentShape(Rectangle())
            // First sideways: the page scrolls under a finger that goes up or down.
            .gesture(DragGesture(minimumDistance: 6).onChanged { drag in
                if held != nil || abs(drag.translation.width) > abs(drag.translation.height) { held = value(drag.location.x, wide) }
            }.onEnded { _ in
                if let held { onSet(flips ? 11 - held : held) }
                held = nil
            })
            .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                let now = value(tap.location.x, wide)
                onSet(flips ? 11 - now : now)
            })
        }
        .frame(height: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(step == nil ? String(localized: "feel.a11y.none", defaultValue: "Not answered") : spoken)
        .accessibilityAdjustableAction { direction in
            let now = place ?? 5, next: Int = switch direction {
            case .increment: min(10, now + 1)
            case .decrement: max(1, now - 1)
            @unknown default: now
            }
            onSet(flips ? 11 - next : next)
        }
    }

    private func value(_ x: CGFloat, _ wide: CGFloat) -> Int { min(10, max(1, 1 + Int((Double((x - 14) / wide) * 9).rounded()))) }
}

/// "As usual": filled from what they always do, one tap from being changed.
struct OrbiUsual: View {
    let card: OrbiCard
    @Environment(\.groundInk) private var inks

    var body: some View {
        if !card.act.asUsual.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "repeat").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "orbi.usual", defaultValue: "as usual")).font(FATypography.sans(14, .medium, relativeTo: .footnote))
            }
            .foregroundStyle(inks.ink)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color.white.opacity(0.14), in: Capsule())
        }
    }
}
