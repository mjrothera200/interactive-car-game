import SwiftUI

struct PageRef: Identifiable {
    let chapterIndex: Int
    let fragmentIndex: Int
    var id: String { "\(chapterIndex)-\(fragmentIndex)" }
}

private enum ReadingSheet: String, Identifiable {
    case share, coverArt, coverArtUpgrade, coverArtOutOfCredits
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

    private var story: RoadGame? { appState.story(with: storyID) }

    /// False for a one-chapter game, which shows no "Chapter 1".
    private var hasChapters: Bool { (story?.chapters.count ?? 1) > 1 }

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

    /// One page per written part; a saved game is read only, so there is nothing past the last part.
    private var totalSlots: Int { pages.count }

    /// True when the reader cannot page any further forward.
    private var isAtLastSlot: Bool { displayIndex >= totalSlots - 1 }

    private var displayIndex: Int {
        min(currentPageIndex ?? 0, max(0, totalSlots - 1))
    }

    var body: some View {
        Group {
            if let story, !pages.isEmpty {
                let headerRef = pages[displayIndex]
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
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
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
            }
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
            // A one-chapter game (every Silly Story) needs no chapter number.
            if hasChapters {
                Text("Chapter \(chapterIndex + 1)")
                    .font(.wpSans(12, weight: .bold))
                    .tracking(1.6)
                    .textCase(.uppercase)
                    .foregroundStyle(WPColor.amberDeep)
            }
            Text(title)
                .font(.wpSerif(27, weight: .semibold))
                .foregroundStyle(WPColor.ink)
        }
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
                if hasChapters {
                    Text("Chapter \(chapterIndex + 1)")
                        .font(.wpSans(11, weight: .bold))
                        .textCase(.uppercase)
                        .foregroundStyle(WPColor.inkFaint)
                }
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
                // Labeled, not just an icon: Share is where the PDF, the cover and the keepsakes are.
                Button { activeSheet = .share } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.wpSans(13.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .overlay(Capsule().stroke(WPColor.line, lineWidth: 1.5))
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
                // A new identity for the scroll view on every page change makes each part open at its first
                // line, instead of keeping the scroll offset of the page before it.
                .id(displayIndex)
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

    /// One part of the game in its own scroll view.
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

                    fragmentBody(fragment.text, isChapterOpening: page.fragmentIndex == 0)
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
            // A one-part game (every Silly Story) reads on one page: no arrows or part count.
            if pages.count > 1 {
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

                    Text("Part \(displayIndex + 1) of \(pages.count)")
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
            }

            // Audio Mode reads the saved game aloud (it no longer writes new parts).
            SecondaryPillButton(title: "Listen in Audio Mode", systemImage: "headphones") {
                nav.presentAudioMode(for: storyID)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 34)
        .background(WPColor.paper)
    }
}

private struct ContentUnavailableFallback: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "book.closed")
                .font(.system(size: 28))
                .foregroundStyle(WPColor.inkFaint)
            Text("This game couldn't be found.")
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
