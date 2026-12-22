import SwiftUI

/// The body data the targets are built on: one summary row that opens into the fields.
struct TargetsAboutPane: View {
    let model: NutritionTargetsModel
    @State private var wheel: WheelField?
    @State private var activityOpen = false

    private enum WheelField: String, Identifiable { case age, height, weight, bodyFat; var id: String { rawValue } }

    private var sexLabel: String { model.sex == .male ? String(localized: "sex.male", defaultValue: "Male") : String(localized: "sex.female", defaultValue: "Female") }
    private var activityLabel: String { (model.activity ?? .moderatelyActive).title }
    private var ageText: String { String(localized: "targets.value.years", defaultValue: "\(model.ageValue) years") }
    private var heightText: String { "\(Int(model.heightValue)) cm" }
    private var weightText: String { "\(NutrientFormat.amount(model.weightValue)) kg" }
    private var bodyFatText: String {
        guard let bodyFat = model.bodyFat else { return String(localized: "targets.value.notSet", defaultValue: "Not set") }
        return "\(NutrientFormat.amount(bodyFat))%"
    }
    private var summary: String { [sexLabel, ageText, heightText, weightText, activityLabel].joined(separator: " · ") }

    var body: some View {
        FuelDisclosure(title: String(localized: "targets.about", defaultValue: "About you"), subtitle: summary) {
            fields
        }
        .padding(.vertical, -8)
        .fuelPane()
        .sheet(item: $wheel) { field in
            wheelSheet(field)
        }
        .sheet(isPresented: $activityOpen) {
            ActivityPickerSheet(selected: model.activity ?? .moderatelyActive) { level in
                model.activity = level; model.touch(); activityOpen = false
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var fields: some View {
        VStack(spacing: 0) {
            PaneDivider()
            row(String(localized: "targets.field.sex", defaultValue: "Sex"), value: sexLabel, edit: nil)
            PaneDivider()
            row(String(localized: "targets.field.age", defaultValue: "Age"), value: ageText) { wheel = .age }
            PaneDivider()
            row(String(localized: "targets.field.height", defaultValue: "Height"), value: heightText) { wheel = .height }
            PaneDivider()
            row(String(localized: "targets.field.weight", defaultValue: "Weight"), value: weightText) { wheel = .weight }
            PaneDivider()
            row(String(localized: "targets.field.bodyFat", defaultValue: "Body Fat"), value: bodyFatText) { wheel = .bodyFat }
            PaneDivider()
            row(String(localized: "targets.field.activity", defaultValue: "Activity Level"), value: activityLabel) { activityOpen = true }
            Text((model.activity ?? .moderatelyActive).body)
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func row(_ label: String, value: String, edit: (() -> Void)?) -> some View {
        if let edit {
            Button(action: edit) {
                rowBody(label, value: value, symbol: "chevron.right")
            }
            .buttonStyle(.plain)
        } else {
            rowBody(label, value: value, symbol: "lock.fill")
                .accessibilityElement(children: .combine)
        }
    }

    private func rowBody(_ label: String, value: String, symbol: String) -> some View {
        let locked = symbol == "lock.fill"
        return HStack(spacing: 8) {
            Text(label).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
            Spacer(minLength: 8)
            Text(value).font(FATypography.sans(15, .semibold, relativeTo: .body))
                .foregroundStyle(locked ? HomeTheme.day.muted : HomeTheme.day.green)
                .multilineTextAlignment(.trailing)
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                .frame(width: 14)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func wheelSheet(_ field: WheelField) -> some View {
        switch field {
        case .age:
            WheelPickerSheet(title: String(localized: "targets.field.age", defaultValue: "Age"), value: Double(model.ageValue), range: 10...100, step: 1, unit: String(localized: "targets.unit.years", defaultValue: "years"), onConfirm: { v in model.age = Int(v); model.touch() })
        case .height:
            WheelPickerSheet(title: String(localized: "targets.field.height", defaultValue: "Height"), value: model.heightValue, range: 100...220, step: 1, unit: "cm", onConfirm: { v in model.heightCm = v; model.touch() })
        case .weight:
            WheelPickerSheet(title: String(localized: "targets.field.weight", defaultValue: "Weight"), value: model.weightValue, range: 30...200, step: 0.5, unit: "kg", onConfirm: { v in model.weightKg = v; model.touch() })
        case .bodyFat:
            WheelPickerSheet(title: String(localized: "targets.field.bodyFatFull", defaultValue: "Body Fat %"), value: model.bodyFat ?? 18, range: 5...55, step: 0.5, unit: "%", onConfirm: { v in model.bodyFat = v; model.touch() })
        }
    }
}
