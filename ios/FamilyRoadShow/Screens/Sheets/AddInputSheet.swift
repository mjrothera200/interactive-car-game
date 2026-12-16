import SwiftUI

struct AddInputSheet: View {
    var storyID: RoadGame.ID
    /// nil = adding a new fragment at the end of the story (the ordinary
    /// "Your Turn" flow, with a choice of continuing in the same chapter, a
    /// new chapter, or ending the story). Non-nil = the reader paged back to
    /// an already-written fragment and wants to change that one in place
    /// instead — the whole sheet relabels itself accordingly, and none of
    /// the three-way choice below applies. Either way, when non-nil, this
    /// sheet offers its Rewrite / Adjustments / Manual Edit tabs.
    var editingFragment: PageRef?
    /// Called after a successful submit (continue, change, start a new
    /// chapter, OR end the story) — just closes this sheet, staying on the
    /// Reading Pane. Ending the story lands here too, not on some separate
    /// "leave the Reading Pane" path — the whole point is the reader stays
    /// right where they are, now on the final page, to read the ending that
    /// was just written. The `Bool` is true only when this particular
    /// submit was "End the Story" — the caller uses it to show "Update
    /// Cover Art and Title" front and center on that one page, right after
    /// it happens, rather than any other time.
    var onFinished: (_ didEndStory: Bool) -> Void
    /// Called when the reader taps "Pause it Here and Come Back Later" —
    /// leaves the Reading Pane entirely, with the story left exactly as it
    /// is, not marked complete.
    var onPaused: () -> Void
    /// True once writing one more fragment would land this story on its
    /// plan's fragment cap — set by `StoryReadingView.mustEndStoryOnly`.
    /// Only meaningful when `!isEditingExisting` (adding new content);
    /// forces `mode` to `.endStory` and hides the three-way picker, so
    /// "Same Chapter" and "New Chapter" — both of which would use up the
    /// story's last allowed fragment slot — are never offered once this
    /// is true. Defaults to `false` so every existing call site still
    /// compiles unchanged.
    var forceEndStoryOnly: Bool = false

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    /// The three things this sheet can do when adding new content (as
    /// opposed to changing something already written — see
    /// `editingFragment`). Presented as a segmented control rather than the
    /// old "Start a New Chapter" toggle, now that there's a third option.
    private enum ContinuationMode: Hashable {
        case sameChapter, newChapter, endStory
    }

    /// The three tabs of the Change dialog (only when `isEditingExisting`): rewrite the part from another direction,
    /// adjust it (to come), or edit the text by hand.
    private enum ChangeMode: Hashable {
        case rewrite, adjustments, manualEdit
    }

    @State private var mode: ContinuationMode = .sameChapter
    @State private var changeMode: ChangeMode = .rewrite
    @State private var proposal: String = ""
    @State private var newChapterTitle: String = ""
    /// Set once the sheet has applied the phase-change suggestion (New Chapter pre-selected, name prefilled), so it
    /// happens only when the sheet opens and the reader's own later choices are never overridden.
    @State private var appliedPhaseSuggestion = false
    /// The "Story so far" recap sheet opened from the link under the header (only offered when a recap exists).
    @State private var showRecap = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    /// The suggestion chip the reader last tapped. While `proposal` still equals it, the text came from the
    /// app and is not sent for moderation; typing or editing anything makes it the reader's own text.
    @State private var chosenChip: String?
    /// Set when the moderation check refuses what the reader typed (shown as an alert).
    @State private var moderationBlocked: ModerationBlockedError?
    /// Fetched fresh the first time the reader switches to "End the Story"
    /// — see `fetchConclusionSuggestions()`. Nothing earlier in the flow
    /// already asked the model for ending ideas the way it does for
    /// "what happens next" ones, so unlike `suggestionChips`' other two
    /// modes, there's no story-stored fallback to read this from instead.
    @State private var conclusionSuggestions: [String] = []
    @State private var isFetchingConclusions = false

    private var isEditingExisting: Bool { editingFragment != nil }
    /// Whether this story has anything to show under "Adjustments": suggested changes (Short and Long Story) or
    /// the character rename (Mini Story). Otherwise the tab is not offered at all.
    private var adjustmentsAvailable: Bool { story?.richDetails != nil || appState.canRenameCharacters(in: storyID) }
    private var story: RoadGame? { appState.story(with: storyID) }

    /// True once the fragment being changed has used its one AI change: only Manual Edit is left for it.
    private var aiChangeUsed: Bool {
        guard let ref = editingFragment, let story,
              story.chapters.indices.contains(ref.chapterIndex),
              story.chapters[ref.chapterIndex].fragments.indices.contains(ref.fragmentIndex) else { return false }
        return story.chapters[ref.chapterIndex].fragments[ref.fragmentIndex].hasBeenChanged
    }

    /// A Mini Story (written on the device) has no "Rewrite" tab: its plot is chosen from the three offered choices, so
    /// there is no open text box to describe another direction. Only Adjustments and Manual Edit are offered for it.
    private var rewriteAvailable: Bool {
        guard let story else { return true }
        if let type = story.storyType { return type != .microfiction }
        return story.richDetails != nil
    }

    /// The tab chosen in the picker; "Rewrite" is never selected when it is not offered.
    private var selectableChangeMode: ChangeMode {
        if changeMode == .rewrite && !rewriteAvailable { return adjustmentsAvailable ? .adjustments : .manualEdit }
        return changeMode
    }

    /// The tab actually showing: Manual Edit whenever the one AI change is used up.
    private var activeChangeMode: ChangeMode { aiChangeUsed ? .manualEdit : selectableChangeMode }

    /// The ideas "Rewrite" offers: the ones on offer when this part was first written that were NOT used for it.
    /// If the reader typed or edited their own idea it matches none of them, so all of them are offered. Empty when
    /// none were stored (the opening part, or a story saved before this existed); typing is always possible.
    private var rewriteOptions: [String] {
        guard let story else { return [] }
        let offered = (story.lastIdeaOptions ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let used = (story.lastChosenIdea ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return used.isEmpty ? offered : offered.filter { $0.lowercased() != used }
    }

    /// Mode 2 ("Advanced Templating"): the story's plot is written by templates, so
    /// the reader picks one of the three code-written choices instead of typing or
    /// speaking an idea. (Changing an earlier part still allows typing.)
    private var choicesOnly: Bool {
        !isEditingExisting && AppConfig.localLLMMode == .template && story?.templateState != nil
    }

    /// The suggestion chips for whichever mode is active. "Same Chapter"
    /// and "New Chapter" both read the story's own AI-generated "what
    /// happens next" ideas from the most recent generation call (see
    /// `Story.suggestedNextIdeas`) — "End the Story" has its own separate
    /// on-demand fetch instead (see `conclusionSuggestions`).
    ///
    /// Deliberately no generic `MockData` fallback here, for either case:
    /// `suggestedNextIdeas` reflects whatever was most recently generated
    /// for the story's current tip, which has nothing to do with a canned,
    /// story-agnostic suggestion — showing one of those as if it were a
    /// real idea for THIS story is worse than showing nothing, whether the
    /// reader is continuing at the end or changing an older fragment.
    /// Nothing shows at all until the story actually has real ideas of its
    /// own on file (see the empty-check around this sheet's chip row).
    private var suggestionChips: [String] {
        if isEditingExisting { return rewriteOptions }
        if mode == .endStory { return conclusionSuggestions }
        return story?.suggestedNextIdeas ?? []
    }

    /// The `StoryFlowKind` phase the NEXT fragment (whichever of
    /// "Same Chapter"/"New Chapter" is picked — both just add the next
    /// fragment to the story's flat count, see `Story.fragmentCount`) will
    /// fall into, so the reader can see it before typing or picking their
    /// own idea — the whole point of a story flow is that they can lean
    /// into "we're in the Complication phase" as easily as the AI can.
    /// `nil` whenever there's no flow to show: editing an existing
    /// fragment, ending the story (no "next phase" once it's over), or
    /// any story without a `storyFlow` (Microfiction, Local, or one that
    /// predates this field — see `StoryRichSetupDetails.storyFlow`'s own
    /// doc comment).
    private var currentFlowPhase: (flowName: String, phase: StoryFlowPhase)? {
        guard !isEditingExisting, mode != .endStory,
              let story,
              let flow = story.richDetails?.storyFlow,
              let fragmentCap = story.storyType?.fragmentCap else {
            return nil
        }
        let phase = flow.phase(forFragmentNumber: story.fragmentCount + 1, fragmentCap: fragmentCap)
        return (flow.displayName, phase)
    }

    /// The phase the next fragment falls in, when it differs from the phase of the fragment just written: a good place
    /// for a new chapter. nil when there is no flow, nothing to add, or the phase has not changed. Not offered when
    /// the cap leaves only "End the Story", for Mode 2 (no New Chapter choice) or for an empty story.
    private var phaseChange: (flow: StoryFlowKind, phase: StoryFlowPhase)? {
        guard !isEditingExisting, !forceEndStoryOnly, !choicesOnly,
              let story,
              story.fragmentCount > 0,
              let flow = story.richDetails?.storyFlow,
              let fragmentCap = story.storyType?.fragmentCap else {
            return nil
        }
        let next = story.fragmentCount + 1
        guard flow.beginsNewPhase(atFragmentNumber: next, fragmentCap: fragmentCap) else { return nil }
        return (flow, flow.phase(forFragmentNumber: next, fragmentCap: fragmentCap))
    }

    /// A chapter name that fits the phase the next fragment falls in (used to prefill the "New Chapter" box), or "".
    private var suggestedChapterName: String {
        guard let story, let flow = story.richDetails?.storyFlow, let fragmentCap = story.storyType?.fragmentCap else { return "" }
        // The title the model proposed with the latest part comes first; the flow's own code-written names are the fallback.
        if let modelTitle = appState.modelSuggestedChapterTitle(for: story.id) { return modelTitle }
        let phase = flow.phase(forFragmentNumber: story.fragmentCount + 1, fragmentCap: fragmentCap)
        return flow.suggestedChapterTitle(for: phase, heroName: story.heroName, existingTitles: story.chapters.map { $0.title })
    }

    /// Short and Long Story only (the Mini Story has no free-text rewrite): once the reader has tapped one of the
    /// offered directions and not yet changed it, remind them the box below is theirs to edit or extend.
    private var showsEditSuggestionNote: Bool {
        isEditingExisting && story?.richDetails != nil && !choicesOnly && chosenChip != nil && proposal == chosenChip
    }

    /// The current on-file text for a fragment being edited — used to seed
    /// `ManualEditSheet` when the reader taps "Or Manually Edit This Text"
    /// below instead of describing the change as a prompt and waiting for
    /// a regeneration.
    private func fragmentText(for ref: PageRef) -> String {
        guard let story,
              story.chapters.indices.contains(ref.chapterIndex),
              story.chapters[ref.chapterIndex].fragments.indices.contains(ref.fragmentIndex) else {
            return ""
        }
        return story.chapters[ref.chapterIndex].fragments[ref.fragmentIndex].text
    }

    /// Validates first — a chapter title is required whenever "New Chapter"
    /// is selected (not otherwise), and the idea field is always required,
    /// whether typed by hand or filled in by tapping a suggestion chip
    /// (`proposal` is the same field either way — see the chip `Button`s
    /// below) — surfacing an inline error and stopping short of submitting
    /// if either is missing. Once past that, runs whichever generation call
    /// this sheet represents (change, continue, start a new chapter, or end
    /// the story), showing a loading state on the button while it's in
    /// flight and an error message in place if it fails — these are real
    /// network calls in `.live` mode, not instant mock text, so both states
    /// need to be visible rather than assumed away.
    private func submit() {
        errorMessage = nil

        if !isEditingExisting && mode == .newChapter && newChapterTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errorMessage = "Please enter a chapter name."
            return
        }
        guard !proposal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = isEditingExisting
                ? "Please describe how to change this part of the story."
                : (choicesOnly
                   ? "Please tap one of the choices above."
                   : mode == .endStory
                   ? "Please describe how the story ends, or tap one of the suggestions above."
                   : "Please type what happens next, or tap one of the suggestions above.")
            return
        }

        isSubmitting = true
        // A tapped suggestion came from the app and needs no moderation; anything typed or edited does.
        let check = !(chosenChip != nil && chosenChip == proposal)
        Task {
            do {
                if let ref = editingFragment {
                    try await appState.changeFragment(storyID, chapterIndex: ref.chapterIndex, fragmentIndex: ref.fragmentIndex, withPrompt: proposal, moderateInput: check)
                } else {
                    switch mode {
                    case .sameChapter:
                        try await appState.continueStory(storyID, withPrompt: proposal, moderateInput: check)
                    case .newChapter:
                        try await appState.startNewChapter(storyID, title: newChapterTitle, openingPrompt: proposal, moderateInput: check)
                    case .endStory:
                        try await appState.endStory(storyID, withPrompt: proposal, moderateInput: check)
                    }
                }
                isSubmitting = false
                onFinished(!isEditingExisting && mode == .endStory)
            } catch {
                isSubmitting = false
                if let blocked = error as? ModerationBlockedError {
                    moderationBlocked = blocked
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// Fetches three fresh "how should this end" ideas — called once, the
    /// first time the reader switches to "End the Story" mode (see the
    /// `.onChange` below), not on every switch back to it.
    private func fetchConclusionSuggestions() {
        guard !isFetchingConclusions else { return }
        errorMessage = nil
        isFetchingConclusions = true
        Task {
            do {
                conclusionSuggestions = try await appState.suggestConclusions(for: storyID)
            } catch {
                errorMessage = error.localizedDescription
            }
            isFetchingConclusions = false
        }
    }

    private var headerText: String {
        if isEditingExisting {
            switch activeChangeMode {
            case .rewrite: return "How should this part be rewritten?"
            case .adjustments: return "What would you like to adjust?"
            case .manualEdit: return "Edit this part by hand"
            }
        }
        switch mode {
        case .sameChapter: return "What happens next?"
        case .newChapter: return "What happens in the new chapter?"
        case .endStory: return "How do you want to end the story?"
        }
    }

    /// Only meaningful when `!isEditingExisting` — the one call site below
    /// already falls back to the plain "Or write your own twist..." prompt
    /// whenever editing an existing fragment, before this is ever read.
    private var proposalPlaceholder: String {
        switch mode {
        case .sameChapter: return "Or write your own twist..."
        case .newChapter: return "How does this chapter begin?"
        case .endStory: return "Or write your own ending..."
        }
    }

    private var primaryButtonTitle: String {
        if isEditingExisting { return "Rewrite this Part" }
        switch mode {
        case .sameChapter: return "Continue the Story"
        case .newChapter: return "Start the Chapter"
        case .endStory: return "End the Story"
        }
    }

    private var primaryButtonIcon: String {
        if isEditingExisting { return "pencil" }
        switch mode {
        case .sameChapter: return "arrow.right"
        case .newChapter: return "sparkles"
        case .endStory: return "flag.checkered"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetGrabber()
                .onAppear {
                    if forceEndStoryOnly && !isEditingExisting { mode = .endStory }
                }

            HStack(alignment: .top) {
                Text(headerText)
                    .font(.wpSerif(21, weight: .semibold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 14)

            if let flowPhase = currentFlowPhase {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "point.3.filled.connected.trianglepath.dotted")
                            .font(.system(size: 11, weight: .semibold))
                        Text("\(flowPhase.flowName) · \(flowPhase.phase.name) phase")
                            .font(.wpSans(11.5, weight: .bold))
                    }
                    .foregroundStyle(WPColor.tealDeep)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(WPColor.cream, in: Capsule())
                    Text(flowPhase.phase.guidance)
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
            }

            // "Story so far": a link to the recap of the story, so the writer can check what happened before choosing what
            // comes next. It opens a small sheet (an inline box would push the suggestions down and fight the keyboard)
            // and keeps whatever has been typed. Only when adding new content, and only when a recap was saved for the
            // newest part: without one nothing is shown and the screen is exactly as it was.
            if AppConfig.recapEnabled, !isEditingExisting, story?.hasRecap == true {
                Button { showRecap = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "text.quote")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Story so far")
                            .font(.wpSans(13, weight: .bold))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(WPColor.amberDeep)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows a short recap of the story")
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }

            // The three-way choice only applies when adding new content —
            // editing an already-written fragment is a single, separate
            // mode with no "which chapter" or "end the story" question.
            if !isEditingExisting && forceEndStoryOnly {
                // The plan's fragment cap is about to be reached —
                // "Same Chapter" and "New Chapter" would both use up the
                // story's last allowed fragment, so only "End the Story"
                // is offered; see `forceEndStoryOnly`'s doc comment.
                HStack(spacing: 6) {
                    Image(systemName: "flag.checkered").foregroundStyle(WPColor.amberDeep)
                    Text("You've reached this story's part limit — time to end it.")
                        .font(.wpSans(12.5, weight: .semibold))
                        .foregroundStyle(WPColor.inkSoft)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            } else if isEditingExisting {
                if aiChangeUsed {
                    Text("You've already used your one change for this part of the story. You can still edit the text by hand.")
                        .font(.wpSerifItalic(13))
                        .foregroundStyle(WPColor.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                } else {
                    Picker("", selection: Binding(get: { selectableChangeMode }, set: { changeMode = $0 }).animation()) {
                        if rewriteAvailable { Text("Rewrite").tag(ChangeMode.rewrite) }
                        if adjustmentsAvailable { Text("Adjustments").tag(ChangeMode.adjustments) }
                        Text("Manual Edit").tag(ChangeMode.manualEdit)
                    }
                    .pickerStyle(.segmented)
                    .tint(WPColor.amberDeep)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                }
            } else if !isEditingExisting {
                Picker("", selection: $mode.animation()) {
                    Text("Same Chapter").tag(ContinuationMode.sameChapter)
                    if !choicesOnly {
                        Text("New Chapter").tag(ContinuationMode.newChapter)
                    }
                    Text("End the Story").tag(ContinuationMode.endStory)
                }
                .pickerStyle(.segmented)
                .tint(WPColor.amberDeep)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }

            // Wrapped in a ScrollView (rather than a fixed VStack) because
            // this sheet's content height isn't fixed — the new-chapter
            // title field, the loading/suggestion row, and the inline
            // validation error all come and go — without this, taller
            // content could get cut off, the same class of bug fixed
            // earlier in the Share sheet. This sheet is presented at
            // `.large` for the same reason (see `StoryReadingView`).
            if isEditingExisting && activeChangeMode == .manualEdit, let ref = editingFragment {
                // No ScrollView here: the editor fills the height the dialog has left, and scrolls inside itself only
                // when the text is longer than that.
                ManualEditPanel(
                    storyID: storyID,
                    chapterIndex: ref.chapterIndex,
                    fragmentIndex: ref.fragmentIndex,
                    initialText: fragmentText(for: ref),
                    onSaved: { onFinished(false) }
                )
                .padding(.bottom, 24)
            } else if isEditingExisting && activeChangeMode == .adjustments, let ref = editingFragment, story?.richDetails != nil {
                // Short and Long Story: three AI-suggested small changes, fetched when the tab is opened.
                AdjustmentsPanel(
                    storyID: storyID,
                    chapterIndex: ref.chapterIndex,
                    fragmentIndex: ref.fragmentIndex,
                    onChanged: { onFinished(false) }
                )
            } else if isEditingExisting && activeChangeMode == .adjustments, let ref = editingFragment, appState.canRenameCharacters(in: storyID) {
                // Mini Story (Mode 2): the one adjustment is giving a character a new name.
                CharacterRenamePanel(
                    storyID: storyID,
                    chapterIndex: ref.chapterIndex,
                    fragmentIndex: ref.fragmentIndex,
                    onChanged: { onFinished(false) }
                )
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // `mode` only ever changes via the Picker above, which
                    // is itself hidden while editing an existing fragment —
                    // so `mode` can only be non-`.sameChapter` here when
                    // `!isEditingExisting` already.
                    if mode == .newChapter && !isEditingExisting {
                        if let change = phaseChange {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "bookmark.fill").font(.system(size: 11, weight: .semibold))
                                Text("The story moves into the \(change.phase.name) phase. A new chapter fits here, and you can change the name or keep going in the same chapter.")
                                    .font(.wpSans(12))
                            }
                            .foregroundStyle(WPColor.tealDeep)
                            .padding(.horizontal, 24)
                            .padding(.bottom, 10)
                        }
                        TextField("New chapter title", text: $newChapterTitle)
                            .font(.wpSerifItalic(15))
                            .padding(14)
                            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                            .padding(.horizontal, 24)
                            .padding(.bottom, 16)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if mode == .endStory && isFetchingConclusions {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Thinking of some endings...")
                                .font(.wpSans(12, weight: .semibold))
                                .foregroundStyle(WPColor.inkFaint)
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                    } else if !suggestionChips.isEmpty {
                        if isEditingExisting {
                            Text("Other directions this part could have taken. Pick one, or write your own below.")
                                .font(.wpSans(12))
                                .foregroundStyle(WPColor.inkSoft)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 10)
                        }
                        // The choices are a vertical list, one per row, each as wide as the sheet and showing
                        // all of its text -- no sideways scrolling to find the next one. (Short and Long Story
                        // show the same list above their own input box.)
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(suggestionChips, id: \.self) { chip in
                                Button { proposal = chip; chosenChip = chip } label: {
                                    SuggestionChip(title: chip, isSelected: proposal == chip, fillsWidth: true)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                    }

                    if showsEditSuggestionNote {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "pencil.line").font(.system(size: 11, weight: .semibold))
                            Text("Feel free to edit or extend this suggestion as you see fit before you tap \"Rewrite this Part\".")
                                .font(.wpSans(12))
                        }
                        .foregroundStyle(WPColor.tealDeep)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)
                    }

                    if !choicesOnly {
                    HStack(alignment: .top, spacing: 10) {
                        TextField(
                            isEditingExisting ? "Or write your own twist..." : proposalPlaceholder,
                            text: $proposal, axis: .vertical
                        )
                        .font(.wpSerifItalic(15))
                        // Grown from 3...6 lines to invite more specific,
                        // detailed input rather than a quick one-liner — the
                        // box now opens noticeably taller and has more room
                        // to grow before it starts scrolling internally.
                        .lineLimit(6...12)
                    }
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                    }

                    if isSubmitting {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Generating...")
                                .font(.wpSans(12, weight: .semibold))
                                .foregroundStyle(WPColor.inkFaint)
                        }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)
                    }

                    PrimaryPillButton(title: primaryButtonTitle, systemImage: primaryButtonIcon) {
                        submit()
                    }
                    .padding(.horizontal, 24)
                    .disabled(isSubmitting)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.wpSans(11.5, weight: .semibold))
                            .foregroundStyle(WPColor.error)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 24)
                            .padding(.top, 10)
                    }

                    VStack(spacing: 8) {
                        // (The chapter name is changed outside this dialog, and manual editing is its "Manual Edit" tab.)
                        // "End the Story Instead" used to live here as its
                        // own link, opening a separate confirmation sheet.
                        // It's gone now that ending is one of the three
                        // segmented-control choices above, generating real
                        // closing text the same way continuing does, rather
                        // than a separate "just mark it done" shortcut.
                        TextLinkButton(title: "Pause it Here and Come Back Later", color: WPColor.inkFaint) {
                            onPaused()
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .padding(.bottom, 30)
                }
            }
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showRecap) {
            RecapSheet(storyID: storyID)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        }
        // Keyboard, the same on every tab of the Change dialog (Rewrite, Adjustments, Manual Edit): a Done button above
        // the keyboard, tapping empty space closes it, and dragging a scrolling list closes it.
        .keyboardDoneToolbar()
        .scrollDismissesKeyboard(.interactively)
        .contentShape(Rectangle())
        .onTapGesture { KeyboardDismiss.now() }
        .onAppear {
            // A new phase begins with this part: suggest a new chapter named for it. The reader can still pick
            // "Same Chapter" or "End the Story", or rename the chapter.
            guard !isEditingExisting, !appliedPhaseSuggestion else { return }
            appliedPhaseSuggestion = true
            if phaseChange != nil {
                let name = suggestedChapterName
                if !name.isEmpty { newChapterTitle = name }
                mode = .newChapter
            }
        }
        .onChange(of: mode) { _, newMode in
            if newMode == .endStory && conclusionSuggestions.isEmpty {
                fetchConclusionSuggestions()
            }
            // Picking "New Chapter" by hand also gets a name that fits the phase, when the box is empty.
            if !isEditingExisting && newMode == .newChapter && newChapterTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                newChapterTitle = suggestedChapterName
            }
        }
        .moderationAlert($moderationBlocked, buttonTitle: "Edit")
    }
}


// MARK: - Change dialog: Adjustments tab (Short and Long Story)

/// Three small changes the AI suggests for the latest part ("Change the character named Bao to Matt."), fetched when
/// the tab opens. Tapping an option adds its sentence to the box below (in the order tapped); tapping it again removes
/// it. As soon as the reader edits the box themselves the options are locked, and "Start over" brings them back.
/// "Rewrite this Part" sends the box as a list of changes (everything else in the part stays as it is).
struct AdjustmentsPanel: View {
    var storyID: RoadGame.ID
    var chapterIndex: Int
    var fragmentIndex: Int
    var onChanged: () -> Void

    @EnvironmentObject private var appState: AppState
    @State private var options: [String] = []
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var selected: [String] = []
    @State private var text = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var moderationBlocked: ModerationBlockedError?

    /// What the box holds when it was filled only by tapping options.
    private var composed: String { selected.joined(separator: " ") }
    /// True once the reader has typed in the box (or changed what the options filled in).
    private var isEdited: Bool { text != composed }
    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if isLoading {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Thinking of some changes...")
                            .font(.wpSans(12, weight: .semibold))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                } else if let loadError {
                    Text(loadError)
                        .font(.wpSans(11.5, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 6)
                    TextLinkButton(title: "Try Again", color: WPColor.tealDeep) { load() }
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                } else if !options.isEmpty {
                    Text("Small changes to this part. Pick as many as you like, or write your own below.")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 10)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(options, id: \.self) { option in
                            Button { toggle(option) } label: {
                                SuggestionChip(title: option, isSelected: selected.contains(option), fillsWidth: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(isEdited)
                            .opacity(isEdited ? 0.45 : 1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 12)
                } else {
                    Text("No ready-made changes for this part. Describe the change you want below.")
                        .font(.wpSerifItalic(13))
                        .foregroundStyle(WPColor.inkFaint)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }

                if isEdited && !options.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("The options are off while you edit the box.")
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkSoft)
                        TextLinkButton(title: "Start over", color: WPColor.tealDeep) {
                            selected = []
                            text = ""
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
                }

                TextField("Or describe the changes you want...", text: $text, axis: .vertical)
                    .font(.wpSerifItalic(15))
                    .lineLimit(5...12)
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)

                if isSubmitting {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Generating...")
                            .font(.wpSans(12, weight: .semibold))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 10)
                }

                PrimaryPillButton(title: "Rewrite this Part", systemImage: "pencil") {
                    submit()
                }
                .padding(.horizontal, 24)
                .disabled(isSubmitting || isLoading)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.wpSans(11.5, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, 10)
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear { if options.isEmpty && !isLoading { load() } }
        .moderationAlert($moderationBlocked, buttonTitle: "Edit")
    }

    /// Adds the option's sentence to the box, or takes it out again; options can be picked in any order.
    private func toggle(_ option: String) {
        guard !isEdited else { return }
        if let index = selected.firstIndex(of: option) {
            selected.remove(at: index)
        } else {
            selected.append(option)
        }
        text = composed
    }

    /// Fetches the ideas (instant when they are already saved on the story).
    private func load() {
        loadError = nil
        isLoading = true
        Task {
            do {
                options = try await appState.suggestAdjustments(for: storyID)
            } catch {
                loadError = error.localizedDescription
            }
            isLoading = false
        }
    }

    private func submit() {
        errorMessage = nil
        guard !isEmpty else {
            errorMessage = "Pick at least one change above, or describe your own."
            return
        }
        isSubmitting = true
        let prompt = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Text made only of tapped options came from the app; anything the reader typed or changed is checked.
        let check = isEdited
        Task {
            do {
                try await appState.changeFragment(storyID, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex, withPrompt: prompt, moderateInput: check, asAdjustments: true)
                isSubmitting = false
                onChanged()
            } catch {
                isSubmitting = false
                if let blocked = error as? ModerationBlockedError {
                    moderationBlocked = blocked
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}


// MARK: - Change dialog: Adjustments tab for a Mini Story (Mode 2)

/// The only adjustment a Mini Story offers: new names for the characters met so far (never the hero). One small box per
/// character, a name and nothing else; the dice button fills in a suggestion of the same gender. The new names replace
/// the old ones everywhere in the story, and nothing is generated.
struct CharacterRenamePanel: View {
    var storyID: RoadGame.ID
    var chapterIndex: Int
    var fragmentIndex: Int
    var onChanged: () -> Void

    @EnvironmentObject private var appState: AppState
    @State private var candidates: [TemplateCharacterRenamer.Candidate] = []
    @State private var names: [String: String] = [:]
    @State private var errorMessage: String?
    @FocusState private var focused: String?

    /// The new names typed so far, by the old name, leaving out empty boxes.
    private var entered: [(old: String, new: String)] {
        candidates.compactMap { candidate in
            let value = (names[candidate.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : (old: candidate.name, new: value)
        }
    }

    private func problem(for candidate: TemplateCharacterRenamer.Candidate) -> String? {
        let value = (names[candidate.name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        let others = entered.filter { $0.old != candidate.name }.map(\.new)
        return appState.renameProblem(for: storyID, name: value, replacing: candidate.name, otherNewNames: others)
    }

    private var canApply: Bool {
        !entered.isEmpty && candidates.allSatisfy { problem(for: $0) == nil }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if candidates.isEmpty {
                    Text("There is no one to rename yet. Characters appear here once the story has introduced them.")
                        .font(.wpSerifItalic(13))
                        .foregroundStyle(WPColor.inkFaint)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                } else {
                    Text("Give a character a new name. It replaces the old name everywhere in your story, and nothing else changes.")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)

                    VStack(spacing: 12) {
                        ForEach(candidates) { candidate in
                            row(for: candidate)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)

                    PrimaryPillButton(title: "Rename", systemImage: "pencil") {
                        apply()
                    }
                    .padding(.horizontal, 24)
                    .disabled(!canApply)
                    .opacity(canApply ? 1 : 0.4)

                    Text("Renaming uses up this part's one change.")
                        .font(.wpSans(11.5))
                        .foregroundStyle(WPColor.inkFaint)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, 10)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.wpSans(11.5, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 24)
                        .padding(.top, 10)
                }
            }
            .padding(.bottom, 30)
        }
        .onAppear { candidates = appState.renameCandidates(for: storyID) }
    }

    @ViewBuilder
    private func row(for candidate: TemplateCharacterRenamer.Candidate) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(candidate.name).font(.wpSerif(17, weight: .semibold)).foregroundStyle(WPColor.ink)
                if !candidate.role.isEmpty {
                    Text(candidate.role).font(.wpSans(12)).foregroundStyle(WPColor.inkFaint)
                }
            }
            HStack(spacing: 10) {
                Image(systemName: "arrow.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(WPColor.inkFaint)
                TextField("New name", text: Binding(
                    get: { names[candidate.name] ?? "" },
                    set: { names[candidate.name] = TemplateCharacterRenamer.cleanedTyping($0) }
                ))
                .font(.wpSerifItalic(16))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focused, equals: candidate.name)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(problem(for: candidate) == nil ? WPColor.line : WPColor.error, lineWidth: 1.5))
                Button {
                    let others = candidates.compactMap { names[$0.name] }.filter { !$0.isEmpty }
                    if let suggestion = appState.suggestedName(for: storyID, replacing: candidate, excluding: others) {
                        names[candidate.name] = suggestion
                    }
                } label: {
                    Image(systemName: "dice")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(WPColor.onAccent)
                        .frame(width: 38, height: 38)
                        .background(WPColor.teal, in: Circle())
                }
                .accessibilityLabel("Suggest a name")
            }
            if let message = problem(for: candidate) {
                Text(message).font(.wpSans(11.5, weight: .semibold)).foregroundStyle(WPColor.error)
            }
        }
        .padding(14)
        .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1))
    }

    private func apply() {
        errorMessage = nil
        focused = nil
        do {
            try appState.renameCharacters(storyID, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex, renames: entered)
            onChanged()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
