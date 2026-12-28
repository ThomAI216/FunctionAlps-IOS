import SwiftUI

/// A Foundation Track questionnaire, full screen: one question at a time, large, on its day's
/// colour (owner, 2026-12-27), then the done page that sends the answers. Closing mid-way keeps what was answered — the
/// Home card offers it again.
///
/// States (rule 5): the questionnaire is read with the track (no extra load); unknown here (a stale card) → an
/// empty state with Close; a page save that fails is said quietly and retried on the next page; a failed send
/// shows the message and Try again.
struct TrackQuestionnaireView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    let questionnaireId: String
    @State private var model: TrackQuestionnaireModel?

    private var theme: TrialTheme {
        let track = dependencies.track
        return track.days.first { $0.questionnaireId == questionnaireId }.map { TrialPlan.of($0).theme } ?? .start
    }

    var body: some View {
        Group {
            if let model {
                TrackQuestionnaireFlow(model: model) { dismiss() }
            } else if dependencies.track.questionnaire(questionnaireId) == nil {
                VStack(spacing: 16) {
                    FAEmptyState(title: String(localized: "track.questionnaire.missing.title", defaultValue: "This questionnaire isn't available"),
                                 message: String(localized: "track.questionnaire.missing.message", defaultValue: "Close this page and pull Home down to refresh."),
                                 systemImage: "list.bullet.clipboard")
                    FuelButton(title: String(localized: "action.close", defaultValue: "Close"), onDeep: true) { dismiss() }
                        .padding(.horizontal, 22)
                }
                .frame(maxHeight: .infinity)
            } else {
                FALoadingState()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(Color.white)
        .background { FuelGround(theme.ground).ignoresSafeArea() }
        .environment(\.colorScheme, .dark)
        .task {
            guard model == nil, let questionnaire = dependencies.track.questionnaire(questionnaireId) else { return }
            let m = TrackQuestionnaireModel(questionnaire: questionnaire, track: dependencies.track, members: dependencies.members,
                                            wearables: dependencies.wearables, notifications: dependencies.notifications,
                                            profile: dependencies.profile)
            model = m
            await m.prepare()
            await m.beginIfNeeded()
            #if DEBUG
            if ShowcaseTrack.questionnaireId == questionnaireId { await m.showcaseJump(to: ShowcaseTrack.questionnaireStep) }
            #endif
        }
    }
}

private struct TrackQuestionnaireFlow: View {
    let model: TrackQuestionnaireModel
    let onClose: () -> Void
    @State private var busy = false
    @State private var editingBaseline = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView(showsIndicators: false) {
                Group {
                    switch model.step {
                    case .intro: Color.clear.frame(height: 1)
                    case .page: page
                    case .done: done
                    }
                }
                .padding(.horizontal, 22).padding(.top, 34).padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(model.step)
                .transition(.opacity)
            }
            .scrollDismissesKeyboard(.interactively)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: model.step)
            bottomBar
        }
        .sheet(isPresented: $editingBaseline, onDismiss: { Task { await model.reloadProfile() } }) {
            NavigationStack { BaselineEditView() }.environment(\.colorScheme, .light)
        }
    }

    // MARK: Bars

    private var topBar: some View {
        let total = max(model.pages.count, 1)
        let reached = min((model.pageIndex ?? 0) + 1, total)
        return VStack(spacing: 6) {
            GeometryReader { geo in
                Capsule().fill(Color.white.opacity(0.24))
                    .overlay(alignment: .leading) { Capsule().fill(Color.white).frame(width: geo.size.width * CGFloat(reached) / CGFloat(total)) }
            }
            .frame(height: 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: "trial.questions.progress", defaultValue: "Question \(reached) of \(total)"))
            HStack {
                Group {
                    if case .page = model.step, !model.isFirstPage {
                        Button { model.back() } label: { Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).frame(width: 48, height: 44, alignment: .leading).contentShape(Rectangle()) }
                            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
                    } else {
                        Color.clear.frame(width: 48, height: 44)
                    }
                }
                Spacer(minLength: 0)
                if case .page = model.step { Text(verbatim: "\(reached) / \(total)").font(FATypography.sans(15, relativeTo: .footnote)).monospacedDigit().opacity(0.85).accessibilityHidden(true) }
                Spacer(minLength: 0)
                Button {
                    Task {
                        await model.close()
                        onClose()
                    }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 44, alignment: .trailing).contentShape(Rectangle())
                }
                .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 22).padding(.top, 10)
    }

    @ViewBuilder
    private var bottomBar: some View {
        Group {
            switch model.step {
            case .intro: EmptyView()
            case .page:
                FuelButton(title: model.isLastPage ? String(localized: "track.questionnaire.send", defaultValue: "Send my answers")
                                                   : String(localized: "track.questionnaire.continue", defaultValue: "Continue"), busy: busy, onDeep: true) { run { await model.next() } }
                    .disabled(!model.canContinue)
                    .opacity(model.canContinue ? 1 : 0.5)
            case .done:
                switch model.sending {
                case .failed:
                    VStack(spacing: 4) {
                        FuelButton(title: String(localized: "action.retry", defaultValue: "Try again"), busy: busy, onDeep: true) { run { await model.retrySend() } }
                        Button(action: onClose) {
                            Text(String(localized: "action.close", defaultValue: "Close")).font(FATypography.sans(16, .semibold, relativeTo: .body)).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                default:
                    FuelButton(title: String(localized: "trial.questions.back", defaultValue: "Back to my day"), onDeep: true, action: onClose)
                        .disabled(model.sending != .sent)
                        .opacity(model.sending == .sent ? 1 : 0.5)
                }
            }
        }
        .padding(.horizontal, 22).padding(.top, 10).padding(.bottom, 10)
    }

    private func run(_ work: @escaping @MainActor () async -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            await work()
            busy = false
        }
    }

    // MARK: Steps

    @ViewBuilder
    private var page: some View {
        if let page = model.page {
            VStack(alignment: .leading, spacing: 26) {
                // The first question comes with the title and why we ask.
                if model.isFirstPage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(model.title).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                        if let intro = model.intro { Text(intro).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(Color.white.opacity(0.86)) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 8)
                }
                ForEach(page.questions) { question in
                    TrackQuestionView(question: question, model: model, onUpdateBaseline: { editingBaseline = true }, onSkip: { run { await model.next() } })
                }
                if model.saveFailed {
                    Text(String(localized: "track.questionnaire.saveFailed", defaultValue: "Your answers couldn't be saved just now. We'll try again on the next page."))
                        .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch model.sending {
            case .idle, .sending:
                HStack(spacing: 12) {
                    ProgressView().tint(Color.white)
                    Text(String(localized: "track.questionnaire.sending", defaultValue: "Sending your answers…")).font(FATypography.sans(17, relativeTo: .body))
                }
                .padding(.top, 60)
            case .failed(let message):
                Text(String(localized: "track.questionnaire.sendFailed", defaultValue: "Your answers weren't sent")).font(FATypography.display(33, relativeTo: .largeTitle))
                Text(message).font(FATypography.sans(17, relativeTo: .body))
            case .sent:
                FineArt(.bloom).frame(height: 240).frame(maxWidth: .infinity)
                Text(String(localized: "track.questionnaire.thanks", defaultValue: "Thank you")).font(FATypography.display(46, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
                if let text = model.doneText { Text(text).font(FATypography.sans(18, relativeTo: .body)).lineSpacing(5).foregroundStyle(Color.white.opacity(0.92)) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
