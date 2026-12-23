import SwiftUI

/// The end of a check-in, a first one or one that was changed.
struct CheckinSavedView: View {
    let paint: CheckinPaint
    let onHome: () -> Void

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            FAOrbMark(size: 150, tone: paint.orb).accessibilityHidden(true)
            Text(String(localized: "checkin.saved.title", defaultValue: "Your check-in is saved."))
                .font(FATypography.display(35, relativeTo: .largeTitle)).foregroundStyle(paint.ink)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .modifier(CheckinHush(paint: paint))
            Spacer()
            TalkButton(title: String(localized: "checkin.saved.home", defaultValue: "Back to Home"), theme: paint.theme, main: true, action: onHome)
        }
        .padding(.horizontal, 24).padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sensoryFeedback(.success, trigger: true)
    }
}

/// The day is being read.
struct CheckinLoadingView: View {
    let paint: CheckinPaint

    var body: some View {
        VStack(spacing: FASpacing.md) {
            ProgressView().tint(paint.ink)
            Text(String(localized: "state.loading", defaultValue: "Loading…")).font(FATypography.callout).foregroundStyle(paint.ink)
        }
        .modifier(CheckinHush(paint: paint))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The day could not be read.
struct CheckinErrorView: View {
    let paint: CheckinPaint
    let retry: () -> Void

    var body: some View {
        VStack(spacing: FASpacing.md) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 32)).foregroundStyle(paint.ink).accessibilityHidden(true)
            Text(String(localized: "feel.error.title", defaultValue: "Couldn't open your check-in"))
                .font(FATypography.headline).foregroundStyle(paint.ink)
            Text(String(localized: "feel.error.message", defaultValue: "Check your connection and try again."))
                .font(FATypography.callout).foregroundStyle(paint.soft)
            TalkButton(title: String(localized: "action.retry", defaultValue: "Try again"), theme: paint.theme, main: true, action: retry)
                .frame(maxWidth: 220)
        }
        .multilineTextAlignment(.center)
        .padding(FASpacing.xl)
        .frame(maxWidth: .infinity)
        .modifier(CheckinPane(paint: paint, radius: 24))
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The member's own words for the care team: typed here, or said to Orbi. What they say also fills what is still open above.
struct CheckinNoteCard: View {
    let model: CheckinPageModel
    let paint: CheckinPaint

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "story.more.title", defaultValue: "Anything else about today?"))
                .font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(paint.ink)
            field
            if model.hasUnreadWords, !model.reading {
                Button { Task { await model.readNote() } } label: {
                    Text(String(localized: "story.fill", defaultValue: "Fill in the check-in from this")).font(FATypography.sans(14, .semibold, relativeTo: .callout)).foregroundStyle(paint.theme.green)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.vertical, 16)
        .modifier(CheckinPane(paint: paint, radius: 26))
        .id("showcase.note")
    }

    /// The system's own placeholder is too faint on glass.
    private var field: some View {
        let hint = String(localized: "checkin.note.orbi", defaultValue: "Type it here, or tap Orbi and say it")
        let words = Binding<String>(get: { model.sheet.note }, set: { next in model.edit { $0.note = next } })
        return TextField(hint, text: words, prompt: Text(hint).foregroundStyle(paint.soft), axis: .vertical)
            .lineLimit(1...10)
            .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(paint.ink)
            .tint(paint.ink)
            .frame(minHeight: 44)
    }
}
