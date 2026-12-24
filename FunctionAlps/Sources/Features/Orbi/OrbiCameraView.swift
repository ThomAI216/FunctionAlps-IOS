import AVFoundation
import PhotosUI
import SwiftUI

/// What the camera was opened for.
struct OrbiAim: Equatable, Sendable {
    /// menu · meal · supplement · fridge · recipe, when it is known; nil = Orbi says what it is.
    var of: String?
    /// The card that asked for the photo.
    var ref: String?
}

/// The camera on Orbi's own page: what it sees, one shutter, and the photo library as the second way. Without the permission it says so, with the way
/// to Settings; the library always works.
struct OrbiCameraView: View {
    let aim: OrbiAim
    let onPhoto: (UIImage) -> Void
    let onClose: () -> Void
    @Environment(\.groundInk) private var inks

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var lens = OrbiLens()
    @State private var state: Stage = .opening
    @State private var shooting = false
    @State private var picked: PhotosPickerItem?
    @State private var failed = false
    @State private var closed = false

    private enum Stage { case opening, live, denied, none }

    var body: some View {
        VStack(spacing: 14) {
            bar
            finder
            Text(line).font(FATypography.sans(15.5, relativeTo: .callout)).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
            controls
        }
        .foregroundStyle(inks.ink)
        .padding(.horizontal, 10).padding(.bottom, 12)
        .task { await open() }
        .onDisappear { closed = true; lens.stop() }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings, or from another app.
            if phase == .active { Task { await open() } } else if phase == .background { lens.stop() }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            picked = nil
            Task { await load(item) }
        }
    }

    private var bar: some View {
        ZStack {
            Text(String(localized: "orbi.camera.title", defaultValue: "Show me")).font(FATypography.sans(14, relativeTo: .footnote))
            HStack {
                OrbiRound(symbol: "xmark", label: String(localized: "orbi.camera.close", defaultValue: "Close the camera"), action: onClose)
                Spacer()
            }
        }
        .padding(.horizontal, 6)
    }

    private var finder: some View {
        ZStack {
            Color.black.opacity(0.35)
            switch state {
            case .live: CameraPreview(session: lens.session, fills: true).accessibilityHidden(true)
            case .denied: denied.foregroundStyle(Color.white).stands(on: .food)
            case .none: FineArt(.cloud).frame(width: 140, height: 140)
            case .opening: ProgressView().tint(Color.white)
            }
            if state == .live { OrbiCorners(scanning: false).padding(34) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
    }

    private var denied: some View {
        VStack(spacing: 14) {
            Text(String(localized: "food.camera.off", defaultValue: "The camera is off for FunctionAlps. You can allow it in Settings."))
                .font(FATypography.sans(17, relativeTo: .body)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            FuelButton(title: String(localized: "track.reminders.settings", defaultValue: "Open Settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
        }
        .padding(28)
    }

    private var line: String {
        if failed { return String(localized: "orbi.camera.failed", defaultValue: "That photo didn't work. Try another one.") }
        return switch aim.of {
        case "menu": String(localized: "orbi.camera.menu", defaultValue: "The menu, flat, with some light.")
        case "meal": String(localized: "orbi.camera.meal", defaultValue: "Your plate, from above.")
        default: String(localized: "orbi.camera.any", defaultValue: "A meal, a menu, a supplement, your kitchen or a recipe.")
        }
    }

    private var controls: some View {
        HStack {
            PhotosPicker(selection: $picked, matching: .images) {
                Image(systemName: "photo.on.rectangle").font(.system(size: 21)).foregroundStyle(inks.ink)
                    .frame(width: 56, height: 56).background(Color.white.opacity(inks.onDark ? 0.12 : 0.5), in: Circle())
                    .overlay { Circle().strokeBorder(inks.ink.opacity(0.35), lineWidth: 1) }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "food.photo.library", defaultValue: "Choose from library"))
            Spacer()
            shutter
            Spacer()
            Color.clear.frame(width: 56, height: 56)
        }
        .padding(.horizontal, 22)
    }

    private var shutter: some View {
        Button { Task { await shoot() } } label: {
            ZStack {
                Circle().strokeBorder(inks.ink, lineWidth: 3).frame(width: 78, height: 78)
                Circle().fill(inks.onDark ? Color.white : HomeTheme.day.button).frame(width: 64, height: 64).scaleEffect(shooting ? 0.86 : 1)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(state != .live || shooting)
        .opacity(state == .live ? 1 : 0.4)
        .accessibilityLabel(String(localized: "orbi.photo.take", defaultValue: "Take a photo"))
    }

    // MARK: Doing

    private func open() async {
        #if DEBUG
        if Showcase.isOn { state = .none; return }
        #endif
        guard state != .live else {
            _ = await lens.start()
            return
        }
        switch CameraAccess.current {
        case .unavailable: state = .none
        case .denied: state = .denied
        case .ready:
            guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
            let ready = await lens.start()
            // Closed while it was opening.
            if closed { lens.stop(); return }
            state = ready ? .live : .none
        }
    }

    private func shoot() async {
        guard !shooting else { return }
        shooting = true
        failed = false
        let data = await lens.shoot()
        shooting = false
        if let image = data.flatMap(UIImage.init(data:)) { onPhoto(image) } else { failed = true }
    }

    private func load(_ item: PhotosPickerItem) async {
        failed = false
        if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { onPhoto(image) } else { failed = true }
    }
}

/// A round button without a ground, as on the pictures.
struct OrbiRound: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(\.groundInk) private var inks

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 18, weight: .medium)).foregroundStyle(inks.ink)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
