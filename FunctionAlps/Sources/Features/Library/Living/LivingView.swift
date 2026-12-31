import SwiftUI

/// A living scene: a drawing that tells its story step by step, then opens for looking around. Upright: the picture above,
/// the words below, the controls at the bottom. On its side (this screen may turn): the words beside the picture, the whole
/// picture on the first and last step.
struct LivingView: View {
    let sceneID: String

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var model: LivingModel?

    var body: some View {
        ZStack {
            LivingInk.paper.ignoresSafeArea()
            if let model { content(model) }
        }
        .environment(\.colorScheme, .light)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(model?.scene?.title.string ?? "")
        .task {
            guard model == nil else { return }
            let m = LivingModel(service: dependencies.living, sceneID: sceneID)
            m.still = reduceMotion
            m.autoplays = !reduceMotion && !voiceOver
            model = m
        }
        .task(id: model?.loadKey) { await model?.load() }
        .onChange(of: reduceMotion) { _, on in
            model?.still = on
            model?.autoplays = !on && !voiceOver
        }
        .onChange(of: router.orbiShown) { _, shown in
            // Orbi is upright, and nothing plays behind him.
            PlayerOrientation.allowLandscape(!shown)
            if shown { model?.pause() }
        }
        .onAppear { PlayerOrientation.allowLandscape(true) }
        .onDisappear {
            PlayerOrientation.allowLandscape(false)
            model?.pause()
        }
    }

    @ViewBuilder
    private func content(_ model: LivingModel) -> some View {
        switch model.phase {
        case .loading:
            VStack(spacing: 0) {
                header(title: "")
                FALoadingState(message: String(localized: "living.loading", defaultValue: "Opening the drawing"))
            }
        case .failed(let error):
            VStack(spacing: 0) {
                header(title: "")
                FAErrorState(title: String(localized: "living.error.title", defaultValue: "This drawing did not open"),
                             message: error.userMessage) { model.retry() }
            }
        case .ready:
            if let picture = model.picture { stage(model, picture) }
        }
    }

    private func stage(_ model: LivingModel, _ picture: LivingPicture) -> some View {
        GeometryReader { geo in
            // By the size class, not the size: the keyboard must not turn the page.
            let sideways = verticalSizeClass == .compact
            let panel = model.topic != nil
            let layout = sideways ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            let words = !panel && !model.exploring && !(sideways && model.isWhole)
            VStack(spacing: 0) {
                if sideways || !panel {
                    header(title: model.scene?.title.string ?? "")
                    if !model.exploring && !panel { LivingBars(model: model) }
                }
                layout {
                    if sideways && words {
                        LivingWords(model: model, sideways: true)
                            .frame(width: min(400, max(250, geo.size.width * 0.31)))
                    }
                    LivingCanvas(model: model, picture: picture,
                                 paused: scenePhase != .active || router.orbiShown || (reduceMotion && !model.playing),
                                 fadesEdges: !sideways && !model.exploring,
                                 fadesLeft: sideways && words)
                        .overlay(alignment: .bottomLeading) {
                            if sideways && model.isWhole && !panel { LivingOnward(model: model, sideways: true).padding(16) }
                        }
                    if panel {
                        LivingTopicView(model: model)
                            .frame(width: sideways ? min(440, geo.size.width * 0.46) : nil,
                                   height: sideways ? nil : geo.size.height * 0.6)
                    } else if !sideways && words {
                        LivingWords(model: model)
                            .frame(height: geo.size.height * 0.34)
                    }
                }
                if sideways || !panel { LivingControls(model: model) }
            }
        }
    }

    private func header(title: String) -> some View {
        HStack(spacing: 8) {
            LibraryBackButton { dismiss() }.foregroundStyle(LivingInk.ink)
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .headline)).foregroundStyle(LivingInk.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 14)
    }
}
