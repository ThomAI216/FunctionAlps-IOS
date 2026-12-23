import SwiftUI

/// The white fine moving drawings on the colour fields. A port of the approved mockup's `art()` (same maths, same
/// opacities, line widths in points); `.linked` and `.cube` are the website's orb states 1 and 2 (`orb.js`).
/// It fills its frame, says nothing to VoiceOver, takes no touches, and rests for Reduce Motion, in the background
/// and off screen.
struct FineArt: View {
    typealias Kind = FineArtKind

    /// The moment drawn when motion is reduced.
    static let restingTime: Double = 2

    private let kind: Kind
    private let tint: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var onScreen = true

    init(_ kind: Kind, tint: Color = .white) {
        self.kind = kind
        self.tint = tint
    }

    private var paused: Bool { reduceMotion || !onScreen || scenePhase != .active }

    var body: some View {
        TimelineView(.animation(minimumInterval: kind.frameInterval, paused: paused)) { timeline in
            canvas(at: reduceMotion ? Self.restingTime : timeline.date.timeIntervalSinceReferenceDate)
        }
        .modifier(OnScreenModifier(visible: $onScreen))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func canvas(at t: Double) -> some View {
        let kind = self.kind
        let tint = self.tint
        return Canvas { context, size in
            guard size.width > 1, size.height > 1 else { return }
            var brush = FineBrush(context: context, tint: tint, size: size, t: t)
            FineScene.draw(kind, with: &brush)
        }
    }
}
