import Foundation

/// One activity a connected wearable (WHOOP, Oura, Withings, Suunto…) filed server-side: `wearable_epoch`, type 1200.
struct WearableActivityRow: Decodable, Sendable, Equatable {
    static let typeId = 1200

    let startTs: String
    let endTs: String?
    let valueText: String?

    /// The part of it that stands in today, in the phone's own clock; nil without both ends.
    func found(on start: Date) -> FoundWalk? {
        guard let from = ISO8601.parse(startTs), let to = endTs.flatMap(ISO8601.parse) else { return nil }
        let minute = Int(from.timeIntervalSince(start) / 60), minutes = Int((to.timeIntervalSince(from) / 60).rounded())
        guard (0..<1440).contains(minute), minutes > 0 else { return nil }
        return FoundWalk(start: minute, minutes: minutes, steps: 0, kind: WalkFinder.kind(valueText))
    }
}
