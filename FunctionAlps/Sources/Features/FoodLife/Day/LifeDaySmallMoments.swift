import SwiftUI

/// "Small moments in your day": each one a switch. Turning it on gives it a free time of its own, to be moved below.
struct LifeDaySmallMoments: View {
    @Binding var day: LifeDay
    /// Called before a change: a line that is open may not be the same line afterwards.
    let onChange: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "life.moments.title", defaultValue: "Small moments in your day")).padding(.bottom, 6)
            ForEach(SmallMoment.allCases, id: \.self) { moment in row(moment) }
        }
    }

    private func row(_ moment: SmallMoment) -> some View {
        let on = LifeDayMoments.isOn(moment, in: day)
        return Toggle(isOn: Binding(get: { on }, set: { next in
            onChange()
            day = LifeDayMoments.set(moment, on: next, in: day)
        })) {
            HStack(spacing: 14) {
                SmallMomentMark(moment: moment)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name(moment)).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(detail(moment, on: on)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(HomeTheme.day.button)
        .frame(minHeight: 62)
        .disabled(!on && !LifeDayMoments.canAdd(moment, to: day))
    }

    private func name(_ moment: SmallMoment) -> String {
        switch moment {
        case .breaks: return String(localized: "life.moments.breaks", defaultValue: "Movement breaks")
        case .walk: return DayWords.sport(.walk)
        case .breath: return DayWords.moment(.breath)
        case .mindful: return DayWords.moment(.mindful)
        case .journal: return DayWords.moment(.journal)
        }
    }

    /// On: when. Off: what it would be.
    private func detail(_ moment: SmallMoment, on: Bool) -> String {
        if on { return LifeDayMoments.times(moment, in: day).map(DialClock.text).formatted(.list(type: .and)) }
        switch moment {
        case .breaks: return String(localized: "life.moments.breaks.sub", defaultValue: "A few times five minutes, spread over the day")
        case .walk: return String(localized: "life.moments.walk.sub", defaultValue: "Thirty minutes")
        case .breath: return String(localized: "life.moments.breath.sub", defaultValue: "Five minutes after waking up")
        case .mindful: return String(localized: "life.moments.mindful.sub", defaultValue: "Ten minutes in the afternoon")
        case .journal: return String(localized: "life.moments.journal.sub", defaultValue: "Twenty minutes in the evening")
        }
    }
}

/// Three little bars, each kind with its own rhythm.
private struct SmallMomentMark: View {
    let moment: SmallMoment

    private var heights: [CGFloat] {
        switch moment {
        case .breaks: return [20, 26, 20]
        case .walk: return [26, 26, 26]
        case .breath: return [12, 26, 12]
        case .mindful: return [18, 26, 18]
        case .journal: return [24, 12, 20]
        }
    }

    private var kind: DialKind { moment.kind.map { DialMath.kind($0) } ?? .training }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(heights.indices, id: \.self) { i in
                Capsule().fill(DialTint.ink(kind)).frame(width: 4, height: heights[i])
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}
