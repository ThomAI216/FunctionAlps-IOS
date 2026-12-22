import SwiftUI

/// "Tell me what you ate": Orbi listens from the moment the sheet opens; the words land in a text area that can
/// be typed in; what was understood is listed under it, then "Analyse".
struct DescribeMealSheet: View {
    @Bindable var model: MealDictationModel
    /// Off for the screenshot scene, which must not start the microphone.
    var autoListen = true
    let onAnalyse: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool

    private var listening: Bool { model.dictation.listening }
    private var writing: Bool { model.dictation.transcribing }

    /// Smaller while typing, so the words stay above the keyboard.
    private var orbSize: CGFloat {
        if focused { return 96 }
        return listening ? 204 : 180
    }

    var body: some View {
        VStack(spacing: 0) {
            closeBar
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    orbi
                    heading
                    if listening { stopButton }
                    textArea
                    if let error = model.dictation.error ?? model.errorMessage {
                        Text(error)
                            .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    DictationResults(model: model, analyseTitle: String(localized: "food.describe.analyse", defaultValue: "Analyse with AI")) {
                        focused = false
                        onAnalyse()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fuelSheet()
        .animation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.2), value: orbSize)
        // Touching the text ends the recording; its words are written down and added to what is there.
        .onChange(of: focused) { _, on in
            guard on else { return }
            if listening { model.dictation.toggle() } else { model.dictation.cancel() }
        }
        .onChange(of: listening) { _, on in if on { focused = false } }
        .task {
            guard autoListen, !listening, !writing else { return }
            model.dictation.toggle()
        }
        // Closing is a cancel: nothing said since the last stop is sent. The words already written stay.
        .onDisappear { model.dictation.cancel() }
    }

    private var closeBar: some View {
        HStack {
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
                    .frame(width: 44, height: 44)
                    .background(HomeTheme.day.chip, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.close", defaultValue: "Close"))
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }

    private var orbi: some View {
        Button { model.dictation.toggle() } label: {
            FAOrbMark(size: orbSize)
                .background {
                    if listening {
                        Circle().fill(Color(hex: 0x3B774D, opacity: 0.22)).blur(radius: 24).padding(-14)
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(writing)
        .accessibilityLabel(listening
            ? String(localized: "note.voice.stop", defaultValue: "Stop and write it down")
            : String(localized: "food.voice.cta", defaultValue: "Describe by voice"))
    }

    private var line: String {
        if listening { return String(localized: "food.describe.listeningTitle", defaultValue: "I'm listening") }
        if writing { return String(localized: "food.voice.transcribing", defaultValue: "Writing it down…") }
        return String(localized: "food.describe.orbTitle", defaultValue: "Tell me what you ate today")
    }

    private var heading: some View {
        HStack(spacing: 10) {
            if writing { ProgressView().tint(HomeTheme.day.ink) }
            Text(line)
                .font(FATypography.sans(22, .semibold, relativeTo: .title2))
                .foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var stopButton: some View {
        Button { model.dictation.toggle() } label: {
            HStack(spacing: 8) {
                Image(systemName: "stop.fill").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "food.describe.stop", defaultValue: "Stop"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .body))
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 32)
            .frame(minHeight: 52)
            .background(HomeTheme.day.button, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var textArea: some View {
        TextField(
            String(localized: "food.describe.placeholder", defaultValue: "or type · e.g. grilled chicken, sweet potato, salad"),
            text: $model.description,
            axis: .vertical
        )
        .lineLimit(3...10)
        .font(FATypography.sans(16, relativeTo: .body))
        .foregroundStyle(HomeTheme.day.ink)
        .focused($focused)
        .onChange(of: model.description) { _, _ in model.typedChanged() }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .modifier(HomeGlass(theme: .day, radius: 24))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
