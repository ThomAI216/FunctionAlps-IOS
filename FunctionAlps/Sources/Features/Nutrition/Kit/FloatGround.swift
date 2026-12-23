import SwiftUI

/// The cream every page stands on, with soft pale colours floating through it, as in a cloud (owner, 2026-12-23: never one solid
/// colour). It fills whatever holds it, a screen or a long sheet, and rests with Reduce Motion.
struct FloatGround: View {
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let tones: [UInt32] = [0xBFDDE6, 0xF7DDBE, 0xC9E0C4, 0xDCD3EE]
    /// One cloud per this many points, so a long sheet has them all the way down.
    private static let step: CGFloat = 430

    var body: some View {
        LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom)
            .overlay {
                GeometryReader { geo in
                    let count = min(14, max(2, Int((geo.size.height / Self.step).rounded(.up))))
                    ForEach(0..<count, id: \.self) { index in cloud(index, width: geo.size.width) }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { drift = true }
            }
    }

    private func cloud(_ index: Int, width: CGFloat) -> some View {
        let tone = Color(hex: Self.tones[index % Self.tones.count])
        let right = index % 2 == 0
        let move: CGFloat = drift ? 0.09 : -0.05
        let x: CGFloat = right ? 0.98 - move : 0.04 + move
        return EllipticalGradient(colors: [tone.opacity(0.62), tone.opacity(0)], center: .center)
            .frame(width: width * 1.2, height: 540)
            .scaleEffect(drift ? 1.1 : 0.96)
            .position(x: width * x, y: 210 + CGFloat(index) * Self.step + (drift ? 24 : -18))
    }
}
