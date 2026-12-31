import SwiftUI
import UIKit
import WidgetKit

extension OrbiScene {
    /// The light at the top, then the three tones of the ground (approved mockup "Orbi, les widgets", 2026-12-23).
    var colors: (glow: UInt32, top: UInt32, middle: UInt32, bottom: UInt32) {
        switch self {
        case .wake: (0xF2A06E, 0x8A56A8, 0x4A2F7E, 0x24184C)
        case .pills: (0x7FD6A0, 0x3C9A70, 0x1F5E45, 0x0F3226)
        case .day: (0xFFC65A, 0xC97A22, 0x8A4714, 0x48220C)
        case .workout: (0xFF9A5C, 0xCC4A2C, 0x8C2318, 0x430F0E)
        case .evening: (0x7E9BF2, 0x3E52A8, 0x1E2A66, 0x0B1030)
        case .done: (0xCFE8BE, 0x5E9476, 0x33604A, 0x183226)
        }
    }
}

/// The coloured ground of the supplements' page.
struct OrbiSky: View {
    let scene: OrbiScene

    var body: some View {
        let c = scene.colors
        ZStack {
            LinearGradient(stops: [.init(color: Color(hex: c.top), location: 0), .init(color: Color(hex: c.middle), location: 0.48), .init(color: Color(hex: c.bottom), location: 1)],
                           startPoint: UnitPoint(x: 0.67, y: 0), endPoint: UnitPoint(x: 0.33, y: 1))
            EllipticalGradient(stops: [.init(color: Color(hex: c.glow), location: 0), .init(color: Color(hex: c.glow, opacity: 0), location: 0.72)],
                               center: UnitPoint(x: 0.82, y: 0.08), startRadiusFraction: 0, endRadiusFraction: 0.85)
        }
    }
}

/// What a widget of Orbi stands on: Home's sky of the hour, or one of the day's drawings. On those the words are always white.
struct OrbiBackdrop: Equatable {
    let ground: OrbiGround
    let scenery: DayScenery?

    private var drawn: DayScenery? { scenery?.kind == .clouds ? nil : scenery }
    var dark: Bool { drawn != nil || ground.dark }
    var ink: Color { dark ? .white : Color(hex: 0x14231F) }
    var orbColor: Color { drawn == nil ? Color(hex: ground.orb) : .white }
    var tones: TaskTones { drawn.map { TaskTones.on($0) } ?? (dark ? .violet : .cream) }
    func picture(tall: Bool) -> String { drawn?.picture(tall: tall) ?? ground.picture }
}

extension OrbiFace {
    var look: OrbiBackdrop { OrbiBackdrop(ground: ground, scenery: scenery) }
}

extension TaskTones {
    static func on(_ scenery: DayScenery) -> TaskTones {
        switch scenery.light {
        case .dawn: .pink
        case .day: scenery.kind == .silk || scenery.kind == .sea ? .blue : .teal
        case .afternoon: .green
        case .dusk: scenery.kind == .silk ? .orange : .violet
        case .night: scenery.kind == .aurora ? .green : .blue
        }
    }
}

/// The picture behind a widget, over the whole of it. A picture keeps its colours even where the phone takes a widget's background away (its
/// clear and tinted looks).
struct WidgetGround: View {
    /// The name of the picture for a square widget, or for a wide one.
    let picture: (_ tall: Bool) -> String

    var body: some View {
        GeometryReader { g in
            image(picture(g.size.height > g.size.width * 0.7)).scaledToFill().frame(width: g.size.width, height: g.size.height).clipped()
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func image(_ name: String) -> some View {
        if #available(iOS 18.0, *) {
            Image(name).resizable().widgetAccentedRenderingMode(.fullColor)
        } else {
            Image(name).resizable()
        }
    }
}

struct OrbiGroundView: View {
    let ground: OrbiBackdrop

    var body: some View { WidgetGround { ground.picture(tall: $0) } }
}

/// Orbi, still, in one colour: the logo's own shape (the wave's first frame), whatever the hour. Its dots are a little fuller than in the app, where he moves; on the
/// Lock Screen, a finger wide, a little more.
struct OrbiStill: View {
    let size: CGFloat
    var color = Color.white

    private var fat: Double { size < 80 ? 1.6 : 1.3 }

    var body: some View {
        KeptColours(size: CGSize(width: size, height: size)) { orb }
            .accessibilityHidden(true)
    }

    private var orb: some View {
        Canvas { ctx, canvas in
            let k: Double = Double(min(canvas.width, canvas.height)) / FAOrbMath.box
            for p in FAOrbMath.wave(t: FAOrbMath.t0) {
                let r: Double = p.r * k * fat
                let dot = CGRect(x: Double(canvas.width) / 2 + p.x * k - r, y: Double(canvas.height) / 2 + p.y * k - r, width: r * 2, height: r * 2)
                let light: Double = min(1, p.a * (1 - 0.4 * min(1, max(0, p.w))) * 1.2)
                ctx.fill(Path(ellipseIn: dot), with: .color(color.opacity(light)))
            }
        }
        .frame(width: size, height: size)
    }
}

/// Orbi listening, on the button: the website's own second orb, its points joined by threads (stage 1 of `heroOrb`, photographed from the site's code).
/// In one colour, the logo's of that hour: it stands on glass.
struct OrbiListening: View {
    let size: CGFloat
    let color: Color

    var body: some View {
        Image("orbi-connected").renderingMode(.template).resizable().foregroundStyle(color).frame(width: size, height: size).accessibilityHidden(true)
    }
}

/// Clear glass, drawn: a widget has no live glass of its own. The sky shows through, brighter at the top, with a lit rim.
struct OrbiGlass: View {
    let dark: Bool

    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [Color.white.opacity(dark ? 0.26 : 0.5), Color.white.opacity(dark ? 0.1 : 0.2)], startPoint: .top, endPoint: .bottom))
            .overlay {
                Capsule().strokeBorder(LinearGradient(colors: [Color.white.opacity(dark ? 0.7 : 1), Color.white.opacity(dark ? 0.16 : 0.4), Color.white.opacity(dark ? 0.4 : 0.8)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
    }
}

/// Breaks a short sentence into even lines and finds the size at which it fits. DM Serif Display stands on tall lines of its own; a
/// widget has no room for them.
enum OrbiLines {
    struct Fit: Equatable { let lines: [String]; let size: CGFloat }

    /// `measure` gives the width of a text at size 1.
    static func fit(_ text: String, width: CGFloat, size: CGFloat, maxLines: Int, measure: (String) -> CGFloat) -> Fit {
        let words = words(text)
        var size = size
        while size > 8 {
            // The fewest lines, then the most even ones.
            for count in 1...max(1, min(maxLines, words.count)) {
                let best = splits(words, count).map { lines in (lines, lines.map(measure).max() ?? 0) }.min { $0.1 < $1.1 }
                if let best, best.1 * size <= width { return Fit(lines: best.0, size: size) }
            }
            size *= 0.95
        }
        return Fit(lines: [text], size: size)
    }

    /// French puts a space before "?": the sign never starts a line. A number stays with what it counts.
    static func words(_ text: String) -> [String] {
        text.split(separator: " ").map(String.init).reduce(into: []) { out, word in
            if let last = out.last, !word.contains(where: { $0.isLetter || $0.isNumber }) || last.allSatisfy(\.isNumber) { out[out.count - 1] = last + "\u{00A0}" + word } else { out.append(word) }
        }
    }

    private static func splits(_ words: [String], _ count: Int) -> [[String]] {
        if count <= 1 { return [[words.joined(separator: " ")]] }
        guard words.count >= count else { return [] }
        return (1...(words.count - count + 1)).flatMap { head in
            splits(Array(words.dropFirst(head)), count - 1).map { [words.prefix(head).joined(separator: " ")] + $0 }
        }
    }
}

/// Orbi's sentence.
struct OrbiTitle: View {
    let text: String
    let width: CGFloat
    let size: CGFloat
    var maxLines = 4
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        let face = UIFont(name: FATypography.displayFace, size: 100) ?? .systemFont(ofSize: 100, weight: .semibold)
        let fit = OrbiLines.fit(text, width: width, size: size, maxLines: maxLines) { ($0 as NSString).size(withAttributes: [.font: face]).width / 100 }
        let tall = face.lineHeight / 100 * fit.size, line = fit.size * 1.09
        VStack(alignment: alignment, spacing: line - tall) {
            ForEach(Array(fit.lines.enumerated()), id: \.offset) { _, words in
                Text(verbatim: words).font(.custom(FATypography.displayFace, fixedSize: fit.size)).lineLimit(1).fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }
}
