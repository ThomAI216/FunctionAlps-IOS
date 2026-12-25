import SwiftUI

/// The day's drinks on one line of hours: the glasses on a shelf, a thin stem down to what each one does, the caffeine and the alcohol lying over
/// each other, the hydration as small strokes under them, the usual night in the shade.
struct DrinkTimelineView: View {
    let timeline: DrinkTimeline
    let service: DrinksService
    /// The food card: smaller, without the night's shade, and nothing in it is touched.
    var small = false
    var empty = DrinkWords.empty
    @Binding var chosen: String?
    var onChange: (Drink) -> Void = { _ in }
    /// Nil on another day: "again" is now.
    var onAgain: ((Drink) -> Void)?
    var onRemove: (Drink) -> Void = { _ in }
    @State private var grown: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let frame = DrinkFrame(small: small)
        GeometryReader { geo in
            let width: CGFloat = geo.size.width
            let shelf = DrinkShelfRow.rows(timeline.groups, service: service, timeline: timeline, frame: frame, width: width)
            ZStack(alignment: .topLeading) {
                DrinkCurves(timeline: timeline, frame: frame, feet: shelf.map { DrinkCurves.Foot(x: $0.x, group: $0.group) }, grown: reduceMotion ? 1 : grown)
                    .clipShape(RoundedRectangle(cornerRadius: small ? 0 : 32, style: .continuous))
                    .accessibilityHidden(true)
                if timeline.groups.isEmpty {
                    Text(empty).font(FATypography.sans(16, relativeTo: .body)).frame(width: width, height: frame.shelf, alignment: .center)
                }
                ForEach(shelf) { item in glass(item, frame) }
                if let item = shelf.first(where: { $0.id == chosen }) { bubble(item, frame, width).zIndex(2) }
            }
            .contentShape(Rectangle())
            .onTapGesture { if chosen != nil { chosen = nil } }
        }
        .frame(height: frame.height)
        .onAppear { withAnimation(.easeOut(duration: 0.9)) { grown = 1 } }
        .animation(reduceMotion ? nil : .spring(duration: 0.28, bounce: 0.15), value: chosen)
    }

    @ViewBuilder
    private func glass(_ item: DrinkShelfRow, _ frame: DrinkFrame) -> some View {
        if small {
            picture(item, frame).position(x: item.x, y: frame.base(item.row) - frame.row / 2)
        } else {
            Button { chosen = chosen == item.id ? nil : item.id } label: { picture(item, frame).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .position(x: item.x, y: frame.base(item.row) - frame.row / 2)
                .accessibilityLabel(DrinkWords.spoken(item.group, timeline))
                .accessibilityHint(String(localized: "drinks.row.hint", defaultValue: "Change the amount or the time, or remove it"))
                .accessibilitySortPriority(-item.group.hour)
        }
    }

    private func picture(_ item: DrinkShelfRow, _ frame: DrinkFrame) -> some View {
        HStack(alignment: .bottom, spacing: 1) {
            if let look = item.look { DrinkGlass(look: look, place: item.place, unit: item.unit) }
            if item.group.count > 1 { Text(verbatim: "×\(item.group.count)").font(.system(size: max(10, 13 * item.unit / frame.unit), weight: .medium)).monospacedDigit().fixedSize() }
        }
        .frame(width: item.width, height: frame.row, alignment: .bottom)
    }

    private func bubble(_ item: DrinkShelfRow, _ frame: DrinkFrame, _ width: CGFloat) -> some View {
        let left: CGFloat = min(max(8, item.x - DrinkBubble.width * 0.3), max(8, width - DrinkBubble.width - 8))
        let drink = item.group.last
        let day = service.days[timeline.day]
        return DrinkBubble(group: item.group, timeline: timeline, late: day?.late?.id == drink.id ? day.flatMap { DrinkWords.late($0) } : nil, canRepeat: onAgain != nil, arrow: item.x - left,
                           onChange: { chosen = nil; onChange(drink) }, onAgain: { chosen = nil; onAgain?(drink) }, onRemove: { chosen = nil; onRemove(drink) })
            .offset(x: left, y: frame.base(item.row) + 10)
            .transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity))
    }
}

/// Where things stand in the card, in points from its top.
struct DrinkFrame {
    let small: Bool

    /// One row of glasses.
    var row: CGFloat { small ? 37 : 46 }
    var unit: CGFloat { DrinkGlassSize.shelf * (small ? 0.8 : 0.98) }
    /// The foot of the lower row, and the line the courses stand on.
    var shelf: CGFloat { small ? 78 : 124 }
    var ground: CGFloat { small ? 164 : 246 }
    var height: CGFloat { ground + 48 }
    var left: CGFloat { small ? 14 : 26 }
    var right: CGFloat { small ? 14 : 22 }
    /// The highest a course may stand.
    var room: CGFloat { ground - shelf - 12 }

    func base(_ row: Int) -> CGFloat { shelf - CGFloat(row) * self.row }
    func x(_ hour: Double, _ timeline: DrinkTimeline, _ width: CGFloat) -> CGFloat { left + (width - left - right) * CGFloat(timeline.place(hour)) }
}

/// One glass in its place on the shelf.
struct DrinkShelfRow: Identifiable {
    let group: DrinkTimeline.Group
    let look: DrinkLooks.Look?
    let place: Double
    let unit: CGFloat
    let x: CGFloat
    let width: CGFloat
    let row: Int
    var id: String { group.id }

    @MainActor
    static func rows(_ groups: [DrinkTimeline.Group], service: DrinksService, timeline: DrinkTimeline, frame: DrinkFrame, width: CGFloat) -> [DrinkShelfRow] {
        guard width > 40 else { return [] }
        let glasses = groups.map { service.glass($0.last) }
        var widths: [Double] = []
        for (group, glass) in zip(groups, glasses) {
            let own: CGFloat = glass.map { DrinkGlassSize(look: $0.look, unit: frame.unit).width } ?? 20
            let number: Double = group.count == 1 ? 0 : (group.count > 9 ? 27 : 20)
            widths.append(Double(max(20, own)) + 3 + number)
        }
        // The whole card's width may be used: only the hours keep a margin.
        let wishes: [Double] = groups.map { Double(frame.x($0.hour, timeline, width)) - 6 }
        let plan = DrinkShelfPlan.place(at: wishes, widths: widths, width: Double(width) - 12)
        return groups.indices.map { index in
            let spot = plan.spots[index]
            return DrinkShelfRow(group: groups[index], look: glasses[index]?.look, place: glasses[index]?.place ?? 0.5, unit: frame.unit * CGFloat(plan.scale),
                                 x: CGFloat(spot.x) + 6, width: CGFloat(widths[index] * plan.scale), row: spot.row)
        }
    }
}
