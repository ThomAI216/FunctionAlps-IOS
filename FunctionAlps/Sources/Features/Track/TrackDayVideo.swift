import SwiftUI

/// Which questionnaire the full-screen flow shows: the page behind owns the presentation, so a submit never tears the flow down mid-way.
struct TrackQuestionnaireRef: Identifiable, Hashable {
    let id: String
}

/// The day's video, played in the card; the first play is the day's `video` activity. A day without a video shows
/// nothing in its place (Thomas, 2026-11-06: no "coming soon" line; the videos arrive with their URLs).
struct TrackDayVideo: View {
    @Environment(AppDependencies.self) private var dependencies
    let day: TrackDay

    var body: some View {
        let track = dependencies.track
        let url = TrackLogic.text(day.videoUrlEn, day.videoUrlFr, locale: track.locale)
            .flatMap { $0.lowercased().hasPrefix("https://") ? URL(string: $0) : nil }
        if let url {
            TrackVideoView(url: url) { Task { await track.videoPlayed(day: day.day) } }
                .id(day.day)
        }
    }
}
