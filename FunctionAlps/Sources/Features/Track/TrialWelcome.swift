import SwiftUI

/// The first thing a new member sees of the trial: the mountain, one sentence, one button (approved mockup, 2026-12-27). Once.
struct TrialWelcome: View {
    let themes: [TrialTheme]
    let onStart: () -> Void

    private static let seenKey = "trial.welcome.seen"

    /// Day 1, nothing done yet, and not seen on this phone.
    @MainActor
    static func isDue(_ track: TrackService) -> Bool {
        #if DEBUG
        if Showcase.isOn { return Showcase.nutritionPage == "welcome" && track.status?.state == .active }
        #endif
        return track.status?.state == .active && track.status?.day == 1 && !track.days.isEmpty && track.responses.isEmpty && track.activity.isEmpty
            && !UserDefaults.standard.bool(forKey: seenKey)
    }

    static func markSeen() { UserDefaults.standard.set(true, forKey: seenKey) }

    var body: some View {
        let page = LivingPage.home(hour: 7)
        VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 0)
            Text(String(localized: "trial.welcome.title", defaultValue: "Fourteen days to find your rhythm."))
                .font(FATypography.display(46, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
            Text(String(localized: "trial.welcome.line", defaultValue: "One small step a day. About ten minutes. We start with where you are."))
                .font(FATypography.sans(18, relativeTo: .body)).lineSpacing(4).foregroundStyle(Color.white.opacity(0.92))
            TrialDots(current: 1, themes: themes).padding(.vertical, 10)
            FuelButton(title: String(localized: "trial.welcome.start", defaultValue: "Start day 1"), onDeep: true, tone: .home, action: onStart)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 22).padding(.bottom, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .background {
            ZStack {
                Color(page.base)
                MountainPhoto()
                LinearGradient(stops: [.init(color: Color(hex: 0x082230, opacity: 0), location: 0.3), .init(color: Color(hex: 0x0B2A3B, opacity: 0.86), location: 0.68), .init(color: Color(hex: 0x082230), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
        }
        .environment(\.colorScheme, .dark)
    }
}

/// The app's morning mountain, as tall as the screen.
private struct MountainPhoto: View {
    var body: some View {
        GeometryReader { geo in
            if let image = Self.image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
            }
        }
        .accessibilityHidden(true)
    }

    private static let image: UIImage? = Bundle.main.url(forResource: "top-morning", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }
}
