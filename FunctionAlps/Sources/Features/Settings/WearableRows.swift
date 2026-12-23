import SwiftUI

// The rows of the Apple Health page: the last fortnight drawn as bars, the other vendors, and the request for a device.

/// Sleep, resting heart rate, HRV and steps as one bar a day (a day without a reading stays empty), with the
/// latest value; the exact figures of every day open under them.
struct WearableRecentDays: View {
    /// Oldest first, at most fourteen.
    let days: [WearableDay]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            series(String(localized: "wearables.col.sleep", defaultValue: "Sleep"), values: days.map { $0.sleepHours }, tint: Color(hex: 0x7A4BC8)) {
                String(format: "%.1f h", $0)
            }
            series(String(localized: "wearables.col.rhr", defaultValue: "RHR"), values: days.map { day in day.restingHr.map { Double($0) } }, tint: Color(hex: 0xC0392F)) {
                "\(Int($0)) bpm"
            }
            series(String(localized: "wearables.col.hrv", defaultValue: "HRV"), values: days.map { $0.hrvMs }, tint: Color(hex: 0x1D6486)) {
                "\(Int($0.rounded())) ms"
            }
            series(String(localized: "wearables.col.steps", defaultValue: "Steps"), values: days.map { day in day.steps.map { Double($0) } }, tint: Color(hex: 0xB87A10)) {
                Int($0).formatted()
            }
            FuelDisclosure(title: String(localized: "wearables.byDay", defaultValue: "Day by day")) {
                table
            }
            .padding(.top, 14)
        }
    }

    private func series(_ name: String, values: [Double?], tint: Color, text: (Double) -> String) -> some View {
        let latest: String = values.compactMap { $0 }.last.map(text) ?? "·"
        let top: Double = max(values.compactMap { $0 }.max() ?? 1, 0.001)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Text(latest).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            .frame(width: 104, alignment: .leading)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, value in
                    let height: CGFloat = value.map { max(4, CGFloat($0 / top) * 46) } ?? 0
                    Capsule().fill(tint.opacity(0.45 + 0.55 * Double(i) / 13))
                        .frame(width: 8, height: height)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 46, alignment: .bottom)
            .accessibilityHidden(true)
        }
        .profileRowLine()
        .accessibilityElement(children: .combine)
    }

    private var table: some View {
        VStack(spacing: 0) {
            HStack {
                Text(String(localized: "wearables.col.day", defaultValue: "Day")).frame(width: 52, alignment: .leading)
                Spacer()
                Text(String(localized: "wearables.col.sleep", defaultValue: "Sleep")).frame(width: 52, alignment: .trailing)
                Text(String(localized: "wearables.col.rhr", defaultValue: "RHR")).frame(width: 46, alignment: .trailing)
                Text(String(localized: "wearables.col.hrv", defaultValue: "HRV")).frame(width: 46, alignment: .trailing)
                Text(String(localized: "wearables.col.steps", defaultValue: "Steps")).frame(width: 56, alignment: .trailing)
            }
            .font(FATypography.sans(12, .semibold, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.bottom, 6)
            ForEach(days.reversed()) { d in
                HStack {
                    Text(String(d.date.suffix(5).replacingOccurrences(of: "-", with: "."))).frame(width: 52, alignment: .leading).foregroundStyle(HomeTheme.day.muted)
                    Spacer()
                    Text(d.sleepHours.map { String(format: "%.1f h", $0) } ?? "·").frame(width: 52, alignment: .trailing)
                    Text(d.restingHr.map { "\($0)" } ?? "·").frame(width: 46, alignment: .trailing)
                    Text(d.hrvMs.map { "\(Int($0.rounded()))" } ?? "·").frame(width: 46, alignment: .trailing)
                    Text(d.steps.map { $0.formatted() } ?? "·").frame(width: 56, alignment: .trailing)
                }
                .font(FATypography.sans(14, .medium, relativeTo: .caption)).foregroundStyle(HomeTheme.day.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { PlanRule() }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// One direct vendor: name, status (the nine server states collapsed), what it adds,
/// Connect / Reconnect / Sync now / Disconnect.
struct VendorRow: View {
    let vendor: WearableVendor
    let account: WearableVendorAccountRow?
    let available: Bool
    let busy: Bool
    let onConnect: () -> Void
    let onSync: () -> Void
    let onDisconnect: () -> Void

    private var presentation: WearableVendorAccountRow.Presentation { account?.presentation ?? .off }
    private var isLive: Bool { account?.isLive == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(vendor.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(statusLine).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(statusColor)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if presentation == .off, available {
                    link(String(localized: "vendor.connect", defaultValue: "Connect"), action: onConnect)
                } else if presentation == .reconnect {
                    link(String(localized: "vendor.reconnect", defaultValue: "Reconnect"), action: onConnect)
                } else if presentation == .off, account == nil {
                    // Not open to members yet: a quiet word where Connect will appear once the vendor is `available`.
                    Text(String(localized: "vendor.tag.inDevelopment", defaultValue: "In development"))
                        .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            if !vendor.adds.isEmpty {
                Text(String(localized: "vendor.adds", defaultValue: "Adds: \(vendor.adds)")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !vendor.viaAppleHealth.isEmpty {
                Text(String(localized: "vendor.viaHealth", defaultValue: "Already via Apple Health: \(vendor.viaAppleHealth)")).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isLive || presentation == .reconnect {
                HStack(spacing: 20) {
                    if isLive {
                        link(String(localized: "wearables.syncNow", defaultValue: "Sync now"), action: onSync)
                    }
                    link(String(localized: "wearables.disconnect", defaultValue: "Disconnect"), tint: ProfilePalette.red, spins: false, action: onDisconnect)
                }
            }
        }
        .profileRowLine()
    }

    private func link(_ title: String, tint: Color = HomeTheme.day.green, spins: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if busy && spins { ProgressView().tint(tint).scaleEffect(0.7) }
                Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
            }
            .foregroundStyle(tint)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    private var statusColor: Color {
        switch presentation {
        case .live, .syncing: HomeTheme.day.green
        case .degraded, .reconnect: ProfilePalette.red
        case .off: HomeTheme.day.muted
        }
    }

    private var statusLine: String {
        switch presentation {
        case .syncing:
            return String(localized: "vendor.status.syncing", defaultValue: "Connected · syncing…")
        case .degraded:
            return String(localized: "vendor.status.degraded", defaultValue: "Connected · the last sync had trouble, retrying")
        case .reconnect:
            return String(localized: "vendor.status.reconnect", defaultValue: "Needs reconnecting — the access expired or was revoked")
        case .live:
            if let at = account?.lastSuccessfulSyncAt {
                return String(localized: "vendor.status.lastSync", defaultValue: "Connected · synced \(at.formatted(.relative(presentation: .named)))")
            }
            if let at = account?.connectedAt {
                return String(localized: "vendor.connectedSince", defaultValue: "Connected · since \(at.formatted(date: .abbreviated, time: .omitted))")
            }
            return String(localized: "wearables.connected", defaultValue: "Connected")
        case .off:
            if account?.status == "disconnected" {
                return String(localized: "vendor.status.disconnected", defaultValue: "Disconnected")
            }
            return available ? String(localized: "vendor.available", defaultValue: "Account link available") : String(localized: "vendor.soon", defaultValue: "In development")
        }
    }
}

/// "Don't see your device?" — a member names the device they use; it reaches the practice on the product feedback
/// channel (`member-feedback`, prefixed "Device request:"), which is how the next direct integration gets chosen.
/// The first line of the body says what already works without asking: any device whose app writes to Apple Health.
struct DeviceRequestForm: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var device = ""
    @State private var busy = false
    @State private var sent = false
    @State private var errorMessage: String?

    static let maxLength = 80
    private var trimmed: String { String(device.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxLength)) }

    var body: some View {
        FuelDisclosure(title: String(localized: "vendor.request.title", defaultValue: "Don't see your device?")) {
            VStack(alignment: .leading, spacing: 12) {
                Text(String(localized: "vendor.request.body", defaultValue: "If its app writes to Apple Health, connect Apple Health above and its data comes in with it. Otherwise tell us which device you use: the practice adds the ones members ask for most."))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if sent {
                    Label(String(localized: "vendor.request.thanks", defaultValue: "Thank you. The practice has your request."), systemImage: "checkmark")
                        .font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                } else {
                    TextField(String(localized: "vendor.request.placeholder", defaultValue: "Brand and model"), text: $device)
                        .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.send)
                        .onSubmit { Task { await submit() } }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                        .background(Color.white.opacity(0.85), in: Capsule())
                        .overlay { Capsule().strokeBorder(HomeTheme.day.green.opacity(trimmed.isEmpty ? 0.15 : 0.6), lineWidth: 1) }
                        .accessibilityLabel(String(localized: "vendor.request.field", defaultValue: "Your device's brand and model"))
                    if let errorMessage {
                        Text(errorMessage).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(ProfilePalette.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    FuelButton(title: busy ? String(localized: "feedback.sending", defaultValue: "Sending...") : String(localized: "vendor.request.send", defaultValue: "Ask for this device"), busy: busy) {
                        Task { await submit() }
                    }
                    .disabled(trimmed.isEmpty || busy)
                    .opacity(trimmed.isEmpty ? 0.45 : 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func submit() async {
        guard !busy, !trimmed.isEmpty else { return }
        busy = true
        errorMessage = nil
        do {
            try await dependencies.account.sendFeedback("Device request: \(trimmed)")
            sent = true
            device = ""
        } catch {
            errorMessage = String(localized: "feedback.failed", defaultValue: "That did not send. Please try again.")
        }
        busy = false
    }
}
