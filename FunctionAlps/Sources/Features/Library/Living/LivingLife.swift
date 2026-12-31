import CoreGraphics
import Foundation

/// What moves in a scene (`life` lines of `scene.json`). A kind this build does not know is left out.
enum LivingLife: Decodable, Sendable, Equatable {
    /// Bits running along a curve.
    struct Path: Decodable, Sendable, Equatable {
        let bit: String
        var on: [String]?
        var rest: Double?
        let n: Int
        let speed: Double
        var size: Double?
        let pts: [CGPoint]
        var ends: [Double]?
        var ease: LivingFlag?
        var dip: Double?
        var shift: Double?
    }

    /// A crowd flowing inside a vessel.
    struct Stream: Decodable, Sendable, Equatable {
        var on: [String]?
        var rest: Double?
        let clip: [CGPoint]
        let mid: [CGPoint]
        let half: Double
        let n: Int
        var count: [String: Double]?
        var secs: [String: Double]?
        var hide: [String: [String]]?
        var main: String?
        var extra: String?
        var size: Double?
    }

    /// Bits that float in place.
    struct Hover: Decodable, Sendable, Equatable {
        let bit: String
        var on: [String]?
        var rest: Double?
        var size: Double?
        let at: [CGPoint]
        var show: [String]?
    }

    /// One bit coming to its place during a step.
    struct Arrive: Decodable, Sendable, Equatable {
        let bit: String
        let at: CGPoint
        let by: CGPoint
        let step: String
        let after: Double
        let secs: Double
        var show: [String]?
        var size: Double?
        var turn: Double?
        var roll: Double?
    }

    struct Spin: Decodable, Sendable, Equatable {
        let bit: String
        var on: [String]?
        var rest: Double?
        let at: CGPoint
        let speed: Double
        var size: Double?
        var from: Double?
    }

    /// The drawing itself squeezing around a place (bent by the shader).
    struct Squeeze: Decodable, Sendable, Equatable {
        var on: [String]?
        var rest: Double?
        let at: CGPoint
        let rx: Double
        let ry: Double
        let amp: Double
        let every: Double
        var sharp: Double?
        var phase: Double?
        var lean: Double?
        var glow: Double?
        var arcs: CGPoint?
    }

    /// A curve drawing itself.
    struct Line: Decodable, Sendable, Equatable {
        let step: String
        let pts: [CGPoint]
        let col: String
        let width: Double
        var dash: LivingFlag?
        let after: Double
        let secs: Double
        var label: LivingText?
        var lat: CGPoint?
    }

    /// A part of a picture lights up in its steps: the same picture with that part in colour, laid over it.
    struct Area: Decodable, Sendable, Equatable {
        let src: String
        let on: [String]
        let at: CGPoint
        let w: Double
        let h: Double
    }

    case path(Path), stream(Stream), hover(Hover), arrive(Arrive), spin(Spin), squeeze(Squeeze), line(Line), area(Area)

    private enum Keys: String, CodingKey { case t }

    init(from decoder: any Decoder) throws {
        let kind = try decoder.container(keyedBy: Keys.self).decode(String.self, forKey: .t)
        switch kind {
        case "path": self = .path(try Path(from: decoder))
        case "stream": self = .stream(try Stream(from: decoder))
        case "hover": self = .hover(try Hover(from: decoder))
        case "arrive": self = .arrive(try Arrive(from: decoder))
        case "spin": self = .spin(try Spin(from: decoder))
        case "squeeze": self = .squeeze(try Squeeze(from: decoder))
        case "line": self = .line(try Line(from: decoder))
        case "area": self = .area(try Area(from: decoder))
        default: throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "unknown life: \(kind)"))
        }
    }

    /// The steps it is lively in.
    var on: [String] {
        switch self {
        case .path(let l): l.on ?? []
        case .stream(let l): l.on ?? []
        case .hover(let l): l.on ?? []
        case .spin(let l): l.on ?? []
        case .squeeze(let l): l.on ?? []
        case .area(let l): l.on
        case .arrive, .line: []
        }
    }

    /// How lively it is in the other steps.
    var rest: Double {
        switch self {
        case .path(let l): l.rest ?? 0
        case .stream(let l): l.rest ?? 0
        case .hover(let l): l.rest ?? 0
        case .spin(let l): l.rest ?? 0
        case .squeeze(let l): l.rest ?? 0
        case .arrive, .line, .area: 0
        }
    }
}
