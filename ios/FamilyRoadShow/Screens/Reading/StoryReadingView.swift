import SwiftUI

struct PageRef: Identifiable {
    let chapterIndex: Int
    let fragmentIndex: Int
    /// Lets `PageRef` be used directly as a `.sheet(item:)` identity —
    /// `AddInputSheet`'s own nested "manually edit this fragment" sheet
    /// presents on one of these (see `AddInputSheet.manualEditTarget`).
    var id: String { "\(chapterIndex)-\(fragmentIndex)" }
}

private enum ReadingSheet: String, Identifiable {
    case addInput, outline, share, coverArt, coverArtUpgrade, coverArtOutOfCredits, manualEdit, renameChapter, finishStory, plans
    var id: String { rawValue }
}

struct StoryReadingView: View {
    var storyID: RoadGame.ID
    @Binding var path: NavigationPath

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) private var dismiss

    @State private var currentPageIndex: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A page turn in progress: the page that is turning in or out, and which way.
    @State private var pageTurn: PageTurnInfo?
    /// How far the turn has gone, 0 to 1.
    @State private var turnProgress: Double = 0

    private struct PageTurnInfo {
        let target: Int
        let forward: Bool
    }
    @State private var activeSheet: ReadingSheet?
    /// Shown when the reader taps Continue / Change on a Short or Long Story whose plan has ended; see `openEditor()`.
    @State private var showPlanEndedAlert = false
    /// "Welcome Back" offer of a recap, shown at most once each time this screen opens on an unfinished story; see `onAppear`.
    @State private var showWelcomeBack = false
    /// True when the Outline opens with its "Story so far" card expanded (the Welcome Back offer's "Yes").
    @State private var outlineOpensWithRecap = false
    @State private var welcomeBackHandled = false
    /// True only in the moment right after the reader submits "End the
    /// Story," for as long as they stay put on the page it landed them on.
    /// Set by the `.addInput` sheet's `onFinished` and cleared by any
    /// explicit navigation away from that page (the footer's arrows, or an
    /// Outline jump) — see `isAtFinishedStoryEnding`.
    @State private var justEndedStory = false
    /// Which fragment (if any) the `.addInput` sheet should open in
    /// "change this fragment" mode for, set right before `activeSheet` is
    /// set to `.addInput` at each of `footer(story:)`'s tap sites. `nil`
    /// means "continue or end the story" mode (append a new fragment);
    /// non-nil means "change this fragment" mode. Needed as its own piece
    /// of state now that BOTH modes can be reached from the very same
    /// page — the story's current tip offers "Continue or End the Story"
    /// and "Change the Story" side by side — so `displayIndex`/
    /// `isAtBlankSlot` alone can no longer say which mode a given tap
    /// meant, the way the old single "editingExisting" computation could.
    @State private var addInputEditingRef: PageRef?

    private var story: RoadGame? { appState.story(with: storyID) }

    /// Opens the Continue / Change dialog, unless this is a Short or Long Story whose plan has ended: then it explains
    /// that and offers the plans screen instead. Reading, paging and listening are never blocked.
    private func openEditor() {
        if appState.isWritingLocked(storyID) {
            showPlanEndedAlert = true
        } else {
            activeSheet = .addInput
        }
    }

    /// The fragment cap that applies to THIS story — captured once at
    /// creation as `Story.storyType` (local/on-device stories are always
    /// `.microfiction`; OpenAI-backed stories carry whichever paid story
    /// type the reader was spending when they started it), so this stays
    /// fixed for the story's whole life even if the reader's owned plans
    /// change later. See `StoryType.fragmentCap`.
    private var fragmentCap: Int {
        (story?.storyType ?? .microfiction).fragmentCap
    }

    /// True once writing one more fragment would reach the plan's
    /// fragment cap for this story — from here on, only "End the Story"
    /// is offered; "Same Chapter" and "New Chapter" both stop being
    /// options (Matt's own wording: "not offer the chance to continue or
    /// continue with a new chapter"). Compares against `pages.count`
    /// (fragments already written) since the blank slot about to be
    /// filled would be the one that lands on the cap.
    private var mustEndStoryOnly: Bool {
        pages.count >= fragmentCap - 1
    }

    /// True once the story has already WRITTEN its plan's full fragment
    /// allowance — as opposed to `mustEndStoryOnly`, which is true one
    /// fragment early to nudge toward ending gracefully. At this point no
    /// further writing is offered at all, not even "End the Story" —
    /// paging back into an already-capped story (including one ended in
    /// a previous visit) must not be able to add past the limit. The
    /// hard backstop is `AppState.guardFragmentCapNotReached(for:)`; this
    /// is the UI never presenting the option in the first place.
    private var isAtFragmentCap: Bool {
        pages.count >= fragmentCap
    }

    /// Whether the fragment currently being viewed has already used its
    /// one allowed AI-driven change (`Fragment.hasBeenChanged`, set by
    /// `AppState.changeFragment`). Manual editing is never gated by
    /// this — see the always-available "Or Manually Edit This Text" link
    /// below.
    private var currentFragmentAlreadyChanged: Bool {
        guard !isAtBlankSlot, pages.indices.contains(displayIndex), let story else { return false }
        let ref = pages[displayIndex]
        guard story.chapters.indices.contains(ref.chapterIndex),
              story.chapters[ref.chapterIndex].fragments.indices.contains(ref.fragmentIndex) else { return false }
        return story.chapters[ref.chapterIndex].fragments[ref.fragmentIndex].hasBeenChanged
    }

    private var pages: [PageRef] {
        guard let story else { return [] }
        var refs: [PageRef] = []
        for (ci, chapter) in story.chapters.enumerated() {
            for fi in chapter.fragments.indices {
                refs.append(PageRef(chapterIndex: ci, fragmentIndex: fi))
            }
        }
        return refs
    }

    /// Total navigable positions: one per written fragment, plus one extra
    /// "blank" slot past the end representing what hasn't been written yet.
    ///
    /// Once the story has written its whole part allowance (`isAtFragmentCap`) there is nothing left to
    /// write, so the blank slot is not there at all: the right arrow and a swipe left stop at the last part.
    private var totalSlots: Int { pages.count + (isAtFragmentCap ? 0 : 1) }

    /// True when the reader cannot page any further forward.
    private var isAtLastSlot: Bool { displayIndex >= totalSlots - 1 }

    private var displayIndex: Int {
        min(currentPageIndex ?? max(0, pages.count - 1), max(0, totalSlots - 1))
    }

    /// Whether the reader has paged past every written fragment into the
    /// blank slot beyond them — the one place there's no fragment text to
    /// show, since nothing has been written there yet.
    private var isAtBlankSlot: Bool { displayIndex == pages.count }

    /// Whether the reader is viewing the story's current tip — the most
    /// recently written fragment, one page short of the blank slot. Along
    /// with `isAtBlankSlot`, this is the only place `footer(story:)` offers
    /// "Continue or End the Story": the app is built around continuing
    /// being the main path, with changing a fragment demoted to a small
    /// link underneath, so reaching for it never costs an extra tap past
    /// the blank slot first. Paging back any further than this shows only
    /// that small "Change the Story" link — there's nothing to continue
    /// FROM on an earlier fragment without paging back to the tip first.
    private var isAtLastWrittenFragment: Bool {
        !isAtBlankSlot && !pages.isEmpty && displayIndex == pages.count - 1
    }

    /// The chapter currently on screen, for the footer's "Change the
    /// Chapter Name" link — the blank slot has no fragment of its own, so
    /// it orients around the chapter of the last written fragment, same as
    /// `header(...)`'s title.
    private var currentChapterIndex: Int {
        guard !pages.isEmpty else { return 0 }
        return isAtBlankSlot ? pages[pages.count - 1].chapterIndex : pages[displayIndex].chapterIndex
    }

    /// True only in the single moment right after the reader taps "End the
    /// Story" and lands on the page it just wrote — where the usual
    /// "Continue or End the Story" / "Change the Story" pair gives way to
    /// a different pair instead, "Finish the Story" and "Change this
    /// Conclusion" (see `footer(story:)`). Deliberately keyed off the
    /// transient `justEndedStory` flag rather than `story.isComplete`: a
    /// "Complete" story reopened later, or paged back to, behaves exactly
    /// like an active one — "Continue or End the Story" is always
    /// reachable at the story's current tip regardless of completion —
    /// and only gets this special ending treatment again by using "End
    /// the Story" again.
    private var isAtFinishedStoryEnding: Bool {
        guard justEndedStory, !isAtBlankSlot else { return false }
        return displayIndex == pages.count - 1
    }

    var body: some View {
        Group {
            if let story, !pages.isEmpty {
                // The blank slot has no fragment of its own to read, so the
                // header still orients around whichever chapter the story is
                // currently in — the chapter of the last written fragment.
                let headerRef = isAtBlankSlot ? pages[pages.count - 1] : pages[displayIndex]
                let headerChapter = story.chapters[headerRef.chapterIndex]

                VStack(spacing: 0) {
                    header(story: story, chapterIndex: headerRef.chapterIndex, chapterTitle: headerChapter.title)

                    pageTurnArea(story: story)

                    footer(story: story)
                }
                .background(WPColor.paper.ignoresSafeArea())
            } else {
                ContentUnavailableFallback()
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            // Opening a story: a finished one is assumed to be for reading
            // start-to-finish, so open at the beginning. A story still in
            // progress is assumed to be for picking up where it left off,
            // so open at the end (the existing default when this stays nil).
            guard currentPageIndex == nil, let story else { return }
            if story.isComplete {
                currentPageIndex = 0
                return
            }
            // Re-opening an unfinished story at its last part: offer the "story so far" recap (Recap feature; off when
            // `AppConfig.recapEnabled` is false). Only when a recap was saved for the newest part: a story with a single
            // part, an older story or a part whose recap never arrived is opened with no offer at all.
            if AppConfig.recapEnabled, !welcomeBackHandled, story.fragmentCount >= 2, story.hasRecap {
                welcomeBackHandled = true
                showWelcomeBack = true
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .addInput:
                AddInputSheet(
                    storyID: storyID,
                    editingFragment: addInputEditingRef,
                    onFinished: { didEndStory in
                        activeSheet = nil
                        if addInputEditingRef == nil {
                            // A new fragment was just appended at the end —
                            // jump to it so the reader sees what was
                            // generated, instead of staying on what's now
                            // the second-to-last page. Ending the story
                            // (one of the sheet's own three choices now)
                            // lands here too — that's how the reader ends
                            // up right on the final page to read the
                            // conclusion just written, rather than being
                            // routed out of the Reading Pane entirely.
                            currentPageIndex = max(0, pages.count - 1)
                            // Only set here, and only when this submit
                            // really was "End the Story" — see
                            // `isAtFinishedStoryEnding`. Left untouched in
                            // the `else` (editing an existing fragment)
                            // deliberately: using "Change the Story" right
                            // on the ending page just written doesn't stop
                            // it from being that page — the reader can
                            // still tap "Finish the Story" afterward
                            // instead of losing that option the moment they
                            // tweak the text.
                            justEndedStory = didEndStory
                        }
                    },
                    onPaused: { activeSheet = nil; path = NavigationPath() },
                    forceEndStoryOnly: mustEndStoryOnly
                )
                // Was `[.fraction(0.6), .large]` — but this sheet's content
                // height varies (the new-chapter title field, the loading/
                // suggestion row, the inline validation error all come and
                // go), and the smaller fraction let the bottom links get
                // pushed below the visible area whenever extra content
                // appeared, with nothing on screen hinting there was more
                // to scroll to. `.large` alone always gives this sheet the
                // most room a sheet can have, so that stops happening
                // regardless of which combination of fields/errors is
                // showing.
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
            case .outline:
                SummaryOutlineSheet(
                    storyID: storyID,
                    showRecapAtStart: outlineOpensWithRecap,
                    onJumpTo: { chapterIndex, fragmentIndex in
                        justEndedStory = false
                        if let i = pages.firstIndex(where: { $0.chapterIndex == chapterIndex && $0.fragmentIndex == fragmentIndex }) {
                            currentPageIndex = i
                        }
                        activeSheet = nil
                    },
                    onFinished: { activeSheet = nil; path = NavigationPath() }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
            case .share:
                // `.large` only — `[.medium, .large]` defaulted to opening
                // at `.medium` (SwiftUI opens on the first detent listed),
                // which cut off the lower export options (PDF, and now
                // the ".wander" file) below the fold on first open.
                ShareExportSheet(storyID: storyID)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            case .coverArt:
                CoverArtEditorSheet(storyID: storyID)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            case .coverArtOutOfCredits:
                CoverArtOutOfCreditsSheet(onEditTitleOnly: {
                    activeSheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { activeSheet = .coverArt }
                })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
            case .coverArtUpgrade:
                // Reached only when the reader owns NO plan that grants
                // cover art at all (see the header button's own action
                // below) — a reader who owns some entitlement but has
                // used it all up still opens the plain editor, which
                // already surfaces `CoverArtGenerationError
                // .entitlementExhausted` itself if they try to generate.
                UpgradeCarouselSheet.coverArtUpgrade()
                    .presentationDetents([.large])
            case .manualEdit:
                if let story, pages.indices.contains(displayIndex) {
                    let ref = pages[displayIndex]
                    ManualEditSheet(
                        storyID: storyID,
                        chapterIndex: ref.chapterIndex,
                        fragmentIndex: ref.fragmentIndex,
                        initialText: story.chapters[ref.chapterIndex].fragments[ref.fragmentIndex].text,
                        onSaved: { activeSheet = nil },
                        onCancel: { activeSheet = nil }
                    )
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
                }
            case .renameChapter:
                if let story, story.chapters.indices.contains(currentChapterIndex) {
                    let chapterIndex = currentChapterIndex
                    ChapterTitleSheet(
                        headerText: "Rename This Chapter",
                        placeholder: "Chapter title",
                        confirmTitle: "Save Chapter Name",
                        initialTitle: story.chapters[chapterIndex].title,
                        onSave: { title in
                            appState.renameChapter(storyID, chapterIndex: chapterIndex, title: title)
                            activeSheet = nil
                        }
                    )
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.hidden)
                }
            case .plans:
                UpgradePlansSheet()
                    .presentationDetents([.large])
            case .finishStory:
                // The same "Your Story is Complete!" cover-art prompt the
                // Outline's own "End the Story" link opens — reached from
                // here via "Finish the Story" right after the ending was
                // just written. Finishing here leaves the Reading Pane
                // entirely, same as finishing from the Outline does.
                EndStoryCoverPromptSheet(
                    storyID: storyID,
                    onFinished: { activeSheet = nil; path = NavigationPath() }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
            }
        }
        .alert("This Story Needs an Active Plan", isPresented: $showPlanEndedAlert) {
            Button("See Plans") { activeSheet = .plans }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text(PlanEndedNotice.message(for: appState.lockedStoryType(for: storyID)))
        }
        .alert("Welcome Back", isPresented: $showWelcomeBack) {
            // The recap lives on the Outline, so "Yes" opens it there with the "Story so far" card already expanded.
            Button("Yes, Recap") { outlineOpensWithRecap = true; activeSheet = .outline }
            Button("No Thanks", role: .cancel) {}
        } message: {
            Text("Would you like a quick recap of the story so far?")
        }
        .onChange(of: nav.returnToLibrarySignal) { _, newValue in
            // Fired when "Pause it Here and Come Back Later" is tapped from
            // Audio Only Mode, which — unlike the phone sheet — can't reach
            // this view's own `path` directly since it's presented as a
            // full-screen cover above the whole tab bar.
            guard newValue != nil else { return }
            path = NavigationPath()
        }
    }

    /// A decorative heading shown only at a chapter's opening fragment —
    /// the compact "Chapter N / title" in the nav bar stays for orientation
    /// on every page, but the opening page gets a proper title treatment
    /// too, like a real chapter start.
    @ViewBuilder
    private func chapterOpening(chapterIndex: Int, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Chapter \(chapterIndex + 1)")
                .font(.wpSans(12, weight: .bold))
                .tracking(1.6)
                .textCase(.uppercase)
                .foregroundStyle(WPColor.amberDeep)
            Text(title)
                .font(.wpSerif(27, weight: .semibold))
                .foregroundStyle(WPColor.ink)
        }
    }

    /// Shown when the reader has paged past every fragment that's actually
    /// been written — this blank slot, not the last real fragment, is where
    /// "Continue the Story" lives. Landing here is a deliberate step forward
    /// from the story as written so far, distinct from reviewing or
    /// tweaking what's already on the page.
    @ViewBuilder
    private func blankContinuationView() -> some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 22))
                .foregroundStyle(WPColor.amberDeep.opacity(0.6))
            Text("What happens next hasn't been written yet.")
                .font(.wpSerifItalic(16))
                .foregroundStyle(WPColor.inkSoft)
            Text("Tap \"Continue or End the Story\" below to add the next part.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkFaint)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
        .padding(.horizontal, 20)
    }

    /// Renders a fragment's body text. At a chapter's opening fragment, the
    /// first letter gets an oversized "drop cap" treatment — a small
    /// typographic flourish that reads as more like a real book/app and
    /// less like a plain text dump. Elsewhere it's just the paragraph.
    ///
    /// The drop-cap letter is deliberately its own `Text` sitting beside the
    /// paragraph in an `HStack`, not concatenated into the paragraph's own
    /// `Text` with `+`. Concatenating two very differently sized `Text`
    /// runs into a real SwiftUI layout quirk where the WHOLE paragraph
    /// (every wrapped line, not just the first) ends up indented relative
    /// to plain fragments — which is exactly the bug that showed up here.
    /// Keeping the paragraph as one single, uniformly-styled `Text`, and
    /// putting the big letter next to it instead of inside it, renders the
    /// paragraph through the exact same code path as every other fragment.
    @ViewBuilder
    private func fragmentBody(_ text: String, isChapterOpening: Bool) -> some View {
        if isChapterOpening, let first = text.first {
            let rest = String(text.dropFirst())
            HStack(alignment: .top, spacing: 2) {
                Text(String(first))
                    .font(.wpSerif(40, weight: .bold))
                    .foregroundStyle(WPColor.amberDeep)
                Text(rest)
                    .font(.wpSerif(17))
                    .foregroundStyle(WPColor.ink)
                    .lineSpacing(7)
            }
        } else {
            Text(text)
                .font(.wpSerif(17))
                .foregroundStyle(WPColor.ink)
                .lineSpacing(7)
        }
    }

    // MARK: Mini Story Markup Mode (AppConfig.miniStoryMarkupMode, AppConfig.miniStoryMarkupTemplate)

    /// The text with whitespace removed and quotes straightened, to tell whether a saved marked part is this fragment.
    private static func markupKey(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
            .replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{2019}", with: "'")
    }

    /// The fragment's text with the model's words highlighted and tagged, or nil when the story has no saved marked
    /// part that matches this text (written before the switch was on, or edited by hand).
    private func markupText(for fragmentText: String, story: RoadGame) -> AttributedString? {
        guard let parts = story.templateState?.markedParts else { return nil }
        let wanted = Self.markupKey(fragmentText)
        guard let marked = parts.first(where: { !$0.isEmpty && Self.markupKey(TemplateMark.strip($0)) == wanted }) else { return nil }
        let modelColor = WPColor.carAmber.opacity(0.45)
        let codeColor = WPColor.tealDeep.opacity(0.22)
        var result = AttributedString()
        for run in TemplateMark.runs(of: marked) {
            var color: Color?
            var labelInk = WPColor.amberDeep
            switch run.kind {
            case .model:
                if AppConfig.miniStoryMarkupMode { color = modelColor }
            case .stock, .code:
                if AppConfig.miniStoryMarkupTemplate {
                    color = codeColor
                    labelInk = WPColor.tealDeep
                }
            case .plain:
                break
            }
            guard let color else {
                result += AttributedString(run.text)
                continue
            }
            if let tag = run.tag, !tag.isEmpty {
                var label = AttributedString("[\(tag)] ")
                label.font = .system(size: 12, weight: .bold, design: .monospaced)
                label.foregroundColor = labelInk
                label.backgroundColor = color
                result += label
            }
            var piece = AttributedString(run.text)
            piece.backgroundColor = color
            result += piece
        }
        return result
    }

    private var markupCaption: String {
        var parts: [String] = []
        if AppConfig.miniStoryMarkupMode { parts.append("yellow = written by the model (including list items it supplied)") }
        if AppConfig.miniStoryMarkupTemplate { parts.append("blue = filled in by code") }
        return "MARKUP MODE: " + parts.joined(separator: ", ") + ". [TAG] = the slot or value behind it"
    }

    @ViewBuilder
    private func markupBody(_ text: String, story: RoadGame, isChapterOpening: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let attributed = markupText(for: text, story: story) {
                Text(markupCaption)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(WPColor.inkFaint)
                Text(attributed)
                    .font(.wpSerif(17))
                    .foregroundStyle(WPColor.ink)
                    .lineSpacing(7)
            } else {
                Text("MARKUP MODE: no markup saved for this part (written before the switch was on, or edited by hand)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(WPColor.inkFaint)
                fragmentBody(text, isChapterOpening: isChapterOpening)
            }
        }
    }

    @ViewBuilder
    private func header(story: RoadGame, chapterIndex: Int, chapterTitle: String) -> some View {
        HStack {
            Button {
                if !path.isEmpty { path.removeLast() } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
            }

            Spacer()

            VStack(spacing: 1) {
                Text("Chapter \(chapterIndex + 1)")
                    .font(.wpSans(11, weight: .bold))
                    .textCase(.uppercase)
                    .foregroundStyle(WPColor.inkFaint)
                Text(chapterTitle)
                    .font(.wpSerifItalic(15))
                    .foregroundStyle(WPColor.ink)
            }

            Spacer()

            HStack(spacing: 14) {
                Button {
                    // "Entitled to have cover art" means ANY owned plan
                    // grants it — Cover Art Only on its own, or picked up
                    // as a side effect of a Short Story/Novelette plan
                    // (every story plan grants cover art too). Not that
                    // check alone: `coverArtGrantedTotal` ignores this
                    // period's usage on purpose, so a reader who's simply
                    // used up their credit still gets the ordinary editor
                    // (which explains the exhausted state itself), while
                    // someone who owns nothing that grants cover art at
                    // all gets sent straight to the upgrade pitch instead
                    // of a dead-end editor.
                    if subscriptionManager.coverArtGrantedTotal > 0 {
                        // Owns cover art but all of it is used up this period: explain, and offer the upgrade screen.
                        activeSheet = subscriptionManager.coverArtRemaining > 0 ? .coverArt : .coverArtOutOfCredits
                    } else {
                        activeSheet = .coverArtUpgrade
                    }
                } label: {
                    Image(systemName: "photo").foregroundStyle(WPColor.ink)
                }
                Button { activeSheet = .share } label: {
                    Image(systemName: "square.and.arrow.up").foregroundStyle(WPColor.ink)
                }
                Button { outlineOpensWithRecap = false; activeSheet = .outline } label: {
                    Image(systemName: "list.bullet").foregroundStyle(WPColor.amberDeep)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    /// The left arrow, and a swipe right: the previous part turns back in over the current one.
    private func goToPreviousPage() {
        guard displayIndex > 0, pageTurn == nil else { return }
        startTurn(to: max(0, displayIndex - 1), forward: false)
    }

    /// The right arrow, and a swipe left: the current part lifts off like a page. Stops at the blank
    /// slot, like the arrow.
    private func goToNextPage() {
        guard !isAtLastSlot, pageTurn == nil else { return }
        startTurn(to: min(totalSlots - 1, displayIndex + 1), forward: true)
    }

    /// Turns to `target` with a page-turn animation (no animation when Reduce Motion is on). The page
    /// changes for real only when the animation ends, so the part underneath is never swapped mid-turn.
    private func startTurn(to target: Int, forward: Bool) {
        justEndedStory = false
        if reduceMotion {
            currentPageIndex = target
            return
        }
        turnProgress = 0
        pageTurn = PageTurnInfo(target: target, forward: forward)
        // One beat later, so the first frame (progress 0) is drawn before the animation starts.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            withAnimation(.easeInOut(duration: 0.55), completionCriteria: .logicallyComplete) {
                turnProgress = 1
            } completion: {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    currentPageIndex = target
                    pageTurn = nil
                    turnProgress = 0
                }
            }
        }
    }

    /// The reading area: the current part, with the next or previous one underneath or turning in
    /// during a page turn, and the swipe gesture.
    @ViewBuilder
    private func pageTurnArea(story: RoadGame) -> some View {
        let progress = turnProgress
        let forward = pageTurn?.forward == true
        let backward = pageTurn?.forward == false
        ZStack {
            // Going forward, the next part waits underneath and is uncovered as the current one lifts off.
            if let pageTurn, pageTurn.forward {
                pageScroll(index: pageTurn.target, story: story)
                    .overlay(Color.black.opacity(0.22 * (1 - progress)).allowsHitTesting(false))
                    .allowsHitTesting(false)
            }
            pageScroll(index: displayIndex, story: story)
                // A new identity for the scroll view on every page change (and when the blank slot turns
                // into the page just written) makes each part open at its first line, instead of keeping
                // the scroll offset of the page before it.
                .id("\(displayIndex)-\(isAtBlankSlot)")
                .overlay(Color.black.opacity(backward ? 0.18 * progress : 0).allowsHitTesting(false))
                .modifier(PageTurnEffect(angle: forward ? -90 * progress : 0))
                .allowsHitTesting(pageTurn == nil)
            // Going back, the previous part swings in over the current one.
            if let pageTurn, !pageTurn.forward {
                pageScroll(index: pageTurn.target, story: story)
                    .modifier(PageTurnEffect(angle: -90 * (1 - progress)))
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        // Swipe left = the right arrow (next part), swipe right = the left arrow (previous part).
        // Simultaneous so the normal up/down scrolling still works; only a mostly horizontal drag counts.
        .simultaneousGesture(
            DragGesture(minimumDistance: 40)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > 70, abs(dx) > abs(dy) * 1.5 else { return }
                    if dx < 0 { goToNextPage() } else { goToPreviousPage() }
                }
        )
    }

    /// One part of the story (or the blank "what happens next" page) in its own scroll view.
    private func pageScroll(index: Int, story: RoadGame) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if pages.indices.contains(index) {
                    let page = pages[index]
                    let chapter = story.chapters[page.chapterIndex]
                    let fragment = chapter.fragments[page.fragmentIndex]

                    if page.fragmentIndex == 0 {
                        chapterOpening(chapterIndex: page.chapterIndex, title: chapter.title)
                    }

                    if AppConfig.miniStoryMarkupMode || AppConfig.miniStoryMarkupTemplate {
                        markupBody(fragment.text, story: story, isChapterOpening: page.fragmentIndex == 0)
                    } else {
                        fragmentBody(fragment.text, isChapterOpening: page.fragmentIndex == 0)
                    }
                } else {
                    blankContinuationView()
                }
            }
            .padding(.horizontal, 26)
            .padding(.top, 14)
            .padding(.bottom, 8)
        }
        // The turning page must hide what is underneath it.
        .background(WPColor.paper)
    }

    @ViewBuilder
    private func footer(story: RoadGame) -> some View {
        VStack(spacing: 14) {
            HStack {
                Button {
                    goToPreviousPage()
                } label: {
                    Image(systemName: "chevron.left")
                        .frame(width: 38, height: 38)
                        .background(WPColor.paper, in: Circle())
                        .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                }
                .disabled(displayIndex == 0)
                .opacity(displayIndex == 0 ? 0.35 : 1)

                Spacer()

                Text(isAtBlankSlot
                     ? "What happens next?"
                     : (displayIndex == pages.count - 1
                        ? "Part \(displayIndex + 1) of \(pages.count) · end of what's written"
                        : "Part \(displayIndex + 1) of \(pages.count)"))
                    .font(.wpSans(12, weight: .semibold))
                    .foregroundStyle(WPColor.inkFaint)

                Spacer()

                Button {
                    goToNextPage()
                } label: {
                    Image(systemName: "chevron.right")
                        .frame(width: 38, height: 38)
                        .background(WPColor.paper, in: Circle())
                        .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                }
                .disabled(isAtLastSlot)
                .opacity(isAtLastSlot ? 0.35 : 1)
            }

            if isAtFinishedStoryEnding {
                // Right after "End the Story," the reader gets a choice
                // instead of being pushed straight into the cover-art
                // editor: the ending they just got is a real fragment like
                // any other, so it stays just as editable — "Change this
                // Conclusion" is the exact same AI-driven edit flow the
                // "Change the Story" link opens everywhere else, just
                // labeled for what this page actually is, and styled as
                // the same small link for the same reason every other
                // "change" entry point is small now — it's a deliberate,
                // secondary action next to "Finish the Story," the
                // deliberate, separate step forward into the same
                // cover-art/finish prompt the Outline's own "End the
                // Story" link already used (`EndStoryCoverPromptSheet`),
                // so there's one consistent place that prompt lives rather
                // than two.
                PrimaryPillButton(title: "Finish the Story", systemImage: "checkmark.seal") {
                    activeSheet = .finishStory
                }
                if !currentFragmentAlreadyChanged {
                    TextLinkButton(title: "Change this Conclusion", color: WPColor.inkFaint) {
                        addInputEditingRef = pages[displayIndex]
                        openEditor()
                    }
                }
            } else if isAtFragmentCap && (isAtBlankSlot || isAtLastWrittenFragment) {
                // Already wrote every fragment this plan allows for this
                // story — including, most commonly, the ending itself.
                // Re-entering later must not offer to add more, whether
                // that's from the blank slot beyond the last fragment or
                // straight from the last written fragment itself (landing
                // there is exactly what happens right after writing the
                // very fragment that reached the cap).
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").foregroundStyle(WPColor.inkFaint)
                    Text("This story has reached its plan's part limit.")
                        .font(.wpSans(12.5, weight: .semibold))
                        .foregroundStyle(WPColor.inkSoft)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)

                // The cap only blocks WRITING a new fragment — changing or
                // manually editing an existing one doesn't add to the
                // count, so that stays available even here.
                if !isAtBlankSlot {
                    changeStoryControl()
                }
            } else if isAtBlankSlot || isAtLastWrittenFragment {
                // The main path this whole screen is built around: keep
                // going. Offered both at the blank slot and right on the
                // last written fragment, so reaching for it is never one
                // extra page-forward tap away from wherever the reader
                // already is.
                if mustEndStoryOnly {
                    // One fragment short of the plan's cap (e.g. 11 of
                    // 12) — the same notice `AddInputSheet` itself shows
                    // once its own `forceEndStoryOnly` kicks in, surfaced
                    // here too so the reader knows why the button right
                    // below just switched to "End the Story" before they
                    // even open the dialog to find out.
                    HStack(spacing: 6) {
                        Image(systemName: "flag.checkered").foregroundStyle(WPColor.amberDeep)
                        Text("You've reached this story's part limit — time to end it.")
                            .font(.wpSans(12.5, weight: .semibold))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                }

                PrimaryPillButton(
                    title: mustEndStoryOnly ? "End the Story" : "Continue or End the Story",
                    systemImage: "arrow.right"
                ) {
                    addInputEditingRef = nil
                    openEditor()
                }

                // Changing a fragment is demoted to a small link here —
                // a deliberate, secondary action, not the main path. Not
                // offered at the blank slot itself, which has no fragment
                // yet to change.
                if !isAtBlankSlot {
                    changeStoryControl()
                }
            } else {
                // An earlier fragment, reached by paging back — never
                // offers "Continue or End the Story" (see
                // `isAtLastWrittenFragment`'s own doc comment), just the
                // small "Change the Story" link.
                changeStoryControl()
            }

            // Renaming used to be buried inside the "Continue"/"Change"
            // sheet (and only reachable there while editing a chapter's
            // very first fragment) — surfaced here instead, right on the
            // Reading Pane itself, so it's obvious regardless of which
            // fragment of the chapter is on screen right now, or whether
            // anything's been written yet.
            TextLinkButton(title: "Change the Chapter Name", color: WPColor.inkFaint) {
                activeSheet = .renameChapter
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 34)
        .background(WPColor.paper)
    }

    /// The secondary "change this fragment" control shown underneath the
    /// primary button at the story's current tip, and standing alone (no
    /// primary button above it) on any earlier fragment — see
    /// `footer(story:)`'s call sites. Ordinarily a plain "Change the
    /// Story" link straight into the AI-driven change dialog, which now
    /// carries its own "Or Manually Edit This Text" link inside it (see
    /// `AddInputSheet`). Degrades to a short notice plus a direct
    /// manual-edit link once this exact fragment has already used its one
    /// AI-driven change (`Fragment.hasBeenChanged`) — manual editing is
    /// never gated by that limit, so it stays a real, one-tap-away option
    /// here rather than something the reader has to open a now-useless
    /// "how do you want to change this" dialog to even find.
    @ViewBuilder
    private func changeStoryControl() -> some View {
        // Only the LATEST part can be changed: as soon as another part is added, every earlier one is fixed (changing
        // an earlier part could seriously damage the plot built on it). So no control at all on earlier pages.
        // The dialog itself handles a part whose one change is already used (only Manual Edit is left then).
        // And none once the part has been changed (rewritten or edited by hand): each part has exactly one change.
        if !isAtBlankSlot && isAtLastWrittenFragment && !currentFragmentAlreadyChanged {
            TextLinkButton(title: "Change the Story", color: WPColor.inkFaint) {
                addInputEditingRef = pages[displayIndex]
                openEditor()
            }
        }
    }
}

private struct ContentUnavailableFallback: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "book.closed")
                .font(.system(size: 28))
                .foregroundStyle(WPColor.inkFaint)
            Text("This story couldn't be found.")
                .font(.wpSans(14))
                .foregroundStyle(WPColor.inkSoft)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WPColor.paper.ignoresSafeArea())
    }
}

/// A page turning about its left edge (the spine): 0 degrees is flat, -90 is edge-on and invisible.
/// Animatable, so the shadow and the cut-off follow the angle on every frame.
private struct PageTurnEffect: ViewModifier, Animatable {
    var angle: Double

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), anchor: .leading, anchorZ: 0, perspective: 0.45)
            .shadow(color: .black.opacity(0.3 * min(1, abs(angle) / 25)), radius: 14, x: 8, y: 0)
            .opacity(abs(angle) >= 89.5 ? 0 : 1)
    }
}
