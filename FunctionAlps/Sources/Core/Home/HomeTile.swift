import Foundation

// The Home screen's glass metric tiles (owner, 2026-12-19: REVA-style tiles — a number with a line chart, a number
// with bars, a gauge, N-of-M dots). This file is the CONTRACT between the pure logic that builds the tiles from the
// member's data (`HomeTiles`, Core/Home) and the views that draw them (`GlassMetricTile`, DesignSystem/Components/Glass).
// Pure values only: no SwiftUI, no colours. A tile with no data says so (`value == nil`); it never shows a guess.

/// What a tile draws beside its number.
enum MetricChart: Sendable, Equatable {
    /// A smooth line through the points, oldest first; the last point is emphasised. Values in any unit: the view
    /// scales them between `range` (or the points' own min/max when nil).
    case line(points: [Double], range: ClosedRange<Double>?)
    /// Thin rounded bars, oldest first; `highlight` is the index drawn in the strong colour (usually the last).
    case bars(values: [Double], highlight: Int?)
    /// A dial: `fraction` 0…1 of a 210° arc.
    case gauge(fraction: Double)
    /// N of M dots: `filled` solid, the rest as rings.
    case dots(filled: Int, total: Int)
    /// Labelled moments, each done or not (supplements: morning, noon, evening, bedtime).
    case pills([MetricPill])
    /// One bar per weekday with its short label; `highlight` is today's index.
    case week(values: [Double], labels: [String], highlight: Int?)
}

struct MetricPill: Sendable, Equatable, Identifiable {
    let id: String
    let label: String
    let done: Bool
}

/// One glass tile on Home, ready to draw.
struct HomeTile: Sendable, Equatable, Identifiable {
    enum Kind: String, Sendable, CaseIterable {
        case energy, sleep, digestion, actions, supplements, steps
    }

    let kind: Kind
    /// "Energy", "Sleep", … (localized).
    let title: String
    /// The big number, already formatted ("7", "7.2", "6,420"). Nil = no data: the tile shows its empty state.
    let value: String?
    /// The small suffix after the number ("/10", " h", "/100"); nil for none.
    let unit: String?
    /// The line under the number: where it comes from, or, when empty, what would fill it ("No check-in yet").
    let caption: String
    /// Nil when there is nothing to draw (the empty state draws a faint baseline instead).
    let chart: MetricChart?
    /// What VoiceOver reads for the whole tile ("Energy, 7 out of 10, last 14 days of check-ins").
    let accessibilityLabel: String

    var id: Kind { kind }
    var isEmpty: Bool { value == nil }
}
