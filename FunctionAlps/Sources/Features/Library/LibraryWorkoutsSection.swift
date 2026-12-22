import SwiftUI

/// "Workouts" in the Library: the clinic's bank (follow-along videos and built sessions), with a compact filter row
/// (level · focus · audience). A card opens the same session overview as a prescribed one (`Route.training`).
struct LibraryWorkoutsSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var filter = TrainingLogic.WorkoutFilter()

    var body: some View {
        let training = dependencies.training
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "training.library.title", defaultValue: "Workouts"),
                               note: String(localized: "training.library.note", defaultValue: "Follow-along videos and sessions from your practice"))
            switch training.library {
            case .idle, .loading:
                FALoadingState().frame(minHeight: 120)
            case .failed(let message):
                FACard {
                    FAErrorState(title: String(localized: "training.library.error", defaultValue: "Couldn't load the workouts"), message: message) {
                        Task { await training.loadLibrary(force: true) }
                    }
                }
            case .loaded(let items):
                if items.isEmpty {
                    FACard {
                        FAEmptyState(title: String(localized: "training.library.empty", defaultValue: "No workouts in your library yet"),
                                     message: String(localized: "training.library.empty.message", defaultValue: "Workouts from your practice will appear here."),
                                     systemImage: "figure.strengthtraining.traditional")
                    }
                } else {
                    filters(items)
                    let shown = TrainingLogic.filter(items, by: filter)
                    if shown.isEmpty {
                        FACard {
                            VStack(spacing: 8) {
                                FAEmptyState(title: String(localized: "training.library.noMatch", defaultValue: "No workouts match"),
                                             message: String(localized: "training.library.noMatch.message", defaultValue: "Try another filter."),
                                             systemImage: "line.3.horizontal.decrease.circle")
                                Button(String(localized: "training.library.clear", defaultValue: "Clear filters")) { filter = .init() }
                                    .font(FATypography.sans(13, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.forest)
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            ForEach(shown) { item in
                                WorkoutCard(item: item) { router.libraryPath.append(.training(item.id.lowercased())) }
                            }
                        }
                    }
                }
            }
        }
        .padding(.bottom, 20)
        .task { await training.loadLibrary() }
    }

    private func filters(_ items: [WorkoutLibraryItem]) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(TrainingLevel.allCases) { level in
                        chip(level.title, on: filter.level == level) { filter.level = filter.level == level ? nil : level }
                    }
                    ForEach(TrainingLogic.availableFocus(items), id: \.self) { key in
                        chip(TrainingLogic.focusTitle(key), on: filter.focus == key) { filter.focus = filter.focus == key ? nil : key }
                    }
                }
            }
            HStack(spacing: 7) {
                chip(TrainingLogic.audienceTitle("all"), on: filter.audience == nil) { filter.audience = nil }
                chip(TrainingLogic.audienceTitle("women"), on: filter.audience == "women") { filter.audience = "women" }
                chip(TrainingLogic.audienceTitle("men"), on: filter.audience == "men") { filter.audience = "men" }
            }
        }
        .padding(.bottom, 10)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(11.5, .bold, relativeTo: .caption)).foregroundStyle(on ? FAColor.cream : Color(hex: 0x4A4A42))
                .padding(.horizontal, 13).padding(.vertical, 7)
                .background(on ? FAColor.forest : Color.white.opacity(0.66), in: Capsule())
                .overlay { Capsule().strokeBorder(on ? FAColor.forest : Color(hex: 0x1A1A16, opacity: 0.1), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct WorkoutCard: View {
    let item: WorkoutLibraryItem
    let onPress: () -> Void

    var body: some View {
        Button(action: onPress) {
            FACard {
                HStack(alignment: .top, spacing: 12) {
                    thumbnail
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.title).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: 6) {
                            if let minutes = item.estMinutes, minutes > 0 {
                                Label(String(localized: "action.minutes", defaultValue: "\(minutes) min"), systemImage: "clock")
                            }
                            Label(kindTitle, systemImage: item.hasVideo ? "play.rectangle" : "list.number")
                        }
                        .font(FATypography.sans(12, .semibold, relativeTo: .caption)).foregroundStyle(FAColor.inkSecondary)
                        let tags = TrainingLogic.tags(level: item.level, focus: item.focus)
                        if !tags.isEmpty {
                            Text(tags.joined(separator: " · ")).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(FAColor.inkSecondary)
                        }
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(FAColor.inkMuted)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    /// The body lit where the workout works: what tells two follow-along videos apart at a glance.
    private var thumbnail: some View {
        let known = BodyMap.known(item.primaryMuscles)
        let light = known.isEmpty ? TrainingLogic.light(focus: item.focus) : WorkoutLight(primary: known, secondary: [], fromFocus: false)
        let height: CGFloat = light.isWholeBody || light.isEmpty ? 80 : 180
        let y: CGFloat = light.isWholeBody || light.isEmpty ? 5 : min(0, 45 - WorkoutBodyFigure.focus(light.primary) * height)
        return RadialGradient(colors: [Color(hex: 0x3F7050), Color(hex: 0x1D3A28)], center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: 60)
            .overlay(alignment: .top) {
                WorkoutBodyFigure(side: TrainingLogic.bodySide(for: light.primary), primary: light.primary, secondary: light.secondary)
                    .frame(width: height * WorkoutBodyFigure.aspect, height: height)
                    .offset(y: y)
            }
            .frame(width: 72, height: 90)
            .clipShape(RoundedRectangle(cornerRadius: FACornerRadius.md, style: .continuous))
            .accessibilityHidden(true)
    }

    private var kindTitle: String {
        switch item.kind {
        case .video: String(localized: "training.library.kind.video", defaultValue: "Video")
        case .built: String(localized: "training.library.kind.session", defaultValue: "Session")
        case .both: String(localized: "training.library.kind.both", defaultValue: "Video + session")
        }
    }
}
