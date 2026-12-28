import SwiftUI

/// The colours and the drawing of a day of the 14-day trial (approved mockups, 2026-12-27): one per theme, the same on Home, on its page, in its
/// questions and on the way through the fourteen days.
extension TrialTheme {
    var ground: FuelGround.Look {
        switch self {
        case .start: .green
        case .food: .sport
        case .move: .carbs
        case .sleep: .vitamins
        case .mind: .protein
        case .link: .violet
        case .keep: .fat
        }
    }

    /// Its dot on the way.
    var dot: Color {
        switch self {
        case .start: Color(hex: 0x7FD0A4)
        case .food: Color(hex: 0xFF9D57)
        case .move: Color(hex: 0x7CC0FF)
        case .sleep: Color(hex: 0xB79AFF)
        case .mind: Color(hex: 0xFF9AA8)
        case .link: Color(hex: 0xFF9AD0)
        case .keep: Color(hex: 0xF0C860)
        }
    }

    /// The colours of what is to do, on its ground.
    var tones: TaskTones {
        switch self {
        case .start: .green
        case .food: .orange
        case .move: .blue
        case .sleep: .violet
        case .mind: .pink
        case .link: .violet
        case .keep: .gold
        }
    }

    /// The colour under the menu bar: the darker middle of the ground, so its white names read.
    var foot: UInt32 {
        switch self {
        case .start: 0x1D5A3C
        case .food: 0x7A2A10
        case .move: 0x1C52B4
        case .sleep: 0x4A238F
        case .mind: 0x93286A
        case .link: 0x5B2A8A
        case .keep: 0x6A4C00
        }
    }

    static func art(day: Int, theme: TrialTheme) -> FineArtKind {
        switch day {
        case 1: .sun
        case 5: .breath
        case 6, 7: .contour
        case 9: .cube
        case 10: .sleep
        case 13: .bloom
        case 14: .meet
        default:
            switch theme {
            case .start: .sun
            case .food: .cloud
            case .move: .move
            case .sleep: .moon
            case .mind: .mind
            case .link: .linked
            case .keep: .bloom
            }
        }
    }
}

/// One day, ready for the screen: its row, its plan, where it stands, and its words in the member's language.
@MainActor
struct TrialDayFace {
    let day: TrackDay
    let plan: TrialPlan
    let progress: TrialProgress
    /// `YYYY-MM-DD`.
    let date: String
    let locale: String

    var theme: TrialTheme { plan.theme }
    var name: String { TrackLogic.text(plan.shortEn, plan.shortFr, locale: locale) ?? TrackLogic.text(day.titleEn, day.titleFr, locale: locale) ?? "" }
    var line: String? { TrackLogic.text(plan.lineEn, plan.lineFr, locale: locale) ?? TrackLogic.text(day.focusEn, day.focusFr, locale: locale) }
    var art: FineArtKind { TrialTheme.art(day: day.day, theme: theme) }

    static func current(_ dependencies: AppDependencies) -> Int? {
        guard let status = dependencies.track.status, status.state == .active else { return nil }
        return min(max(status.day, 1), 14)
    }

    static func record(_ dependencies: AppDependencies) -> TrialRecord {
        TrialRecord(activity: dependencies.track.activity, submitted: dependencies.track.submitted, checkins: dependencies.trialDays.checkins, meals: dependencies.trialDays.meals)
    }

    /// nil off the trial, or for a day it does not have.
    static func of(_ number: Int, _ dependencies: AppDependencies, record: TrialRecord? = nil, today: String = ISO8601.dayString(Date(), calendar: .current)) -> TrialDayFace? {
        let track = dependencies.track
        guard let status = track.status, status.state == .active, let day = track.days.first(where: { $0.day == number }) else { return nil }
        let date = TrialLogic.date(of: number, current: status.day, today: today)
        return TrialDayFace(day: day, plan: .of(day), progress: TrialLogic.progress(day, on: date, record: record ?? Self.record(dependencies)), date: date, locale: track.locale)
    }
}

/// White words of the trial.
enum TrialWords {
    static func dayOf(_ day: Int) -> String { String(localized: "trial.dayOf", defaultValue: "Day \(day) of 14") }
    static var read: String { String(localized: "trial.step.read", defaultValue: "Read") }
    static var act: String { String(localized: "trial.step.do", defaultValue: "Do") }
    static var tell: String { String(localized: "trial.step.tell", defaultValue: "Tell") }
    static var way: String { String(localized: "trial.way", defaultValue: "Your fourteen days") }
    static func minutes(_ n: Int) -> String { String(localized: "library.minutes", defaultValue: "\(n) min") }
}

/// A drawing that fills its frame fades out at the edges instead of being cut in a straight line; the round ones stay whole.
struct TrialArtEdge: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.14), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06), .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
    }
}

/// The see-through pane of the trial's pages.
struct TrialPane: ViewModifier {
    var radius: CGFloat = 28
    var padding: CGFloat = 18

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.13), in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 1) }
    }
}

/// The mark in front of a step: loose dots while it is open, woven once it is done. The row says it in words too.
struct TrialMark: View {
    let done: Bool
    var tones: TaskTones = .green
    var size: CGFloat = 28

    var body: some View { TaskOrb(done: done, rush: done ? 0 : 0.35, tones: tones, size: size * 1.1).frame(width: size, height: size) }
}

/// The fourteen days as a small wave of lights, today in its ring.
struct TrialDots: View {
    let current: Int
    let themes: [TrialTheme]

    var body: some View {
        GeometryReader { geo in
            let step = (geo.size.width - 28) / 13
            ForEach(Array(themes.enumerated()), id: \.offset) { index, theme in
                let today = index + 1 == current
                Circle().fill(theme.dot)
                    .opacity(index < current ? 1 : 0.42)
                    .frame(width: today ? 15 : 10, height: today ? 15 : 10)
                    .overlay { if today { Circle().strokeBorder(Color.white, lineWidth: 1.6).padding(-5) } }
                    .position(x: 14 + CGFloat(index) * step, y: geo.size.height / 2 + CGFloat(sin(Double(index) * 0.9)) * 6)
            }
        }
        .frame(height: 36)
        .accessibilityHidden(true)
    }
}
