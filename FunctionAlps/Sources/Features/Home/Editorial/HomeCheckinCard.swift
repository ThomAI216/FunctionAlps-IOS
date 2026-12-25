import SwiftUI

/// Home's own card for the check-in: dawn in the morning, night from six, there until it is done (`HomeCheckin`). The six arcs wait to be
/// filled, the week shows its days, and the whole card is the way in.
struct HomeCheckinCard: View {
    let ask: HomeCheckin
    /// What has been answered today: in the evening the morning's arcs are already lit.
    let values: FeelingValues
    let onStart: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var morning: Bool { ask.slot == .morning }

    var body: some View {
        Button(action: onStart) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 14) {
                    words
                    if !typeSize.isAccessibilitySize { ring }
                }
                HomeCheckinWeek(ask: ask)
                Text(String(localized: "home.checkinCard.start", defaultValue: "Start my check-in"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    .foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Color.white, in: Capsule())
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(HomeDeepCard(look: morning ? .dawn : .dusk))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ask.title + ". " + ask.line)
        .accessibilityValue(ask.row)
        .accessibilityHint(String(localized: "home.checkinCard.start", defaultValue: "Start my check-in"))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ask.title).font(FATypography.display(28, relativeTo: .title))
            Text(ask.line).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.86))
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ring: some View {
        FeelingRing(values: values, theme: .night, onPhoto: true, size: 104)
            .overlay {
                Image(systemName: morning ? "sun.max.fill" : "moon.stars.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(morning ? Color(hex: 0xFFE2A8) : Color(hex: 0xE4DCFF))
            }
            .accessibilityHidden(true)
    }
}

/// Seven days as seven small lights: full when told, half when today has only its morning, and today breathing until it is.
private struct HomeCheckinWeek: View {
    let ask: HomeCheckin
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathes = false

    private static let light: CGFloat = 14

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { lights; row.lineLimit(1).fixedSize() }
            VStack(alignment: .leading, spacing: 8) { lights; row.fixedSize(horizontal: false, vertical: true) }
        }
        .onAppear { breathes = !reduceMotion }
    }

    private var row: some View {
        Text(ask.row).font(FATypography.sans(14, .medium, relativeTo: .footnote)).foregroundStyle(Color.white)
    }

    private var lights: some View {
        HStack(spacing: 7) {
            ForEach(ask.week) { day in
                light(day.told, today: day.id == ask.week.last?.id)
            }
        }
    }

    private func light(_ told: HomeCheckin.Told, today: Bool) -> some View {
        ZStack {
            if today {
                Circle().fill(Color.white.opacity(0.34))
                    .scaleEffect(breathes ? 1.7 : 1)
                    .opacity(breathes ? 0.15 : 0.8)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 2.2).repeatForever(autoreverses: true), value: breathes)
            }
            Circle().fill(Color.white.opacity(told == .whole ? 0.95 : 0.16))
            if told == .part {
                Circle().trim(from: 0, to: 0.5).fill(Color.white.opacity(0.95)).rotationEffect(.degrees(90))
            }
            if told != .whole { Circle().strokeBorder(Color.white.opacity(today ? 0.95 : 0.4), lineWidth: today ? 1.5 : 1) }
        }
        .frame(width: Self.light, height: Self.light)
    }
}
