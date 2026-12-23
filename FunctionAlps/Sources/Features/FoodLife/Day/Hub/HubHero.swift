import SwiftUI

/// The top of "Your day": the circle with Orbi in its middle (a tap talks to him), and under it what was tapped on the ring.
struct HubHero: View {
    let day: DialDay
    let now: DayNow
    /// The day's actions, with their own times where they have one.
    let rows: [HomeActionRow]
    /// The time now, where the circle's pointer stands.
    let minute: Int
    /// The supplements and coffees outside the ring; nil when there are none.
    let supplements: DialSupplements?
    /// What was last tapped on the ring.
    @Binding var picked: DialStop?
    let onTalk: () -> Void
    let onMove: () -> Void
    let onToggle: (HomeActionRow) -> Void

    @State private var width: CGFloat = 340

    private var detail: DayDetail? { picked.map { DayDetail.of($0, rows: rows) } }
    private var size: CGFloat { min(360, max(250, width)) }

    var body: some View {
        VStack(spacing: 14) {
            circle
            if let detail {
                line(detail)
            } else {
                VStack(spacing: 4) {
                    Text(now.line).font(FATypography.display(24, relativeTo: .title2))
                    Text(String(localized: "hub.circle.touch", defaultValue: "Touch anything on the circle")).font(FATypography.sans(15, relativeTo: .callout))
                        .opacity(0.85)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 4)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measured in
            if measured > 0 { width = measured }
        }
    }

    private var circle: some View {
        DayDial(day: day, size: size, look: .large, supplements: supplements, now: minute, selection: $picked)
            .overlay { orb }
            .frame(maxWidth: .infinity)
    }

    /// Small enough to leave the ring its taps.
    private var orb: some View {
        let width = DayDial.innerDiameter(size: size, supplements: supplements != nil) * 0.78
        return Button(action: onTalk) {
            FAOrbMark(size: width, tone: .white).contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"))
    }

    private func line(_ detail: DayDetail) -> some View {
        let action = rows.first { $0.id == detail.actionId }
        return HStack(spacing: 14) {
            if let action { tick(action) }
            VStack(alignment: .leading, spacing: 2) {
                Text(detail.title).font(FATypography.display(24, relativeTo: .title2))
                Text(detail.hours).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(action: onMove) {
                Text(String(localized: "hub.move", defaultValue: "Move")).font(FATypography.sans(14, .semibold, relativeTo: .footnote))
                    .padding(.horizontal, 14).frame(minHeight: 44)
                    .background(Color.white.opacity(0.18), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color.white)
    }

    private func tick(_ row: HomeActionRow) -> some View {
        Button { onToggle(row) } label: {
            ZStack {
                if row.done {
                    Circle().fill(Color.white)
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(HomeTheme.day.ink)
                } else {
                    Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.6)
                }
            }
            .frame(width: 32, height: 32)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.done
            ? String(localized: "plan.a11y.done", defaultValue: "Done: \(row.title)")
            : String(localized: "plan.a11y.markDone", defaultValue: "Mark as done: \(row.title)"))
        .accessibilityAddTraits(row.done ? .isSelected : [])
    }
}
