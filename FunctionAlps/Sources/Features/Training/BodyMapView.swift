import SwiftUI

/// The muscle map: the body, front and back, with the muscles an exercise works lit — the main ones in the brand
/// green, the helping ones lighter. The drawing is `BodyMapData` (react-native-body-highlighter, MIT); which regions
/// light is `BodyMap.regionStates`. Colours are the app's tokens, so it follows the theme.
struct BodyMapView: View {
    let primary: [String]
    let secondary: [String]

    var body: some View {
        let states = BodyMap.regionStates(primary: primary, secondary: secondary)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(BodySide.allCases) { side in
                    VStack(spacing: 4) {
                        BodyFigure(side: side, states: states[side] ?? [:])
                            .aspectRatio(CGFloat(side.viewBox.width / side.viewBox.height), contentMode: .fit)
                        Text(side.title.uppercased())
                            .font(FATypography.label).tracking(0.8).foregroundStyle(FAColor.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: 300)
            legend
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var legend: some View {
        let main = BodyMap.known(primary), also = BodyMap.known(secondary).filter { !main.contains($0) }
        return VStack(alignment: .leading, spacing: 6) {
            if !main.isEmpty { legendRow(color: FAColor.forest, title: String(localized: "training.muscles.main", defaultValue: "Main muscles"), keys: main) }
            if !also.isEmpty { legendRow(color: FAColor.forestSoft.opacity(0.55), title: String(localized: "training.muscles.also", defaultValue: "Also working"), keys: also) }
        }
    }

    private func legendRow(color: Color, title: String, keys: [String]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(title + " · " + keys.map(BodyMap.label).joined(separator: ", "))
                .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(FAColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var accessibilityText: String {
        let main = BodyMap.known(primary).map(BodyMap.label).joined(separator: ", ")
        let also = BodyMap.known(secondary).map(BodyMap.label).joined(separator: ", ")
        var parts = [String(localized: "training.muscles.title", defaultValue: "Muscles worked")]
        if !main.isEmpty { parts.append(String(localized: "training.muscles.main", defaultValue: "Main muscles") + ": " + main) }
        if !also.isEmpty { parts.append(String(localized: "training.muscles.also", defaultValue: "Also working") + ": " + also) }
        return parts.joined(separator: ". ")
    }
}

/// One side of the body, drawn on a Canvas: context regions (head, hands, feet) first, the resting muscles over them,
/// the lit ones last.
private struct BodyFigure: View {
    let side: BodySide
    let states: [String: MuscleLevel]

    var body: some View {
        Canvas { context, size in
            let box = side.viewBox
            let scale = min(size.width / box.width, size.height / box.height)
            let offsetX = (size.width - box.width * scale) / 2, offsetY = (size.height - box.height * scale) / 2
            let transform = CGAffineTransform(translationX: offsetX, y: offsetY)
                .scaledBy(x: scale, y: scale)
                .translatedBy(x: -box.x, y: -box.y)

            let contextSlugs = BodyMap.contextRegions[side] ?? []
            let regions = BodyMap.segments(for: side)
            // Draw order: context, resting muscles, secondary, primary.
            func rank(_ slug: String) -> Int {
                if contextSlugs.contains(slug) { return 0 }
                switch states[slug] {
                case .none: return 1
                case .some(.secondary): return 2
                case .some(.primary): return 3
                }
            }
            for slug in regions.keys.sorted(by: { (rank($0), $0) < (rank($1), $1) }) {
                let fill: Color
                switch rank(slug) {
                case 0: fill = FAColor.ink.opacity(0.06)
                case 1: fill = FAColor.ink.opacity(0.12)
                case 2: fill = FAColor.forestSoft.opacity(0.55)
                default: fill = FAColor.forest
                }
                for segments in regions[slug] ?? [] {
                    let path = Self.path(segments).applying(transform)
                    context.fill(path, with: .color(fill))
                }
            }
        }
    }

    static func path(_ segments: [PathSegment]) -> Path {
        var path = Path()
        for segment in segments {
            switch segment {
            case .move(let p): path.move(to: p)
            case .line(let p): path.addLine(to: p)
            case .quad(let c, let p): path.addQuadCurve(to: p, control: c)
            case .cubic(let c1, let c2, let p): path.addCurve(to: p, control1: c1, control2: c2)
            case .close: path.closeSubpath()
            }
        }
        return path
    }
}
