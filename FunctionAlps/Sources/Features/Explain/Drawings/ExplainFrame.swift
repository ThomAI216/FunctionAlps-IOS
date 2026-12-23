import Foundation

/// One picture of a film.
enum ExplainFrame {
    /// `time` counts from the start of the beat and may run on past its end: the drawing then only breathes.
    static func marks(_ film: ExplainFilm, beat: Int, time: Double, fade: Double = 1) -> [ExplainMark] {
        var pen = ExplainPen(fade: fade)
        switch film {
        case .foodDay: pen.foodDay(beat, time)
        case .today: pen.today(beat, time)
        case .protein: pen.protein(beat, time)
        case .carbs: pen.carbs(beat, time)
        case .fats: pen.fats(beat, time)
        case .fibre: pen.fibre(beat, time)
        case .plantsScore: pen.plantsScore(beat, time)
        case .fatScore: pen.fatScore(beat, time)
        case .carbScore: pen.carbScore(beat, time)
        case .micros: pen.micros(beat, time)
        }
        return pen.marks
    }
}
