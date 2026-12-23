import SwiftUI

/// Orbi while one talks with him: the globe follows the conversation (`OrbiMood`).
struct OrbiMoodGlobe: View {
    private let mood: OrbiMood
    private let size: CGFloat
    private let tone: FAOrbMark.Tone
    private let level: @MainActor () -> Double
    @State private var mode: OrbiGlobeMode = .wave

    init(mood: OrbiMood, size: CGFloat, tone: FAOrbMark.Tone = .brand, level: @escaping @MainActor () -> Double = { 0 }) {
        self.mood = mood
        self.size = size
        self.tone = tone
        self.level = level
    }

    var body: some View {
        OrbiGlobe(mode: mode, size: size, tone: tone, level: level)
            .task(id: mood) { await follow() }
    }

    private func follow() async {
        var passed: Double = 0
        for step in mood.steps(from: mode) {
            if step.after > passed {
                try? await Task.sleep(for: .seconds(step.after - passed))
                if Task.isCancelled { return }
                passed = step.after
            }
            mode = step.mode
        }
    }
}

#if DEBUG
/// The four modes side by side on the day's ground and the evening's, for the screenshots (`-FAShowcase orbi-globe`).
struct OrbiGlobeShowcase: View {
    var body: some View {
        HStack(spacing: 0) {
            column(.day, tone: .brand)
            column(.night, tone: .white)
        }
        .ignoresSafeArea()
    }

    private func column(_ theme: HomeTheme, tone: FAOrbMark.Tone) -> some View {
        VStack(spacing: 34) {
            ForEach(OrbiGlobeMode.allCases, id: \.self) { mode in
                VStack(spacing: 14) {
                    OrbiGlobe(mode: mode, size: 132, tone: tone, level: { mode == .connecting ? 0.4 : 0 })
                    Text(verbatim: mode.rawValue).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.sheetTop)
    }
}
#endif
