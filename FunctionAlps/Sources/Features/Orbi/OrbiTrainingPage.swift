import SwiftUI

/// A workout done in the conversation: the guided player and its questions at the end, or its one video and "I did this workout".
struct OrbiTrainingPage: View {
    let model: OrbiModel
    let opened: OrbiOpened
    let session: TrainingSession
    let entryId: String?
    let lowered: Bool
    let front: Bool
    /// The training pages may ask for a page of the app at their end. From here nothing leads out of the conversation.
    @State private var nowhere = AppRouter()
    @State private var finished = false

    var body: some View {
        Group {
            if !session.blocks.isEmpty {
                TrainingRunFlow(session: session, entryId: entryId, onClose: over)
            } else if finished {
                SessionFinishView(videoWorkout: session, openedAt: opened.at, entryId: entryId, onClose: over)
            } else {
                video
            }
        }
        .environment(nowhere)
    }

    private func over() {
        model.close()
        model.changed()
    }

    private var video: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                OrbiPageTitle(line: PlanLogic.minutesLabel(session.estMinutes), title: session.title)
                if let url = session.youtubeUrl.flatMap(URL.init(string:)) {
                    OrbiMediaView(media: OrbiMedia(title: session.title, url: url, minutes: session.estMinutes), starts: opened.starts, lowered: lowered, front: front)
                }
                ForEach(TrainingLogic.paragraphs(session.descriptionMd), id: \.self) { words in Text(words).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(5) }
                FuelButton(title: String(localized: "training.video.done", defaultValue: "I did this workout")) { finished = true }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, 26)
        }
        .foregroundStyle(Color.white)
        .stands(on: .food)
    }
}
