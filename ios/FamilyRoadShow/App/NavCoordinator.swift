import Foundation

/// Coordinates the one piece of navigation state that needs to reach across
/// the whole app rather than living inside a single tab's NavigationStack:
/// entering Audio Only Mode, which is presented as a full-screen cover from
/// the app root regardless of which tab or how deep the nav stack is when
/// it's triggered (from StorySetupView for a new story, or from
/// ContinueStorySheet for an existing one).
@MainActor
final class NavCoordinator: ObservableObject {
    struct AudioModeSession: Identifiable {
        let id: RoadGame.ID
        /// Set when Audio Mode opens BEFORE the story exists (a new story begun in Audio Only Mode): the story is made
        /// while Audio Mode shows and says "Stand by" (see `AudioModeController`), then the session carries on with it.
        /// `id` is then only a placeholder for the cover.
        var creation: (@MainActor () async throws -> RoadGame)?
        /// Set when Audio Mode should start at a given chapter and read on from there (the CarPlay chapter list), instead of
        /// its usual start (recap offer, latest part, or the whole story from the beginning). nil: the usual start.
        var startChapter: Int?
        /// The stock cover shown on the car's and lock screen's Now Playing card while a new story is being made (only
        /// used with `creation`). nil: the Fantasy cover.
        var placeholderCoverName: String?
    }

    @Published var audioModeSession: AudioModeSession?

    /// Why a story begun in Audio Only Mode could not be made; the setup screen shows it (and clears it) when Audio Mode closes.
    @Published var audioCreationError: String?

    /// Bumped on every Audio Mode exit to mean *all the way* back to the
    /// story library — not just out of Audio Only Mode. Audio Only Mode is
    /// presented as a full-screen cover over the whole tab bar, so it can't
    /// reach into whichever tab's NavigationStack has something pushed
    /// underneath it (StorySetupView, mid-creating a new story in Audio
    /// Mode; or the Reading Pane, in principle) to pop it directly —
    /// StoryLibraryView and StoryReadingView both listen for this instead
    /// and clear their own path when it changes. This always fires now: an
    /// earlier version only bumped it for "Pause it Here," which left "End
    /// the Story" (and back/X) revealing whatever was left pushed
    /// underneath instead of the library, since dismissing the cover alone
    /// doesn't clear the NavigationStack beneath it.
    @Published var returnToLibrarySignal: UUID?

    func presentAudioMode(for storyID: RoadGame.ID, startingAtChapter chapter: Int? = nil) {
        let session = AudioModeSession(id: storyID, creation: nil, startChapter: chapter)
        // The voice loop starts here, not in the screen: the car can ask for it with no phone window, and a story picked
        // while another is playing replaces it (see `AudioModeController`).
        SharedApp.audio.begin(session)
        audioModeSession = session
    }

    /// Opens Audio Mode straight away for a story that is still to be made: it shows and says "Stand by. Generating the
    /// start of your story." while `create` runs, then narrates the new story.
    func presentAudioMode(creating create: @escaping @MainActor () async throws -> RoadGame, placeholderCoverName: String? = nil) {
        audioCreationError = nil
        let session = AudioModeSession(id: UUID(), creation: create, placeholderCoverName: placeholderCoverName)
        SharedApp.audio.begin(session)
        audioModeSession = session
    }

    func dismissAudioMode() {
        returnToLibrarySignal = UUID()
        audioModeSession = nil
    }
}
