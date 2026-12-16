import Foundation

/// The words around the "while we make your Mini Story, look at Short Stories" screens: the heading, the line pointing the
/// reader to the Short Story button, and what Audio Mode says out loud. The slides themselves are the Short Story upgrade
/// carousel (`NewStoryTypePickerView.shortStoryPitchSlides`), so the pitch reads the same everywhere. Wording follows the
/// website (design/website-v1.md): no "endless", parts are "up to", and the AI provider is not named.
enum ShortStoryPitch {
    static let waitingTitle = "While we create your Mini Story, check out Short Stories"

    /// Shown under the carousel. It points at the Short Story button on the new story screen, which opens the standard
    /// upgrade dialog; the waiting screen itself has no purchase button.
    static let nextStepHint = "Like what you see? Choose Short Story the next time you start a new story."

    /// True when the pitch is for this reader: no live plan gives Short Stories (a plan that has lapsed counts as none).
    /// A reader who owns one just sees the plain waiting screen.
    @MainActor
    static func shouldShow(_ subscriptions: SubscriptionManager) -> Bool {
        (subscriptions.granted(for: .shortStory) ?? 0) == 0
    }

    /// What Audio Mode says while the Mini Story is made, one short line at a time. Audio Mode stops after the line it is
    /// in the middle of once the story is ready, so each line stands on its own and none depends on the next.
    static var spokenLines: [String] {
        [
            "While you wait, here's a quick look at Short Stories.",
            "A Short Story runs up to \(StoryType.shortStory.fragmentCap) parts, and it's written with richer storytelling.",
            "Characters have real personalities, motivations, and flaws, and the choices they make have consequences that shape what happens next.",
            "Every scene moves the story forward, and the ending pays off the details and relationships you built along the way.",
            "You can choose from \(StoryGenreCategory.allCases.count) genres and over 200 subgenres, and combine them any way you like.",
            "Short Story plans include real cover art for your stories, too.",
            "To try one, choose Short Story the next time you start a new story."
        ]
    }
}
