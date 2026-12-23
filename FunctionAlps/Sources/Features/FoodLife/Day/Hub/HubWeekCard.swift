import SwiftUI

/// "Your week": seven small dials in one card. A tap shows that day underneath, in the same card.
struct HubWeekCard: View {
    let life: FoodLife

    @Environment(AppRouter.self) private var router
    @State private var chosen: Int?
    @State private var width: CGFloat = 320

    private var size: CGFloat { min(44, max(32, (width - 36) / 7)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "home.week.title", defaultValue: "Your week")).font(FATypography.display(27, relativeTo: .title2))
                .accessibilityAddTraits(.isHeader)
            if let summary { Text(summary).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 0) {
                ForEach(1...7, id: \.self) { weekday in
                    small(weekday).frame(maxWidth: .infinity)
                }
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { measured in
                if measured > 0 { width = measured }
            }
            if let chosen {
                opened(chosen)
            } else {
                Text(String(localized: "hub.week.touch", defaultValue: "Touch a day to see it here.")).font(FATypography.sans(15, relativeTo: .callout))
            }
        }
        .fuelGroundCard(.vitamins)
    }

    private var summary: String? {
        let office = life.days.filter { $0.work?.kind == .office }.count
        let home = life.days.filter { $0.work?.kind == .home }.count
        var parts: [String] = []
        if home > 0 { parts.append(String(localized: "hub.week.home", defaultValue: "At home: \(home) days")) }
        if office > 0 { parts.append(String(localized: "hub.week.office", defaultValue: "At the office: \(office) days")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func small(_ weekday: Int) -> some View {
        let on = chosen == weekday
        return Button { chosen = on ? nil : weekday } label: {
            VStack(spacing: 4) {
                DayDial(day: DialDay(life.day(weekday: weekday)), size: size, center: .none).allowsHitTesting(false)
                Text(RhythmWords.weekdayLetter(weekday)).font(FATypography.sans(13, on ? .bold : .regular, relativeTo: .footnote))
                Capsule().fill(Color.white.opacity(on ? 0.95 : 0)).frame(width: 14, height: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DayWords.weekday(weekday) + ", " + LifeSummary.day(life.day(weekday: weekday)))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func opened(_ weekday: Int) -> some View {
        let day = life.day(weekday: weekday)
        return VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Color.white.opacity(0.22)).frame(height: 1).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline) {
                Text(DayWords.weekday(weekday)).font(FATypography.display(24, relativeTo: .title3))
                Spacer(minLength: 8)
                if let work = day.work { Text(DayWords.work(work.kind)).font(FATypography.sans(15, relativeTo: .callout)) }
            }
            DayStrip(day: DialDay(day)).frame(height: 70)
            HStack {
                Text(verbatim: "7:00")
                Spacer(minLength: 0)
                Text(verbatim: "13:00")
                Spacer(minLength: 0)
                Text(verbatim: "19:00")
                Spacer(minLength: 0)
                Text(verbatim: "1:00")
                Spacer(minLength: 0)
                Text(verbatim: "7:00")
            }
            .font(FATypography.sans(12, relativeTo: .caption)).opacity(0.85).accessibilityHidden(true)
            Text(LifeSummary.day(day)).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true)
            HubPill(title: String(localized: "hub.week.change", defaultValue: "Change this day")) {
                LifeDayPick.ask(weekday)
                router.push(.foodLife(.day))
            }
        }
    }
}
