import SwiftUI
import WidgetKit

// Orbi's widgets say one thing: talk to me (owner, 2026-12-24). The app icon's own still, and one touch on any of them opens him listening. The same views stand on
// the Home Screen, the Lock Screen and in the Debug showcase.

private var talkWords: String { String(localized: "life.talk.talk", defaultValue: "Talk to Orbi") }

/// The app icon, alone.
struct OrbiSmallView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            OrbiStill(size: min(g.size.width, g.size.height) * OrbiStill.tile).frame(width: g.size.width, height: g.size.height)
        }
        .talks(face)
    }
}

struct OrbiMediumView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 338, g.size.height / 158)
            HStack(spacing: 18 * k) {
                OrbiStill(size: 128 * k)
                OrbiTalkWords(width: 148 * k, size: 28 * k, alignment: .leading)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .talks(face)
    }
}

struct OrbiLargeView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k: CGFloat = min(g.size.width / 338, g.size.height / 354)
            VStack(spacing: 8 * k) {
                OrbiStill(size: 236 * k)
                OrbiTalkWords(width: 290 * k, size: 34 * k, alignment: .center)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .talks(face)
    }
}

/// "Talk to Orbi": dark on the icon's cream, white where the phone takes the ground away (its tinted and clear looks).
private struct OrbiTalkWords: View {
    let width: CGFloat
    let size: CGFloat
    let alignment: HorizontalAlignment
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        OrbiTitle(text: talkWords, width: width, size: size, maxLines: 2, alignment: alignment)
            .foregroundStyle(mode == .fullColor ? Color(hex: 0x1A1A16) : Color.white)
    }
}

// MARK: The Lock Screen

struct OrbiInlineView: View {
    let face: OrbiFace

    var body: some View {
        Text(verbatim: talkWords).widgetURL(face.talk)
    }
}

/// The smallest place the Lock Screen has: Orbi fills it, with nothing behind him.
struct OrbiCircularView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            OrbiStill(size: min(g.size.width, g.size.height), color: .white).widgetAccentable().frame(width: g.size.width, height: g.size.height)
        }
        .talks(face)
    }
}

private extension View {
    /// The whole widget is one touch: Orbi opens and listens.
    func talks(_ face: OrbiFace) -> some View {
        accessibilityElement(children: .ignore).accessibilityLabel(talkWords).accessibilityAddTraits(.isButton).widgetURL(face.talk)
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
