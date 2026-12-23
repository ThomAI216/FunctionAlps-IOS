import SwiftUI

/// What can be drawn. This file and the drawings know nothing of the app: the widgets are built with them too.
enum FineArtKind: Hashable, Sendable {
    case contour, ridge, sleep, breath, molecule, move, mind, sun
    case range(Double)
    /// A lab line: how far from the range the light circles (`LabLook.out`).
    case standing(Double)
    case heart, sheets, bloom, talk, meet, linked, cube, voice
    /// The moments of a day: a walk, deep work, digestion, a meal; then the kitchen's herbs and the line of energy.
    case walk, deep, digest, bowl, sprig, charge

    /// Seconds between two frames: the two full fields are the heaviest to draw.
    var frameInterval: Double {
        switch self {
        case .contour, .meet: return 1.0 / 20.0
        default: return 1.0 / 24.0
        }
    }
}

enum FineScene {
    static func draw(_ kind: FineArtKind, with brush: inout FineBrush) {
        switch kind {
        case .contour: contour(brush)
        case .ridge: ridge(brush)
        case .meet: meet(brush)
        case .sleep: sleep(brush)
        case .breath: breath(brush)
        case .move: move(brush)
        case .heart: heart(brush)
        case .mind: mind(brush)
        case .sun: sun(brush)
        case .range(let value): range(brush, value: value)
        case .standing(let out): standing(brush, out: out)
        case .talk: talk(brush)
        case .voice: voice(brush)
        case .bloom: bloom(brush)
        case .molecule: molecule(&brush)
        case .sheets: sheets(&brush)
        case .linked: linked(brush)
        case .cube: cube(brush)
        case .walk: walk(brush)
        case .deep: deep(brush)
        case .digest: digest(brush)
        case .bowl: bowl(brush)
        case .sprig: sprig(brush)
        case .charge: charge(brush)
        }
    }
}
