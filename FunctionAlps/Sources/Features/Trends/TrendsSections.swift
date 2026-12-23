import SwiftUI

// The rest of the Trends page: the plan and the ways on, each in a glass pane on the page's ground (owner, 2026-12-23). The meals are in
// TrendsFoodBlock.

// MARK: Your plan

/// Daily actions done against due, one bar a day, then each supplement with the days it was taken.
struct TrendsPlanBlock: View {
    let page: TrendsEngine.Page
    var supplementRows: [TrendsEngine.SupplementRow] = []
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "trends.plan.heading", defaultValue: "Your plan"))
            kept(page.adherence)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .groundPane()
        }
    }

    private func kept(_ adherence: TrendsEngine.Adherence) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if adherence.due == 0 {
                quiet(String(localized: "trends.plan.empty", defaultValue: "No plan actions were due in this period."))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: "\(adherence.done)").font(.system(size: 42, weight: .light)).tracking(-1.5).monospacedDigit()
                    Text(String(localized: "trends.plan.of", defaultValue: "of \(adherence.due) daily actions done"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(ground.muted)
                }
                .foregroundStyle(ground.ink)
                .accessibilityElement(children: .combine)
                bars(adherence)
            }
            if !supplementRows.isEmpty {
                VStack(spacing: 0) { ForEach(supplementRows) { supplement($0) } }
                    .padding(.top, 2)
                    .id("trends.supplements")
            } else if !page.supplementNames.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(page.supplementNames.joined(separator: ", "))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(ground.ink)
                    quiet(String(localized: "trends.plan.supplements.hint", defaultValue: "Tick them in your plan to see them here."))
                }
            }
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ground.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func bars(_ adherence: TrendsEngine.Adherence) -> some View {
        let n = adherence.days.count
        let gap: CGFloat = n >= 28 ? 4 : (n > 7 ? 7 : 14)
        return HStack(alignment: .top, spacing: gap) {
            ForEach(Array(adherence.days.enumerated()), id: \.element.id) { i, day in
                VStack(spacing: 6) {
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ground.tint.opacity(ground.onDark ? 0.16 : 0.1))
                        if day.done > 0, day.due > 0 {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(filled)
                                .frame(height: max(8, 70 * CGFloat(day.done) / CGFloat(day.due)))
                        }
                    }
                    .frame(height: 70)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    // Four weeks carry a date every seventh day, wider than its bar.
                    Text(n < 28 ? TrendsFormat.weekdayInitial(day.day) : ((n - 1 - i) % 7 == 0 ? TrendsFormat.dayNumber(day.day) : " "))
                        .font(FATypography.sans(12, i == n - 1 ? .semibold : .regular, relativeTo: .caption))
                        .foregroundStyle(i == n - 1 ? ground.ink : ground.muted)
                        .fixedSize()
                        .frame(width: 8)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "trends.plan.a11y", defaultValue: "Daily actions done: \(adherence.done) of \(adherence.due)"))
    }

    /// A kept day: the greens of the plan, white on a ground.
    private var filled: LinearGradient {
        if ground.onDark { return LinearGradient(colors: [Color.white, Color.white.opacity(0.72)], startPoint: .top, endPoint: .bottom) }
        return LinearGradient(stops: [.init(color: Color(hex: 0x96C478), location: 0), .init(color: Color(hex: 0x37714A), location: 0.55), .init(color: Color(hex: 0x1F5138), location: 1)],
                              startPoint: .top, endPoint: .bottom)
    }

    private func supplement(_ row: TrendsEngine.SupplementRow) -> some View {
        let size: CGFloat = row.days.count > 7 ? 9 : 14
        // Four weeks of dots take a line of their own: beside the name they were wider than the screen.
        let long = row.days.count > 14
        let layout = long ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(row.name).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(ground.ink)
                .lineLimit(2).minimumScaleFactor(0.8)
                .frame(width: long ? nil : 98, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(row.days) { day in dot(SupplementLogic.mark(day), size: size).frame(maxWidth: .infinity) }
            }
            .accessibilityHidden(true)
            Text(row.due > 0 ? String(localized: "trends.supp.count", defaultValue: "\(row.taken) of \(row.due) days") : "")
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(ground.muted)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: long ? nil : 86, alignment: .trailing)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    /// Full = taken, half = partly, a ring = not taken, a speck = not due that day.
    @ViewBuilder
    private func dot(_ mark: SupplementLogic.DayMark, size: CGFloat) -> some View {
        let green = ground.onDark ? Color.white : Color(hex: 0x37714A)
        switch mark {
        case .taken: Circle().fill(green).frame(width: size, height: size)
        case .partial:
            Circle().strokeBorder(green, lineWidth: 1.5)
                .overlay { Circle().trim(from: 0.25, to: 0.75).fill(green) }
                .frame(width: size, height: size)
        case .missed, .pending: Circle().strokeBorder(ground.tint.opacity(ground.onDark ? 0.6 : 0.35), lineWidth: 1.5).frame(width: size, height: size)
        case .notDue: Circle().fill(ground.tint.opacity(ground.onDark ? 0.45 : 0.2)).frame(width: 3, height: 3)
        }
    }
}

// MARK: The ways on

/// The devices and the patterns the practitioner shared: lines in one pane.
struct TrendsWays: View {
    let page: TrendsEngine.Page
    @Environment(\.groundInk) private var ground

    var body: some View {
        VStack(spacing: 0) {
            ForEach(page.devices) { device in
                NavigationLink(value: Route.trendDevice(device.key)) { line(device.name, status(device)) { mark(device) } }
            }
            NavigationLink(value: Route.trendPatterns) {
                line(String(localized: "trends.patterns.row", defaultValue: "Patterns shared by your practitioner"),
                     String(localized: "trends.patterns.note", defaultValue: "Only what your practitioner has reviewed and shared appears here.")) { EmptyView() }
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18).padding(.vertical, 6)
        .groundPane()
    }

    private func line<Mark: View>(_ title: String, _ detail: String?, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 14) {
            mark()
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(FATypography.sans(17, relativeTo: .headline)).foregroundStyle(ground.ink)
                if let detail { Text(detail).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(ground.muted) }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(ground.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Oura is drawn as its ring; the others keep their own symbol.
    @ViewBuilder
    private func mark(_ device: TrendsEngine.Device) -> some View {
        Group {
            if device.key == "oura" {
                Circle().strokeBorder(ground.ink, lineWidth: 5).shadow(color: Color(hex: 0x16301F, opacity: 0.35), radius: 4, y: 4)
            } else {
                Image(systemName: WearableVendor.sourceSymbol(device.sourceId)).font(.system(size: 20)).foregroundStyle(ground.onDark ? Color.white : WearableVendor.sourceTint(device.sourceId))
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }

    private func status(_ device: TrendsEngine.Device) -> String {
        let sync = device.lastSync.map { HealthFormat.clock($0) }
        if device.isAppleHealth {
            guard let sync else { return String(localized: "trends.device.phone", defaultValue: "This iPhone") }
            return String(localized: "trends.device.phoneSync", defaultValue: "This iPhone · last sync \(sync)")
        }
        guard let sync else { return String(localized: "trends.device.connected", defaultValue: "Connected") }
        return String(localized: "trends.device.connectedSync", defaultValue: "Connected · last sync \(sync)")
    }
}
