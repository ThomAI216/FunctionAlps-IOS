import SwiftUI

/// Settings → Devices → Apple Health & Apple Watch. The phone is the connection: Apple Health already
/// holds what the Watch (and any device that syncs into Health) recorded, so one permission sheet
/// covers them all. Direct vendor accounts (Oura, WHOOP, Withings, Garmin…) link below through their own
/// consent page; a device that is in neither list can be asked for (`DeviceRequestForm`).
struct WearablesView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var days: [WearableDay] = []
    @State private var connections: [WearableConnectionRow] = []
    @State private var member: Member?
    /// nil while the current Privacy Notice is being read; false = the approved notice predates wearable data.
    @State private var disclosed: Bool?
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var confirmDisconnect = false
    // Direct vendors
    @State private var vendorRows: [WearableVendorRow] = []
    private var availableVendors: Set<String> { Set(vendorRows.filter(\.isAvailable).map(\.key)) }
    @State private var accounts: [WearableVendorAccountRow] = []
    @State private var vendorDisclosed: Bool?
    @State private var busyVendor: String?
    @State private var vendorMessage: String?
    @State private var confirmVendorDisconnect: WearableVendor?

    private var service: WearableService { dependencies.wearables }

    var body: some View {
        FuelScene(
            title: String(localized: "wearables.apple.title", defaultValue: "Apple Health & Apple Watch"),
            look: .green,
            backLabel: String(localized: "settings.title", defaultValue: "Settings")
        ) {
            hero
        } sheet: {
            VStack(alignment: .leading, spacing: 0) {
                if service.isConnected { recent }
                whatWeRead
                others
                if service.isConnected {
                    Button { confirmDisconnect = true } label: {
                        Text(String(localized: "wearables.disconnect", defaultValue: "Disconnect"))
                            .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(ProfilePalette.red)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                }
            }
        }
        .task { await load() }
        .confirmationDialog(String(localized: "wearables.disconnect.confirm", defaultValue: "Stop syncing Apple Health?"), isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button(String(localized: "wearables.disconnect", defaultValue: "Disconnect"), role: .destructive) { Task { await service.disconnect() } }
            Button(String(localized: "common.cancel", defaultValue: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "wearables.disconnect.body", defaultValue: "This phone stops sending new readings. What was already synced stays in your record; to revoke Health access itself, use Settings → Health."))
        }
        .confirmationDialog(String(localized: "vendor.disconnect.confirm", defaultValue: "Unlink this account?"), isPresented: Binding(get: { confirmVendorDisconnect != nil }, set: { if !$0 { confirmVendorDisconnect = nil } }), titleVisibility: .visible) {
            Button(String(localized: "wearables.disconnect", defaultValue: "Disconnect"), role: .destructive) {
                if let v = confirmVendorDisconnect { Task { await disconnect(v, erase: false) } }
            }
            Button(String(localized: "vendor.disconnect.erase", defaultValue: "Disconnect and delete synced data"), role: .destructive) {
                if let v = confirmVendorDisconnect { Task { await disconnect(v, erase: true) } }
            }
            Button(String(localized: "common.cancel", defaultValue: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "vendor.disconnect.body", defaultValue: "We delete the access credential and stop pulling. Readings already in your record stay, under the retention rules of the Privacy Notice — or choose to delete them as well."))
        }
    }

    // MARK: Direct vendors

    private func connect(_ vendor: WearableVendor) async {
        guard busyVendor == nil else { return }
        busyVendor = vendor.key
        vendorMessage = nil
        do {
            switch try await service.connectVendor(vendor.key) {
            case .ok:
                await load()
            case .failed(_, let reason):
                if reason != "denied" { vendorMessage = VendorCallback.message(for: reason) }
            }
        } catch let error as AppError {
            vendorMessage = error.userMessage
        } catch {
            vendorMessage = VendorCallback.message(for: "unknown")
        }
        busyVendor = nil
    }

    private func syncVendors() async {
        guard busyVendor == nil else { return }
        busyVendor = "*"
        await service.syncVendorsNow()
        await load()
        busyVendor = nil
    }

    private func disconnect(_ vendor: WearableVendor, erase: Bool) async {
        busyVendor = vendor.key
        do { try await service.disconnectVendor(vendor.key, erase: erase); await load() }
        catch let error as AppError { vendorMessage = error.userMessage }
        catch { vendorMessage = VendorCallback.message(for: "unknown") }
        busyVendor = nil
    }

    // MARK: Hero

    /// The connection with Apple Health: its state, the one action, and anything that went wrong.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(statusLine)
                .font(FATypography.sans(16, .medium, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
            Text(String(localized: "wearables.intro", defaultValue: "Connect a wearable to bring your steps, sleep, heart rate and recovery into FunctionAlps automatically."))
                .font(FATypography.sans(15, relativeTo: .body))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.trailing, 40)
            if !WearableService.isAvailable {
                heroNote(String(localized: "wearables.unavailable", defaultValue: "Apple Health isn't available on this device."))
            } else if service.isConnected {
                FuelButton(title: service.state == .syncing ? String(localized: "wearables.syncing", defaultValue: "Syncing…") : String(localized: "wearables.syncNow", defaultValue: "Sync now"), onDeep: true) {
                    Task { await service.sync(); await load() }
                }
                .disabled(service.state == .syncing)
                .frame(maxWidth: 200)
                .padding(.top, 40)
            } else {
                heroNote(String(localized: "wearables.apple.body", defaultValue: "Your Apple Watch already writes into Apple Health on this iPhone. Allow FunctionAlps to read it and your nights, steps and heart data arrive on their own, including while the app is closed."))
                if disclosed == true {
                    FuelButton(title: busy ? String(localized: "wearables.connecting", defaultValue: "Opening Apple Health…") : String(localized: "wearables.connect", defaultValue: "Connect Apple Health"), onDeep: true) {
                        Task { await connect() }
                    }
                    .disabled(busy)
                    .padding(.top, 20)
                } else if disclosed == false {
                    // Disclosure follows the code: no data leaves the phone under a notice that does not describe it.
                    heroNote(String(localized: "wearables.gated", defaultValue: "Connecting opens as soon as the updated Privacy Notice, which describes this data, is published. Nothing is read until then."))
                }
            }
            if case .failed(let message) = service.state { heroError(message) }
            if let errorMessage { heroError(errorMessage) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottomTrailing) {
            FineArt(.heart).frame(width: 236, height: 236).offset(x: 24, y: 10).allowsHitTesting(false)
        }
    }

    private func heroNote(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 14)
    }

    private func heroError(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.circle")
            .font(FATypography.sans(15, .semibold, relativeTo: .body))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Color.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.top, 12)
    }

    private var statusLine: String {
        guard service.isConnected else { return String(localized: "wearables.notConnected", defaultValue: "Not connected") }
        if let at = service.lastSyncAt {
            return String(localized: "wearables.lastSync", defaultValue: "Connected · synced \(at.formatted(.relative(presentation: .named)))")
        }
        return String(localized: "wearables.connected", defaultValue: "Connected")
    }

    // MARK: Recent days

    private var recent: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "wearables.recent", defaultValue: "Last 14 days"))
            if days.isEmpty {
                Text(String(localized: "wearables.recent.empty", defaultValue: "Nothing has landed yet. After the first sync your nights and days appear here."))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            } else {
                WearableRecentDays(days: Array(days.suffix(14)))
            }
        }
        .padding(.bottom, 30)
    }

    // MARK: What is read

    private var whatWeRead: some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelDisclosure(title: String(localized: "wearables.reads", defaultValue: "What we read")) {
                VStack(alignment: .leading, spacing: 10) {
                    readRow(String(localized: "wearables.read.activity", defaultValue: "Steps, distance, active energy, exercise minutes and workouts"))
                    readRow(String(localized: "wearables.read.sleep", defaultValue: "Sleep: in bed, asleep, deep, REM, awake and interruptions"))
                    readRow(String(localized: "wearables.read.heart", defaultValue: "Heart rate, resting heart rate, heart-rate variability (SDNN)"))
                    readRow(String(localized: "wearables.read.breath", defaultValue: "Breathing rate, blood oxygen, VO₂ max and weight"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(String(localized: "wearables.read.note", defaultValue: "Read-only. Nothing is written back to Health, and you can turn any type off in Settings → Health → Data Access & Devices → FunctionAlps."))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readRow(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Other devices

    private var others: some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelHeading(String(localized: "wearables.others", defaultValue: "Other devices"))
                .padding(.top, 34)
            if let vendorMessage {
                Text(vendorMessage).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(ProfilePalette.red)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            if vendorDisclosed == false {
                Text(String(localized: "vendor.gated", defaultValue: "Linking a wearable account opens with the next update of the Privacy Notice, which describes this data. Apple Health above works today."))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            }
            ForEach(WearableVendor.catalogue(rows: vendorRows)) { vendor in
                VendorRow(
                    vendor: vendor,
                    account: accounts.first { $0.vendor == vendor.key },
                    available: availableVendors.contains(vendor.key) && vendorDisclosed == true,
                    busy: busyVendor == vendor.key,
                    onConnect: { Task { await connect(vendor) } },
                    onSync: { Task { await syncVendors() } },
                    onDisconnect: { confirmVendorDisconnect = vendor }
                )
            }
            Text(String(localized: "vendor.footnote", defaultValue: "Devices without a public service (Eight Sleep, RingConn, Renpho, Zepp…) still arrive through Apple Health when their app writes to it."))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true).padding(.vertical, 12)
            DeviceRequestForm()
        }
    }

    // MARK: Actions

    private func connect() async {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        do {
            try await service.connect()
            await load()
        } catch {
            errorMessage = String(localized: "wearables.connectFailed", defaultValue: "Apple Health couldn't be opened. Check Settings → Health → Data Access & Devices and try again.")
        }
        busy = false
    }

    private func load() async {
        if member == nil { member = try? await dependencies.members.currentMember() }
        guard let member else { return }
        async let recent = service.recentDays(patientId: member.patientId)
        async let links = service.connections(patientId: member.patientId)
        async let accs = service.vendorAccounts(patientId: member.patientId)
        async let notice = dependencies.account.legalDocument(key: "privacy_policy")
        days = await recent
        connections = await links
        accounts = await accs
        let version = (try? await notice)?.version
        disclosed = service.isConnected || WearableDisclosure.isDisclosed(noticeVersion: version)
        vendorDisclosed = WearableDisclosure.isVendorDisclosed(noticeVersion: version)
        vendorRows = await service.vendorRows()
    }
}
