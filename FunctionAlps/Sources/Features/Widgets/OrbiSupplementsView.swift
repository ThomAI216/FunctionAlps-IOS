import SwiftUI

/// The supplements of the moment, with Orbi: where a widget lands when it is time to take them. A touch ticks, nothing is asked twice.
struct OrbiSupplementsView: View {
    /// Nil = the whole day.
    let moment: SupplementMoment?

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    private var service: SupplementService { dependencies.supplements }
    private var theme: HomeTheme { HomeClock.hour() >= HomeLayout.eveningHour ? .night : .day }
    private var rows: [SupplementLogic.Row] { service.rows().filter { moment == nil || $0.moment == moment } }
    private var allTaken: Bool { !rows.isEmpty && rows.allSatisfy(\.taken) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            switch service.phase {
            case .loaded: page
            case .idle, .loading: FALoadingState(message: String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
            case .failed(let message):
                FAErrorState(title: String(localized: "supp.error.title", defaultValue: "Couldn't load your supplements"), message: message) { Task { await service.retry() } }
                    .padding(20).background(FAColor.cream, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).padding(20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await service.load() }
        .onDisappear { service.clearTickError() }
    }

    private var title: String {
        guard let at = moment.flatMap({ OrbiWidgetState.PillMoment(rawValue: $0.rawValue) }) else { return String(localized: "supp.home.title", defaultValue: "Supplements today") }
        return OrbiLine.pills(at).text
    }

    private var line: String {
        if let error = service.tickError { return error }
        if rows.isEmpty { return String(localized: "orbi.pills.nothing", defaultValue: "Nothing to take here today.") }
        return allTaken ? String(localized: "orbi.pills.noted", defaultValue: "All noted.") : String(localized: "orbi.pills.tap", defaultValue: "Tap what you have taken.")
    }

    private var page: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                FAOrbMark(size: typeSize >= .xxLarge ? 104 : 160, tone: theme.dark ? .white : .brand).padding(.top, 44)
                Text(title).font(FATypography.display(34, relativeTo: .largeTitle)).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Text(line).font(FATypography.sans(18, relativeTo: .title3)).foregroundStyle(theme.muted).accessibilityAddTraits(.updatesFrequently)
                if !rows.isEmpty { list.padding(.top, 14) }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) { buttons }
        .sensoryFeedback(.success, trigger: allTaken) { _, now in now }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                Button { Task { await service.setTaken(!row.taken, supplementId: row.supplementId, moment: row.moment) } } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            Circle().strokeBorder(Color.white.opacity(row.taken ? 1 : 0.75), lineWidth: 2)
                            if row.taken {
                                Circle().fill(Color.white)
                                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Color(hex: 0x1F5E45))
                            }
                        }
                        .frame(width: 30, height: 30)
                        Text(row.name).font(FATypography.sans(19, .medium, relativeTo: .title3)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    .frame(minHeight: 60)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(row.name)
                .accessibilityAddTraits(row.taken ? .isSelected : [])
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 22).padding(.vertical, 10)
        .background { OrbiSky(scene: .pills) }
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if !rows.isEmpty, !allTaken {
                TalkButton(title: String(localized: "orbi.pills.all", defaultValue: "I took them all"), theme: theme, main: true, action: takeAll)
            }
            TalkButton(title: String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"), theme: theme, main: allTaken) { router.openCheckin(listening: true) }
            TalkLink(title: allTaken || rows.isEmpty ? String(localized: "action.close", defaultValue: "Close") : String(localized: "track.notNow", defaultValue: "Not now"), theme: theme) { router.pop() }
            Text(String(localized: "talk.isAI", defaultValue: "Orbi is an AI.")).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
        }
        .padding(.horizontal, 20).padding(.bottom, 8)
    }

    private func takeAll() {
        let open = rows.filter { !$0.taken }
        Task { for row in open { await service.setTaken(true, supplementId: row.supplementId, moment: row.moment) } }
    }
}
