import SwiftUI

/// Today's day of the trial, first on Home: its theme, the three steps with what is done, and the way through the fourteen days.
///
/// Off the trial: nothing. Not started yet, or its content still on the way: one quiet line in the card's place. Its content could not be read: the error, with a retry. After the
/// last day it stays on day 14 until its questions are in.
struct TrialHomeCard: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let track = dependencies.track
        if track.status?.state == .invited {
            waiting
        } else if let message = track.contentError {
            FACard {
                FAErrorState(title: String(localized: "track.error.title", defaultValue: "Couldn't load your day"), message: message) { Task { await track.retry() } }
            }
        } else if track.mode != .hidden, let current = TrialDayFace.current(dependencies), let face = TrialDayFace.of(current, dependencies) {
            TrialTodayCard(face: face)
        } else if track.mode != .hidden, track.status?.state == .active, track.days.isEmpty {
            waiting
        }
    }

    private var waiting: some View {
        HStack(spacing: 10) {
            ProgressView().tint(Color.white)
            Text(String(localized: "track.loading", defaultValue: "Getting your day ready…")).font(FATypography.sans(15, relativeTo: .body))
        }
        .foregroundStyle(Color.white)
        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(.green) }
        .modifier(DeepCardRim())
    }
}

private struct TrialTodayCard: View {
    let face: TrialDayFace
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var article: LibraryArticle?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NavigationLink(value: Route.trialDay(nil)) { day }.buttonStyle(.plain)
            NavigationLink(value: Route.trialPath) { way }.buttonStyle(.plain)
        }
        .foregroundStyle(Color.white)
        .background { FuelGround(face.theme.ground) }
        .modifier(DeepCardRim())
        .task(id: face.day.readSlug) {
            guard let slug = face.day.readSlug else { return }
            article = try? await dependencies.library.item(slug: slug)
        }
    }

    private var day: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(TrialWords.dayOf(face.day.day)).font(FATypography.sans(14, .medium, relativeTo: .footnote))
                .padding(.horizontal, 13).padding(.vertical, 6)
                .background(Color.white.opacity(0.16), in: Capsule())
            Text(face.name).font(FATypography.display(38, relativeTo: .largeTitle))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, typeSize.isAccessibilitySize ? 16 : 62)
            if let line = face.line {
                Text(line).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            VStack(spacing: 0) {
                if let read = face.progress.read { step(TrialWords.read, article?.title, done: read) }
                if let done = face.progress.done { step(TrialWords.act, lead, done: done) }
                step(TrialWords.tell, told, done: face.progress.told)
            }
            .padding(.top, 16)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            if !typeSize.isAccessibilitySize { FineArt(face.art).frame(width: 220, height: 220).offset(x: 44, y: -26) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func step(_ name: String, _ what: String?, done: Bool) -> some View {
        HStack(spacing: 14) {
            TrialMark(done: done, tones: face.theme.tones)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(FATypography.sans(16, .semibold, relativeTo: .body))
                if let what { Text(what).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.84)).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).opacity(0.7).accessibilityHidden(true)
        }
        .padding(.vertical, 11)
        .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.2)).frame(height: 1).accessibilityHidden(true) }
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? String(localized: "trial.done", defaultValue: "Done") : String(localized: "trial.open", defaultValue: "To do"))
    }

    private var lead: String? { face.plan.things.first(where: \.lead).flatMap { TrialThing(thing: $0, face: face, track: dependencies.track, sex: nil).title } }

    private var told: String {
        if let id = face.day.questionnaireId, let q = dependencies.track.questionnaire(id) {
            return TrackLogic.text(q.titleEn, q.titleFr, locale: face.locale) ?? q.titleEn
        }
        return String(localized: "trial.tell.checkin", defaultValue: "How you feel today")
    }

    private var way: some View {
        VStack(alignment: .leading, spacing: 4) {
            TrialDots(current: face.day.day, themes: dependencies.track.days.map { TrialPlan.of($0).theme })
            HStack(spacing: 6) {
                Text(TrialWords.way).font(FATypography.sans(14, .medium, relativeTo: .footnote))
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 30)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.14))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
