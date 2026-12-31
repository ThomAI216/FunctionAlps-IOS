import SwiftUI

/// While something is really being read: loose dots that gather into the weaving orb (owner, 2026-12-28), where a wheel used to turn. A quick
/// read never shows it: it comes after a quarter of a second.
struct FAGatheringOrb: View {
    var size: CGFloat = 76
    var onDark = false
    /// Another colour than the brand's two, as in a button.
    var ink: Color? = nil
    @State private var shown = false
    @State private var mode: OrbiGlobeMode = .scattered

    var body: some View {
        OrbiGlobe(mode: mode, size: size, tone: ink.map { .color($0) } ?? (onDark ? .white : .brand), points: .small)
            .opacity(shown ? 1 : 0)
            .task {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.35)) { shown = true }
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                mode = .wave
            }
    }
}
