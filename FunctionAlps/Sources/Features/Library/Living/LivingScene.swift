import CoreGraphics
import Foundation

/// Words that are a plain string or `{en, fr}` (the living scenes' files). Shown in the app's language; English when there is no French.
struct LivingText: Decodable, Sendable, Equatable, Hashable {
    let en: String
    let fr: String?

    init(_ en: String, fr: String? = nil) {
        self.en = en
        self.fr = fr
    }

    private enum Keys: String, CodingKey { case en, fr }

    init(from decoder: any Decoder) throws {
        if let plain = try? decoder.singleValueContainer().decode(String.self) {
            self.init(plain)
            return
        }
        let c = try decoder.container(keyedBy: Keys.self)
        let french = try c.decodeIfPresent(String.self, forKey: .fr)
        guard let english = try c.decodeIfPresent(String.self, forKey: .en) ?? french else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "no words"))
        }
        self.init(english, fr: french)
    }

    func value(_ language: AppLanguage = .running) -> String { language == .french ? (fr ?? en) : en }
    var string: String { value() }
}

/// An array element that may be unreadable (an unknown life kind, a broken line): it is left out, the rest stays.
struct LivingLossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
}

/// A yes written as `true` or `1`.
struct LivingFlag: Decodable, Sendable, Equatable, Hashable {
    let on: Bool
    init(_ on: Bool) { self.on = on }
    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let flag = try? c.decode(Bool.self) { on = flag } else { on = try c.decode(Double.self) != 0 }
    }
}

/// A rectangle by its centre and half sides: `[x, y, rx, ry]`.
struct LivingBox: Decodable, Sendable, Equatable {
    let x, y, rx, ry: Double

    init(x: Double, y: Double, rx: Double, ry: Double) {
        self.x = x
        self.y = y
        self.rx = rx
        self.ry = ry
    }

    init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        try self.init(x: c.decode(Double.self), y: c.decode(Double.self), rx: c.decode(Double.self), ry: c.decode(Double.self))
    }

    func contains(_ p: CGPoint, more: Double = 0) -> Bool {
        abs(p.x - x) <= rx + more && abs(p.y - y) <= ry + more
    }
}

/// Where the story looks: a centre and a width, `[x, y, w]`.
struct LivingEye: Decodable, Sendable, Equatable {
    let x, y, w: Double

    init(x: Double, y: Double, w: Double) {
        self.x = x
        self.y = y
        self.w = w
    }

    init(from decoder: any Decoder) throws {
        var c = try decoder.unkeyedContainer()
        try self.init(x: c.decode(Double.self), y: c.decode(Double.self), w: c.decode(Double.self))
    }
}

/// One "living infographic": a drawing, its story, what moves in it and where to tap (`scene.json`).
struct LivingScene: Decodable, Sendable, Equatable {
    struct Part: Decodable, Sendable, Equatable {
        let src: String
        let at: CGPoint
        let w: Double
        var h: Double?
        var alpha: Double?
        var turn: Double?
        var flip: LivingFlag?
    }

    struct Word: Decodable, Sendable, Equatable {
        let say: LivingText
        let at: CGPoint
        var px: Double?
        var col: String?
        var align: String?
        var bold: LivingFlag?
    }

    /// The atlas of the small moving things: `at[name] = [x, y, w, h, centre x, centre y]` in the atlas' pixels.
    struct Bits: Decodable, Sendable, Equatable {
        let src: String
        let scale: Double
        let at: [String: [Double]]
    }

    struct Step: Decodable, Sendable, Equatable {
        let id: String
        let secs: Double
        var n: Int?
        var tone: String?
        let head: LivingText
        let text: LivingText
        let eye: [LivingEye]
        var look: [LivingBox]?
        var topic: String?
    }

    struct Spot: Decodable, Sendable, Equatable {
        let topic: String
        let at: LivingBox
        var label: LivingText?
        var look: [LivingBox]?
    }

    let id: String
    let title: LivingText
    let size: CGSize
    /// One drawn picture, or `parts` and `words`.
    let image: String?
    let parts: [Part]
    let words: [Word]
    let bits: Bits?
    let steps: [Step]
    let life: [LivingLife]
    let spots: [Spot]
    let to: [String]

    private enum Keys: String, CodingKey { case id, title, size, image, parts, words, bits, steps, life, spots, to }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(LivingText.self, forKey: .title)
        size = try c.decode(CGSize.self, forKey: .size)
        image = try c.decodeIfPresent(String.self, forKey: .image)
        parts = try c.decodeIfPresent([Part].self, forKey: .parts) ?? []
        words = try c.decodeIfPresent([Word].self, forKey: .words) ?? []
        bits = try c.decodeIfPresent(Bits.self, forKey: .bits)
        steps = try c.decode([Step].self, forKey: .steps).filter { $0.eye.count == 2 }
        life = (try c.decodeIfPresent([LivingLossy<LivingLife>].self, forKey: .life) ?? []).compactMap(\.value)
        spots = (try c.decodeIfPresent([LivingLossy<Spot>].self, forKey: .spots) ?? []).compactMap(\.value)
        to = try c.decodeIfPresent([String].self, forKey: .to) ?? []
        guard !steps.isEmpty, size.width > 0, size.height > 0 else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "a scene with no story or no size"))
        }
    }
}
