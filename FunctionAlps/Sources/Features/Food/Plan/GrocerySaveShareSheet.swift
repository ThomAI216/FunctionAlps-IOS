import SwiftUI
import UIKit

/// What the share sheet hands over.
private struct ShareItems: Identifiable {
    let id = UUID()
    let items: [Any]
}

/// "Save or share your list": Still to buy / Whole list, then the iPhone share sheet as text (Notes, Reminders,
/// Messages, Mail), a PDF with tick boxes, or a plain copy. No Reminders permission: the share sheet needs none.
struct GrocerySaveShareSheet: View {
    let list: GroceryList
    let onDone: () -> Void

    @State private var scope: GroceryShareScope = .stillToBuy
    @State private var shareItems: ShareItems?
    @State private var copied = false
    @State private var pdfFailed = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(String(localized: "grocery.save.title", defaultValue: "Save or share your list"))
                        .font(FATypography.sans(22, .semibold, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(action: onDone) {
                        Text(String(localized: "action.done", defaultValue: "Done"))
                            .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                FASegmentedControl(options: GroceryShareScope.allCases, selection: scope, title: label) { scope = $0 }
                preview
                actions
                if pdfFailed {
                    PlanWarning(text: String(localized: "grocery.save.pdf.failed", defaultValue: "Couldn't create the PDF. Try again."))
                }
                Text(String(localized: "grocery.save.note", defaultValue: "A shared copy is a snapshot. Ticks you make in Notes or Reminders stay there, and a later swap in your plan changes the list here, not the copy."))
                    .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
            }
            .padding(20)
        }
        .fuelSheet()
        .onChange(of: scope) { _, _ in copied = false }
        .sheet(item: $shareItems) { ShareSheet(items: $0.items).presentationDetents([.medium, .large]) }
    }

    private var actions: some View {
        VStack(spacing: 0) {
            action(title: String(localized: "grocery.save.text", defaultValue: "Share as text"),
                   detail: String(localized: "grocery.save.text.detail", defaultValue: "Opens the iPhone share sheet. Pick Notes to keep it as a note, or Reminders, Messages or Mail."),
                   icon: "square.and.arrow.up") { shareItems = ShareItems(items: [textValue]) }
            PlanHairline()
            action(title: String(localized: "grocery.save.pdf", defaultValue: "Save as PDF"),
                   detail: String(localized: "grocery.save.pdf.detail", defaultValue: "Grouped by aisle, with tick boxes. Keep it in Files or print it."),
                   icon: "doc.richtext") { sharePDF() }
            PlanHairline()
            action(title: copied ? String(localized: "grocery.save.copied", defaultValue: "Copied") : String(localized: "grocery.save.copy", defaultValue: "Copy"),
                   detail: String(localized: "grocery.save.copy.detail", defaultValue: "The list as plain text, ready to paste anywhere."),
                   icon: "doc.on.doc") {
                UIPasteboard.general.string = textValue
                copied = true
            }
        }
        .fuelPane(padding: 16)
    }

    private func label(_ s: GroceryShareScope) -> String {
        let count = GroceryLogic.lineCount(list, scope: s)
        switch s {
        case .stillToBuy: return String(localized: "grocery.scope.left", defaultValue: "Still to buy · \(count)")
        case .whole: return String(localized: "grocery.scope.whole", defaultValue: "Whole list · \(count)")
        }
    }

    private var title: String {
        let base = String(localized: "grocery.share.title", defaultValue: "Groceries")
        if let period = GroceryLogic.periodLabel(start: list.periodStart, end: list.periodEnd) { return "\(base) · \(period)" }
        return base
    }

    private var textValue: String { GroceryLogic.text(list, scope: scope, title: title) }

    private var preview: some View {
        let sections = GroceryLogic.sections(list, scope: scope)
        return VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "grocery.save.preview", defaultValue: "What gets shared"))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            Text(title).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
            if sections.isEmpty {
                Text(String(localized: "grocery.save.nothing", defaultValue: "Nothing left to buy.")).font(FATypography.callout).foregroundStyle(HomeTheme.day.muted)
            }
            ForEach(Array(sections.prefix(2).enumerated()), id: \.offset) { _, section in
                previewSection(section)
            }
            if sections.count > 2 {
                Text(String(localized: "grocery.save.more", defaultValue: "… and the other aisles, in shop order")).font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .fuelPane()
    }

    private func previewSection(_ section: GroceryShareSection) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(section.title).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
            ForEach(Array(section.lines.prefix(4).enumerated()), id: \.offset) { _, line in
                Text(line).font(FATypography.callout).foregroundStyle(HomeTheme.day.ink)
            }
        }
    }

    private func action(title: String, detail: String, icon: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                    Text(detail).font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: icon).font(.system(size: 17, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(GroceryLogic.lineCount(list, scope: scope) == 0)
    }

    private func sharePDF() {
        let sections = GroceryLogic.sections(list, scope: scope)
        let subtitle = GroceryLogic.periodLabel(start: list.periodStart, end: list.periodEnd)
        let data = GroceryPDF.render(sections: sections, title: String(localized: "grocery.share.title", defaultValue: "Groceries"), subtitle: subtitle)
        do {
            let url = try GroceryPDF.writeTemporaryFile(data, name: "functionalps-groceries-\(list.periodStart ?? "list").pdf")
            pdfFailed = false
            shareItems = ShareItems(items: [url])
        } catch {
            pdfFailed = true
        }
    }
}
