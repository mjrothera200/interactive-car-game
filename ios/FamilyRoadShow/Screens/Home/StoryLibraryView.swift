import SwiftUI
import StoreKit
import UniformTypeIdentifiers

enum LibraryMode: Equatable {
    case solo, together

    var title: String {
        switch self {
        case .solo: return "My Games"
        case .together: return "Wandering Together"
        }
    }
}

/// Ways to order the story grid. Newest/Oldest First go by when a story was
/// begun; Recently Updated goes by the last time anyone actually touched it
/// (continued it, changed a part, renamed it, ended it) — a story you
/// started weeks ago but added to five minutes ago should surface above one
/// you just created and haven't opened since, which Newest First alone
/// can't express. The two title sorts are the plain alphabetical fallback.
enum LibrarySortOption: String, CaseIterable, Identifiable, Hashable {
    case newestFirst = "Newest First"
    case oldestFirst = "Oldest First"
    case recentlyUpdated = "Recently Updated"
    case titleAZ = "Title A–Z"
    case titleZA = "Title Z–A"

    var id: String { rawValue }

    func sorted(_ stories: [Story]) -> [Story] {
        switch self {
        case .newestFirst:
            return stories.sorted { $0.createdAt > $1.createdAt }
        case .oldestFirst:
            return stories.sorted { $0.createdAt < $1.createdAt }
        case .recentlyUpdated:
            return stories.sorted { $0.updatedAt > $1.updatedAt }
        case .titleAZ:
            return stories.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .titleZA:
            return stories.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedDescending }
        }
    }
}

/// Shared implementation behind both the "My Stories" and "Wandering
/// Together" tabs — same chrome, different backing story list.
struct StoryLibraryView: View {
    var mode: LibraryMode

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator

    private struct ContinueSheetTarget: Identifiable { let id: Story.ID }

    @State private var path = NavigationPath()
    @Environment(\.requestReview) private var requestReview
    @State private var searchText = ""
    /// Focus of the search box, so the keyboard can be closed by tapping elsewhere, dragging the list, or Done.
    @FocusState private var searchFocused: Bool
    @State private var continueSheetTarget: ContinueSheetTarget?
    @State private var sortOption: LibrarySortOption = .newestFirst

    // MARK: Import (.wander files)
    @State private var isShowingImporter = false
    /// Drives a single result `.alert` for both success and failure —
    /// success shows the imported title, failure shows `StoryImportError`'s
    /// own plain-language message. One `String?` either way keeps this
    /// screen from needing two near-identical alert modifiers.
    @State private var importAlertMessage: String?
    private var isShowingImportAlert: Binding<Bool> {
        Binding(get: { importAlertMessage != nil }, set: { if !$0 { importAlertMessage = nil } })
    }

    private var stories: [Story] {
        let all = mode == .solo ? appState.soloStories : appState.togetherStories
        let filtered = searchText.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(searchText) }
        return sortOption.sorted(filtered)
    }

    /// The big title at the top of the library, in the website's style: bold serif, with the last word in italic amber
    /// ("Let your story *wander.*").
    private var libraryHeading: some View {
        (Text("Come on ")
            .font(.wpSerif(36, weight: .bold))
            .foregroundColor(WPColor.ink)
         + Text("down!")
            .font(.wpSerifItalic(36, weight: .bold))
            .foregroundColor(WPColor.amberDeep))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    libraryHeading

                    // iCloud Sync: "Restoring your stories" after a reinstall. (The one-time notice for existing
                    // readers is in Settings > Advanced.)
                    ICloudSyncNoticeCard(kind: .restoring)

                    newStoryButton

                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(WPColor.inkFaint)
                            TextField("Search games", text: $searchText)
                                .font(.wpSans(14))
                                .focused($searchFocused)
                                .submitLabel(.search)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(WPColor.paper, in: Capsule())
                        .overlay(Capsule().stroke(WPColor.line, lineWidth: 1.5))

                        Menu {
                            // A Picker's options, shown inside a Menu, render
                            // as a list of buttons with the selected one
                            // automatically checkmarked — which also gives us
                            // "a way to change it" for free via the binding.
                            Picker("Sort By", selection: $sortOption) {
                                ForEach(LibrarySortOption.allCases) { option in
                                    Text(option.rawValue).tag(option)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                                .foregroundStyle(WPColor.ink)
                                .padding(10)
                                .background(WPColor.paper, in: Circle())
                                .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                        }

                        // Restores a ".wander" file exported from
                        // `ShareExportSheet` — same down-arrow-import glyph
                        // paired with that sheet's own up-arrow-export one.
                        // Lands in whichever of the two library tabs the
                        // imported story's own `isMultiUser` says it
                        // belongs in (see `AppState.importStory(from:)`),
                        // regardless of which tab this button was tapped
                        // from.
                        Button { isShowingImporter = true } label: {
                            Image(systemName: "square.and.arrow.down")
                                .foregroundStyle(WPColor.ink)
                                .padding(10)
                                .background(WPColor.paper, in: Circle())
                                .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                        }
                    }

                    if stories.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 16) {
                            ForEach(stories) { story in
                                StoryCardView(story: story)
                                    .onTapGesture {
                                        searchFocused = false
                                        continueSheetTarget = ContinueSheetTarget(id: story.id)
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
                // Tapping empty space closes the keyboard (the search box, buttons and story cards are children, so
                // they still take their own taps first).
                .contentShape(Rectangle())
                .onTapGesture { searchFocused = false }
            }
            // Dragging the list closes the keyboard too.
            .scrollDismissesKeyboard(.interactively)
            .keyboardDoneBar(isShown: searchFocused)
            .background(WPColor.cream.ignoresSafeArea())
            // The heading is part of the scrolling content (`libraryHeading`), so the bar itself stays empty.
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: NewStoryRoute.self) { route in
                // Mock mode always gets the plain flow — there's no live AI
                // provider selection to branch on there, and the mock
                // services don't have an Open AI counterpart to exercise
                // this richer flow against anyway. In `.live` mode, always
                // show the story-length picker — even for a reader who
                // owns nothing beyond Free/Microfiction — so Short Story
                // and Novelette are always visible (locked, upgrade-
                // eligible) at the exact moment a reader starts a story.
                // See `NewStoryTypePickerView`, which handles its own
                // lock state and upgrade sheets per type.
                // Family Road Show (step 3a): New Game always opens the game catalog. The old Wander Story setup
                // destinations below stay reachable from nothing and are deleted in step 3b.
                GameCatalogView(path: $path)
            }
            .navigationDestination(for: GameSetupRoute.self) { route in
                GameSetupPlaceholderView(gameType: route.gameType)
            }
            .navigationDestination(for: NewStoryTypeRoute.self) { route in
                if route.storyType == .microfiction {
                    StorySetupView(isMultiUser: route.isMultiUser, path: $path, prefill: route.prefill)
                } else {
                    OpenAIStorySetupFlow(isMultiUser: route.isMultiUser, storyType: route.storyType, path: $path, prefill: route.prefill)
                }
            }
            .navigationDestination(for: SurpriseRoute.self) { route in
                SurpriseCardView(storyType: route.storyType, path: $path)
            }
            .navigationDestination(for: StoryRoute.self) { route in
                StoryReadingView(storyID: route.storyID, path: $path)
            }
            .sheet(item: $continueSheetTarget) { target in
                ContinueStorySheet(
                    storyID: target.id,
                    onContinueReading: {
                        continueSheetTarget = nil
                        path.append(StoryRoute(storyID: target.id))
                    },
                    onContinueAudioMode: {
                        // Deliberately does NOT also push the Reading Pane
                        // onto `path` — Audio Mode and the Reading Pane are
                        // an either/or choice, not a stack. Audio Mode is
                        // presented as its own full-screen cover straight
                        // from here, so dismissing it (back, X, or Pause)
                        // reveals this library screen directly, instead of
                        // surfacing a Reading Pane the reader never asked for.
                        continueSheetTarget = nil
                        nav.presentAudioMode(for: target.id)
                    },
                    onDeleted: {
                        continueSheetTarget = nil
                    }
                )
                // A story whose plan has ended shows the "plan has ended" card as well, which does not fit in the half-height
                // sheet (least of all in a Mac window), so that one opens at three quarters of the screen instead.
                // The Update Cover Art and Title button (only while the story has no generated cover) adds a fourth button, and
                // the out-of-credit notice can add more, so those open taller still.
                .presentationDetents(libraryDetents(for: target.id))
                .presentationDragIndicator(.hidden)
            }
            // A story was just finished: once the library is back on screen, ask for a review if one is due.
            .onChange(of: appState.reviewAskPending) { _, _ in askForReviewIfDue() }
            .onChange(of: path.count) { _, _ in askForReviewIfDue() }
            .onChange(of: continueSheetTarget?.id) { _, _ in askForReviewIfDue() }
            .onChange(of: nav.returnToLibrarySignal) { _, newValue in
                // Covers "began a new story in Audio Only Mode" specifically
                // — StorySetupView is pushed onto `path` before Audio Mode
                // ever opens, and Audio Mode itself never touches `path`
                // (it's a separate full-screen cover), so without this,
                // leaving Audio Mode from that flow left StorySetupView
                // sitting on screen underneath instead of showing this
                // library.
                guard newValue != nil else { return }
                path = NavigationPath()
            }
            .fileImporter(
                isPresented: $isShowingImporter,
                // Filters by this app's OWN declared type (see
                // `StoryPortableFile.utTypeIdentifier` and project.yml's
                // `UTExportedTypeDeclarations`) — the same type
                // Files/iCloud Drive/Mail already show a `.wander`
                // attachment as, now that it's a properly registered
                // document type rather than an ad hoc one built on the
                // fly. Both fallbacks only matter if that registration
                // somehow isn't visible yet (a fresh install before the
                // system has indexed it, say) — `.fileImporter` still
                // needs SOME content type to filter by either way.
                allowedContentTypes: [
                    UTType(StoryPortableFile.utTypeIdentifier)
                        ?? UTType(filenameExtension: StoryPortableFile.fileExtension)
                        ?? .json
                ]
            ) { result in
                switch result {
                case .success(let url):
                    do {
                        let story = try appState.importStory(from: url)
                        importAlertMessage = "“\(story.title)” has been added to your library."
                    } catch {
                        importAlertMessage = error.localizedDescription
                    }
                case .failure(let error):
                    importAlertMessage = error.localizedDescription
                }
            }
            .alert("Import Game", isPresented: isShowingImportAlert) {
                Button("OK") { importAlertMessage = nil }
            } message: {
                Text(importAlertMessage ?? "")
            }
        }
    }

    /// How tall the story sheet opens: three buttons normally; taller when the plan-ended card shows, and taller again
    /// when the story has no generated cover and so also offers "Update Cover Art and Title".
    private func libraryDetents(for storyID: Story.ID) -> Set<PresentationDetent> {
        let locked = appState.lockedStoryType(for: storyID) != nil
        let needsCover = appState.story(with: storyID)?.coverImageData == nil
        // The Podcast button (hidden test feature) adds one more row.
        let hasPodcast = appState.podcastAvailable(for: storyID)
        switch (locked, needsCover) {
        case (false, false): return hasPodcast ? [.fraction(0.72), .large] : [.fraction(0.62), .large]
        case (true, false): return hasPodcast ? [.fraction(0.92), .large] : [.fraction(0.85), .large]
        case (false, true): return hasPodcast ? [.fraction(0.88), .large] : [.fraction(0.78), .large]
        case (true, true): return [.large]
        }
    }

    /// Asks for an App Store review (Apple's own dialog) after the reader has finished a story, if one is due
    /// (`ReviewPrompt`). Only when the library itself is showing: nothing pushed on top, no sheet open, no Audio Mode.
    /// Waits a moment so the screen has settled, and checks again before asking.
    private func askForReviewIfDue() {
        guard appState.reviewAskPending, path.isEmpty, continueSheetTarget == nil, nav.audioModeSession == nil else { return }
        appState.reviewAskPending = false
        guard ReviewPrompt.isDue() else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard path.isEmpty, continueSheetTarget == nil, nav.audioModeSession == nil else { return }
            ReviewPrompt.recordAsk()
            requestReview()
        }
    }

    /// Microfiction Story (the on-device/local free tier) is always
    /// unlimited, so tapping "New Story" never needs to be blocked —
    /// there's always at least Microfiction to fall back to, even with
    /// zero paid entitlement owned. See `NewStoryRoute`'s own destination
    /// switch just above, which always offers the story-length picker in
    /// `.live` mode now, with Short Story/Novelette shown locked when
    /// unowned rather than hidden.
    private var newStoryButtonLabel: some View {
        HStack {
            Image(systemName: "plus.circle.fill")
            Text("New Game").fontWeight(.bold)
        }
        .font(.wpSans(15))
        .foregroundStyle(WPColor.onAccent)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(WPColor.amberDeep, in: Capsule())
    }

    private var newStoryButton: some View {
        NavigationLink(value: NewStoryRoute(isMultiUser: mode == .together)) {
            newStoryButtonLabel
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "book")
                .font(.system(size: 32))
                .foregroundStyle(WPColor.inkFaint)
            Text(mode == .solo ? "No games yet" : "No shared stories yet")
                .font(.wpSerif(17, weight: .semibold))
                .foregroundStyle(WPColor.ink)
            Text("Tap “New Game” to start one.")
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }
}
