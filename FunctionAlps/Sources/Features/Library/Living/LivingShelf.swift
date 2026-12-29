import Observation
import SwiftUI

/// The bank as the shelf and its page read it.
@MainActor
@Observable
final class LivingShelfModel {
    private(set) var phase: Loadable<[LivingBankEntry]> = .loading
    private let service: LivingService

    init(service: LivingService) { self.service = service }

    var entries: [LivingBankEntry] { phase.value ?? [] }

    func load() async {
        if phase.value == nil { phase = .loading }
        do {
            let rows = try await service.bank()
            phase = rows.isEmpty ? .empty : .loaded(rows)
        } catch {
            guard !Task.isCancelled else { return }
            Log.data.error("living.bank: \(String(describing: error), privacy: .public)")
            phase = .failed(error as? AppError ?? .network(detail: error.localizedDescription))
        }
    }

    func thumb(_ entry: LivingBankEntry) -> URL? { service.thumbURL(entry) }
}

/// "Living scenes" on the Library home. Nothing at all while the bank cannot be read.
struct LivingShelfSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: LivingShelfModel?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Always there, so that the read starts.
            Color.clear.frame(height: 0)
            if let model, !model.entries.isEmpty {
                LibrarySectionHead(title: String(localized: "living.title", defaultValue: "Living scenes"), page: .library)
                LibraryCoverRow {
                    ForEach((1...3).flatMap { level in model.entries.filter { $0.shelfLevel == level } }) { entry in
                        LivingCard(entry: entry, thumb: model.thumb(entry), width: 220) { router.libraryPath.append(.living(entry.id)) }
                    }
                }
                Button { router.libraryPath.append(.livingShelf) } label: {
                    Text(String(localized: "living.all", defaultValue: "See all"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(LivingPage.library.ink)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 28)
            }
        }
        .task {
            let m = model ?? LivingShelfModel(service: dependencies.living)
            model = m
            if m.entries.isEmpty { await m.load() }
        }
    }
}

/// A drawing's card: its thumbnail and its title, on the paper.
struct LivingCard: View {
    let entry: LivingBankEntry
    let thumb: URL?
    var width: CGFloat?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 0) {
                LivingInk.paper
                    .aspectRatio(16 / 10, contentMode: .fit)
                    .overlay { CachedCoverImage(url: thumb, maxPixel: 700) }
                    .clipped()
                Text(entry.title.string)
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(LivingInk.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
            }
            .frame(width: width)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(LivingInk.line, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(entry.title.string)
    }
}

/// All the drawings, by level.
struct LivingShelfPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model: LivingShelfModel?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                LibraryBackButton(label: String(localized: "library.title", defaultValue: "Library")) { dismiss() }
                    .foregroundStyle(LivingInk.ink)
                Text(String(localized: "living.title", defaultValue: "Living scenes"))
                    .font(FATypography.display(34, relativeTo: .largeTitle)).foregroundStyle(LivingInk.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 12)
                state
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .background(LivingInk.paper.ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            let m = model ?? LivingShelfModel(service: dependencies.living)
            model = m
            await m.load()
        }
    }

    @ViewBuilder
    private var state: some View {
        switch model?.phase ?? .loading {
        case .loading:
            FALoadingState().frame(minHeight: 240)
        case .failed(let error):
            FAErrorState(title: String(localized: "living.shelf.error", defaultValue: "Couldn't load the living scenes"),
                         message: error.userMessage) { Task { await model?.load() } }
        case .empty:
            FAEmptyState(title: String(localized: "library.empty.title", defaultValue: "Nothing here yet"),
                         message: String(localized: "library.empty.message", defaultValue: "New reads appear here as they are published."))
        case .loaded(let entries):
            ForEach(1...3, id: \.self) { level in
                let some = entries.filter { $0.shelfLevel == level }
                if !some.isEmpty { section(level, some) }
            }
        }
    }

    private func section(_ level: Int, _ entries: [LivingBankEntry]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2)
        return VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: Self.name(level))
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(entries) { entry in
                    LivingCard(entry: entry, thumb: model?.thumb(entry)) { router.libraryPath.append(.living(entry.id)) }
                }
            }
        }
        .padding(.top, 20)
    }

    private static func name(_ level: Int) -> String {
        switch level {
        case 1: String(localized: "living.level.1", defaultValue: "Everyday life")
        case 2: String(localized: "living.level.2", defaultValue: "How it works")
        default: String(localized: "living.level.3", defaultValue: "Inside the body")
        }
    }
}
