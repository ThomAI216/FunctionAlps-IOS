import AppIntents
import SwiftUI
import WidgetKit

// Orbi's widgets say one thing: tell me (owner, 2026-12-24). The logo's own still on the left, on the colours of the moment, and one touch opens him listening. The
// large one also holds what comes next, ticked there. The same views stand on the Home Screen, the Lock Screen and in the Debug showcase. Drawn on the mockup's
// sizes and scaled to the phone's: `k` is 1 on the mockup.

private var tellWords: String { String(localized: "orbi.widget.tell", defaultValue: "Tell Orbi") }

struct OrbiSmallView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width, g.size.height) / 158
            VStack(alignment: .leading, spacing: 0) {
                OrbiStill(size: 88 * k).padding(.leading, -3 * k)
                Spacer(minLength: 0)
                OrbiTitle(text: tellWords, width: 130 * k, size: 24 * k, maxLines: 2)
            }
            .padding(.top, 10 * k).padding(.leading, 14 * k).padding(.bottom, 13 * k)
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
            .background { OrbiKeptSky(face: face, size: g.size) }
        }
        .foregroundStyle(Color.white)
        .tells(face)
    }
}

struct OrbiMediumView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 338, g.size.height / 158)
            HStack(spacing: 18 * k) {
                OrbiStill(size: 126 * k)
                VStack(alignment: .leading, spacing: 14 * k) {
                    OrbiTitle(text: tellWords, width: 158 * k, size: 29 * k, maxLines: 2)
                    OrbiTalkLabel(k: k)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { OrbiKeptSky(face: face, size: g.size) }
        }
        .foregroundStyle(Color.white)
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
                    OrbiStill(size: (face.rows.isEmpty ? 150 : 118) * k)
                    OrbiTitle(text: String(localized: "orbi.widget.tellSomething", defaultValue: "Tell Orbi something"), width: 164 * k, size: 28 * k, maxLines: 3)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: face.rows.isEmpty ? .infinity : nil)
                if !face.rows.isEmpty { OrbiRows(face: face, k: k).padding(.leading, 6 * k).frame(maxHeight: .infinity) }
                Link(destination: face.talk) { OrbiTalkLabel(k: k, wide: true) }
            }
            .padding(.top, 10 * k).padding(.horizontal, 14 * k).padding(.bottom, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
            .background { OrbiKeptSky(face: face, size: g.size) }
        }
        .foregroundStyle(Color.white)
        .widgetURL(face.talk)
    }
}

// MARK: Pieces

/// "Talk", with Orbi listening in small in the place of a microphone.
private struct OrbiTalkLabel: View {
    let k: CGFloat
    var wide = false
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        // In the phone's tinted and clear looks every colour turns white: the word must stay readable on its button.
        let solid = mode == .fullColor
        let ink: Color = solid ? Color(hex: 0x1A1A16) : .white
        HStack(spacing: 9 * k) {
            OrbiListening(size: 24 * k, color: ink)
            Text(String(localized: "talk.speak", defaultValue: "Talk")).font(.custom(FATypography.sansSemiboldFace, fixedSize: 16 * k)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(ink)
        .padding(.leading, 13 * k).padding(.trailing, 18 * k)
        .frame(maxWidth: wide ? .infinity : nil)
        .frame(height: (wide ? 46 : 42) * k)
        .background(Color.white.opacity(solid ? 1 : 0.24), in: Capsule())
    }
}

private struct OrbiRows: View {
    let face: OrbiFace
    let k: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(face.rows) { row in
                if let link = row.link {
                    Link(destination: link) { OrbiRowLabel(row: row, k: k) }
                } else {
                    Toggle(isOn: row.done, intent: OrbiTickIntent(row: row.id, done: !row.done, day: face.day)) { OrbiRowTitle(text: row.text, k: k) }
                        .toggleStyle(OrbiCheckStyle(k: k))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct OrbiRowTitle: View {
    let text: String
    let k: CGFloat

    var body: some View {
        // Names of supplements and habits: hidden while the phone is locked.
        Text(text).font(.custom(FATypography.sansMediumFace, fixedSize: 16 * k)).lineLimit(1).minimumScaleFactor(0.8).privacySensitive()
    }
}

/// A line that opens a page.
private struct OrbiRowLabel: View {
    let row: OrbiRow
    let k: CGFloat

    var body: some View {
        HStack(spacing: 11 * k) {
            OrbiCheck(done: row.done, symbol: "arrow.right", k: k)
            OrbiRowTitle(text: row.text, k: k)
            Spacer(minLength: 0)
        }
        .frame(height: 44 * k)
        .contentShape(Rectangle())
    }
}

private struct OrbiCheckStyle: ToggleStyle {
    let k: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 11 * k) {
            OrbiCheck(done: configuration.isOn, k: k)
            configuration.label
            Spacer(minLength: 0)
        }
        .frame(height: 44 * k)
        .contentShape(Rectangle())
    }
}

/// The circle of a line: empty, or full with its mark cut in the ground's colour.
private struct OrbiCheck: View {
    let done: Bool
    /// Drawn while it is still open, for a line that opens a page.
    var symbol: String?
    let k: CGFloat
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let solid = done && mode == .fullColor
        ZStack {
            if done { Circle().fill(Color.white.opacity(solid ? 1 : 0.25)) }
            Circle().strokeBorder(Color.white.opacity(done ? 1 : 0.75), lineWidth: 2 * k)
            if let name = done ? "checkmark" : symbol {
                Image(systemName: name).font(.system(size: (done ? 13 : 11) * k, weight: .bold)).foregroundStyle(solid ? Color(hex: 0x1F2A25) : Color.white)
            }
        }
        .frame(width: 26 * k, height: 26 * k)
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
