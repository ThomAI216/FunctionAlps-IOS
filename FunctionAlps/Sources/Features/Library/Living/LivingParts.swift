import SwiftUI

/// The living scenes' own inks: the drawing's near-white paper and navy, the same in light and dark.
enum LivingInk {
    static let paper = Color(hex: 0xFEFEFD)
    static let ink = Color(hex: 0x142050)
    static let soft = Color(hex: 0x4A566B)
    static let teal = Color(hex: 0x116E76)
    static let slate = Color(hex: 0x54647C)
    static let line = Color(hex: 0xDFE3E8)
    static let tint = Color(hex: 0xE8F3F3)

    static func tone(_ name: String?) -> Color { name == "teal" ? teal : name == "slate" ? slate : ink }
}

/// A round control, 44 points.
struct LivingRound: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(LivingInk.ink)
                .frame(width: 44, height: 44)
                .background(Color.white, in: Circle())
                .overlay { Circle().strokeBorder(LivingInk.line, lineWidth: 1) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A pill with words: filled, or a pale chip.
struct LivingPill: View {
    let title: String
    var fill = LivingInk.tint
    var ink = LivingInk.teal
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(ink)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .frame(minHeight: 44)
                .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One thin bar a step, filling as the story goes.
struct LivingBars: View {
    let model: LivingModel

    var body: some View {
        let count = model.scene?.steps.count ?? 0
        let index = model.index
        TimelineView(.animation(paused: !model.playing)) { _ in
            let progress = model.playback?.progress ?? 0
            HStack(spacing: 4) {
                ForEach(0..<count, id: \.self) { i in
                    let part = i < index ? 1 : i > index ? 0 : progress
                    Capsule().fill(LivingInk.line)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in Capsule().fill(LivingInk.ink).frame(width: geo.size.width * part) }
                        }
                        .frame(height: 4)
                }
            }
        }
        .padding(.horizontal, 14)
        .accessibilityHidden(true)
    }
}

/// The step's words, and where to go from the last one.
struct LivingWords: View {
    let model: LivingModel
    /// Beside the picture: words from the left.
    var sideways = false

    var body: some View {
        ScrollView {
            if let step = model.step {
                VStack(alignment: sideways ? .leading : .center, spacing: 8) {
                    if let n = step.n {
                        Text("\(n)").font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(Color.white)
                            .frame(minWidth: 28, minHeight: 28)
                            .background(LivingInk.tone(step.tone), in: Circle())
                            .accessibilityHidden(true)
                    }
                    Text(step.head.string).font(FATypography.display(30, relativeTo: .title)).foregroundStyle(LivingInk.tone(step.tone))
                        .accessibilityAddTraits(.isHeader)
                    Text(step.text.string).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(LivingInk.soft)
                    if let topic = step.topic, model.topics.topics[topic] != nil {
                        LivingPill(title: String(localized: "living.more", defaultValue: "Learn more"), fill: LivingInk.tone(step.tone), ink: .white) {
                            model.openTopic(topic)
                        }
                    }
                    LivingOnward(model: model, sideways: sideways)
                }
                .multilineTextAlignment(sideways ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: sideways ? .leading : .center)
                .padding(.horizontal, 22).padding(.vertical, 8)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .id(model.index)
    }
}

/// "Where next?": the drawings the last step leads to.
struct LivingOnward: View {
    let model: LivingModel
    var sideways = false

    var body: some View {
        let next = model.onward
        if !next.isEmpty {
            VStack(alignment: sideways ? .leading : .center, spacing: 8) {
                Text(String(localized: "living.next", defaultValue: "Where next?"))
                    .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(LivingInk.soft)
                ForEach(next) { entry in
                    LivingPill(title: entry.title.string) { model.open(entry.id) }
                }
            }
            .padding(.top, 8)
        }
    }
}

/// Step back, play, next; zoom; explore.
struct LivingControls: View {
    let model: LivingModel

    var body: some View {
        HStack(spacing: 6) {
            if !model.exploring {
                LivingRound(symbol: "chevron.left", label: String(localized: "living.back", defaultValue: "Step back")) { model.back() }
                LivingRound(symbol: model.playing ? "pause.fill" : "play.fill",
                            label: model.playing ? String(localized: "living.pause", defaultValue: "Pause")
                                                 : String(localized: "living.play", defaultValue: "Play")) { model.togglePlay() }
                    .accessibilityValue(String(localized: "living.step.value", defaultValue: "Step \(model.index + 1) of \(model.scene?.steps.count ?? 0)"))
                LivingRound(symbol: "chevron.right", label: String(localized: "living.forward", defaultValue: "Next step")) { model.next() }
            }
            Spacer(minLength: 0)
            LivingRound(symbol: "minus", label: String(localized: "living.zoom.out", defaultValue: "Zoom out")) { model.zoom(1 / 1.5) }
            LivingRound(symbol: "plus", label: String(localized: "living.zoom.in", defaultValue: "Zoom in")) { model.zoom(1.5) }
            if !model.exploring || (model.scene?.steps.count ?? 0) > 1 {
                LivingPill(title: model.exploring ? String(localized: "living.story", defaultValue: "Play the story")
                                                  : String(localized: "living.explore", defaultValue: "Explore"),
                           fill: LivingInk.teal, ink: .white) { model.toggleExplore() }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }
}
