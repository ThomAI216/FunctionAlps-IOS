import SwiftUI

/// A nutrient's drawing: the real structure for vitamins and fatty acids, the element's symbol and atomic number for minerals.
/// It fits the frame it is given. `drawn` (0…1) lets the bonds draw themselves in. Decorative: hidden from VoiceOver.
struct MoleculeView: View {
    let nutrientKey: String
    var color: Color = .white
    var lineScale: CGFloat = 1
    var drawn: CGFloat = 1

    var body: some View {
        Group {
            if let element = NutrientCatalog.elements[nutrientKey] {
                GeometryReader { geo in
                    let side = min(geo.size.width, geo.size.height)
                    ZStack {
                        Text(element.symbol).font(.custom("DMSerifDisplay-Regular", fixedSize: side * 0.62))
                        Text(verbatim: "\(element.number)").font(.system(size: max(8, side * 0.17), weight: .semibold))
                            .opacity(0.75)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                    .foregroundStyle(color)
                    .frame(width: side, height: side)
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            } else if let data = MoleculeData.of(nutrientKey) {
                GeometryReader { geo in
                    let scale = Self.scale(data.bounds, in: geo.size)
                    ZStack {
                        MoleculeShape(d: data.fill, bounds: data.bounds).fill(color).opacity(Double(max(0, drawn * 2 - 1)))
                        ForEach(Array(data.strokes.enumerated()), id: \.offset) { _, stroke in
                            MoleculeShape(d: stroke.d, bounds: data.bounds).trim(from: 0, to: drawn)
                                .stroke(color, style: StrokeStyle(lineWidth: max(0.9, stroke.w * scale) * lineScale, lineCap: .round, lineJoin: .round))
                        }
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    static func scale(_ bounds: CGRect, in size: CGSize) -> CGFloat {
        guard bounds.width > 0, bounds.height > 0 else { return 1 }
        return min(size.width / bounds.width, size.height / bounds.height)
    }
}

/// Path data in drawing units, fitted and centred in the frame.
struct MoleculeShape: Shape {
    let d: String
    let bounds: CGRect

    func path(in rect: CGRect) -> Path {
        let scale = MoleculeView.scale(bounds, in: rect.size)
        let dx = rect.midX - bounds.midX * scale, dy = rect.midY - bounds.midY * scale
        func at(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * scale + dx, y: p.y * scale + dy) }
        var path = Path()
        for step in MoleculePath.steps(d) {
            switch step {
            case .move(let p): path.move(to: at(p))
            case .line(let p): path.addLine(to: at(p))
            case .quad(let p, let c): path.addQuadCurve(to: at(p), control: at(c))
            case .close: path.closeSubpath()
            }
        }
        return path
    }
}
