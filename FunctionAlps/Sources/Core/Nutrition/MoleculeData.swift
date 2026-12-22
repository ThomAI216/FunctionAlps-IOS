import CoreGraphics
import Foundation

/// The 2D structure of each vitamin and fatty acid: the RDKit drawings of the Expo app (`lib/data/molecule-svgs.ts`, made from
/// PubChem SMILES), kept as plain path data in `Resources/Media/molecules.json`. Omega-3 is drawn as EPA, as it was there;
/// EPA itself was redrawn on 2026-12-22 as the natural all-cis form (C20H30O2), because the old drawing showed the trans one.
/// Minerals are elements, not molecules: they have a periodic-table tile (`NutrientCatalog.elements`).
struct MoleculeData: Decodable, Sendable {
    struct Stroke: Decodable, Sendable {
        /// Line width in drawing units (the drawing is 280 wide).
        let w: Double
        let d: String
    }

    /// Wedge bonds and atom letters.
    let fill: String
    let strokes: [Stroke]
    /// x, y, width, height of the ink.
    let box: [Double]

    static let all: [String: MoleculeData] = {
        guard let url = Bundle.main.url(forResource: "molecules", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: MoleculeData].self, from: data)) ?? [:]
    }()

    static func of(_ nutrientKey: String) -> MoleculeData? { all[nutrientKey == "omega3" ? "epa" : nutrientKey] }

    var bounds: CGRect {
        guard box.count == 4 else { return CGRect(x: 0, y: 0, width: 280, height: 200) }
        return CGRect(x: box[0], y: box[1], width: box[2], height: box[3])
    }
}

/// Reads the four absolute SVG commands the drawings use: M, L, Q and Z.
enum MoleculePath {
    enum Step: Equatable, Sendable {
        case move(CGPoint), line(CGPoint), quad(CGPoint, control: CGPoint), close
    }

    static func steps(_ d: String) -> [Step] {
        var steps: [Step] = []
        var command: Character = "M"
        var numbers: [Double] = []

        func flush() {
            switch command {
            case "M" where numbers.count >= 2:
                steps.append(.move(CGPoint(x: numbers[0], y: numbers[1])))
            case "L" where numbers.count >= 2:
                for i in stride(from: 0, to: numbers.count - 1, by: 2) { steps.append(.line(CGPoint(x: numbers[i], y: numbers[i + 1]))) }
            case "Q" where numbers.count >= 4:
                for i in stride(from: 0, to: numbers.count - 3, by: 4) {
                    steps.append(.quad(CGPoint(x: numbers[i + 2], y: numbers[i + 3]), control: CGPoint(x: numbers[i], y: numbers[i + 1])))
                }
            default: break
            }
            numbers = []
        }

        for token in d.split(whereSeparator: { $0 == " " || $0 == "," }) {
            if let first = token.first, first.isLetter {
                flush()
                command = first
                if first == "Z" { steps.append(.close) }
            } else if let value = Double(token) {
                numbers.append(value)
            }
        }
        flush()
        return steps
    }
}
