import CoreGraphics
import Foundation

/// Where one identified food sits in the member's own photo (`ai_identified_foods[].box`): normalised
/// 0-1, origin at the photo's TOP-LEFT, exactly as the vision step writes it
/// (`supabase/functions/_shared/meals/identify-parts.ts`).
///
/// Absent on every food the model could not see — salt, an oil, a food only the words mention — on a
/// meal with no photo, and on every meal analysed before boxes existed. Nothing is computed from it:
/// it is only how the phone knows where to cut.
struct FoodBox: Sendable, Equatable, Codable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    /// Which photo of a multi-photo meal the box belongs to. 0 is the first.
    var photoIndex: Int = 0

    /// The same gate the server applies, run again here: a row can be older than the gate, or hand-edited.
    init?(values: [Double], photoIndex: Int = 0) {
        guard values.count == 4, values.allSatisfy({ $0.isFinite && $0 >= 0 }) else { return nil }
        let x = min(0.98, values[0])
        let y = min(0.98, values[1])
        let width = min(values[2], 1 - x)
        let height = min(values[3], 1 - y)
        guard width >= 0.02, height >= 0.02 else { return nil }
        guard !(width > 0.995 && height > 0.995) else { return nil }
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.photoIndex = max(0, photoIndex)
    }

    /// `[x, y, width, height]` on the wire — the shape the edge function writes. `photoIndex` travels
    /// beside it as the item's own `box_photo`, so the array stays four numbers.
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let values = try container.decode([Double].self)
        guard let box = FoodBox(values: values) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a usable box: \(values)")
        }
        self = box
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode([x, y, width, height])
    }

    var area: Double { width * height }

    /// The box in the pixels of an image that size, top-left origin (CGImage space).
    func rect(in size: CGSize) -> CGRect {
        CGRect(x: CGFloat(x) * size.width, y: CGFloat(y) * size.height,
               width: CGFloat(width) * size.width, height: CGFloat(height) * size.height)
    }

    /// Grown by a share of its own size on every side, kept inside the photo. The lift gets a little
    /// room around the food: a mask that starts hard against the crop's edge comes out with a cut edge.
    func padded(by fraction: Double) -> FoodBox {
        let dx = width * fraction
        let dy = height * fraction
        let x = max(0, self.x - dx)
        let y = max(0, self.y - dy)
        let box = FoodBox(values: [x, y, min(width + dx * 2, 1 - x), min(height + dy * 2, 1 - y)], photoIndex: photoIndex)
        return box ?? self
    }

    /// The food runs into the photo's own border, so the photo already cut it. Whatever we lift would
    /// end in a straight sliced edge, which is the one thing a cut-out must not have.
    func touchesFrame(tolerance: Double = 0.012) -> Bool {
        x <= tolerance || y <= tolerance || x + width >= 1 - tolerance || y + height >= 1 - tolerance
    }
}

/// What came back from Apple's subject lifting for one food: how many subjects it found, and how big
/// the one we kept is against the crop it was lifted from. Sizes, never pixels — enough to tell a
/// clean cut-out from a mask that took the whole plate, and pure enough to test.
struct FoodLift: Sendable, Equatable {
    let instances: Int
    /// The lifted subject's own extent.
    let subject: CGSize
    /// The crop it was lifted from.
    let crop: CGSize

    /// Did the lift find THIS food, rather than nothing or everything?
    ///
    /// The crop is the box grown by `FoodCutout.padding` on each side, so a clean subject fills about
    /// four fifths of it in each direction. Far under that and the mask caught a highlight or a shadow
    /// instead of the food; at the very edge of the crop in BOTH directions and it ran into whatever
    /// the food is touching, or there was no edge to find at all (a sauce, a purée, a dressing).
    var isUsable: Bool {
        guard instances >= 1, crop.width > 0, crop.height > 0, subject.width > 0, subject.height > 0 else { return false }
        let fillX = Double(subject.width / crop.width)
        let fillY = Double(subject.height / crop.height)
        guard min(fillX, fillY) >= 0.18, fillX * fillY >= 0.1 else { return false }
        return !(fillX > 0.97 && fillY > 0.97)
    }
}

/// What stands at the head of a food's row on the meal page. One frame, four ways of filling it, so
/// the row never changes height or indent as the phone works its way up the ladder.
enum FoodMarkLevel: String, Sendable, Equatable, CaseIterable {
    /// The food cut out of the member's own photo along its own edge (the owner's choice).
    case cutout
    /// A round crop of the box with a hairline rim: the photo is right, the edge is not.
    case roundCrop
    /// A small drawing in the app's own hand, for a food the photo never showed.
    case drawn
    /// No photo at all: a bar in the food group's colour, and larger words.
    case bar

    /// A sighted member reads the little drawing as "we never saw this one in the picture". Said in
    /// words for VoiceOver, on the row — the mark itself stays decoration.
    var spokenNote: String? {
        self == .drawn ? String(localized: "meal.item.notInPhoto", defaultValue: "Not in the photo") : nil
    }
}

enum FoodCutout {
    /// How much room the lift gets around the box, as a share of the box on each side.
    static let padding: Double = 0.12
    /// The side of the mark in points. 42-48 pt (owner's sheet); 46 leaves the row at 68 pt.
    static let side: CGFloat = 46
    /// How many single subjects are tried when the crop holds more than one. A bound on the work, not a rule.
    static let maxInstances: Int = 3

    /// What a clean subject fills of its crop: the box inside the box-plus-padding, in area.
    static var idealFill: Double {
        let side = 1 / (1 + 2 * padding)
        return side * side
    }

    /// Which of the subjects Vision found looks most like the food the box named: the usable one whose
    /// share of the crop sits closest to what a food filling its own box would be. A subject that is
    /// far smaller is a highlight or a seed; one that fills the crop is the neighbouring food too.
    static func best(of lifts: [FoodLift]) -> Int? {
        var best: (index: Int, distance: Double)?
        for (index, lift) in lifts.enumerated() where lift.isUsable {
            let fill = Double(lift.subject.width * lift.subject.height) / Double(lift.crop.width * lift.crop.height)
            let distance = abs(fill - idealFill)
            if best == nil || distance < best!.distance { best = (index, distance) }
        }
        return best?.index
    }

    /// The ladder, in order, each step silent and automatic.
    ///
    ///   no photo            -> a bar in the group's colour; there is nothing to cut
    ///   no box              -> the drawn mark. NEVER a crop of the middle of the plate: that would show
    ///                          the member a picture of some other food under this food's name
    ///   the box is clipped  -> the round crop; the photo cut the food, so it has no edge of its own
    ///   no usable mask      -> the round crop
    ///   a good mask         -> the cut-out
    ///
    /// `lift` nil means "not lifted yet, or the lift failed". Both answer the round crop, which is why
    /// a row can show its photo immediately and quietly improve a moment later without moving.
    static func level(hasPhoto: Bool, box: FoodBox?, lift: FoodLift?) -> FoodMarkLevel {
        guard hasPhoto else { return .bar }
        guard let box else { return .drawn }
        guard !box.touchesFrame() else { return .roundCrop }
        guard let lift, lift.isUsable else { return .roundCrop }
        return .cutout
    }
}
