import SwiftUI

/// The in-app thread with the nutritionist (the Expo `profile-messages.tsx`): the header on a moving colour,
/// day-grouped bubbles (mine green, hers white), an optional context chip, the composer.
struct MessagesView: View {
    /// "Ask about this meal" arrives with the meal; held in state so the member can drop it.
    var initialContext: MessageContext? = nil
    var contextMealName: String? = nil

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    /// The composer is focused: the floating bar hides (AppRouter.composing) and the composer sits on the keyboard.
    @FocusState private var composerFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var messages: [PatientMessage] = []
    @State private var loading = true
    @State private var text = ""
    @State private var sending = false
    @State private var context: MessageContext?
    @State private var member: Member?
    /// Who the member is talking to (photo, name, title); empty until it loads or while migration 288 is not applied.
    @State private var team: CareTeam = .empty
    @State private var errorMessage: String?
    /// Voice in the composer (Thomas, 2026-11-06): the meal describer's recorder, the sovereign Whisper
    /// (`transcribe-audio`, Infomaniak). The words land in the field for review; nothing is sent on its own.
    @State private var dictation: SpeechDictation?
    @State private var micPulse = false

    private var canSend: Bool { MessagingLogic.validate(text) && !sending }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        if loading {
                            ProgressView().tint(HomeTheme.day.green).padding(.top, 60)
                        } else if messages.isEmpty {
                            emptyState.padding(.top, 40)
                        } else {
                            ForEach(MessagingLogic.groupByDay(messages)) { group in
                                Text(group.label)
                                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                                    .padding(.vertical, 4)
                                ForEach(group.items) { m in bubble(m).id(m.id) }
                            }
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 20)
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }

            if let context {
                HStack(spacing: 8) {
                    Text(String(localized: "messages.about", defaultValue: "About: \(context.chipLabel(mealName: contextMealName))"))
                        .font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { self.context = nil } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.green)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "messages.removeContext", defaultValue: "Remove context"))
                }
                .padding(.horizontal, 20)
                .overlay(alignment: .top) { PlanRule() }
            }

            if let errorMessage {
                Text(errorMessage).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(QuietColor.red).padding(.horizontal, 20).padding(.bottom, 4)
            }

            composer
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            context = initialContext
            // A message Orbi prepared: in the composer, to read and send.
            if let draft = router.takeMessageDraft() {
                text = draft
                composerFocused = true
            }
            member = try? await dependencies.members.currentMember()
            async let teamRead = dependencies.messaging.careTeam()
            await load()
            team = await teamRead
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await load() } }
        }
    }

    /// Who you talk to on a moving colour, with the voice drawing under it. Without a team it keeps the plain title and the promise.
    private var header: some View {
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: 34, bottomTrailingRadius: 34, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            QuietBack(tint: .white)
            headerWho
            // It steps aside while typing, so the thread keeps its room above the keyboard.
            if !composerFocused {
                FineArt(.talk).frame(height: 72)
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            FuelGround(.green).clipShape(shape).ignoresSafeArea(edges: .top)
        }
        .animation(.easeOut(duration: 0.2), value: composerFocused)
    }

    @ViewBuilder
    private var headerWho: some View {
        if let first = team.first {
            HStack(spacing: 12) {
                CareAvatar(member: first, size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(first.name).font(FATypography.display(20, relativeTo: .title3))
                        .accessibilityAddTraits(.isHeader)
                    Text(headerSubtitle(first)).font(FATypography.sans(13.5, relativeTo: .footnote)).opacity(0.92)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "settings.messages", defaultValue: "Messages")).font(FATypography.display(28, relativeTo: .title))
                    .accessibilityAddTraits(.isHeader)
                // The promise, pinned — NOT a "no AI" claim: the clinician may draft with help, a human always sends.
                Text(String(localized: "messages.promise", defaultValue: "Direct line with your nutritionist"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).opacity(0.92)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func headerSubtitle(_ member: CareMember) -> String {
        if let title = CareTeamLogic.title(member, french: CareTeamLogic.appIsFrench) {
            return String(localized: "messages.header.sub", defaultValue: "\(title) · usually replies within a day")
        }
        return String(localized: "messages.header.subNoTitle", defaultValue: "Usually replies within a day")
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Text(String(localized: "messages.promise", defaultValue: "Direct line with your nutritionist"))
                .font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink).multilineTextAlignment(.center)
            Text(String(localized: "messages.empty.body", defaultValue: "Ask about a meal, how you felt after eating, your check-ins · anything.\n\nYour nutritionist reads every message and replies personally."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.center).lineSpacing(4)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
    }

    private func bubble(_ m: PatientMessage) -> some View {
        VStack(alignment: m.mine ? .trailing : .leading, spacing: 3) {
            if !m.mine {
                Text(team.firstName ?? String(localized: "messages.her", defaultValue: "Your nutritionist"))
                    .font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.green).padding(.leading, 4)
            }
            Text(m.text)
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4)
                .foregroundStyle(m.mine ? Color.white : HomeTheme.day.ink)
                .padding(.horizontal, 18).padding(.vertical, 14)
                .background { bubbleGround(mine: m.mine) }
            // What the practice sent with this message (CLINICAL migration 277): a card per item, opening in
            // the library reader. The open is stamped fail-soft; the item is already unlocked for this member.
            // A personal mini track sent with this message: one card that opens it (its items are not repeated below).
            if let track = m.track {
                PersonalTrackMessageCard(summary: track, madeBy: team.firstName) { router.openPersonalTrack(track.id) }
                    .padding(.top, 2)
            }
            if !m.resources.isEmpty {
                // Owner, 2026-11-05: "these were the resources attached, you can find them in the library" — one
                // card, one tap, and the member lands on the mini track made for them (the Library tab).
                ResourcesAttachedCard(resources: m.resources) { router.openSentTrack() }
                    .padding(.top, 2)
            }
            HStack(spacing: 5) {
                if m.unread { Circle().fill(HomeTheme.day.green).frame(width: 6, height: 6) }
                Text(m.createdAt.formatted(date: .omitted, time: .shortened)).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
        .padding(m.mine ? .leading : .trailing, (m.resources.isEmpty && m.track == nil) ? 60 : 24)
    }

    /// Mine in green, theirs on white; the small corner points to who wrote it.
    private func bubbleGround(mine: Bool) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: mine ? 26 : 8, bottomTrailingRadius: mine ? 8 : 26, topTrailingRadius: 26, style: .continuous)
        let colors: [Color] = mine ? [Color(hex: 0x1F5A3C), Color(hex: 0x3F7648)] : [Color.white.opacity(0.9), Color.white.opacity(0.85)]
        return shape.fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .shadow(color: Color(hex: 0x16301F, opacity: mine ? 0 : 0.14), radius: 11, y: 7)
    }

    /// Starter phrases above the composer: a tap fills the field (never sends) and puts the cursor in it.
    private var quickStarts: some View {
        let starts: [(label: String, phrase: String)] = [
            (String(localized: "messages.chip.meal", defaultValue: "About a meal"),
             String(localized: "messages.chip.meal.text", defaultValue: "I have a question about a meal: ")),
            (String(localized: "messages.chip.feel", defaultValue: "How I feel today"),
             String(localized: "messages.chip.feel.text", defaultValue: "Today I feel ")),
            (String(localized: "messages.chip.plan", defaultValue: "My plan"),
             String(localized: "messages.chip.plan.text", defaultValue: "A question about my plan: ")),
        ]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(starts, id: \.label) { start in
                    Button {
                        text = start.phrase
                        composerFocused = true
                    } label: {
                        Text(start.label)
                            .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .frame(minHeight: 44)
                            .background(Color.white.opacity(0.8), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.top, 8)
    }

    private var composer: some View {
        VStack(spacing: 0) {
            if text.isEmpty && !composerFocused { quickStarts }
            composerRow
        }
    }

    private var composerRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(composerPlaceholder, text: $text, axis: .vertical)
                .focused($composerFocused)
                // Grows a line at a time up to five, then scrolls inside, like a chat app.
                .lineLimit(1...5)
                .animation(.easeOut(duration: 0.16), value: text)
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .padding(.horizontal, 18).padding(.vertical, 14)
                .frame(minHeight: 52)
                .background(Color.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(HomeTheme.day.green.opacity(text.isEmpty ? 0.16 : 0.6), lineWidth: 1) }
            if let dictation { micButton(dictation) }
            Button { Task { await send() } } label: {
                ZStack {
                    Circle().fill(canSend ? HomeTheme.day.button : HomeTheme.day.green.opacity(0.1))
                    if sending { ProgressView().tint(HomeTheme.day.green) } else {
                        Image(systemName: "paperplane.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(canSend ? Color.white : HomeTheme.day.muted)
                    }
                }
                .frame(width: 52, height: 52)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel(String(localized: "messages.send", defaultValue: "Send message"))
        }
        // Above the floating bar while reading; on the keyboard while typing (the bar steps aside then).
        .overlay(alignment: .topLeading) {
            if let error = dictation?.error {
                Text(error).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(QuietColor.red)
                    .padding(.horizontal, 16).offset(y: -20)
            }
        }
        .padding(.horizontal, 14).padding(.top, 10).padding(.bottom, composerFocused ? 10 : FASpacing.tabBarInset)
        .onChange(of: composerFocused) { _, focused in router.composing = focused }
        .onDisappear { router.composing = false }
        .task {
            guard dictation == nil else { return }
            let meals = dependencies.meals
            let d = SpeechDictation { audio, mime in try await meals.transcribe(audio: audio, mimeType: mime) }
            d.onFinal = { words in
                let current = text.trimmingCharacters(in: .whitespacesAndNewlines)
                text = current.isEmpty ? words : current + " " + words
            }
            dictation = d
            // Home's mic: the composer is focused and the recording starts; the words still wait for review.
            if router.pendingDictation {
                router.pendingDictation = false
                composerFocused = true
                d.toggle()
            }
        }
    }

    private var composerPlaceholder: String {
        if dictation?.listening == true { return String(localized: "messages.voice.listening", defaultValue: "Listening… tap the button when you're done") }
        if dictation?.transcribing == true { return String(localized: "messages.voice.transcribing", defaultValue: "Writing it down…") }
        if let name = team.firstName { return String(localized: "messages.placeholder.to", defaultValue: "Write to \(name)…") }
        return String(localized: "messages.placeholder", defaultValue: "Write a message…")
    }

    /// The microphone, beside Send and the same size: tap to speak, tap again to stop; the words land in the field.
    private func micButton(_ dictation: SpeechDictation) -> some View {
        let active = dictation.listening || dictation.transcribing
        return Button { dictation.toggle() } label: {
            ZStack {
                Circle().fill(active ? HomeTheme.day.button : HomeTheme.day.green.opacity(0.1))
                if dictation.transcribing {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: dictation.listening ? "stop.fill" : "mic")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(active ? Color.white : HomeTheme.day.green)
                }
            }
            .frame(width: 52, height: 52)
            .opacity(dictation.listening && micPulse ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(dictation.transcribing || sending)
        .accessibilityLabel(dictation.listening
            ? String(localized: "messages.voice.stop", defaultValue: "Stop and write it down")
            : String(localized: "messages.voice.start", defaultValue: "Dictate a message"))
        .onChange(of: dictation.listening) { _, on in
            if on { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { micPulse = true } } else { withAnimation(.default) { micPulse = false } }
        }
    }

    private func load() async {
        messages = (try? await dependencies.messaging.thread()) ?? []
        loading = false
        await dependencies.messaging.markRead()
        router.unreadMessages = 0
    }

    private func send() async {
        guard canSend, let member else { return }
        sending = true
        errorMessage = nil
        do {
            try await dependencies.messaging.send(text, member: member, context: context)
            text = ""
            context = nil
            await load()
        } catch let error as AppError {
            errorMessage = error.userMessage
        } catch {
            errorMessage = String(localized: "messages.failed", defaultValue: "That did not send. Please try again.")
        }
        sending = false
    }
}
