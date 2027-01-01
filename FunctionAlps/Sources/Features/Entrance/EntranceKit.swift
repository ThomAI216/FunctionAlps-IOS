import SwiftUI

/// One page of the entrance or of the discovery: Orbi as he is woven so far, a few large words, and what to touch at the bottom.
struct EntrancePage<Middle: View, Foot: View>: View {
    let page: LivingPage
    var woven: Double
    var weavesAlone = false
    var large = false
    var onBack: (() -> Void)?
    @ViewBuilder let middle: Middle
    @ViewBuilder let foot: Foot
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 0) {
                    OrbiWeave(woven: woven, ink: { _ in orb }, onItsOwn: weavesAlone)
                        .frame(width: side(geo.size))
                        .padding(.top, large ? geo.size.height * 0.05 : 10)
                        .padding(.bottom, 14)
                    if large { Spacer(minLength: 0) }
                    VStack(alignment: .leading, spacing: 14) { middle }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !large { Spacer(minLength: 24) }
                    VStack(spacing: 6) { foot }.padding(.top, 20)
                }
                .padding(.horizontal, 24).padding(.bottom, 16)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(ink)
        .overlay(alignment: .topLeading) {
            if let onBack {
                Button(action: onBack) { Image(systemName: "chevron.left").font(.system(size: 20, weight: .medium)).frame(width: 48, height: 48).contentShape(Rectangle()) }
                    .buttonStyle(.plain).foregroundStyle(ink).padding(.leading, 10)
                    .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            }
        }
        .environment(\.livingPage, page)
        .environment(\.colorScheme, page.dark || large ? .dark : .light)
        .preferredColorScheme(page.dark || large ? .dark : .light)
    }

    private func side(_ size: CGSize) -> CGFloat {
        if typeSize.isAccessibilitySize { return 120 }
        return large ? min(size.width * 0.8, size.height * 0.4) : min(size.width * 0.56, size.height * 0.27)
    }

    /// Over the mountain everything is white.
    private var ink: Color { large ? .white : page.ink }
    private var orb: Color { page.dark || large ? .white : Color(hex: 0x1F4A3A) }
}

struct EntranceTitle: View {
    let text: String
    var line: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(FATypography.display(34, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
            if let line { Text(line).font(FATypography.sans(18, relativeTo: .body)).lineSpacing(4).opacity(0.94) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The quiet second way under the button.
struct EntranceLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(17, .medium, relativeTo: .body)).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Where the code is typed, before the account and after it.
struct EntranceCodeField: View {
    @Binding var code: String
    let refusal: String?
    let busy: Bool
    let onEnter: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EntranceTitle(text: String(localized: "entrance.code.title", defaultValue: "Your code."),
                          line: refusal ?? String(localized: "entrance.code.line", defaultValue: "It is in your invitation message."))
            TextField(String(localized: "entrance.code.field", defaultValue: "Your code"), text: $code)
                .font(FATypography.sans(24, .semibold, relativeTo: .title2)).multilineTextAlignment(.center)
                .textInputAutocapitalization(.characters).autocorrectionDisabled().submitLabel(.go)
                .focused($focused)
                .onSubmit(onEnter)
                .padding(.horizontal, 16).frame(minHeight: 62)
                .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5) }
            FuelButton(title: String(localized: "entrance.code.enter", defaultValue: "Enter"), busy: busy, onDeep: true, tone: .home, action: onEnter)
                .disabled(!EntranceLogic.looksWhole(code))
        }
        .onChange(of: refusal) { _, now in if let now { AccessibilityNotification.Announcement(now).post() } }
    }
}

/// The mountain of the entrance, darker where the words stand.
struct EntranceMountain: View {
    let page: LivingPage

    var body: some View {
        MountainGround(page: page)
            .overlay {
                LinearGradient(stops: [.init(color: Color(hex: 0x082230, opacity: 0.1), location: 0), .init(color: Color(hex: 0x0A2532, opacity: 0.88), location: 0.62),
                                       .init(color: Color(hex: 0x082230), location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
            .accessibilityHidden(true)
    }
}
