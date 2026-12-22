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

/// 7 / 14 / 28 days: three words, a soft light behind the chosen one.
struct TrendWindowPicker: View {
    let selection: TrendWindow
    let onSelect: (TrendWindow) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(TrendWindow.allCases) { window in
                let on = selection == window
                Button { onSelect(window) } label: {
                    Text(window.label)
                        .font(FATypography.sans(15, on ? .semibold : .regular, relativeTo: .subheadline))
                        .foregroundStyle(on ? HomeTheme.day.ink : HomeTheme.day.muted)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 14)
                        .frame(minWidth: 44, minHeight: 44)
                        .background {
                            if on {
                                EllipticalGradient(stops: [.init(color: HomeTheme.day.tint.opacity(0.13), location: 0), .init(color: HomeTheme.day.tint.opacity(0.09), location: 0.6), .init(color: HomeTheme.day.tint.opacity(0), location: 1)],
                                                   center: .center)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.leading, -14)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// A green way on, in words.
struct TrendTextLink: View {
    let title: String
    var chevron = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).multilineTextAlignment(.leading)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true) }
            }
            .foregroundStyle(HomeTheme.day.green)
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

/// "‹ Trends" over a detail page's title and its one-line subtitle.
struct TrendDetailHeader<Subtitle: View>: View {
    let title: String
    @ViewBuilder let subtitle: Subtitle
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { dismiss() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold))
                    Text(String(localized: "trends.title", defaultValue: "Trends")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                }
                .foregroundStyle(FAColor.forest)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            Text(title)
                .font(FATypography.display(34, relativeTo: .largeTitle))
                .foregroundStyle(FAColor.ink)
                .accessibilityAddTraits(.isHeader)
            subtitle
                .font(FATypography.sans(14, relativeTo: .subheadline))
                .foregroundStyle(FAColor.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
