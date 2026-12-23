import SwiftUI

/// One workout as a large dark-green card, the body lit where it works: Home's workout card, for the library.
struct WorkoutBigCard: View {
    let item: WorkoutLibraryItem
    /// The small orange line over the title.
    let lead: String
    var height: CGFloat = 250
    /// Turns a whole-body figure round, so neighbouring cards do not look the same.
    var turned = false
    let onOpen: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if !lead.isEmpty {
                        LibraryPill(text: lead)
                        Spacer(minLength: 16)
                    }
                    Text(WorkoutShelf.title(item.title))
                        .font(FATypography.display(29, relativeTo: .title)).foregroundStyle(Color.white)
                        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 230, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(WorkoutShelf.detail(item))
                        .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.9))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.system(size: 17)).foregroundStyle(WorkoutHero.ground)
                    .frame(width: 50, height: 50).background(Color.white, in: Circle()).accessibilityHidden(true)
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
            .background { WorkoutBackdrop(light: WorkoutShelf.light(item), card: true, turned: turned) }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// The first card of the library, on the page and in the Library tab: what the practice planned next, else a place to start.
struct WorkoutLeadCard: View {
    let lead: WorkoutShelf.Lead
    /// In the Library tab: on the cover of movement, as its other cards.
    var onCover = false
    @Environment(AppRouter.self) private var router

    var body: some View {
        if onCover {
            LibraryWorkoutCover(title: WorkoutShelf.title(lead.item.title), line: WorkoutShelf.detail(lead.item),
                                planned: lead.entry == nil ? nil : line, onOpen: start)
        } else {
            WorkoutBigCard(item: lead.item, lead: line, height: 210, onOpen: start)
        }
    }

    private func start() {
        // Only today's entry travels along: finishing the workout ticks it off the calendar.
        if lead.isToday, let entry = lead.entry {
            router.libraryPath.append(.trainingEntry(sessionId: entry.sessionId.lowercased(), entryId: entry.id.lowercased()))
        } else {
            router.libraryPath.append(.training(lead.item.id.lowercased()))
        }
    }

    private var line: String {
        guard let entry = lead.entry else { return lead.item.focus.map(TrainingLogic.focusTitle).joined(separator: ", ") }
        guard lead.isToday else { return String(localized: "training.library.chosen", defaultValue: "Chosen for you") }
        if let time = ScheduleLogic.timeText(entry) {
            return String(localized: "training.planned.todayAt", defaultValue: "Planned for today, \(time)")
        }
        return String(localized: "training.planned.today", defaultValue: "Planned for today")
    }
}
