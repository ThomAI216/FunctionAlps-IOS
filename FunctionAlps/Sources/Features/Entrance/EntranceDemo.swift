import SwiftUI

/// Four screens anybody may look at. Everything on them is invented and says so; nothing is read, sent or kept.
struct EntranceDemo: View {
    static let count = 4
    let index: Int
    let onNext: () -> Void
    let onClose: () -> Void

    private var page: LivingPage { .home(hour: [12, 9, 21, 7.5][index]) }
    private var isLast: Bool { index == Self.count - 1 }

    var body: some View {
        EntrancePage(page: page, woven: 14, weavesAlone: isLast) {
            Text(String(localized: "entrance.demo.example", defaultValue: "Example"))
                .font(FATypography.sans(14, .semibold, relativeTo: .footnote))
                .padding(.horizontal, 13).padding(.vertical, 6)
                .background(page.ink.opacity(0.13), in: Capsule())
            EntranceTitle(text: title, line: isLast ? String(localized: "entrance.demo.way.line", defaultValue: "One small step a day. Each step weaves a thread.") : nil)
            picture
        } foot: {
            FuelButton(title: isLast ? String(localized: "entrance.door.code", defaultValue: "I have a code") : String(localized: "entrance.demo.next", defaultValue: "Next"),
                       onDeep: page.dark, action: onNext)
            EntranceLink(title: String(localized: "entrance.demo.close", defaultValue: "Close the demo"), action: onClose)
        }
        .livingGround(page, bar: false)
    }

    private var title: String {
        switch index {
        case 0: String(localized: "entrance.demo.day", defaultValue: "Your day, on one page.")
        case 1: String(localized: "entrance.demo.meal", defaultValue: "One photo, and the meal is noted.")
        case 2: String(localized: "entrance.demo.nights", defaultValue: "Your nights, told simply.")
        default: String(localized: "entrance.demo.way", defaultValue: "Fourteen days to find your thread.")
        }
    }

    @ViewBuilder private var picture: some View {
        switch index {
        case 0:
            HStack(spacing: 10) {
                tile("7", String(localized: "entrance.demo.energy", defaultValue: "Energy"), .carbs)
                tile("7 h 40", String(localized: "entrance.demo.sleep", defaultValue: "Sleep"), .vitamins)
            }
        case 1:
            VStack(spacing: 14) {
                bar(String(localized: "macros.proteins", defaultValue: "Proteins"), 0.72)
                bar(String(localized: "entrance.demo.vegetables", defaultValue: "Vegetables"), 0.88)
                bar(String(localized: "entrance.demo.fibre", defaultValue: "Fibre"), 0.55)
            }
            .padding(.top, 4)
        case 2:
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array([0.62, 0.70, 0.48, 0.80, 0.74, 0.90, 0.84].enumerated()), id: \.offset) { _, height in
                    Capsule().fill(page.ink).frame(height: 120 * height)
                }
            }
            .frame(height: 120, alignment: .bottom)
            .accessibilityHidden(true)
        default: EmptyView()
        }
    }

    private func tile(_ value: String, _ name: String, _ look: FuelGround.Look) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(FATypography.display(34, relativeTo: .title))
            Text(name).font(FATypography.sans(16, .medium, relativeTo: .body))
        }
        .foregroundStyle(.white)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(look) }
        .modifier(DeepCardRim())
        .accessibilityElement(children: .combine)
    }

    private func bar(_ name: String, _ share: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(FATypography.sans(16, .medium, relativeTo: .body))
            GeometryReader { geo in
                Capsule().fill(page.ink.opacity(0.15))
                    .overlay(alignment: .leading) { Capsule().fill(page.ink).frame(width: geo.size.width * share) }
            }
            .frame(height: 12)
            .accessibilityHidden(true)
        }
    }
}
