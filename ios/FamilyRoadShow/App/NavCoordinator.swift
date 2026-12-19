import Foundation

/// Coordinates the one piece of navigation state that needs to reach across
/// the whole app rather than living inside a single tab's NavigationStack:
/// entering Audio Only Mode, which is presented as a full-screen cover from
/// the app root regardless of which tab or how deep the nav stack is when
/// it's triggered (the reading view's "Listen in Audio Mode", or the car's lists).
/// Audio Mode only narrates saved games.
@MainActor
final class NavCoordinator: ObservableObject {
    struct AudioModeSession: Identifiable {
        let id: RoadGame.ID
        /// Set when Audio Mode should start at a given chapter and read on from there (the CarPlay chapter list), instead of
        /// its usual start (the latest part, or the whole story from the beginning). nil: the usual start.
        var startChapter: Int?
        /// Set when Audio Mode hosts a Silly Story round (collecting the words by voice) before the game exists; `id`
        /// is then only a placeholder until the game is saved.
        var play: SillyStoryAudioPlay?
    }

    @Published var audioModeSession: AudioModeSession?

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
        let session = AudioModeSession(id: storyID, startChapter: chapter)
        // The voice loop starts here, not in the screen: the car can ask for it with no phone window, and a story picked
        // while another is playing replaces it (see `AudioModeController`).
        SharedApp.audio.begin(session)
        audioModeSession = session
    }

    /// Back to My Games from anywhere in its navigation stack (the end of a game's setup and play).
    func returnToLibrary() {
        returnToLibrarySignal = UUID()
    }

    /// Opens Audio Mode to play a Silly Story round hands-free (see `SillyStoryAudioPlay`).
    func presentAudioMode(playing play: SillyStoryAudioPlay) {
        let session = AudioModeSession(id: UUID(), play: play)
        SharedApp.audio.begin(session)
        audioModeSession = session
    }

    /// Hands any hosted game (Surprise Me) to Audio Mode.
    func presentAudioMode(launching launch: GameAudioLaunch) {
        switch launch {
        case .sillyStory(let play): presentAudioMode(playing: play)
        }
    }

    func dismissAudioMode() {
        returnToLibrarySignal = UUID()
        audioModeSession = nil
    }
}
