#if DEBUG
import SwiftUI

/// The widgets as the phone draws them, at the sizes of an iPhone 16 Pro's Home Screen, over the whole screen: the screenshots of the
/// owner's review. The sample goes through the same rules as a member's day; only the clock is set.
struct OrbiWidgetsShowcase: View {
    private let page = Showcase.nutritionPage ?? "small"

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xC9D8CF), Color(hex: 0x8FA9A0), Color(hex: 0x51706A)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Group {
                switch page {
                case "medium": column(["07:00", "08:05", "13:00", "17:30"], medium)
                case "medium-2": column(["20:00", "21:30"], medium)
                case "large": column(["07:00", "08:05"], large)
                case "large-2": column(["13:00", "17:30"], large)
                case "large-3": column(["20:00", "closed"], large)
                case "lock": lock
                default: small
                }
            }
            .padding(.top, 20)
        }
    }

    private var small: some View {
        LazyVGrid(columns: [GridItem(.fixed(158), spacing: 22), GridItem(.fixed(158))], spacing: 22) {
            ForEach(["07:00", "08:05", "13:00", "17:30", "20:00", "21:30"], id: \.self) { clock in
                let face = Self.face(clock)
                card(face, width: 158, height: 158) { OrbiSmallView(face: face) }
            }
        }
    }

    private func medium(_ face: OrbiFace) -> some View { card(face, width: 338, height: 158, wide: true) { OrbiMediumView(face: face) } }
    private func large(_ face: OrbiFace) -> some View { card(face, width: 338, height: 354) { OrbiLargeView(face: face) } }

    private func column(_ clocks: [String], _ view: @escaping (OrbiFace) -> some View) -> some View {
        VStack(spacing: 20) { ForEach(clocks, id: \.self) { view(Self.face($0)) } }
    }

    private func card(_ face: OrbiFace, width: CGFloat, height: CGFloat, wide: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        content().frame(width: width, height: height)
            .background { OrbiSky(scene: face.scene, light: OrbiSky.light(wide, face)) }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var lock: some View {
        VStack(spacing: 40) {
            ForEach(["07:00", "08:05", "20:00"], id: \.self) { clock in
                let face = Self.face(clock)
                VStack(spacing: 14) {
                    OrbiInlineView(face: face).font(.system(size: 17, weight: .semibold))
                    HStack(spacing: 14) {
                        OrbiRectangularView(face: face).frame(width: 172, height: 76)
                        OrbiCircularView(face: face).frame(width: 76, height: 76).background(Color.white.opacity(0.18), in: Circle())
                        OrbiPillsView(face: face).frame(width: 76, height: 76).background(Color.white.opacity(0.18), in: Circle())
                    }
                }
            }
        }
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
    }

    /// `closed` = a day on which the app was not opened yet.
    static func face(_ clock: String) -> OrbiFace {
        let french = ConsentLogic.locale() == "fr"
        let now = Date(), today = OrbiWidgetState.key(now)
        var state = OrbiWidgetState()
        state.day = clock == "closed" ? "2000-01-01" : today
        state.talkKey = "sample"
        let minute = clock == "closed" ? 13 * 60 : HomeLayout.minutes(of: clock) ?? 0
        state.pretend = minute
        state.lastAnswer = minute >= 21 * 60 ? 20 : nil
        if clock == "17:30" { state.workout = .init(sessionId: UUID().uuidString, entryId: UUID().uuidString, start: 18 * 60 + 30, minutes: 40) }
        if clock != "closed" {
            let later = minute > 9 * 60
            state.pills = [.init(day: today, pills: [
                .init(id: "d", name: french ? "Vitamine D" : "Vitamin D", at: .morning, taken: minute > 8 * 60),
                .init(id: "o", name: french ? "Oméga 3" : "Omega 3", at: .morning, taken: later),
                .init(id: "b", name: french ? "Magnésium" : "Magnesium", at: .morning, taken: later),
            ])]
            state.actions = [
                .init(row: "habit.light", title: french ? "Dix minutes de lumière" : "Ten minutes of light", part: .morning, done: minute > 9 * 60),
                .init(row: "habit.move", title: french ? "Activation, cinq minutes" : "Activation, five minutes", part: .morning, done: false),
                .init(row: "habit.walk", title: french ? "Marche de dix minutes" : "Ten-minute walk", part: .midday, done: minute > 17 * 60),
                .init(row: "habit.breath", title: french ? "Respiration, cinq minutes" : "Breathing, five minutes", part: .evening, done: minute > 21 * 60),
                .init(row: "habit.screens", title: french ? "Écrans de côté" : "Screens away", part: .evening, done: false),
            ]
        }
        return OrbiFace.make(state, at: now)
    }
}
#endif
