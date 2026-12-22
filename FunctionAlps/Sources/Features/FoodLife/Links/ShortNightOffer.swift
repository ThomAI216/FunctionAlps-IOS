import SwiftUI

/// After the morning check-in, once: does today's food follow the short night? Nothing changes without the tap, and the
/// amounts never do. Draws nothing unless `ShortNight.asks` says so.
struct ShortNightOffer: View {
    let theme: HomeTheme
    let hour: Int
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var saved = false
    @State private var day: FoodDay?
    @State private var busy = false
    @State private var done = false
    @State private var error: String?

    private var asks: Bool {
        ShortNight.asks(focus: dependencies.focus.focus, saved: saved, day: day, answered: dependencies.foodLife.shortNightAnswered, hour: hour)
    }

    var body: some View {
        // The stack stays, so the read below runs while there is nothing to draw.
        VStack(alignment: .leading, spacing: 10) {
            if done { changed } else if asks || busy { question }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // Nothing to say takes no room: the page's own spacing (14) is given back.
        .padding(.top, done || asks || busy ? 0 : -14)
        .task(id: ShortNight.isRead(dependencies.focus.focus)) { await load() }
        .sensoryFeedback(.success, trigger: done)
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "lifeSleep.different", defaultValue: "Slept badly?")).font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text(String(localized: "after.shortNight.body", defaultValue: "Today's food can follow a short night. Your amounts stay the same, only the last coffee comes earlier."))
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if let error { Text(error).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(FAColor.danger) }
            FuelFlow {
                word(String(localized: "after.shortNight.yes", defaultValue: "Adapt today"), color: theme.green, action: adapt)
                word(String(localized: "after.shortNight.no", defaultValue: "Not today"), color: theme.muted) { answer() }
            }
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
    }

    private var changed: some View {
        Button { router.push(.foodLife(.different)) } label: {
            HStack(spacing: 10) {
                Text(String(localized: "after.shortNight.done", defaultValue: "Today's food follows your short night. Your amounts stay the same."))
                    .font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(theme.ink)
            .padding(.horizontal, 4)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func word(_ title: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(color)
                .frame(minHeight: 44).padding(.trailing, 16).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Reading and answering

    /// Quiet when anything is missing: the question then stays away.
    private func load() async {
        guard ShortNight.isRead(dependencies.focus.focus), day == nil else { return }
        let foodLife = dependencies.foodLife
        guard let read = try? await foodLife.loadLife(), read.saved, let today = try? await foodLife.loadDays(count: 1).first else { return }
        saved = true
        day = today
    }

    private func answer() {
        guard let day else { return }
        dependencies.foodLife.answerShortNight(day: day.date)
    }

    private func adapt() {
        guard let day, !busy else { return }
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do {
                try await dependencies.foodLife.sleptBadly(day: day.date)
                done = true
            } catch {
                let app = error as? AppError ?? AppError.unknown(detail: String(describing: error))
                if case .unauthorized = app { await dependencies.auth.handleUnauthorized() }
                self.error = app.userMessage
            }
        }
    }
}
