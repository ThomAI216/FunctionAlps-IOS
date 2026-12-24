import PhotosUI
import SwiftUI

/// "Photograph a supplement": the camera, the reading, "Is this it?", how they take it, added. The pages follow each other
/// on one route, so Back always leaves the scan.
struct SupplementScanView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: SupplementScanModel?

    var body: some View {
        ZStack {
            if let model {
                SupplementScanSteps(model: model).supplementPhotos(model)
            } else {
                HomeTheme.day.sheetTop.ignoresSafeArea()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model == nil else { return }
            let scan = SupplementScanModel(service: dependencies.supplements)
            scan.resumeKept()
            model = scan
        }
    }
}

enum SupplementLook {
    /// The one colour of every supplement page.
    static let ground: FuelGround.Look = .supplements
}

private struct SupplementScanSteps: View {
    let model: SupplementScanModel

    var body: some View {
        Group {
            switch model.step {
            case .start: SupplementScanStart(model: model)
            case .turnOver: SupplementScanTurnOver(model: model)
            case .reading, .searching: SupplementScanWaiting(searching: model.step == .searching)
            case .results: SupplementResults(model: model)
            case .hunting: SupplementHunting(model: model)
            case .notFound: SupplementNotFound(model: model)
            case .product: SupplementScanProduct(model: model)
            case .added: SupplementScanAdded(model: model)
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.3), value: model.step)
    }
}

// MARK: - Photos

/// Opens the camera or the photos for whichever page asks.
struct SupplementPhotoActions: Sendable {
    var camera: @MainActor @Sendable () -> Void = {}
    var library: @MainActor @Sendable () -> Void = {}
}

private struct SupplementPhotoKey: EnvironmentKey {
    static let defaultValue = SupplementPhotoActions()
}

extension EnvironmentValues {
    var supplementPhotos: SupplementPhotoActions {
        get { self[SupplementPhotoKey.self] }
        set { self[SupplementPhotoKey.self] = newValue }
    }
}

/// The camera and the photo picker. A photo goes to Vision on this phone and is let go: never uploaded, never saved.
private struct SupplementPhotoHost: ViewModifier {
    let model: SupplementScanModel
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var shot: UIImage?
    @State private var chosen: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .environment(\.supplementPhotos, SupplementPhotoActions(camera: { openCamera() }, library: { showsLibrary = true }))
            .fullScreenCover(isPresented: $showsCamera, onDismiss: { useShot() }) {
                CameraPicker(onImage: { shot = $0 }, onCancel: {}).ignoresSafeArea()
            }
            .photosPicker(isPresented: $showsLibrary, selection: $chosen, maxSelectionCount: 2, matching: .images)
            .onChange(of: chosen) { _, items in
                guard !items.isEmpty else { return }
                Task { await load(items) }
            }
            .task { await offerCamera() }
    }

    /// The member tapped "Photograph a supplement": the camera is what they expect. Once only, and where it may open.
    private func offerCamera() async {
        #if DEBUG
        if Showcase.isOn { return }
        #endif
        guard !model.cameraOffered else { return }
        model.cameraOffered = true
        guard model.step == .start, CameraAccess.current == .ready else { return }
        // The page finishes sliding in first: a cover raised during a push can be dropped.
        try? await Task.sleep(for: .milliseconds(550))
        guard !Task.isCancelled else { return }
        showsCamera = true
    }

    private func openCamera() {
        if CameraAccess.current == .ready { showsCamera = true } else { showsLibrary = true }
    }

    /// Only once the camera is gone, so the next page never fights its dismissal.
    private func useShot() {
        guard let image = shot else { return }
        shot = nil
        model.picked([image])
    }

    private func load(_ items: [PhotosPickerItem]) async {
        var images: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { images.append(image) }
        }
        chosen = []
        model.picked(images)
    }
}

extension View {
    func supplementPhotos(_ model: SupplementScanModel) -> some View { modifier(SupplementPhotoHost(model: model)) }
}
