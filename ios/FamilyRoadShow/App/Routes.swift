import Foundation

/// Pushed onto a tab's NavigationStack to open the Reading Pane for a story.
struct StoryRoute: Hashable {
    let storyID: RoadGame.ID
}

/// Pushed onto a tab's NavigationStack by New Game: opens the game catalog (`GameCatalogView`).
struct NewGameRoute: Hashable {}
