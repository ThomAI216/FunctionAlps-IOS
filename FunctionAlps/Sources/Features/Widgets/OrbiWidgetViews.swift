import AppIntents
import SwiftUI
import WidgetKit

/// A widget's content at one moment. The same views stand on the Home Screen and in the Debug showcase. Drawn on the mockup's sizes and
/// scaled to the phone's: `k` is 1 on the mockup.
struct OrbiSmallView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width, g.size.height) / 158
            ZStack(alignment: .topTrailing) {
                OrbiStill(size: 74 * k, wave: face.scene.wave).padding(.trailing, 7 * k).padding(.top, 4 * k).widgetAccentable()
                OrbiTitle(text: face.line.text, width: g.size.width - 24 * k, size: 19.5 * k)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(.leading, 14 * k).padding(.bottom, 13 * k)
            }
        }
        .foregroundStyle(Color.white)
        .widgetURL(face.link)
    }
}

struct OrbiMediumView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / 338, g.size.height / 158)
            if face.scene == .pills { supplements(g.size, k) } else { question(g.size, k) }
        }
        .foregroundStyle(Color.white)
        .widgetURL(face.link)
    }

    private func question(_ size: CGSize, _ k: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            OrbiStill(size: 106 * k, wave: face.scene.wave).padding(.trailing, 10 * k).padding(.top, 2 * k).widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                OrbiTitle(text: face.line.text, width: 196 * k, size: 22.5 * k, maxLines: 3)
                Spacer(minLength: 0)
                OrbiButtons(face: face, k: k)
            }
            .padding(.top, 13 * k).padding(.leading, 18 * k).padding(.bottom, 14 * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func supplements(_ size: CGSize, _ k: CGFloat) -> some View {
        HStack(spacing: 14 * k) {
            VStack(alignment: .leading, spacing: 0) {
                OrbiStill(size: 68 * k, wave: face.scene.wave).padding(.leading, -5 * k).widgetAccentable()
                Spacer(minLength: 0)
                OrbiTitle(text: face.line.text, width: 128 * k, size: 20 * k)
            }
            .frame(width: 130 * k, alignment: .leading)
            .padding(.top, 10 * k).padding(.bottom, 13 * k)
            OrbiRows(face: face, k: k)
        }
        .padding(.leading, 16 * k).padding(.trailing, 14 * k)
        .frame(width: size.width, height: size.height)
    }
}

struct OrbiLargeView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / 338, g.size.height / 354)
            VStack(spacing: 0) {
                if face.rows.isEmpty {
                    // Nothing to tick (the app was not opened today): Orbi takes the room.
                    OrbiStill(size: 176 * k, wave: face.scene.wave).widgetAccentable()
                    OrbiTitle(text: face.line.text, width: 270 * k, size: 29 * k, maxLines: 2, alignment: .center).padding(.top, 6 * k)
                    Spacer(minLength: 0)
                } else {
                    ZStack(alignment: .topTrailing) {
                        OrbiStill(size: 114 * k, wave: face.scene.wave).padding(.top, 4 * k).widgetAccentable()
                        OrbiTitle(text: face.line.text, width: 190 * k, size: 27 * k, maxLines: 4)
                            .padding(.top, 14 * k).padding(.leading, 4 * k)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 130 * k, alignment: .top)
                    OrbiRows(face: face, k: k).padding(.leading, 4 * k).frame(maxHeight: .infinity)
                }
                OrbiButtons(face: face, k: k, wide: true)
            }
            .padding(.top, 6 * k).padding(.horizontal, 14 * k).padding(.bottom, 14 * k)
            .frame(width: g.size.width, height: g.size.height)
        }
        .foregroundStyle(Color.white)
        .widgetURL(face.link)
    }
}

// MARK: Pieces

/// "Talk", and what belongs to the moment beside it.
private struct OrbiButtons: View {
    let face: OrbiFace
    let k: CGFloat
    var wide = false
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        HStack(spacing: 8 * k) {
            pill(String(localized: "talk.speak", defaultValue: "Talk"), symbol: "mic", main: true, to: face.talk)
            switch face.second {
            case .meal: pill(String(localized: "orbi.meal", defaultValue: "Meal photo"), symbol: "camera", main: false, to: URL(string: "functionalps://food?capture=1")!)
            case .workout(let page): pill(String(localized: "orbi.workout", defaultValue: "My workout"), symbol: nil, main: false, to: page)
            case nil: EmptyView()
            }
        }
    }

    private func pill(_ title: String, symbol: String?, main: Bool, to url: URL) -> some View {
        // In the phone's tinted and clear looks every colour turns white: the words must stay readable on their button.
        let solid = main && mode == .fullColor
        return Link(destination: url) {
            HStack(spacing: 7 * k) {
                if let symbol { Image(systemName: symbol).font(.system(size: 14.5 * k, weight: .semibold)).accessibilityHidden(true) }
                Text(title).font(.custom(FATypography.sansSemiboldFace, fixedSize: (wide && face.second == nil ? 16 : 14.5) * k)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(solid ? Color(hex: 0x1A1A16) : Color.white)
            .padding(.horizontal, 15 * k)
            .frame(maxWidth: wide ? .infinity : nil)
            .frame(height: (wide ? 46 : 40) * k)
            .background(Color.white.opacity(solid ? 1 : 0.22), in: Capsule())
        }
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

// MARK: The Lock Screen: a question or a number, never a name

struct OrbiInlineView: View {
    let face: OrbiFace

    var body: some View {
        Text(face.lockText).widgetURL(face.link)
    }
}

struct OrbiRectangularView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            HStack(spacing: 8) {
                OrbiStill(size: min(50, g.size.height - 8), wave: face.scene.wave).widgetAccentable()
                OrbiTitle(text: face.lockText, width: g.size.width - min(50, g.size.height - 8) - 10, size: 18, maxLines: 3)
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .widgetURL(face.link)
    }
}

struct OrbiCircularView: View {
    let face: OrbiFace

    var body: some View {
        GeometryReader { g in
            ZStack {
                AccessoryWidgetBackground()
                OrbiStill(size: min(g.size.width, g.size.height) * 0.86, wave: face.scene.wave).widgetAccentable()
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(face.lockText)
        .widgetURL(face.link)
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
    /// The Lock Screen says how many supplements wait, never which.
    var lockText: String { scene == .pills ? Self.countText(left) : line.text }

    static func countText(_ left: Int) -> String {
        switch left {
        case 0: String(localized: "orbi.pills.none", defaultValue: "All taken")
        case 1: String(localized: "orbi.pills.one", defaultValue: "1 supplement to take")
        default: String(localized: "orbi.pills.many", defaultValue: "\(left) supplements to take")
        }
    }

    var pillsLink: URL { scene == .pills ? link : URL(string: "functionalps://orbi/supplements")! }
}
