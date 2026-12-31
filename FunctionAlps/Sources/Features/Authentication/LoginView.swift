import AuthenticationServices
import SwiftUI

/// Signing in where the day will begin (owner, 2026-12-28, approved moving mockup "At the mountain"): Home's own picture and ground of the
/// hour, the orb that gathers over it, and the email-first steps under it. Signed in, the same orb goes over to Home (`OpeningStage.cross`).
/// Once a step asks for typing the orb steps up and the picture pales, so that every word stands on one quiet colour.
struct LoginView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(OpeningStage.self) private var opening: OpeningStage?
    @State private var model: LoginViewModel?
    @State private var showPassword = false
    @State private var showDetails = false
    @State private var legalKey: LegalKey?
    /// The email field is open: Apple and Google are one tap back.
    @State private var asksEmail = false
    /// The hour the page opened in; it does not change under the finger.
    @State private var look = SignInLook(page: HomeClock.page())
    /// The orb's place, in the window.
    @State private var orb: CGRect?
    @FocusState private var focus: Field?

    private enum Field { case email, password, confirm, firstName, lastName, phone }
    private struct LegalKey: Identifiable { let id: String }

    /// Something is being typed or read: the words need the room.
    private var works: Bool { asksEmail || focus != nil || (model.map { $0.flow != .email } ?? false) }

    var body: some View {
        ZStack {
            SignInGround(look: look, pale: works)
            SignInOrb(orb: orb.map(OpeningOrb.init))
            ScrollView {
                VStack(spacing: 0) {
                    header
                    if let model { step(model).modifier(SignInArrival(order: 2)) }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 28)
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .animation(.easeInOut(duration: 0.45), value: works)
        .environment(\.colorScheme, look.dark ? .dark : .light)
        // The clock stands on the picture, or on the pale ground.
        .preferredColorScheme(look.dark || !works ? .dark : .light)
        .onAppear {
            if model == nil { model = LoginViewModel(auth: dependencies.auth) }
            #if DEBUG
            if Showcase.screen == .signIn, let page = Showcase.nutritionPage {
                asksEmail = page == "email"
                if page == "signup" { model?.email = "marie@email.com"; model?.continueWithEmail(); model?.show(.signup) }
                if page == "login" { model?.email = "marie@email.com"; model?.continueWithEmail() }
            }
            #endif
        }
        .sheet(item: $legalKey) { key in
            NavigationStack { LegalDocumentView(key: key.id) }
                .environment(\.colorScheme, .light).preferredColorScheme(.light)
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(verbatim: "FunctionAlps")
                .font(FATypography.display(22, relativeTo: .title2))
                .foregroundStyle(works ? look.ink : Color.white)
                .shadow(color: Color(hex: 0x0E2018, opacity: works ? 0 : 0.45), radius: 8)
                .padding(.top, 10)
                .modifier(SignInArrival(order: 0))
            Color.clear
                .frame(width: works ? 84 : 226, height: works ? 84 : 226)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                    // It glides when the page rearranges itself, and simply follows the finger that scrolls.
                    let far: Bool = orb.map { abs($0.width - frame.width) > 8 || abs($0.midY - frame.midY) > 60 } ?? false
                    withAnimation(far ? .easeInOut(duration: 0.45) : nil) { orb = frame }
                    opening?.signInOrb = frame
                }
                .padding(.top, works ? 6 : 24)
                .accessibilityHidden(true)
            if !works {
                VStack(spacing: 10) {
                    Text(String(localized: "login.headline", defaultValue: "Your Functional Health Space"))
                        .font(FATypography.display(36, relativeTo: .largeTitle))
                        .foregroundStyle(look.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(String(localized: "login.emailLead", defaultValue: "Sign in or create your account."))
                        .font(FATypography.sans(16, relativeTo: .body))
                        .foregroundStyle(look.muted)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                // The words begin where the picture has melted into the ground.
                .padding(.top, 72)
                .modifier(SignInArrival(order: 1))
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: One step at a time

    @ViewBuilder
    private func step(_ model: LoginViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            switch model.flow {
            case .email: emailStep(model)
            case .login: loginStep(model)
            case .signup: signupStep(model)
            case .signupDone: SignInInbox(
                look: look, title: String(localized: "signup.done.title", defaultValue: "Check your inbox"),
                lead: String(localized: "signup.done.lead", defaultValue: "A confirmation email has just been sent to"),
                email: model.capturedEmail,
                trail: String(localized: "signup.done.trail", defaultValue: "Click the link to activate your account."),
                link: nil, onLink: {}
            )
            case .forgot: forgotStep(model)
            case .forgotSent: SignInInbox(
                look: look, title: String(localized: "forgot.sent.title", defaultValue: "Email sent"),
                lead: String(localized: "forgot.sent.lead", defaultValue: "If an account exists for"),
                email: model.capturedEmail,
                trail: String(localized: "forgot.sent.trail", defaultValue: "a password reset email has been sent."),
                link: String(localized: "forgot.backToSignIn", defaultValue: "Back to sign in"), onLink: { model.show(.login) }
            )
            }
        }
        .padding(.top, 22)
        .frame(maxWidth: .infinity)
        .animation(.easeInOut(duration: 0.2), value: model.flow)
    }

    /// Apple · Google · or the email address.
    @ViewBuilder
    private func emailStep(_ model: LoginViewModel) -> some View {
        @Bindable var model = model
        if asksEmail {
            stepTitle(String(localized: "login.title", defaultValue: "Sign in"), String(localized: "login.emailLead", defaultValue: "Sign in or create your account."))
            fieldLabel(String(localized: "login.email", defaultValue: "Email")).padding(.top, 20)
            field {
                TextField(text: $model.email, prompt: prompt(String(localized: "login.emailPlaceholder", defaultValue: "marie@email.com"))) {
                    Text(String(localized: "login.email", defaultValue: "Email"))
                }
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.continue)
                .focused($focus, equals: .email)
                .onSubmit { model.continueWithEmail() }
                // The field exists only now: asked for in the tap, the keyboard would not come.
                .task { focus = .email }
            }
            errorLine(model)
            mainButton(String(localized: "action.continue", defaultValue: "Continue"), busy: model.isSubmitting, enabled: model.canContinue) {
                model.continueWithEmail()
            }
            .padding(.top, 18)
            linkButton(String(localized: "login.otherWays", defaultValue: "Other ways to sign in")) {
                focus = nil
                asksEmail = false
            }
            .padding(.top, 8)
        } else {
            socialButtons(model)
            errorLine(model)
            Button {
                asksEmail = true
            } label: {
                Text(String(localized: "login.withEmail", defaultValue: "Continue with email"))
                    .font(FATypography.sans(17, .medium, relativeTo: .body)).foregroundStyle(look.ink)
                    .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            VStack(spacing: 6) {
                Text(String(localized: "login.swiss2", defaultValue: "A Swiss company · your data stays private."))
                Text(String(localized: "login.help", defaultValue: "Use the same account as the FunctionAlps app and members site."))
            }
            .font(FATypography.sans(13, relativeTo: .footnote))
            .foregroundStyle(look.muted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
        }
    }

    @ViewBuilder
    private func loginStep(_ model: LoginViewModel) -> some View {
        @Bindable var model = model
        stepTitle(String(localized: "login.title", defaultValue: "Sign in"), String(localized: "login.welcomeBack", defaultValue: "Welcome back."))

        fieldLabel(String(localized: "login.email", defaultValue: "Email")).padding(.top, 20)
        emailReadOnly(model)
        fieldLabel(String(localized: "login.password", defaultValue: "Password")).padding(.top, 14)
        passwordField($model.password, placeholder: "••••••••", contentType: .password, focusKey: .password, submit: .go) { Task { await model.submit() } }
        errorLine(model)
        mainButton(String(localized: "login.submit", defaultValue: "Sign in"), busy: model.isSubmitting, enabled: model.canSubmit) {
            Task { await model.submit() }
        }
        .padding(.top, 18)
        linkButton(String(localized: "login.forgot", defaultValue: "Forgot password?")) { model.show(.forgot) }
            .padding(.top, 12)
        linkButton(String(localized: "login.noAccount", defaultValue: "New here? Create your account")) { model.show(.signup) }
            .padding(.top, 8)
    }

    @ViewBuilder
    private func signupStep(_ model: LoginViewModel) -> some View {
        @Bindable var model = model
        Text(String(localized: "signup.lead", defaultValue: "Not yet a member? Join the FunctionAlps ecosystem."))
            .font(FATypography.display(24, relativeTo: .title2))
            .foregroundStyle(look.ink)
            .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                fieldLabel(String(localized: "signup.firstName", defaultValue: "First name"))
                field {
                    TextField(text: $model.firstName, prompt: prompt(String(localized: "signup.firstNamePlaceholder", defaultValue: "Marie"))) { Text(String(localized: "signup.firstName", defaultValue: "First name")) }
                        .textContentType(.givenName).textInputAutocapitalization(.words).submitLabel(.next)
                        .focused($focus, equals: .firstName).onSubmit { focus = .lastName }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                fieldLabel(String(localized: "signup.lastName", defaultValue: "Last name"))
                field {
                    TextField(text: $model.lastName, prompt: prompt(String(localized: "signup.lastNamePlaceholder", defaultValue: "Dupont"))) { Text(String(localized: "signup.lastName", defaultValue: "Last name")) }
                        .textContentType(.familyName).textInputAutocapitalization(.words).submitLabel(.next)
                        .focused($focus, equals: .lastName).onSubmit { focus = .phone }
                }
            }
        }
        .padding(.top, 16)

        fieldLabel(String(localized: "signup.phone", defaultValue: "Phone")).padding(.top, 14)
        field {
            TextField(text: $model.phone, prompt: prompt("+41 79 123 45 67")) { Text(String(localized: "signup.phone", defaultValue: "Phone")) }
                .textContentType(.telephoneNumber).keyboardType(.phonePad)
                .focused($focus, equals: .phone)
        }

        fieldLabel(String(localized: "login.email", defaultValue: "Email")).padding(.top, 14)
        emailReadOnly(model)

        fieldLabel(String(localized: "login.password", defaultValue: "Password")).padding(.top, 14)
        passwordField($model.password, placeholder: String(localized: "signup.passwordHint", defaultValue: "Min. 8 chars, 1 uppercase, 1 special"), contentType: .newPassword, focusKey: .password, submit: .next) { focus = .confirm }
        SignInPasswordChecklist(look: look, check: model.passwordCheck)

        fieldLabel(String(localized: "signup.confirmPassword", defaultValue: "Confirm password")).padding(.top, 14)
        passwordField($model.confirmPassword, placeholder: String(localized: "signup.confirmPlaceholder", defaultValue: "Repeat your password"), contentType: .newPassword, focusKey: .confirm, submit: .done) { focus = nil }
        if !model.confirmPassword.isEmpty, !model.passwordsMatch {
            Text(String(localized: "signup.mismatch", defaultValue: "Passwords do not match."))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(look.error).padding(.top, 4)
        }

        consentRow(model).padding(.top, 16)

        errorLine(model)
        mainButton(String(localized: "signup.cta", defaultValue: "Create my account"), busy: model.isSubmitting, enabled: model.canSignUp) {
            Task { await model.signUp() }
        }
        .padding(.top, 18)
        linkButton(String(localized: "signup.alreadyMember", defaultValue: "Already a member? Sign in")) { model.show(.login) }
            .padding(.top, 12)
    }

    @ViewBuilder
    private func forgotStep(_ model: LoginViewModel) -> some View {
        stepTitle(String(localized: "forgot.title", defaultValue: "Reset your password"),
                  String(localized: "forgot.lead", defaultValue: "A reset link will be sent to your email address."))
        fieldLabel(String(localized: "login.email", defaultValue: "Email")).padding(.top, 20)
        emailReadOnly(model)
        mainButton(String(localized: "forgot.cta", defaultValue: "Send reset link"), busy: model.isSubmitting, enabled: !model.isSubmitting) {
            Task { await model.requestReset() }
        }
        .padding(.top, 18)
        linkButton(String(localized: "action.back", defaultValue: "Back")) { model.show(.login) }
            .padding(.top, 12)
    }

    // MARK: Pieces

    private func socialButtons(_ model: LoginViewModel) -> some View {
        VStack(spacing: 11) {
            SignInWithAppleButton(.continue) { request in
                model.prepareAppleRequest(request)
            } onCompletion: { result in
                Task { await model.completeAppleSignIn(result) }
            }
            .signInWithAppleButtonStyle(look.dark ? .white : .black)
            .frame(height: 54)
            .clipShape(Capsule())
            .disabled(model.isSocialBusy)

            Button {
                Task { await model.signInWithGoogle() }
            } label: {
                HStack(spacing: 10) {
                    Image("GoogleG").resizable().frame(width: 19, height: 19).accessibilityHidden(true)
                    Text(String(localized: "login.google", defaultValue: "Continue with Google"))
                        .font(FATypography.sans(18, .medium, relativeTo: .body))
                        .foregroundStyle(look.ink)
                }
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(look.dark ? Color.white.opacity(0.16) : Color.white, in: Capsule())
                .overlay(Capsule().strokeBorder(look.rim, lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.isSocialBusy)
        }
        .overlay {
            if model.isSocialBusy {
                ProgressView().tint(look.ink).padding(14).background(look.dark ? Color(hex: 0x1A1440) : Color.white, in: Circle())
            }
        }
    }

    private func stepTitle(_ title: String, _ lead: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(FATypography.display(32, relativeTo: .title)).foregroundStyle(look.ink).accessibilityAddTraits(.isHeader)
            Text(lead).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(look.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func prompt(_ text: String) -> Text { Text(text).foregroundStyle(look.ink.opacity(0.66)) }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(FATypography.sans(15, .medium, relativeTo: .callout))
            .foregroundStyle(look.muted)
            .padding(.bottom, 6)
    }

    private func field<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(FATypography.sans(17, relativeTo: .body))
            .foregroundStyle(look.ink)
            .tint(look.ink)
            .modifier(SignInField(look: look))
    }

    /// The captured address, read-only, with "change" back to the email step.
    private func emailReadOnly(_ model: LoginViewModel) -> some View {
        HStack {
            Text(model.capturedEmail).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(look.ink).lineLimit(1).truncationMode(.middle)
            Spacer()
            Button { model.backToEmail() } label: {
                Text(String(localized: "login.changeEmail", defaultValue: "change")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.ink).underline()
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .modifier(SignInField(look: look))
    }

    private func passwordField(_ text: Binding<String>, placeholder: String, contentType: UITextContentType, focusKey: Field, submit: SubmitLabel, onSubmit: @escaping () -> Void) -> some View {
        field {
            HStack {
                Group {
                    if showPassword {
                        TextField(text: text, prompt: prompt(placeholder)) { Text(String(localized: "login.password", defaultValue: "Password")) }
                    } else {
                        SecureField(text: text, prompt: prompt(placeholder)) { Text(String(localized: "login.password", defaultValue: "Password")) }
                    }
                }
                .textContentType(contentType)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(submit)
                .focused($focus, equals: focusKey)
                .onSubmit(onSubmit)
                Button {
                    showPassword.toggle()
                } label: {
                    Image(systemName: showPassword ? "eye.slash" : "eye")
                        .foregroundStyle(look.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showPassword
                    ? String(localized: "login.hidePassword", defaultValue: "Hide password")
                    : String(localized: "login.showPassword", defaultValue: "Show password"))
            }
        }
    }

    /// The tick that gates account creation (NOT the legal record — that is the consent gate on first launch).
    private func consentRow(_ model: LoginViewModel) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { model.consent.toggle() } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(model.consent ? look.ink : .clear)
                    RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(model.consent ? look.ink : look.ink.opacity(0.6), lineWidth: 1.5)
                    if model.consent { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(look.dark ? Color(hex: 0x1A1A16) : Color.white) }
                }
                .frame(width: 24, height: 24).padding(10).padding(.leading, -10).padding(.top, -10).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "signup.consent.a11y", defaultValue: "I accept the Terms of Service and the Privacy Policy"))
            .accessibilityAddTraits(model.consent ? [.isSelected] : [])
            VStack(alignment: .leading, spacing: 2) {
                Button { model.consent.toggle() } label: {
                    Text(String(localized: "signup.consent.lead", defaultValue: "By creating my account, I accept the"))
                        .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.muted).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                FlowLayout(spacing: 5) {
                    Button { legalKey = LegalKey(id: "terms_of_use") } label: {
                        Text(String(localized: "signup.consent.terms", defaultValue: "Terms of Service")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.ink).underline()
                    }
                    .buttonStyle(.plain)
                    Text(String(localized: "signup.consent.and", defaultValue: "and the")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.muted)
                    Button { legalKey = LegalKey(id: "privacy_policy") } label: {
                        Text(String(localized: "signup.consent.privacy", defaultValue: "Privacy Policy")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.ink).underline()
                    }
                    .buttonStyle(.plain)
                }
                Text(String(localized: "signup.consent.trail", defaultValue: "including non-clinical AI analysis of my meals and check-ins."))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.muted).lineSpacing(3)
            }
        }
    }

    @ViewBuilder
    private func errorLine(_ model: LoginViewModel) -> some View {
        if let message = model.errorMessage {
            Text(message)
                .font(FATypography.sans(15, .medium, relativeTo: .callout))
                .foregroundStyle(look.error)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
                .accessibilityLabel(String(localized: "login.errorPrefix", defaultValue: "Sign-in error:") + " " + message)
            if BuildInfo.showsTechnicalDetails, let detail = model.errorDetail {
                DisclosureGroup(isExpanded: $showDetails) {
                    Text(detail)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(look.muted)
                        .textSelection(.enabled)
                        .padding(.top, 4)
                } label: {
                    Text(String(localized: "login.technicalDetails", defaultValue: "Technical details (TestFlight only)"))
                        .font(FATypography.sans(14, relativeTo: .footnote))
                        .foregroundStyle(look.muted)
                }
                .tint(look.muted)
                .padding(.top, 4)
            }
        }
    }

    /// While it waits for an answer it is an empty pane with the page's own ink: dimmed glass could not be read.
    private func mainButton(_ title: String, busy: Bool, enabled: Bool, action: @escaping () -> Void) -> some View {
        let onGlass: Color = look.dark ? Color(hex: 0x1A1A16) : Color.white, full = enabled || busy
        return Button(action: action) {
            ZStack {
                if busy {
                    FAGatheringOrb(size: 34, ink: onGlass)
                } else {
                    Text(title)
                        .font(FATypography.sans(18, .semibold, relativeTo: .body))
                        .foregroundStyle(full ? onGlass : look.ink.opacity(0.78))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                if full {
                    ButtonGlass(white: look.dark)
                } else {
                    Capsule().fill(look.field.opacity(0.6)).overlay { Capsule().strokeBorder(look.rim, lineWidth: 1) }
                }
            }
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.25), value: full)
        }
        .buttonStyle(SignInButtonStyle())
        .disabled(!enabled)
    }

    private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(look.ink).underline()
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Unlike the plain style it does not dim a button that waits.
private struct SignInButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.975 : 1).animation(.spring(duration: 0.3), value: configuration.isPressed)
    }
}

#Preview {
    LoginView()
        .environment(AppDependencies.preview(signedIn: false))
}
