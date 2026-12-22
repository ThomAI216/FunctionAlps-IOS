import ImageIO
import UIKit
import Vision

/// What the phone read on the photos of a supplement: text lines and a barcode. This, never the photo, goes to our server.
struct LabelReading: Sendable, Equatable {
    var lines: [String] = []
    var barcode: String?

    var isEmpty: Bool { lines.isEmpty && barcode == nil }

    /// The front, then the back. A line seen on both counts once.
    func adding(_ other: LabelReading) -> LabelReading {
        var seen = Set(lines)
        return LabelReading(lines: lines + other.lines.filter { seen.insert($0).inserted }, barcode: barcode ?? other.barcode)
    }
}

/// One piece of text and where it stands on the photo (0 to 1, from the top left).
struct LabelPiece: Sendable, Equatable {
    var text: String
    var box: CGRect
}

enum LabelText {
    /// Top to bottom. The composition is a table whose amounts are read as pieces of their own, far to the right of their
    /// names: a piece that looks like an amount joins the text on its row, so "Magnesium" and "100 mg" stay together.
    /// Anything else keeps its own line, as two columns of prose must not run into each other.
    static func lines(_ pieces: [LabelPiece]) -> [String] {
        let read = pieces
            .map { LabelPiece(text: $0.text.trimmingCharacters(in: .whitespacesAndNewlines), box: $0.box) }
            .filter { !$0.text.isEmpty }
        let amounts = read.filter { isAmount($0.text) }.sorted { $0.box.minX < $1.box.minX }
        let names = read.filter { !isAmount($0.text) }.sorted(by: before)
        var rows: [(piece: LabelPiece, amounts: [LabelPiece])] = names.map { ($0, []) }
        var alone: [LabelPiece] = []
        for amount in amounts {
            if let row = home(of: amount, in: names) { rows[row].amounts.append(amount) } else { alone.append(amount) }
        }
        let joined: [(box: CGRect, text: String)] = rows.map { row in
            (row.piece.box, ([row.piece.text] + row.amounts.map(\.text)).joined(separator: " "))
        }
        let rest: [(box: CGRect, text: String)] = alone.map { ($0.box, $0.text) }
        return (joined + rest).sorted { $0.box.minY < $1.box.minY }.map(\.text)
    }

    /// The nearest name on the left of an amount, on the same row.
    private static func home(of amount: LabelPiece, in names: [LabelPiece]) -> Int? {
        let near = names.indices.filter { i in
            let name = names[i].box
            guard name.minX < amount.box.minX else { return false }
            let shared = min(name.maxY, amount.box.maxY) - max(name.minY, amount.box.minY)
            return shared > min(name.height, amount.box.height) * 0.5
        }
        return near.max { names[$0].box.maxX < names[$1].box.maxX }
    }

    /// "100 mg", "27 %", "<0.5 g", "1'000 IU": short, and it starts with its number.
    static func isAmount(_ text: String) -> Bool {
        guard text.count <= 24 else { return false }
        let bare = text.drop { "<>~≈(".contains($0) || $0 == " " }
        return bare.first?.isNumber == true
    }

    private static func before(_ a: LabelPiece, _ b: LabelPiece) -> Bool {
        a.box.minY != b.box.minY ? a.box.minY < b.box.minY : a.box.minX < b.box.minX
    }

    /// A product barcode is 8 to 14 digits; anything else on the pack (a link, a batch code) is not one.
    static func barcode(_ payloads: [String]) -> String? {
        payloads.first { (8...14).contains($0.count) && $0.allSatisfy { ("0"..."9").contains($0) } }
    }
}

/// Reads a photo with Apple Vision, on the phone and off the main actor. The photo is not kept, saved or sent.
enum SupplementLabelReader {
    static func read(_ image: UIImage) async -> LabelReading {
        await Task.detached(priority: .userInitiated) { recognise(image) }.value
    }

    /// Names a general dictionary would "correct".
    private static let words = [
        "bisglycinate", "glycinate", "citrate", "malate", "taurate", "picolinate", "methylcobalamin", "cholecalciferol", "menaquinone", "MK-7",
        "methylfolate", "ubiquinol", "ubiquinone", "EPA", "DHA", "mg", "µg", "mcg", "IU", "UI", "NRV", "VNR", "AJR", "NRW", "bisglycinat", "Magnesium",
    ]

    private static func recognise(_ image: UIImage) -> LabelReading {
        guard let picture = image.cgImage else { return LabelReading() }
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.recognitionLanguages = ["en-US", "fr-FR", "de-DE", "it-IT"]
        text.usesLanguageCorrection = true
        text.customWords = words
        // The composition is printed small: a line of one hundredth of the photo still counts.
        text.minimumTextHeight = 0.008
        let codes = VNDetectBarcodesRequest()
        codes.symbologies = [.ean13, .ean8, .upce]
        let handler = VNImageRequestHandler(cgImage: picture, orientation: orientation(image.imageOrientation), options: [:])
        // One request failing leaves the other its answer.
        try? handler.perform([text])
        try? handler.perform([codes])
        let pieces: [LabelPiece] = (text.results ?? []).compactMap { found in
            guard let best = found.topCandidates(1).first, best.confidence >= 0.3 else { return nil }
            let box = found.boundingBox   // from the bottom left
            return LabelPiece(text: best.string, box: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height))
        }
        return LabelReading(lines: LabelText.lines(pieces), barcode: LabelText.barcode((codes.results ?? []).compactMap(\.payloadStringValue)))
    }

    private static func orientation(_ side: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch side {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
