import SwiftUI

/// The Surprise Me card: what the app picked for a story of one length (the genre, the hero, the setting and, for Short and
/// Long Story, the tone, style and premise), with Begin, Begin in Audio Only Mode, Shuffle (another pick, free: nothing is
/// created until Begin) and Edit Details (the normal setup screen, already filled in with this pick).
///
/// Reached from the "Surprise Me" rows on the New Story screen (`NewStoryTypePickerView`); the length has already been
/// checked there (plan, credits, hardware, and OpenAI permission for a Short or Long Story), and is checked again here
/// because credits can change while the card is open. See `other/surprise-me-design-v1.md`.
struct SurpriseCardView: View {
    var storyType: StoryType
    @Binding var path: NavigationPath

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @EnvironmentObject private var profile: UserProfile

    @State private var scope: SurpriseScope = .anything
    @State private var pick: SurpriseStory?
    @State private var didStart = false
    @State private var isCreating = false
    @State private var errorMessage: String?
    @State private var showProfile = false

    private var lengthState: StoryLengthState {
        StoryLengthState.current(for: storyType, subscriptionManager: subscriptionManager)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if let pick {
                    card(for: pick)
                } else {
                    noPickMessage
                }
                scopeRow
                profileHint
                buttons
            }
            .padding(20)
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle("Surprise Me")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { startIfNeeded() }
        // The hero changes from random to Myself (or back) when the profile is completed in the sheet below.
        .onChange(of: profile.isReadyToBeHero) { _, _ in reroll(avoidingCurrent: false) }
        // A story begun in Audio Only Mode that could not be made: Audio Mode has closed, so say why here.
        .onChange(of: nav.audioCreationError) { _, message in
            guard message != nil else { return }
            errorMessage = Self.couldNotStart
            nav.audioCreationError = nil
        }
        .sheet(isPresented: $showProfile) {
            MyProfileView(presentation: .sheet) { showProfile = false }
                .environmentObject(profile)
                .presentationDetents([.large])
        }
    }

    static let couldNotStart = "Couldn't start a surprise. Try again."

    // MARK: Pieces

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Surprise Me: \(storyType.displayName)")
                .font(.wpSerif(22, weight: .semibold))
                .foregroundStyle(WPColor.ink)
            Text("Here is a story to start. Begin it as it is, shuffle for another, or edit the details first.")
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card(for pick: SurpriseStory) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            cardLine("Genre", pick.genreText)
            cardLine("Hero", heroText(for: pick))
            if let interest = pick.composedInterest {
                cardLine("Romantic interest", interest)
            }
            cardLine("Setting", "\(pick.place) · \(pick.timeframe)")
            if pick.storyType != .microfiction {
                cardLine("Tone and style", (pick.tones.map(\.rawValue) + [pick.style.rawValue]).joined(separator: ", "))
                if let premise = pick.premise {
                    cardLine("Premise", premise)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }

    private func cardLine(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            SectionLabel(text: label)
            Text(text)
                .font(.wpSerifItalic(16))
                .foregroundStyle(WPColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func heroText(for pick: SurpriseStory) -> String {
        pick.heroIsMyself ? "You (\(pick.heroName)), \(pick.heroAbout)" : "\(pick.heroName), \(pick.heroAbout)"
    }

    private var noPickMessage: some View {
        Text("There is no \(storyType.displayName) surprise for that genre yet. Choose another below.")
            .font(.wpSans(13))
            .foregroundStyle(WPColor.inkSoft)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }

    /// "Surprise me with: Anything", opening a menu of the genres this length can use.
    private var scopeRow: some View {
        Menu {
            Button { choose(.anything) } label: { scopeLabel("Anything", isOn: scope == .anything) }
            let mix = SurpriseHistory.shared.mixCategories
            if !mix.isEmpty && storyType != .microfiction {
                Button { choose(.myMix(mix)) } label: { scopeLabel("My mix", isOn: scope == .myMix(mix)) }
            }
            Divider()
            ForEach(genreChoices, id: \.self) { category in
                Button { choose(.oneGenre(category)) } label: { scopeLabel(category.rawValue, isOn: scope == .oneGenre(category)) }
            }
        } label: {
            HStack {
                Text("Surprise me with:")
                    .font(.wpSans(14))
                    .foregroundStyle(WPColor.inkSoft)
                Text(scope.label)
                    .font(.wpSans(14, weight: .bold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WPColor.inkFaint)
            }
            .padding(14)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
        }
        .disabled(isCreating)
    }

    @ViewBuilder
    private func scopeLabel(_ title: String, isOn: Bool) -> some View {
        if isOn {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    /// The genres offered for "One genre": Children's first, then the rest in the app's usual order. A Mini Story has only its
    /// six, and while the hero would be Myself, Romance is left out (a Myself hero never gets a romance pick).
    private var genreChoices: [StoryGenreCategory] {
        let hasSeed = StoryGenreCategory.allCases.filter { category in
            SurpriseSeed.all.contains { $0.category == category && (storyType != .microfiction || $0.isUsableForMini) }
        }
        let withoutRomance = SurpriseLauncher.myselfFirstName != nil ? hasSeed.filter { $0 != .romance } : hasSeed
        return withoutRomance.filter { $0 == .childrens } + withoutRomance.filter { $0 != .childrens }
    }

    @ViewBuilder
    private var profileHint: some View {
        if AppConfig.heroSelfEnabled {
            if !profile.isReadyToBeHero {
                HStack(alignment: .top, spacing: 8) {
                    Text("Add your first name and a selfie, and turn on Allow Selfie in Cover Art, in My Profile and Surprise Me will make you the hero.")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("My Profile") { showProfile = true }
                        .font(.wpSans(12, weight: .bold))
                        .foregroundStyle(WPColor.tealDeep)
                }
            } else if storyType == .microfiction, subscriptionManager.coverArtGrantedTotal == 0 {
                Text("You can upgrade at the end of this mini-story for Cover Art to see yourself in the story.")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if isCreating {
                HStack(spacing: 8) {
                    ProgressView()
                    CyclingProgressText(messages: StorySetupView.openingMessages)
                }
            }
            if let reason = lengthState.unavailableReason {
                Text(reason)
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
            }
            if let errorMessage {
                Text(errorMessage)
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.error)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }

            let canBegin = pick != nil && lengthState.canStart && !isCreating
            PrimaryPillButton(title: "Begin Your Story", systemImage: "sparkle") { begin(audioOnly: false) }
                .disabled(!canBegin)
            SecondaryPillButton(title: "Begin Your Story in Audio Only Mode", systemImage: "headphones") { begin(audioOnly: true) }
                .disabled(!canBegin)
            HStack(spacing: 10) {
                SecondaryPillButton(title: "Shuffle", systemImage: "shuffle") { reroll(avoidingCurrent: true) }
                    .disabled(isCreating)
                SecondaryPillButton(title: "Edit Details", systemImage: "slider.horizontal.3") { editDetails() }
                    .disabled(pick == nil || isCreating)
            }
        }
    }

    // MARK: Actions

    /// The first pick, from the default scope (Anything, or My mix from Settings). If that scope has no story for this length
    /// (a Mini Story and a mix of genres it does not have) the card falls back to Anything rather than showing nothing.
    private func startIfNeeded() {
        guard !didStart else { return }
        didStart = true
        scope = SurpriseHistory.shared.defaultScope(for: storyType)
        reroll(avoidingCurrent: false)
        if pick == nil, scope != .anything {
            scope = .anything
            reroll(avoidingCurrent: false)
        }
    }

    private func choose(_ newScope: SurpriseScope) {
        scope = newScope
        reroll(avoidingCurrent: false)
    }

    private func reroll(avoidingCurrent: Bool) {
        errorMessage = nil
        let avoid = avoidingCurrent ? (pick.map { [$0.seedID] } ?? []) : []
        pick = SurpriseLauncher.pick(type: storyType, scope: scope, avoiding: avoid)
    }

    private func editDetails() {
        guard let pick else { return }
        AIProviderPreference.selected = (storyType == .microfiction) ? .local : .openAI
        path.append(NewStoryTypeRoute(isMultiUser: false, storyType: storyType, prefill: pick))
    }

    private func begin(audioOnly: Bool) {
        guard let pick, lengthState.canStart, !isCreating else { return }
        errorMessage = nil
        let chosenScope = scope
        let state = appState
        Task {
            // A Short or Long Story is written by OpenAI: permission is asked once, before anything is sent.
            if storyType != .microfiction, await CloudAIConsent.requestIfNeeded() == false { return }
            if audioOnly {
                // Audio Mode opens straight away and says (and shows) "Stand by. Generating the start of your story." while
                // the story is made. It does not also push the Reading Pane: dismissing it lands back on the library.
                nav.presentAudioMode(creating: {
                    try await SurpriseLauncher.create(pick, scope: chosenScope, appState: state)
                }, placeholderCoverName: pick.theme.coverArtAssetName)
            } else {
                isCreating = true
                do {
                    let story = try await SurpriseLauncher.create(pick, scope: chosenScope, appState: state)
                    isCreating = false
                    path = NavigationPath()
                    path.append(StoryRoute(storyID: story.id))
                } catch {
                    isCreating = false
                    errorMessage = (error is ModerationBlockedError) ? Self.couldNotStart : error.localizedDescription
                }
            }
        }
    }
}
