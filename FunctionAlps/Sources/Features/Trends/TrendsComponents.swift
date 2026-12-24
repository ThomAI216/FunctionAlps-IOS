import SwiftUI

// Small pieces the Trends page and the pages behind it share.

/// The little uppercase caption over a card ("YOUR FUNCTIONAL SCORE").
struct TrendLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(FATypography.label)
            .tracking(0.9)
            .foregroundStyle(FAColor.inkSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 7 / 14 / 28 days: three words, a soft light behind the chosen one. On a page's own ground they are small and faded, the chosen one only
/// a little clearer (owner, 2026-12-24): the curve under them is what is looked at.
struct TrendWindowPicker: View {
    let selection: TrendWindow
    let onSelect: (TrendWindow) -> Void
    @Environment(\.groundInk) private var ground
    @Environment(\.colorSchemeContrast) private var contrast

    /// How white the days that are not chosen are, and the chosen one.
    nonisolated static let faded: Double = 0.7
    nonisolated static let chosen: Double = 0.94

    private var side: CGFloat { ground.onDark ? 10 : 14 }

    var body: some View {
        HStack(spacing: ground.onDark ? 0 : 4) {
            ForEach(TrendWindow.allCases) { window in
                let on = selection == window
                Button { onSelect(window) } label: {
                    Text(window.label)
                        .font(FATypography.sans(ground.onDark ? 13 : 15, on ? .semibold : .regular, relativeTo: .subheadline))
                        .foregroundStyle(ink(on))
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, side)
                        .frame(minWidth: 44, minHeight: 44)
                        .background { if on { light } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.leading, -side)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func ink(_ on: Bool) -> Color {
        guard ground.onDark else { return on ? HomeTheme.day.ink : HomeTheme.day.muted }
        if contrast == .increased { return Color.white }
        return Color.white.opacity(on ? Self.chosen : Self.faded)
    }

    @ViewBuilder
    private var light: some View {
        if ground.onDark {
            Capsule().fill(Color.white.opacity(0.1)).padding(.vertical, 9)
        } else {
            EllipticalGradient(stops: [.init(color: HomeTheme.day.tint.opacity(0.13), location: 0), .init(color: HomeTheme.day.tint.opacity(0.09), location: 0.6), .init(color: HomeTheme.day.tint.opacity(0), location: 1)],
                               center: .center)
        }
    }
}

/// A green way on, in words.
struct TrendTextLink: View {
    let title: String
    var chevron = true
    /// Finer and on one line, where it shares its row with another one.
    var thin = false
    let action: () -> Void
    @Environment(\.groundInk) private var ground
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title).font(FATypography.sans(thin ? 14 : 15, thin ? .regular : .semibold, relativeTo: .subheadline)).multilineTextAlignment(.leading)
                    .lineLimit(thin && !typeSize.isAccessibilitySize ? 1 : nil).minimumScaleFactor(thin ? 0.75 : 1)
                if chevron { Image(systemName: "chevron.right").font(.system(size: thin ? 11 : 12, weight: thin ? .regular : .semibold)).accessibilityHidden(true) }
            }
            .foregroundStyle(ground.way)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A line over the window's days. Gaps (a day not logged) break the line; the dots are the logged days.
/// `columns` centres each point in its day's column, so a value strip under the curve lines up with it.
struct TrendCurve: View {
    let values: [Double?]
    let tint: Color
    var showAllDots = false
    var columns = false
    var lineWidth: CGFloat = 1.8

    private var domain: ClosedRange<Double> {
        let present = values.compactMap { $0 }
        guard let lo = present.min(), let hi = present.max() else { return 0...10 }
        let mid = (lo + hi) / 2
        let span = max(hi - lo + 2, 4)
        return (mid - span / 2)...(mid + span / 2)
    }

    private func points(in size: CGSize) -> [CGPoint?] {
        let n = values.count
        let range = domain
        let inset: CGFloat = 4
        let height = max(1, size.height - 2 * inset)
        return values.enumerated().map { i, value in
            guard let value else { return nil }
            let x: CGFloat
            if columns { x = (CGFloat(i) + 0.5) * size.width / CGFloat(max(1, n)) }
            else if n > 1 { x = inset + CGFloat(i) * (size.width - 2 * inset) / CGFloat(n - 1) }
            else { x = size.width / 2 }
            let t = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
            return CGPoint(x: x, y: size.height - inset - CGFloat(t) * height)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            let last = pts.lastIndex(where: { $0 != nil })
            ZStack {
                Path { path in
                    var open = false
                    for point in pts {
                        if let point {
                            if open { path.addLine(to: point) } else { path.move(to: point); open = true }
                        } else {
                            open = false
                        }
                    }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                ForEach(pts.indices, id: \.self) { i in
                    if let point = pts[i], showAllDots || i == last {
                        Circle()
                            .fill(tint)
                            .frame(width: i == last ? 8 : 5, height: i == last ? 8 : 5)
                            .position(point)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
