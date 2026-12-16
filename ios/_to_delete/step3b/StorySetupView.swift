import SwiftUI

struct StorySetupView: View {
    var isMultiUser: Bool
    @Binding var path: NavigationPath
    /// Starting values from Surprise Me's "Edit Details" (the card's pick, shown here to change before beginning), or nil for
    /// a normal setup. Applied once, when the screen first appears.
    var prefill: SurpriseStory? = nil

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator
    @EnvironmentObject private var onboarding: OnboardingState
    @EnvironmentObject private var subscriptionManager: SubscriptionManager

    @State private var selectedTheme: StoryTheme = .fantasy
    // The Hero is two boxes (the name, then who they are), so is the Romance's romantic interest, and the Setting is two
    // boxes (the location, then the timeframe), like Short Story and Long Story; `createStory` joins each pair into the stored "Name, who they are"
    // and "Place, Timeframe" strings (see `StoryInput.composeHero` and `composeSetting`), so nothing downstream changes.
    @State private var heroName: String = ""
    @State private var heroAbout: String = ""
    /// "Myself" chosen above the hero's name (`HeroMyselfControl`): the name box then holds the saved first name, read-only.
    @State private var heroIsMyself = AppConfig.heroSelfEnabled
    @State private var romanticName: String = ""
    @State private var romanticAbout: String = ""
    @State private var settingPlace: String = ""
    @State private var settingTimeframe: String = ""
    // Shown under a box in red when "Begin Your Story" is tapped and it is empty or not usable (see `validateInputs`).
    @State private var heroNameError: String?
    @State private var heroAboutError: String?
    @State private var placeError: String?
    @State private var timeframeError: String?
    @State private var romanticNameError: String?
    @State private var romanticAboutError: String?
    @State private var isCreating = false
    @State private var errorMessage: String?
    @State private var showIntro = false
    /// The full-screen "check out Short Stories" screen shown while the opening is written, for readers without a Short
    /// Story plan (`ShortStoryPitch.shouldShow`). `readyStory` is set when the story is made while that screen is up: the
    /// reader then taps Start Reading, and `openWhenWaitingCloses` opens the story once the screen is gone.
    @State private var showWaiting = false
    @State private var readyStory: Story?
    @State private var openWhenWaitingCloses: (() -> Void)?
    @State private var appliedPrefill = false

    /// The text boxes, so the keyboard can be moved from one to the next and closed (see `advanceFocus`).
    private enum Field: Hashable { case heroName, heroAbout, romanticName, romanticAbout, place, timeframe }
    @FocusState private var focusedField: Field?

    /// The line shown while the opening is being written, one every 10 seconds (see `CyclingProgressText`).
    static let openingMessages = [
        "Writing your opening scene...",
        "Still working on it. Stand by...",
        "Almost there...",
        "Just a little longer...",
        "Thank you for waiting..."
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {

                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "Choose a Theme")
                        // Three across (two rows) rather than two across (three rows), so the whole form fits on screen.
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(StoryTheme.allCases) { theme in
                                Button {
                                    selectedTheme = theme
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: theme.symbolName)
                                        Text(theme.rawValue).fontWeight(.semibold)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                    }
                                    .font(.wpSans(13))
                                    .foregroundStyle(selectedTheme == theme ? WPColor.onAccent : WPColor.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .fill(selectedTheme == theme ? WPColor.amber : WPColor.paper)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .stroke(selectedTheme == theme ? .clear : WPColor.line, lineWidth: 1.5)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "Your Hero")
                        HeroMyselfControl(isMyself: $heroIsMyself, name: $heroName)
                        if heroIsMyself && AppConfig.heroSelfEnabled {
                            HeroMyselfDetail(name: heroName, isMiniStory: true)
                        } else {
                            inputBox(StoryInputHint.hints(for: selectedTheme).heroNamePlaceholder, text: $heroName, error: heroNameError, field: .heroName)
                                .onChange(of: heroName) { _, _ in heroNameError = nil }
                            errorLine(heroNameError, normal: "A first name.")
                        }
                        inputBox(StoryInputHint.hints(for: selectedTheme).heroAboutPlaceholder, text: $heroAbout, error: heroAboutError, field: .heroAbout)
                            .onChange(of: heroAbout) { _, _ in heroAboutError = nil }
                        errorLine(heroAboutError, normal: "Who they are: an occupation or a few words of description.")
                    }

                    // Revealed only for a Romance: who the hero falls for. Saying who they are
                    // ("a shepherd", "a woman who runs the inn") is how the reader chooses their gender.
                    if selectedTheme == .romance {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionLabel(text: "Hero's Romantic Interest")
                            inputBox("e.g. Jimmy", text: $romanticName, error: romanticNameError, field: .romanticName)
                                .onChange(of: romanticName) { _, _ in romanticNameError = nil }
                            errorLine(romanticNameError, normal: "The person your hero falls for: a first name. Your hero above is the main character.")
                            inputBox("e.g. a shepherd", text: $romanticAbout, error: romanticAboutError, field: .romanticAbout)
                                .onChange(of: romanticAbout) { _, _ in romanticAboutError = nil }
                            errorLine(romanticAboutError, normal: "Who they are, like \"a shepherd\" or \"a woman who runs the inn\". This is how you choose their gender.")
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "The Setting")
                        inputBox(StoryInputHint.hints(for: selectedTheme).placePlaceholder, text: $settingPlace, error: placeError, field: .place)
                            .onChange(of: settingPlace) { _, _ in placeError = nil }
                        errorLine(placeError, normal: "Where the story takes place.")
                        inputBox(StoryInputHint.hints(for: selectedTheme).timeframePlaceholder, text: $settingTimeframe, error: timeframeError, field: .timeframe)
                            .onChange(of: settingTimeframe) { _, _ in timeframeError = nil }
                        errorLine(timeframeError, normal: "When it takes place: an era, a year or a season.")
                    }
                }
                .padding(20)
                // Tapping empty space closes the keyboard. The boxes and buttons are children, so they still take their own
                // taps first; `contentShape` makes the gaps between them count as tappable.
                .contentShape(Rectangle())
                .onTapGesture { focusedField = nil }
            }
            // Dragging the form down also closes the keyboard, and a Done button sits above it.
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
                    .fontWeight(.semibold)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle("Begin Your Story")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            applyPrefillIfNeeded()
            // A Surprise Me pick being edited skips the first-time intro: the reader got here by choice from the card.
            if !onboarding.hasSeenNewStoryIntro && prefill == nil {
                showIntro = true
            }
        }
        // A story begun in Audio Only Mode that could not be made: Audio Mode has closed, so say why here.
        .onChange(of: nav.audioCreationError) { _, message in
            guard let message else { return }
            errorMessage = message
            nav.audioCreationError = nil
        }
        .fullScreenCover(isPresented: $showWaiting, onDismiss: {
            // Opened from here, after the screen has gone, so the story does not slide in underneath a closing cover.
            readyStory = nil
            if let open = openWhenWaitingCloses {
                openWhenWaitingCloses = nil
                open()
            }
        }) {
            MiniStoryWaitingView(isReady: readyStory != nil, onStart: { showWaiting = false }, onClose: { showWaiting = false })
        }
        .sheet(isPresented: $showIntro, onDismiss: {
            // Marked seen on any dismissal, not just the "Got it" tap — a
            // swipe-to-dismiss still means the reader has seen it, and
            // either way it shouldn't show again.
            onboarding.hasSeenNewStoryIntro = true
        }) {
            NewStoryIntroSheet(onGotIt: { showIntro = false })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        }
    }

    /// Fills the boxes from a Surprise Me pick (once). Myself keeps the saved first name; the Someone else boxes take the
    /// pick's hero, and the romantic interest boxes are filled for a Romance.
    private func applyPrefillIfNeeded() {
        guard let prefill, !appliedPrefill else { return }
        appliedPrefill = true
        selectedTheme = prefill.theme
        heroIsMyself = prefill.heroIsMyself && AppConfig.heroSelfEnabled
        heroName = prefill.heroName
        heroAbout = prefill.heroAbout
        romanticName = prefill.interestName ?? ""
        romanticAbout = prefill.interestAbout ?? ""
        settingPlace = prefill.place
        settingTimeframe = prefill.timeframe
    }

    /// The Begin buttons, pinned under the scrolling form so both are always on screen (the Audio Only button
    /// used to sit below the fold on some iPhones and needed a scroll to find).
    private var footer: some View {
        VStack(spacing: 10) {
            if isCreating {
                HStack(spacing: 8) {
                    ProgressView()
                    // Changes every 10 seconds: the opening is the longest wait of a Mini Story.
                    CyclingProgressText(messages: Self.openingMessages)
                }
            }

            PrimaryPillButton(title: "Begin Your Story", systemImage: "sparkle") {
                // Replaces this setup screen on the stack rather
                // than pushing on top of it — appending here left
                // `path` as [setup, reading], so backing out of the
                // Reading Pane landed right back on the (now
                // stale/irrelevant) story details form instead of
                // the library. A freshly-created story's "back"
                // should go straight home.
                focusedField = nil
                createStory { story in
                    path = NavigationPath()
                    path.append(StoryRoute(storyID: story.id))
                }
            }
            .disabled(isCreating)

            SecondaryPillButton(title: "Begin Your Story in Audio Only Mode", systemImage: "headphones") {
                // Deliberately does NOT also push the Reading Pane
                // onto `path` — see the matching comment in
                // StoryLibraryView. Audio Mode and the Reading Pane
                // are an either/or choice, so dismissing Audio Mode
                // should land back on the library, not on a Reading
                // Pane the reader never chose to open.
                // Audio Mode opens straight away and says (and shows) "Stand by. Generating the start of your
                // story." while the story is made, instead of waiting here in silence.
                focusedField = nil
                errorMessage = nil
                guard validateInputs() else { return }
                let state = appState
                let theme = selectedTheme
                let hero = StoryInput.composeHero(name: heroName, description: heroAbout)
                let interest = selectedTheme == .romance ? StoryInput.composeHero(name: romanticName, description: romanticAbout) : nil
                let setting = StoryInput.composeSetting(place: settingPlace, timeframe: settingTimeframe)
                let multiUser = isMultiUser
                let isSelf = heroIsMyself && AppConfig.heroSelfEnabled
                nav.presentAudioMode(creating: {
                    try await state.newStory(
                        theme: theme, tone: StoryTone.defaultTone, heroName: hero,
                        romanticInterest: interest, setting: setting, isMultiUser: multiUser, heroIsSelf: isSelf
                    )
                }, placeholderCoverName: theme.coverArtAssetName)
            }
            .disabled(isCreating)

            if let errorMessage {
                Text(errorMessage)
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.error)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(WPColor.cream.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(WPColor.line).frame(height: 1) }
    }

    /// A grey-bordered text box for one input; the border turns red when `error` is set.
    private func inputBox(_ placeholder: String, text: Binding<String>, error: String?, field: Field) -> some View {
        TextField(placeholder, text: text)
            .focused($focusedField, equals: field)
            // Return moves to the next box, and shows "Done" (closing the keyboard) on the last one.
            .submitLabel(field == .timeframe ? .done : .next)
            .onSubmit { advanceFocus(from: field) }
            .font(.wpSerifItalic(16))
            .padding(14)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(error == nil ? WPColor.line : WPColor.error, lineWidth: 1.5))
    }

    /// Return on a box: go to the next box in the order they appear, or close the keyboard after the last one.
    private func advanceFocus(from field: Field) {
        switch field {
        case .heroName: focusedField = .heroAbout
        case .heroAbout: focusedField = selectedTheme == .romance ? .romanticName : .place
        case .romanticName: focusedField = .romanticAbout
        case .romanticAbout: focusedField = .place
        case .place: focusedField = .timeframe
        case .timeframe: focusedField = nil
        }
    }

    /// The line under a box: the red message when there is one, else the short caption.
    private func errorLine(_ error: String?, normal: String) -> some View {
        Text(error ?? normal)
            .font(.wpSans(12, weight: error == nil ? .regular : .semibold))
            .foregroundStyle(error == nil ? WPColor.inkFaint : WPColor.error)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The hero's name and description, the location and the timeframe each need something typed, and the name has
    /// to be a first name with no comma (the story code stores "Name, who they are" and "Place, Timeframe" and splits
    /// them at the commas, see `StoryInput`; this screen joins the boxes itself). For a Romance the romantic interest
    /// is two boxes in the same way (a first name, then who they are). Marks each box that fails in red with a message
    /// that says what to type, and returns false when any does.
    private func validateInputs() -> Bool {
        // Myself (the default) needs a first name, a selfie and Allow Selfie in Cover Art turned on; the screen shows "Edit your profile..." until they exist.
        if heroIsMyself && AppConfig.heroSelfEnabled && !UserProfile.shared.isReadyToBeHero {
            errorMessage = UserProfile.myselfNeedsProfileMessage
            return false
        }
        let hints = StoryInputHint.hints(for: selectedTheme)
        // The name: first names only (a comma would make it two things), checked before anything else.
        let nameText = heroName.trimmingCharacters(in: .whitespacesAndNewlines)
        if nameText.isEmpty {
            heroNameError = "Name your hero, like \"\(HeroInput(hints.hero).name)\"."
        } else if nameText.contains(",") || nameText.contains("\u{FF0C}") {
            heroNameError = "Type just the name here, with no comma. Who they are goes in the next box."
        } else {
            heroNameError = NameCheck.problem(forName: nameText)
        }
        heroAboutError = StoryInput.cleanedDescription(heroAbout).isEmpty
            ? "Say who your hero is, like \"\(HeroInput(hints.hero).about)\"."
            : nil
        placeError = StoryInput.cleanedPlace(settingPlace).isEmpty
            ? "Say where the story takes place, like \"\(hints.place)\"."
            : nil
        timeframeError = StoryInput.cleanedTimeframe(settingTimeframe).isEmpty
            ? "Say when it takes place, like \"\(hints.timeframe)\"."
            : nil
        // The romantic interest (Romance only) is two boxes in the same way: a first name, then who they are.
        if selectedTheme == .romance {
            let interestName = romanticName.trimmingCharacters(in: .whitespacesAndNewlines)
            if interestName.isEmpty {
                romanticNameError = "Name the person your hero falls for, like \"Jimmy\"."
            } else if interestName.contains(",") || interestName.contains("\u{FF0C}") {
                romanticNameError = "Type just the name here, with no comma. Who they are goes in the next box."
            } else {
                romanticNameError = NameCheck.problem(forName: interestName)
            }
            romanticAboutError = StoryInput.cleanedDescription(romanticAbout).isEmpty
                ? "Say who they are, like \"a shepherd\" or \"a woman who runs the inn\"."
                : nil
        } else {
            romanticNameError = nil
            romanticAboutError = nil
        }
        if heroNameError != nil || heroAboutError != nil || placeError != nil || timeframeError != nil
            || romanticNameError != nil || romanticAboutError != nil {
            errorMessage = "Please fix the boxes marked in red above."
            return false
        }
        return true
    }

    /// Generates the opening line and creates the story, then calls
    /// `onCreated` with it — shared by both "Begin Your Story" buttons,
    /// which only differ in what happens once the story exists. Now an
    /// async network call in `.live` mode rather than instant mock text,
    /// so both buttons show a loading state while it's in flight and an
    /// error in place if it fails, instead of just hanging or silently
    /// doing nothing.
    private func createStory(onCreated: @escaping (Story) -> Void) {
        errorMessage = nil
        guard validateInputs() else { return }
        isCreating = true
        readyStory = nil
        openWhenWaitingCloses = nil
        showWaiting = ShortStoryPitch.shouldShow(subscriptionManager)
        Task {
            do {
                let story = try await appState.newStory(
                    theme: selectedTheme, tone: StoryTone.defaultTone,
                    heroName: StoryInput.composeHero(name: heroName, description: heroAbout),
                    romanticInterest: selectedTheme == .romance ? StoryInput.composeHero(name: romanticName, description: romanticAbout) : nil,
                    setting: StoryInput.composeSetting(place: settingPlace, timeframe: settingTimeframe),
                    isMultiUser: isMultiUser,
                    heroIsSelf: heroIsMyself && AppConfig.heroSelfEnabled
                )
                isCreating = false
                if showWaiting {
                    // The reader is looking at the Short Story screen: let them finish a card, then tap to open.
                    openWhenWaitingCloses = { onCreated(story) }
                    readyStory = story
                } else {
                    onCreated(story)
                }
            } catch {
                isCreating = false
                showWaiting = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
