import Foundation

/// What lies behind a widget (owner, 2026-12-28: "so it's not just a clear same background"): one of several drawings, in the colours of the
/// hour. It changes with each light of the day and from one day to the next, and is the same for everybody who looks at the same moment.
struct DayScenery: Equatable, Sendable {
    /// `relief` is the library's own mountain of lines; `clouds` is Home's sky, which only Orbi's widgets have.
    enum Kind: String, CaseIterable, Sendable { case ridges, silk, sea, relief, stars, aurora, clouds }

    enum Light: String, CaseIterable, Sendable {
        case dawn, day, afternoon, dusk, night

        static func at(_ minute: Int) -> Light {
            switch minute {
            case 300..<510: .dawn
            case 510..<780: .day
            case 780..<1044: .afternoon
            case 1044..<1200: .dusk
            default: .night
            }
        }
    }

    let kind: Kind
    let light: Light

    /// Northern lights only at night. Two lights that follow each other never have the same drawing.
    static func pick(day: String, minute: Int, clouds: Bool = false) -> DayScenery {
        let light = Light.at(minute)
        var kinds: [Kind] = [.ridges, .silk, .stars, .relief, .sea]
        if clouds { kinds.append(.clouds) }
        if light == .night { kinds.append(.aurora) }
        let turn = day.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 9973 }
        let step = Light.allCases.firstIndex(of: light) ?? 0
        var kind = kinds[(turn + step) % kinds.count]
        if light == .night, kind == kinds[(turn + step - 1) % (kinds.count - 1)] { kind = kinds[(turn + step + 1) % kinds.count] }
        return DayScenery(kind: kind, light: light)
    }

    /// The picture's name; nil for the clouds, which `OrbiGround` holds. `tall`: for a square widget, else for a wide one.
    func picture(tall: Bool) -> String? { kind == .clouds ? nil : "day-\(kind.rawValue)-\(light.rawValue)-\(tall ? "l" : "m")" }
}
