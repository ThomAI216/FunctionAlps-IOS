import SwiftUI
import UIKit

/// The first page, under the camera: photograph it, choose a photo, or type its name.
struct SupplementScanStart: View {
    @Bindable var model: SupplementScanModel
    @Environment(\.supplementPhotos) private var photos

    var body: some View {
        FuelScene(title: String(localized: "supp.scan.title", defaultValue: "Your supplement"), look: SupplementLook.ground) {
            Text(String(localized: "supp.scan.start", defaultValue: "First the front, then the composition."))
                .font(FATypography.sans(16, relativeTo: .body))
            CapsuleInstrument().frame(height: 118).padding(.top, 14)
        } sheet: {
            SupplementScanNotice(model: model)
            VStack(spacing: 10) {
                FuelButton(title: String(localized: "supp.scan.front", defaultValue: "Photograph the front")) { photos.camera() }
                PlanPill(title: String(localized: "supp.scan.library", defaultValue: "Choose from my photos"), filled: false) { photos.library() }
            }
            KitchenNote(String(localized: "supp.scan.private", defaultValue: "The photo stays on your phone. Only the words and the barcode on it are sent, to find the product."))
            SupplementNameField(model: model, title: String(localized: "supp.scan.type", defaultValue: "Or type its name"))
        }
    }
}

/// The front is taken.
struct SupplementScanTurnOver: View {
    let model: SupplementScanModel
    @Environment(\.supplementPhotos) private var photos

    var body: some View {
        FuelScene(title: String(localized: "supp.scan.turn", defaultValue: "Turn it over"), look: SupplementLook.ground) {
            Text(String(localized: "supp.scan.turn.line", defaultValue: "The composition is usually on the back or on the side."))
                .font(FATypography.sans(16, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            CapsuleInstrument().frame(height: 118).padding(.top, 14)
        } sheet: {
            VStack(spacing: 10) {
                FuelButton(title: String(localized: "supp.scan.back", defaultValue: "Photograph the composition")) { photos.camera() }
                PlanPill(title: String(localized: "supp.scan.library", defaultValue: "Choose from my photos"), filled: false) { photos.library() }
                PlanPill(title: String(localized: "supp.scan.skip", defaultValue: "Skip"), filled: false) { model.skipBack() }
            }
        }
    }
}

/// Reading on the phone, then the search: two real steps, one calm drawing.
struct SupplementScanWaiting: View {
    let searching: Bool

    var body: some View {
        FuelScene(title: title, look: SupplementLook.ground) {
            CapsuleInstrument(searching: true).frame(height: 118).padding(.top, 14)
        } sheet: {
            VStack(alignment: .leading, spacing: 6) {
                row(String(localized: "supp.scan.step.read", defaultValue: "Reading the words, on your phone"), done: searching, active: !searching)
                row(String(localized: "supp.scan.step.search", defaultValue: "Looking for the product and its composition"), done: false, active: searching)
            }
        }
        .onChange(of: searching, initial: true) { UIAccessibility.post(notification: .announcement, argument: title) }
    }

    private var title: String {
        searching ? String(localized: "supp.scan.searching", defaultValue: "Searching") : String(localized: "supp.scan.reading", defaultValue: "Reading your label")
    }

    private func row(_ text: String, done: Bool, active: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                if done {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                } else {
                    Circle().fill(active ? HomeTheme.day.green : HomeTheme.day.muted.opacity(0.4)).frame(width: 7, height: 7)
                }
            }
            .frame(width: 18)
            .accessibilityHidden(true)
            Text(text).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(active ? HomeTheme.day.ink : HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? String(localized: "supp.scan.step.done", defaultValue: "Done") : "")
    }
}

/// Added: what happens now, and back to the list.
struct SupplementScanAdded: View {
    let model: SupplementScanModel
    @Environment(\.dismiss) private var dismiss
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        FuelScene(title: String(localized: "supp.added.title", defaultValue: "Added"), look: SupplementLook.ground) {
            Text(model.added?.name ?? "").font(FATypography.sans(18, .medium, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            CapsuleInstrument(ingredients: model.edit?.lines.count ?? 0).frame(height: 118).padding(.top, 14)
        } sheet: {
            VStack(alignment: .leading, spacing: 10) {
                KitchenNote(model.added?.linked == true
                    ? String(localized: "supp.added.linked", defaultValue: "Its composition is kept with your prescription. The dose and the reminders stay as your practitioner set them.")
                    : String(localized: "supp.added.line", defaultValue: "It is now with your supplements of the day. Your practitioner can see it."))
                if model.added?.completedLater == true {
                    KitchenNote(String(localized: "supp.added.later", defaultValue: "I go on looking for its composition. When I find it, it will be on its page."))
                }
                if remindersBlocked {
                    KitchenNote(String(localized: "supp.added.blocked", defaultValue: "Notifications are off on this phone, so there will be no reminder. You can turn them on in the phone's settings."))
                }
            }
            VStack(spacing: 10) {
                FuelButton(title: String(localized: "supp.added.done", defaultValue: "Back to my supplements")) { dismiss() }
                PlanPill(title: String(localized: "supp.added.again", defaultValue: "Photograph another one"), filled: false) { model.again() }
            }
        }
    }

    private var remindersBlocked: Bool { model.added?.reminds == true && dependencies.notifications.authorization == .denied }
}

// MARK: - Pieces

/// What went wrong, with the way to the consents when that is what is missing.
struct SupplementScanNotice: View {
    let model: SupplementScanModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let notice = model.notice {
            VStack(spacing: 10) {
                PlanNotice(message: notice) { model.notice = nil }
                if model.needsConsent {
                    PlanPill(title: String(localized: "consents.heading", defaultValue: "Your consents"), filled: false) { router.push(.consents) }
                }
            }
        }
    }
}

/// The name, typed: searched, or simply added when the search did not help.
struct SupplementNameField: View {
    @Bindable var model: SupplementScanModel
    let title: String
    @FocusState private var focused: Bool

    private var hasName: Bool { SupplementPageBlocks.trimmed(model.typedName) != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(title)
            SupplementTextField(label: String(localized: "supp.scan.type.placeholder", defaultValue: "Name and brand"), text: $model.typedName)
                .focused($focused)
                .submitLabel(.search)
                .onSubmit { model.searchTyped() }
            if hasName {
                FuelButton(title: String(localized: "supp.scan.search", defaultValue: "Search")) {
                    focused = false
                    model.searchTyped()
                }
                PlanPill(title: String(localized: "supp.scan.byName", defaultValue: "Add it without searching"), filled: false) {
                    focused = false
                    model.addByName()
                }
            }
        }
    }
}

struct SupplementTextField: View {
    let label: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    var body: some View {
        TextField(label, text: $text)
            .font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .keyboardType(keyboard)
            .padding(.horizontal, 20)
            .frame(minHeight: 56)
            .modifier(HomeGlass(theme: .day, radius: 28))
            .accessibilityLabel(label)
    }
}
