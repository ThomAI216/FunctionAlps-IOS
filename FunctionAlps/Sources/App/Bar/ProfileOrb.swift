import SwiftUI

/// The member's own orb, top right on the four main pages: a sphere of dots with a light scanning it, their initials inside.
/// It opens the profile.
struct ProfileOrb: View {
    let initials: String
    /// White, over a picture or a deep colour.
    let onDeep: Bool
    /// Messages from the practice not read yet: a small dot with their number.
    var unread = 0
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Button(action: action) {
            ZStack {
                if onDeep { Circle().fill(Color.black.opacity(0.22)).blur(radius: 7) }
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion || scenePhase != .active)) { timeline in
                    let time: Double = reduceMotion ? 1 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 10_000)
                    Canvas { context, size in Self.draw(&context, size, time, onDeep ? .white : HomeTheme.day.green) }
                }
                if initials.isEmpty {
                    Image(systemName: "person").font(.system(size: 17, weight: .medium))
                } else {
                    Text(verbatim: initials).font(.system(size: 17, weight: .semibold)).tracking(0.3).lineLimit(1).minimumScaleFactor(0.6).frame(width: 34)
                }
            }
            .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
            .frame(width: 54, height: 54)
            .contentShape(Circle())
            .overlay(alignment: .topTrailing) { badge }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "tab.profile", defaultValue: "Profile"))
        .accessibilityValue(unread > 0 ? String(localized: "profile.unread", defaultValue: "Unread messages: \(unread)") : "")
    }

    @ViewBuilder
    private var badge: some View {
        if unread > 0 {
            Text(verbatim: unread > 9 ? "9+" : String(unread))
                .font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white)
                .padding(.horizontal, 4)
                .frame(minWidth: 17, minHeight: 17)
                .background(Color(hex: 0xD9480F), in: Capsule())
                .allowsHitTesting(false)
        }
    }

    /// Rings of dots; the light goes down the sphere and comes back. The middle stays quiet behind the initials.
    private static func draw(_ context: inout GraphicsContext, _ size: CGSize, _ time: Double, _ color: Color) {
        let radius: Double = Double(min(size.width, size.height)) / 2 - 2
        let light: Double = cos(time * 0.9) * 1.1
        for ring in 0..<11 {
            let latitude: Double = (Double(ring) + 0.5) / 11 * .pi - .pi / 2
            let y = sin(latitude), wide = cos(latitude)
            let count = max(4, Int((26 * wide).rounded()))
            let near: Double = exp(-pow((y - light) / 0.22, 2))
            for index in 0..<count {
                let angle: Double = Double(index) / Double(count) * 2 * .pi + time * 0.12
                let z: Double = sin(angle) * wide
                guard z > -0.1 else { continue }
                let x: Double = cos(angle) * wide
                let edge: Double = min(1, (x * x + y * y).squareRoot())
                let quiet: Double = edge < 0.62 ? 0.28 : 1
                let opacity: Double = min(1, (0.34 + 0.3 * edge + 0.5 * near) * quiet)
                let dot: Double = 0.75 + 0.55 * near
                let box = CGRect(x: Double(size.width) / 2 + x * radius - dot, y: Double(size.height) / 2 + y * radius - dot, width: dot * 2, height: dot * 2)
                context.fill(Path(ellipseIn: box), with: .color(color.opacity(opacity)))
            }
        }
    }
}
