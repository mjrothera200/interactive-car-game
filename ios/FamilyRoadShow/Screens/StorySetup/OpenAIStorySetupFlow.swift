import SwiftUI

/// The richer, multi-screen setup flow shown for a Short Story or
/// Novelette — see `NewStoryTypePickerView`/`StoryLibraryView`'s
/// `NewStoryTypeRoute` destination for where the reader's story-type
/// choice is made and how it gets here as `storyType`. Captures genre
/// (with subgenres), tone/style, a literary theme statement, and a
/// few character-guiding questions about the hero — all bundled as
/// `StoryRichSetupDetails` and fed into
/// `OpenAIResponsesStoryTextGenerationService`'s system prompt (see that
/// type's `premiseSummary(for:)`). `StorySetupView` itself is completely
/// unchanged and still used, as-is, for Microfiction.
///
/// Structured as one container view stepping through a fixed sequence
/// (`Step`) rather than a `NavigationPath` push per step — every step
/// shares the same "answer this, tap Continue" shape and none of them are
/// ever navigated to from anywhere else, so a `NavigationPath` entry per
/// step would add indirection without buying anything. The one thing that
/// DOES still push onto the caller's `path` — same as `StorySetupView` — is
/// the Reading Pane once a story is actually created, at the very end.
struct OpenAIStorySetupFlow: View {
    var isMultiUser: Bool
    /// Which paid story type (Short Story or Novelette) this story
    /// spends — decided upstream, before this flow ever appears, by
    /// `NewStoryTypePickerView` (or auto-picked by `StoryLibraryView`
    /// when only one paid type is owned). Fixed for the whole flow; see
    /// `reviewStep` and `createStory()` for where it's actually used.
    var storyType: StoryType
    @Binding var path: NavigationPath
    /// Starting values from Surprise Me's "Edit Details" (the card's pick, shown here to change before beginning), or nil for
    /// a normal setup. Applied once, when the screen first appears.
    var prefill: SurpriseStory? = nil

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator

    private enum Step: Int, CaseIterable {
        // Hero comes before Premise — Matt's own ordering: who the story
        // is about should be settled before what it's really "about" in
        // the thematic sense.
        case genre, world, voice, hero, premise, review

        var title: String {
            switch self {
            case .genre: return "The Genre"
            case .world: return "The World"
            case .voice: return "The Voice"
            case .hero: return "Your Hero"
            case .premise: return "Premise and Flow"
            case .review: return "Begin Your Story"
            }
        }
    }

    @State private var step: Step = .genre
    @State private var appliedPrefill = false

    // MARK: Genre
    // No default selection — Primary Genre is a mandatory field the reader
    // has to actively choose (see `validationMessage(for:)`), not a silent
    // "Fantasy" starting point.
    @State private var primaryGenre: StoryGenreSelection? = nil
    @State private var secondaryGenres: [StoryGenreSelection] = []
    @State private var showingPrimaryPicker = false
    @State private var showingSecondaryPicker = false
    /// Shown under the secondary genres when choosing a primary genre removed some (see `dropSecondaryGenresThatDoNotFit`).
    @State private var genreNotice: String? = nil

    // MARK: World
    @State private var setting = ""
    @State private var timeframe = ""
    @State private var worldDetails = ""
    // Unlike the fields above, this one IS meant to start pre-selected —
    // Matt's own ask was a pick list "that defaults to light."
    @State private var worldBuildingDepth: StoryWorldBuildingDepth = .light

    // MARK: Voice
    // Tone/Style are set from the primary genre (`GenreCraftDefaults`) each time the genre changes, until the reader picks
    // their own in the tone and style list (`craftIsCustomized`); after that a new genre never replaces their choice.
    // Both are still required (see `validationMessage(for:)`); the list always keeps at least one tone selected.
    @State private var toneDescriptors: Set<StoryToneDescriptor> = [.whimsical]
    @State private var style: StoryStyle? = .literary
    @State private var craftIsCustomized = false
    @State private var showingToneStylePicker = false

    // MARK: Premise
    @State private var literaryTheme = ""
    // Pre-selected, same "defaults to a concrete value, not mandatory"
    // shape as `worldBuildingDepth` above — Matt's own ask was "Rising
    // Tension" as the default.
    @State private var storyFlow: StoryFlowKind = .risingTension

    // MARK: Hero
    // The hero and the romantic interest are each two boxes, a first name and who they are; `composedHero` and
    // `composedInterest` join them into the stored "Name, who they are" strings (see `StoryInput.composeHero`).
    @State private var heroName = ""
    @State private var heroAbout = ""
    /// "Myself" chosen above the hero's name (`HeroMyselfControl`): the name box then holds the saved first name, read-only.
    @State private var heroIsMyself = AppConfig.heroSelfEnabled
    @State private var romanticInterest = ""
    @State private var romanticAbout = ""
    @State private var heroArchetype: StoryHeroArchetype?
    @State private var heroMotivation = ""
    @State private var heroFlaw = ""

    @State private var isCreating = false
    @State private var errorMessage: String?
    /// Set when the end-of-setup moderation check refuses an answer (shown as an alert that jumps back to the
    /// step holding the flagged box).
    @State private var moderationBlocked: ModerationBlockedError?
    /// Set when the reader tries to move past a step with a required field
    /// left unsatisfied (see `validationMessage(for:)`) — shown in the
    /// footer, and cleared the moment that step's required field(s) are
    /// satisfied. Separate from `errorMessage` above, which is only ever
    /// about a failed story-creation request on the Review step.
    @State private var validationError: String?

    /// The text boxes across the steps, so the keyboard can be closed (and, for the one-line name boxes, moved along).
    private enum Field: Hashable {
        case setting, timeframe, worldDetails, theme
        case heroName, heroAbout, romanticName, romanticAbout, motivation, flaw
    }
    @FocusState private var focusedField: Field?

    var body: some View {
        VStack(spacing: 0) {
            progressHeader
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    switch step {
                    case .genre: genreStep
                    case .world: worldStep
                    case .voice: voiceStep
                    case .hero: heroStep
                    case .premise: premiseStep
                    case .review: reviewStep
                    }
                }
                .padding(20)
                // Tapping empty space closes the keyboard. Boxes and buttons are children, so they still take their own
                // taps first; `contentShape` makes the gaps between them count.
                .contentShape(Rectangle())
                .onTapGesture { focusedField = nil }
            }
            // Dragging the form down also closes the keyboard.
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
        // Moving to another step (or to the review) never carries the keyboard along.
        .onChange(of: step) { _, _ in focusedField = nil }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle(step.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { applyPrefillIfNeeded() }
        .sheet(isPresented: $showingPrimaryPicker) {
            GenrePickerView(isMultiSelect: false, singleSelection: $primaryGenre, multiSelection: .constant([]))
        }
        .sheet(isPresented: $showingSecondaryPicker) {
            GenrePickerView(isMultiSelect: true, excluding: primaryGenre, blendingWith: primaryGenre.map { [$0] } ?? [], singleSelection: .constant(nil), multiSelection: $secondaryGenres)
        }
        .sheet(isPresented: $showingToneStylePicker) {
            ToneStylePickerView(
                tones: $toneDescriptors, style: $style, isCustomized: $craftIsCustomized,
                genreName: primaryGenre?.displayName ?? "your genre", recommended: GenreCraftDefaults.recommended(for: primaryGenre)
            )
        }
        // Clears a shown validation error the moment its own field is
        // satisfied, rather than leaving a stale "Choose a primary genre"
        // message on screen after the reader has already fixed it.
        .onChange(of: primaryGenre) { _, _ in
            validationError = nil
            dropSecondaryGenresThatDoNotFit()
            keepStoryFlowInStep()
            applyRecommendedCraftIfNeeded()
        }
        .onChange(of: setting) { _, _ in validationError = nil }
        .onChange(of: toneDescriptors) { _, _ in validationError = nil }
        .onChange(of: style) { _, _ in validationError = nil }
        .onChange(of: heroName) { _, _ in validationError = nil }
        .onChange(of: heroAbout) { _, _ in validationError = nil }
        .onChange(of: romanticInterest) { _, _ in validationError = nil }
        .onChange(of: romanticAbout) { _, _ in validationError = nil }
        .moderationAlert($moderationBlocked) { blocked in
            if let target = stepHolding(blocked.issues.first?.field) { step = target }
        }
    }

    // MARK: - Chrome (progress header + footer)

    private var progressHeader: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule()
                    .fill(s.rawValue <= step.rawValue ? WPColor.amberDeep : WPColor.line)
                    .frame(height: 4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 10) {
            if step == .review {
                // A full, prominent "Back" — same weight every other
                // step's own Back button gets — rather than a small text
                // link easy to miss, so it's obvious this screen isn't a
                // dead end and every earlier answer can still be changed.
                SecondaryPillButton(title: "Back") { goBack() }
                    .disabled(isCreating)
                if isCreating {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Writing your opening scene...")
                            .font(.wpSans(12, weight: .semibold))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                }
                PrimaryPillButton(title: "Begin Your Story", systemImage: "sparkle") {
                    createStory { story in
                        path = NavigationPath()
                        path.append(StoryRoute(storyID: story.id))
                    }
                }
                .disabled(isCreating)
                SecondaryPillButton(title: "Begin Your Story in Audio Only Mode", systemImage: "headphones") {
                    createStory { story in nav.presentAudioMode(for: story.id) }
                }
                .disabled(isCreating)
                if let errorMessage {
                    Text(errorMessage)
                        .font(.wpSans(11.5, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            } else {
                if let validationError {
                    Text(validationError)
                        .font(.wpSans(11.5, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                HStack(spacing: 12) {
                    if step != .genre {
                        SecondaryPillButton(title: "Back") { goBack() }
                    }
                    PrimaryPillButton(title: "Continue") { attemptGoForward() }
                }
            }
        }
        .padding(20)
    }

    /// This step's unmet requirement, in plain language — `nil` when the
    /// step has nothing required, or everything required is already
    /// satisfied. `attemptGoForward()` is the only caller; checked fresh
    /// on every tap of "Continue" rather than gating the button's
    /// `disabled` state, so a reader who taps it while something's still
    /// missing sees exactly what's wrong instead of a button that just
    /// silently won't respond.
    private func validationMessage(for step: Step) -> String? {
        switch step {
        case .genre:
            return primaryGenre == nil ? "Choose a primary genre to continue." : nil
        case .world:
            return setting.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "Tell us where the story takes place to continue."
                : nil
        case .voice:
            if toneDescriptors.isEmpty { return "Pick at least one tone to continue." }
            if style == nil { return "Pick a style to continue." }
            return nil
        case .hero:
            // Myself (the default) needs a first name, a selfie and Allow Selfie in Cover Art turned on; the screen shows "Edit your profile..." until they exist.
            if heroIsMyself && AppConfig.heroSelfEnabled && !UserProfile.shared.isReadyToBeHero {
                return UserProfile.myselfNeedsProfileMessage
            }
            let nameText = heroName.trimmingCharacters(in: .whitespacesAndNewlines)
            if nameText.isEmpty { return "Name your hero to continue." }
            // The name box takes a first name and no comma; who they are goes in the box below it.
            if nameText.contains(",") || nameText.contains("\u{FF0C}") {
                return "Type just your hero's name in the first box, with no comma. Who they are goes in the next box."
            }
            // First names only (hero, and the romantic interest when it is shown); the descriptions are left alone.
            if let problem = NameCheck.problem(forName: nameText) { return "Your hero: " + problem }
            if isRomanceStory {
                let interestName = romanticInterest.trimmingCharacters(in: .whitespacesAndNewlines)
                if !interestName.isEmpty {
                    if interestName.contains(",") || interestName.contains("\u{FF0C}") {
                        return "Romantic interest: type just their name in the first box, with no comma. Who they are goes in the next box."
                    }
                    if let problem = NameCheck.problem(forName: interestName) { return "Romantic interest: " + problem }
                } else if !StoryInput.cleanedDescription(romanticAbout).isEmpty {
                    return "Romantic interest: add their name, or clear the description to let the AI invent one."
                }
            }
            // The hero needs a descriptor or occupation.
            if StoryInput.cleanedDescription(heroAbout).isEmpty {
                let example = HeroInput((inputHints ?? StoryInputHint.general).hero).about
                return "Your hero needs a descriptor or occupation. Say who they are in the second box, like \"\(example)\"."
            }
            return nil
        case .premise, .review:
            // Premise stays optional — falls back to a generic literary
            // theme at story-creation time.
            return nil
        }
    }

    private func attemptGoForward() {
        if let message = validationMessage(for: step) {
            validationError = message
            return
        }
        validationError = nil
        step = Step(rawValue: step.rawValue + 1) ?? .review
    }

    private func goBack() {
        validationError = nil
        step = Step(rawValue: step.rawValue - 1) ?? .genre
    }

    // MARK: - Step 1: Genre

    private var genreStep: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Primary Genre",
                    isRequired: true,
                    description: "Sets the story's core genre — shapes its tone, tropes, and structure, and is also what the AI illustrates the cover art around."
                )
                Button { showingPrimaryPicker = true } label: {
                    pickerRow(title: primaryGenre?.displayName ?? "Choose a genre")
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Secondary Genres",
                    isRequired: false,
                    description: "Blend in one or two more genres for a hybrid story — e.g. Mystery + Romance."
                )

                if !secondaryGenres.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(secondaryGenres) { selection in
                                HStack(spacing: 6) {
                                    Text(selection.displayName)
                                    Button {
                                        secondaryGenres.removeAll { $0 == selection }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                    }
                                }
                                .font(.wpSans(13, weight: .bold))
                                .foregroundStyle(WPColor.onAccent)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(WPColor.teal))
                            }
                        }
                    }
                }

                Button { genreNotice = nil; showingSecondaryPicker = true } label: {
                    pickerRow(title: secondaryGenres.isEmpty ? "Add secondary genres" : "Edit secondary genres")
                }
                .buttonStyle(.plain)

                if let genreNotice {
                    Text(genreNotice)
                        .font(.wpSans(13))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Genre-specific example text for the Hero, location and timeframe boxes

    /// The examples for the primary genre when it is one of the six that Mini Story shares (same text in both flows);
    /// nil for the other genres, which keep the general examples below.
    private var inputHints: StoryInputHints? { StoryInputHint.hints(for: primaryGenre?.category) }
    private var heroNamePlaceholder: String { (inputHints ?? StoryInputHint.general).heroNamePlaceholder }
    private var heroAboutPlaceholder: String { (inputHints ?? StoryInputHint.general).heroAboutPlaceholder }

    /// The stored hero string, "Name, who they are", from the two hero boxes.
    private var composedHero: String { StoryInput.composeHero(name: heroName, description: heroAbout) }

    /// The stored romantic-interest string, or nil when the reader left both boxes blank (the AI invents one).
    private var composedInterest: String? {
        guard isRomanceStory else { return nil }
        let text = StoryInput.composeHero(name: romanticInterest, description: romanticAbout)
        return text.isEmpty ? nil : text
    }
    private var locationPlaceholder: String { inputHints?.placePlaceholder ?? "e.g. a medieval coastal kingdom" }
    private var timeframePlaceholder: String { inputHints?.timeframePlaceholder ?? "e.g. late autumn, several years after the war" }

    // MARK: - Step 2: World

    private var worldStep: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Where does it take place?",
                    isRequired: true,
                    description: "Grounds every scene — the AI builds the story's locations and atmosphere around this."
                )
                TextField(locationPlaceholder, text: $setting, axis: .vertical)
                    .focused($focusedField, equals: .setting)
                    .lineLimit(2...5)
                    .font(.wpSerifItalic(16))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "In What Timeframe Does It Take Place?",
                    isRequired: false,
                    description: "Anchors the story in time — an era, a season, or how long ago it's set."
                )
                TextField(timeframePlaceholder, text: $timeframe, axis: .vertical)
                    .focused($focusedField, equals: .timeframe)
                    .lineLimit(1...3)
                    .font(.wpSerifItalic(15))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Anything Else About the World?",
                    isRequired: false,
                    description: "History, politics, culture, the rules of the world — anything worth the AI knowing as it writes."
                )
                TextField(inputHints?.worldDetailsPlaceholder ?? StoryInputHint.general.worldDetailsPlaceholder, text: $worldDetails, axis: .vertical)
                    .focused($focusedField, equals: .worldDetails)
                    .lineLimit(2...5)
                    .font(.wpSerifItalic(15))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "World-Building Depth",
                    isRequired: false,
                    description: "How much invented world detail — history, politics, culture — actually surfaces in the writing. Defaults to Light."
                )
                chipWrap(StoryWorldBuildingDepth.allCases) { option in
                    Button { worldBuildingDepth = option } label: {
                        TonePill(title: option.rawValue, isSelected: worldBuildingDepth == option)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Step 3: Voice (Tone / Style)

    private var voiceStep: some View {
        let genreName = primaryGenre?.displayName ?? "your genre"
        return VStack(alignment: .leading, spacing: 18) {
            fieldHeader(
                "Tone and Style",
                isRequired: true,
                description: craftIsCustomized
                    ? "You've chosen your own tone and style for this story."
                    : "We've picked the tone and style that suit \(genreName). Most stories read best this way, but you can change them."
            )

            VStack(alignment: .leading, spacing: 16) {
                craftSummary(label: "Tone", items: GenreCraftDefaults.ordered(toneDescriptors).map { CraftItem(name: $0.rawValue, definition: $0.definition) })
                Divider()
                craftSummary(label: "Style", items: style.map { [CraftItem(name: $0.rawValue, definition: $0.definition)] } ?? [])
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))

            Button { showingToneStylePicker = true } label: {
                pickerRow(title: "See all tones and styles")
            }
            .buttonStyle(.plain)

            if craftIsCustomized {
                Button {
                    let recommended = GenreCraftDefaults.recommended(for: primaryGenre)
                    toneDescriptors = Set(recommended.tones)
                    style = recommended.style
                    craftIsCustomized = false
                } label: {
                    Text("Use the recommendation for \(genreName)")
                        .font(.wpSans(14, weight: .bold))
                        .foregroundStyle(WPColor.amberDeep)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// One labeled group in the Voice step's summary card: each choice's name with its one-line explanation beneath.
    private struct CraftItem: Identifiable {
        let name: String
        let definition: String
        var id: String { name }
    }

    private func craftSummary(label: String, items: [CraftItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: label)
            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.wpSans(15.5, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text(item.definition)
                        .font(.wpSans(13))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Sets tone and style from the primary genre unless the reader has picked their own.
    private func applyRecommendedCraftIfNeeded() {
        guard !craftIsCustomized, primaryGenre != nil else { return }
        let recommended = GenreCraftDefaults.recommended(for: primaryGenre)
        toneDescriptors = Set(recommended.tones)
        style = recommended.style
    }

    // MARK: - Step 4: Premise (Story Flow, literary theme)

    private var premiseStep: some View {
        VStack(alignment: .leading, spacing: 26) {
            // Story Flow (Required) is shown before Theme (Optional) —
            // Matt's own call, required fields leading optional ones on
            // this step, same reasoning as `reviewStep`'s row order below.
            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Story Flow",
                    // Required, not optional, per Matt's own call — even
                    // though it can never actually be left blank (it's
                    // pre-selected to Rising Tension, same "always has a
                    // concrete value" shape as `worldBuildingDepth`).
                    // Marking it Required here is purely about signaling
                    // its importance to the reader, not a gate
                    // `validationMessage(for:)` needs to enforce — there's
                    // nothing for it to check.
                    isRequired: true,
                    description: storyFlowDescription
                )
                VStack(spacing: 8) {
                    ForEach(StoryFlowKind.flowChoices(for: primaryGenre)) { flow in
                        storyFlowOption(flow)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Theme",
                    isRequired: false,
                    description: "The underlying idea this story explores — not a plot summary. Leave blank and the AI will find one as the story unfolds."
                )
                TextField("e.g. the cost of forbidden knowledge", text: $literaryTheme, axis: .vertical)
                    .focused($focusedField, equals: .theme)
                    .lineLimit(2...5)
                    .font(.wpSerifItalic(16))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }
        }
    }

    /// The text under "Story Flow": for a Mystery story, the kinds of mystery on offer; for a genre with its own flows, those;
    /// otherwise the general flows.
    private var storyFlowDescription: String {
        if StoryFlowKind.flowChoices(for: primaryGenre) != StoryFlowKind.pickerCases {
            if primaryGenre?.category == .mystery {
                return "The kind of mystery this is, and the shape its parts follow, phase by phase. The opening situation and the answer are chosen for you, so the story still surprises you."
            }
            return "The kind of story this is, and the shape its parts follow, phase by phase. We've put the best fit for your genre first, and the AI's suggestions shift to match wherever the story is in it."
        }
        return "The narrative shape your parts are paced against, phase by phase — the AI's suggestions shift to match wherever the story currently is in it. Defaults to Rising Tension."
    }

    /// Resets the chosen flow to the recommended one whenever the genre or the sub-genre changes: a Mystery story gets the
    /// first Mystery flow that fits, a story in a genre with its own flows gets the recommended one (it is first in the
    /// list), and any other genre uses the general list. The reader can still pick a different flow on the Story Flow screen
    /// afterwards; it stays until they change the genre or sub-genre again.
    private func keepStoryFlowInStep() {
        let choices = StoryFlowKind.flowChoices(for: primaryGenre)
        storyFlow = choices.first ?? .risingTension
    }

    /// One selectable row in the Story Flow list — a radio-style pick
    /// (exactly one flow applies to a story, unlike Tone's multi-select
    /// chips), styled as its own bordered card rather than `TonePill`
    /// since a flow's `summary` runs a full sentence and needs room a
    /// compact pill doesn't have.
    private func storyFlowOption(_ flow: StoryFlowKind) -> some View {
        let isSelected = storyFlow == flow
        return Button {
            storyFlow = flow
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? WPColor.amberDeep : WPColor.inkFaint)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(flow.displayName)
                        .font(.wpSerifItalic(15))
                        .foregroundStyle(WPColor.ink)
                    Text(flow.summary)
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? WPColor.amberDeep : WPColor.line, lineWidth: isSelected ? 2 : 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 5: Hero

    private var heroStep: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Your Hero",
                    isRequired: true,
                    description: "Your hero's first name, then who they are: the AI writes your story around them by name from the very first scene."
                )
                HeroMyselfControl(isMyself: $heroIsMyself, name: $heroName)
                if heroIsMyself && AppConfig.heroSelfEnabled {
                    HeroMyselfDetail(name: heroName)
                } else {
                    TextField(heroNamePlaceholder, text: $heroName)
                        .focused($focusedField, equals: .heroName)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .heroAbout }
                        .font(.wpSerifItalic(16))
                        .padding(14)
                        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                }
                TextField(heroAboutPlaceholder, text: $heroAbout)
                    .focused($focusedField, equals: .heroAbout)
                    .submitLabel(.next)
                    .onSubmit { focusedField = isRomanceStory ? .romanticName : .motivation }
                    .font(.wpSerifItalic(16))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }

            // Revealed only when the primary or a secondary genre is Romance
            // (or a romantic subgenre such as Romantic Fantasy).
            if isRomanceStory {
                VStack(alignment: .leading, spacing: 10) {
                    fieldHeader(
                        "Hero's Romantic Interest",
                        isRequired: false,
                        description: "Who your hero falls for. The hero above is the main character. Give a first name, then a few words on who they are, like \"a shepherd\" or \"a woman who runs the inn\", to choose their gender. Leave both blank and the AI will invent one."
                    )
                    TextField("e.g. Jimmy", text: $romanticInterest)
                        .focused($focusedField, equals: .romanticName)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .romanticAbout }
                        .font(.wpSerifItalic(16))
                        .padding(14)
                        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                    TextField("e.g. a shepherd", text: $romanticAbout)
                        .focused($focusedField, equals: .romanticAbout)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .motivation }
                        .font(.wpSerifItalic(16))
                        .padding(14)
                        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Archetype",
                    isRequired: false,
                    description: "A general character type — the fallen mentor, the reluctant chosen one — that guides how your hero is written. Tap again to clear."
                )
                chipWrap(StoryHeroArchetype.allCases) { option in
                    Button {
                        heroArchetype = (heroArchetype == option) ? nil : option
                    } label: {
                        TonePill(title: option.rawValue, isSelected: heroArchetype == option)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Motivation",
                    isRequired: false,
                    description: "What your hero wants — gives the AI something concrete to drive the plot toward."
                )
                TextField("e.g. to learn what really happened to their mentor", text: $heroMotivation, axis: .vertical)
                    .focused($focusedField, equals: .motivation)
                    .lineLimit(2...4)
                    .font(.wpSerifItalic(15))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }

            VStack(alignment: .leading, spacing: 10) {
                fieldHeader(
                    "Flaw",
                    isRequired: false,
                    description: "What holds your hero back, or gets in their own way — gives the AI something for the story to test."
                )
                TextField("e.g. trusts their own judgment too much to ask for help", text: $heroFlaw, axis: .vertical)
                    .focused($focusedField, equals: .flaw)
                    .lineLimit(2...4)
                    .font(.wpSerifItalic(15))
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
            }
        }
    }

    // MARK: - Step 6: Review

    private var reviewStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            summaryRow(label: "Story Length", value: storyType.displayName)
            summaryRow(label: "Genre", value: genreSummaryText)
            summaryRow(label: "Setting", value: setting.isEmpty ? "a place not yet named" : setting)
            if !timeframe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                summaryRow(label: "Timeframe", value: timeframe)
            }
            if !worldDetails.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                summaryRow(label: "World Details", value: worldDetails)
            }
            summaryRow(label: "World-Building Depth", value: worldBuildingDepth.rawValue)
            summaryRow(label: "Tone", value: toneDescriptors.isEmpty ? "—" : toneDescriptors.map(\.rawValue).sorted().joined(separator: ", "))
            summaryRow(label: "Style", value: style?.rawValue ?? "—")
            summaryRow(label: "Hero", value: heroSummaryText)
            // Story Flow (Required) before Theme (Optional) — mirrors
            // `premiseStep`'s own field order, Matt's own call.
            summaryRow(label: "Story Flow", value: storyFlow.displayName)
            summaryRow(label: "Theme", value: literaryTheme.isEmpty ? "—" : literaryTheme)
        }
        .padding(16)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }

    private var genreSummaryText: String {
        // `validationMessage(for:)` never lets the reader reach Review
        // without a primary genre chosen — "No genre selected" here would
        // only ever show up if that guard was somehow bypassed, so it's
        // deliberately not a silent "Fantasy" default standing in for a
        // now-mandatory field.
        var text = primaryGenre?.displayName ?? "No genre selected"
        if !secondaryGenres.isEmpty {
            text += " + " + secondaryGenres.map(\.displayName).joined(separator: ", ")
        }
        return text
    }

    /// True when the primary or a secondary genre is Children's Fiction.
    private var isChildrensStory: Bool {
        primaryGenre?.category == .childrens || secondaryGenres.contains { $0.category == .childrens }
    }

    /// True when the primary or a secondary genre is Romance or a romantic
    /// subgenre. Never true for a Children's story: there is no romantic interest to ask for, and the writer is
    /// told to leave romance out.
    private var isRomanceStory: Bool {
        guard !isChildrensStory else { return false }
        return (primaryGenre?.isRomance ?? false) || secondaryGenres.contains { $0.isRomance }
    }

    /// Choosing or changing the primary genre can leave secondary genres that no longer fit a Children's story (or a
    /// Children's secondary genre next to a primary genre that does not suit it). Removes them and says so.
    private func dropSecondaryGenresThatDoNotFit() {
        guard let primary = primaryGenre else { return }
        var kept = secondaryGenres
        if primary.category == .childrens || kept.contains(where: { $0.category == .childrens }) {
            if !primary.suitsChildrensBlend {
                kept = kept.filter { $0.category != .childrens }
            } else {
                kept = kept.filter { $0.suitsChildrensBlend }
            }
        }
        guard kept != secondaryGenres else { return }
        let removed = secondaryGenres.count - kept.count
        secondaryGenres = kept
        genreNotice = removed == 1
            ? "One secondary genre was removed because it does not suit a Children's story."
            : "\(removed) secondary genres were removed because they do not suit a Children's story."
    }

    private var heroSummaryText: String {
        // `validationMessage(for:)` never lets the reader reach Review
        // without naming their hero — same defensive-backstop reasoning as
        // `genreSummaryText`'s "No genre selected" above, never expected
        // to actually show up.
        var text = heroName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "No hero named" : composedHero
        if let heroArchetype { text += " (\(heroArchetype.rawValue))" }
        if let interest = composedInterest { text += ", romantic interest: \(interest)" }
        return text
    }

    private func summaryRow(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            SectionLabel(text: label)
            Text(value)
                .font(.wpSerifItalic(15))
                .foregroundStyle(WPColor.ink)
        }
    }

    // MARK: - Shared step helpers

    /// Small "Required"/"Optional" badge shown next to a field's label —
    /// added so the reader can tell at a glance, before filling anything
    /// in, which fields this flow actually needs (Primary Genre, Setting,
    /// Tone, Style, Your Hero — see `validationMessage(for:)`) versus
    /// which are only there to enrich the story further if the reader
    /// wants to.
    private struct RequirementBadge: View {
        var isRequired: Bool
        var body: some View {
            Text(isRequired ? "Required" : "Optional")
                .font(.wpSans(9.5, weight: .bold))
                .tracking(0.4)
                .foregroundStyle(isRequired ? WPColor.onAccent : WPColor.inkFaint)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(isRequired ? WPColor.amberDeep : WPColor.line, in: Capsule())
        }
    }

    /// A field's header — its label, a Required/Optional badge, and a
    /// short description of how it actually shapes the generated story —
    /// used at the top of every field in this flow so the reader isn't
    /// guessing whether a field matters, or what filling it in (or
    /// skipping it) will actually do, before they've written anything.
    private func fieldHeader(_ title: String, isRequired: Bool, description: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                SectionLabel(text: title)
                RequirementBadge(isRequired: isRequired)
            }
            Text(description)
                .font(.wpSans(12))
                .foregroundStyle(WPColor.inkSoft)
        }
    }

    private func pickerRow(title: String) -> some View {
        HStack {
            Text(title)
                .font(.wpSerifItalic(15))
                .foregroundStyle(WPColor.ink)
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(WPColor.inkFaint)
        }
        .padding(14)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }

    /// A flowing chip layout for a fixed `CaseIterable` option set
    /// (Tone/Style/Archetype) — an adaptive `LazyVGrid` rather than
    /// a fixed-column one, so a short label ("Epic") and a long one
    /// ("Mentor-Turned-Protagonist") each take only the row space they
    /// need instead of every chip being forced into equal-width columns.
    private func chipWrap<T: Identifiable, Content: View>(_ items: [T], @ViewBuilder content: @escaping (T) -> Content) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            ForEach(items) { item in
                content(item)
            }
        }
    }

    /// Fills every answer from a Surprise Me pick (once), so the reader can step through and change anything.
    private func applyPrefillIfNeeded() {
        guard let prefill, !appliedPrefill else { return }
        appliedPrefill = true
        // A Surprise Me pick carries its own tone and style; a later change of genre must not replace them.
        craftIsCustomized = true
        primaryGenre = StoryGenreSelection(category: prefill.category, subgenre: prefill.subgenre)
        secondaryGenres = []
        setting = prefill.place
        timeframe = prefill.timeframe
        worldDetails = prefill.worldDetails ?? ""
        toneDescriptors = Set(prefill.tones)
        style = prefill.style
        literaryTheme = prefill.premise ?? ""
        heroIsMyself = prefill.heroIsMyself && AppConfig.heroSelfEnabled
        heroName = prefill.heroName
        heroAbout = prefill.heroAbout
        romanticInterest = prefill.interestName ?? ""
        romanticAbout = prefill.interestAbout ?? ""
    }

    private func createStory(onCreated: @escaping (Story) -> Void) {
        errorMessage = nil
        isCreating = true
        let resolvedLiteraryTheme = literaryTheme.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? SurprisePicker.defaultPremise(for: primaryGenre?.category)
            : literaryTheme
        let trimmedTimeframe = timeframe.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedWorldDetails = worldDetails.trimmingCharacters(in: .whitespacesAndNewlines)
        let details = StoryRichSetupDetails(
            // `primaryGenre`/`style` are mandatory fields the reader can't
            // get past their own step without choosing (see
            // `validationMessage(for:)`) — these `??` fallbacks are a
            // defensive backstop only, never expected to actually fire.
            primaryGenre: primaryGenre ?? StoryGenreSelection(category: .fantasy, subgenre: nil),
            secondaryGenres: secondaryGenres,
            toneDescriptors: GenreCraftDefaults.ordered(toneDescriptors),
            style: style ?? .literary,
            literaryTheme: resolvedLiteraryTheme,
            heroArchetype: heroArchetype,
            heroMotivation: heroMotivation.trimmingCharacters(in: .whitespacesAndNewlines),
            heroFlaw: heroFlaw.trimmingCharacters(in: .whitespacesAndNewlines),
            timeframe: trimmedTimeframe.isEmpty ? nil : trimmedTimeframe,
            worldDetails: trimmedWorldDetails.isEmpty ? nil : trimmedWorldDetails,
            worldBuildingDepth: worldBuildingDepth,
            storyFlow: StoryFlowKind.flowChoices(for: primaryGenre).contains(storyFlow) ? storyFlow : (StoryFlowKind.flowChoices(for: primaryGenre).first ?? .risingTension),
            romanticInterest: composedInterest
        )
        Task {
            do {
                let story = try await appState.newStory(
                    richDetails: details, heroName: composedHero, setting: setting, isMultiUser: isMultiUser,
                    storyType: storyType, heroIsSelf: heroIsMyself && AppConfig.heroSelfEnabled
                )
                isCreating = false
                onCreated(story)
            } catch {
                isCreating = false
                if let blocked = error as? ModerationBlockedError {
                    moderationBlocked = blocked
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// The setup step that holds a flagged box, so "Edit My Answers" lands on it.
    private func stepHolding(_ field: ModerationFieldID?) -> Step? {
        switch field {
        case .setting, .timeframe, .worldDetails: return .world
        case .heroName, .romanticInterest, .heroMotivation, .heroFlaw: return .hero
        case .literaryTheme: return .premise
        default: return nil
        }
    }
}
