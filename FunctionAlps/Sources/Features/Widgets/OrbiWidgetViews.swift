import AppIntents
import SwiftUI
import WidgetKit

// Orbi's widgets say one thing: tell me (owner, 2026-12-24). The logo's own still on the left, on Home's sky of the hour, and one touch opens him listening. The
// large one also holds what comes next, ticked there. The same views stand on the Home Screen, the Lock Screen and in the Debug showcase. Drawn on the mockup's
// sizes and scaled to the phone's: `k` is 1 on the mockup.

private var tellWords: String { String(localized: "orbi.widget.tell", defaultValue: "Talk with Orbi") }

struct OrbiSmallView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width, g.size.height) / 158
            VStack(alignment: .leading, spacing: 0) {
                OrbiStill(size: 88 * k, color: face.look.orbColor).padding(.leading, -3 * k)
                Spacer(minLength: 0)
                OrbiWidgetWords(text: tellWords, width: 132 * k, height: 28 * k, size: 22 * k, lines: 1, color: face.look.ink)
            }
            .padding(.top, 10 * k).padding(.leading, 14 * k).padding(.bottom, 13 * k)
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
            .background { OrbiGroundView(ground: face.look) }
        }
        .tells(face)
    }
}

struct OrbiMediumView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 338, g.size.height / 158)
            HStack(spacing: 18 * k) {
                OrbiStill(size: 126 * k, color: face.look.orbColor)
                VStack(alignment: .leading, spacing: 14 * k) {
                    OrbiWidgetWords(text: tellWords, width: 166 * k, height: 34 * k, size: 27 * k, lines: 1, color: face.look.ink)
                    OrbiTalkLabel(ground: face.look, k: k)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { OrbiGroundView(ground: face.look) }
        }
        .tells(face)
    }
}

struct OrbiLargeView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 338, g.size.height / 354)
            VStack(spacing: 0) {
                HStack(spacing: 14 * k) {
                    OrbiStill(size: (face.rows.isEmpty ? 150 : 118) * k, color: face.look.orbColor)
                    OrbiWidgetWords(text: tellWords, width: 164 * k, height: 72 * k, size: 31 * k, lines: 2, color: face.look.ink)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: face.rows.isEmpty ? .infinity : nil)
                if !face.rows.isEmpty { OrbiRows(face: face, k: k, width: g.size.width - 40 * k).padding(.leading, 6 * k).frame(maxHeight: .infinity) }
                Link(destination: face.talk) { OrbiTalkLabel(ground: face.look, k: k, width: g.size.width - 28 * k) }
            }
            .padding(.top, 10 * k).padding(.horizontal, 14 * k).padding(.bottom, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { OrbiGroundView(ground: face.look) }
        }
        .widgetURL(face.talk)
    }
}

// MARK: Pieces

/// The words, as a picture where the phone would turn them white: by day they stand dark on a light sky.
private struct OrbiWidgetWords: View {
    let text: String
    let width: CGFloat
    let height: CGFloat
    let size: CGFloat
    let lines: Int
    let color: Color

    var body: some View {
        KeptColours(size: CGSize(width: width, height: height)) {
            OrbiTitle(text: text, width: width, size: size, maxLines: lines).foregroundStyle(color).frame(width: width, height: height, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// "Talk", on glass, with Orbi listening in the place of a microphone.
private struct OrbiTalkLabel: View {
    let ground: OrbiBackdrop
    let k: CGFloat
    /// Nil: as wide as its words need.
    var width: CGFloat?

    var body: some View {
        let size = CGSize(width: width ?? 122 * k, height: (width == nil ? 46 : 50) * k)
        KeptColours(size: size) {
            HStack(spacing: 8 * k) {
                OrbiListening(size: (width == nil ? 37 : 41) * k, color: ground.orbColor)
                Text(String(localized: "talk.speak", defaultValue: "Talk")).font(.custom(FATypography.sansSemiboldFace, fixedSize: 17 * k)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(ground.ink)
            }
            .padding(.trailing, 8 * k)
            .frame(width: size.width, height: size.height)
            .background { OrbiGlass(dark: ground.dark) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "talk.speak", defaultValue: "Talk"))
    }
}

private struct OrbiRows: View {
    let face: OrbiFace
    let k: CGFloat
    let width: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(face.rows) { row in
                if let link = row.link {
                    Link(destination: link) { OrbiRowView(row: row, done: row.done, symbol: "arrow.right", ground: face.look, k: k, width: width) }
                } else {
                    Toggle(isOn: row.done, intent: OrbiTickIntent(row: row.id, done: !row.done, day: face.day)) { Text(verbatim: row.text) }
                        .toggleStyle(OrbiCheckStyle(row: row, ground: face.look, k: k, width: width))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OrbiCheckStyle: ToggleStyle {
    let row: OrbiRow
    let ground: OrbiBackdrop
    let k: CGFloat
    let width: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        OrbiRowView(row: row, done: configuration.isOn, symbol: nil, ground: ground, k: k, width: width)
    }
}

/// A line: its circle, empty or full, and its name. `symbol`: drawn while it is open, for a line that opens a page.
private struct OrbiRowView: View {
    let row: OrbiRow
    let done: Bool
    let symbol: String?
    let ground: OrbiBackdrop
    let k: CGFloat
    let width: CGFloat

    var body: some View {
        KeptColours(size: CGSize(width: width, height: 44 * k)) {
            HStack(spacing: 11 * k) {
                check
                Text(verbatim: row.text).font(.custom(FATypography.sansMediumFace, fixedSize: 16 * k)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(ground.ink)
            .frame(width: width, height: 44 * k)
        }
        // Names of supplements and habits: hidden while the phone is locked.
        .privacySensitive()
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.text)
    }

    @ViewBuilder
    private var check: some View {
        if let symbol, !done {
            // It opens a page.
            Circle().strokeBorder(ground.ink.opacity(0.75), lineWidth: 2 * k)
                .overlay { Image(systemName: symbol).font(.system(size: 11 * k, weight: .bold)).foregroundStyle(ground.ink) }
                .frame(width: 26 * k, height: 26 * k)
        } else {
            WidgetTaskMark(done: done, rush: 0.4, tones: ground.tones, size: 30 * k, seed: Double(row.text.count % 7)).frame(width: 30 * k, height: 26 * k)
        }
    }
}

// MARK: The Lock Screen

struct OrbiInlineView: View {
    let face: OrbiFace

    var body: some View {
        Text(verbatim: tellWords).widgetURL(face.talk)
    }
}

/// The smallest place the Lock Screen has: Orbi fills it, with nothing behind him.
struct OrbiCircularView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            OrbiStill(size: min(g.size.width, g.size.height)).widgetAccentable().frame(width: g.size.width, height: g.size.height)
        }
        .tells(face)
    }
}

/// The wide place on the Lock Screen: Orbi, and the words beside him.
struct OrbiRectangularView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let orb: CGFloat = min(g.size.height, 68)
            HStack(spacing: 9) {
                OrbiStill(size: orb).widgetAccentable()
                OrbiTitle(text: tellWords, width: max(40, g.size.width - orb - 11), size: 22, maxLines: 2)
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .tells(face)
    }
}

private extension View {
    /// The whole widget is one touch: Orbi opens and listens.
    func tells(_ face: OrbiFace) -> some View {
        accessibilityElement(children: .ignore).accessibilityLabel(tellWords).accessibilityAddTraits(.isButton).widgetURL(face.talk)
    }
}

/// The day's supplements as a number: how many are left, or that they are all taken.
struct OrbiPillsView: View {
    let face: OrbiFace

    private var left: Int { face.pills - face.pillsTaken }

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "pills.fill").font(.system(size: 17, weight: .medium)).widgetAccentable()
                if face.pills > 0 {
                    if left > 0 { Text(left, format: .number).font(.system(size: 19, weight: .semibold, design: .rounded)) } else { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "careplan.supplements", defaultValue: "Supplements"))
        .accessibilityValue(face.pills == 0 ? "" : OrbiFace.countText(left))
        .widgetURL(face.pillsLink)
    }
}

extension OrbiFace {
    static func countText(_ left: Int) -> String {
        switch left {
        case 0: String(localized: "orbi.pills.none", defaultValue: "All taken")
        case 1: String(localized: "orbi.pills.one", defaultValue: "1 supplement to take")
        default: String(localized: "orbi.pills.many", defaultValue: "\(left) supplements to take")
        }
    }

    var pillsLink: URL { scene == .pills ? link : URL(string: "functionalps://orbi/supplements")! }
}
