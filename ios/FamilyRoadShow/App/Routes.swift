import Foundation

/// Pushed onto a tab's NavigationStack to open the Reading Pane for a story.
struct StoryRoute: Hashable {
    let storyID: Story.ID
}

/// Pushed onto a tab's NavigationStack to open "Begin Your Story."
struct NewStoryRoute: Hashable {
    let isMultiUser: Bool
}

/// Pushed once the reader has picked which story type to spend — see
/// `NewStoryTypePickerView`. Carries that choice forward to whichever
/// setup screen actually generates the story (`StorySetupView` for
/// Microfiction, `OpenAIStorySetupFlow` for Short Story/Novelette) — see
/// `StoryLibraryView`'s own `navigationDestination(for: NewStoryTypeRoute
/// .self)`.
struct NewStoryTypeRoute: Hashable {
    let isMultiUser: Bool
    let storyType: StoryType
    /// Set when the reader taps Edit Details on the Surprise Me card: the setup screen opens filled in with that pick.
    var prefill: SurpriseStory? = nil
}

/// Pushed from the New Story screen's "Surprise Me" rows: opens the Surprise Me card for one story length (solo stories only).
struct SurpriseRoute: Hashable {
    let storyType: StoryType
}
