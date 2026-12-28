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
                case "medium": column(["07:00", "13:00", "20:00"], medium)
                case "large": column(["13:00", "20:00"], large)
                case "lock": lock
                case "day-wide": days([(495, false), (1063, false), (720, true), (1290, true)], wide: true)
                case "day-circle": days([(1063, false), (560, false)], wide: false)
                case "day-arc": days([(1100, true), (840, true)], wide: false)
                default: LazyVGrid(columns: [GridItem(.fixed(158), spacing: 22), GridItem(.fixed(158))], spacing: 22) {
                    ForEach(["07:00", "08:05", "13:00", "16:00", "18:00", "23:00"], id: \.self) { small(Self.face($0)) }
                }
                }
            }
        }
    }

    /// "Your day" at a few minutes of a sample day, as a circle or as an arc.
    private func days(_ list: [(minute: Int, arc: Bool)], wide: Bool) -> some View {
        VStack(spacing: 18) {
            ForEach(list, id: \.minute) { item in
                let face = Self.day(item.minute)
                Group {
                    if wide {
                        if item.arc { DayArcMedium(face: face) } else { DayCircleMedium(face: face) }
                    } else if item.arc { DayArcLarge(face: face) } else { DayCircleLarge(face: face) }
                }
                .frame(width: 364, height: wide ? 170 : 382)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
        }
    }

    private static func day(_ minute: Int) -> DayWidgetFace {
        let french = ConsentLogic.locale() == "fr"
        func action(_ id: String, _ en: String, _ fr: String, _ at: Int) -> YourDaySnapshot.Action {
            .init(id: "habit." + id, name: french ? fr : en, minute: at, timed: true, done: at + 20 < minute && id != "nsdr")
        }
        let day = YourDaySnapshot(date: "2026-12-2\(minute % 7)", wake: 405, bed: 1380, stops: [
            .init(kind: .meal, name: french ? "Petit-déjeuner" : "Breakfast", minute: 450, length: 30, done: minute > 450 ? true : nil),
            .init(kind: .meal, name: french ? "Déjeuner" : "Lunch", minute: 770, length: 35, done: minute > 770 ? true : nil),
            .init(kind: .move, name: french ? "Pause active" : "Movement break", minute: 1063, length: 30),
            .init(kind: .meal, name: french ? "Dîner" : "Dinner", minute: 1170, length: 35),
        ], actions: [
            action("light", "Daylight first thing", "Lumière du jour", 465), action("walk", "10-minute walk after lunch", "10 minutes de marche après le déjeuner", 840),
            action("breath", "Five slow breaths", "Cinq respirations lentes", 930), action("nsdr", "Deep rest, 10 min", "Repos profond, 10 min", 1290),
        ])
        let now = YourDayNow(day, at: minute)
        return DayWidgetFace(day: day, minute: minute, title: now.headRow?.name ?? "", sub: now.headRow?.minute.map { String(format: "%d:%02d", $0 / 60, $0 % 60) },
                             greeting: String(localized: "home.greeting.evening", defaultValue: "Good evening"), talk: URL(string: "functionalps://orbi")!)
    }

    private func small(_ face: OrbiFace) -> some View { card(face, width: 158, height: 158) { OrbiSmallView(face: face) } }
    private func medium(_ face: OrbiFace) -> some View { card(face, width: 338, height: 158) { OrbiMediumView(face: face) } }
    private func large(_ face: OrbiFace) -> some View { card(face, width: 338, height: 354) { OrbiLargeView(face: face) } }

    private func column(_ clocks: [String], _ view: @escaping (OrbiFace) -> some View) -> some View {
        VStack(spacing: 20) { ForEach(clocks, id: \.self) { view(Self.face($0)) } }
    }

    private func card(_ face: OrbiFace, width: CGFloat, height: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        content().frame(width: width, height: height)
            .background { OrbiGroundView(ground: face.look) }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var lock: some View {
        let face = Self.face("08:05")
        return VStack(spacing: 14) {
            OrbiInlineView(face: face).font(.system(size: 17, weight: .semibold))
            HStack(spacing: 14) {
                OrbiCircularView(face: face).frame(width: 76, height: 76)
                OrbiRectangularView(face: face).frame(width: 172, height: 76)
                OrbiPillsView(face: face).frame(width: 76, height: 76).background(Color.white.opacity(0.18), in: Circle())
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
