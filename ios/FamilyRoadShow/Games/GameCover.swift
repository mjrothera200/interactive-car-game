import UIKit

/// The default covers bundled in Assets.xcassets, made once by other/scripts/make-cover-art.py (prompts in
/// other/cover-art/cover-prompts.json). Used most specific first:
///
/// 1. Template: "TemplateCover-<template id>" (none yet; added later only where one is worth it).
/// 2. Category: "CategoryCover-<shelf raw value>", for example "CategoryCover-mysteries".
/// 3. Game: "GameCover-<game>", for example "GameCover-silly-story".
///
/// A missing asset is skipped, so a cover added later (or a template cover dropped into the catalog) is picked up by
/// every game, old ones included, with no change to saved data. Below all of these, `CoverArtView` draws its gradient.
@MainActor
enum GameCover {
    static func templateAsset(_ templateID: String) -> String { "TemplateCover-\(templateID)" }
    static func categoryAsset(_ category: SillyStoryCategory) -> String { "CategoryCover-\(category.rawValue)" }

    static func gameAsset(_ gameType: GameType) -> String {
        switch gameType {
        case .sillyStory: return "GameCover-silly-story"
        }
    }

    private static var known: [String: Bool] = [:]

    /// True when the asset catalog has an image with this name (remembered after the first look).
    static func exists(_ name: String) -> Bool {
        if let hit = known[name] { return hit }
        let found = UIImage(named: name) != nil
        known[name] = found
        return found
    }

    /// The best bundled cover for a game of this type and template, or nil when none is bundled.
    static func defaultName(gameType: GameType, templateID: String?) -> String? {
        var candidates: [String] = []
        if let templateID {
            candidates.append(templateAsset(templateID))
            if let template = SillyStoryTemplateLibrary.shared.template(id: templateID) {
                candidates.append(categoryAsset(template.category))
            }
        }
        candidates.append(gameAsset(gameType))
        return candidates.first(where: exists)
    }
}

extension RoadGame {
    /// The bundled cover to show: the game's own `coverImageName` when that asset exists, else the default cover for
    /// its template, category or game type. A cover made for this game (`coverImageData`) still wins over both; that
    /// order is in `CoverArtView` and `NowPlayingArtwork`.
    @MainActor
    var displayCoverImageName: String? {
        if let name = coverImageName, GameCover.exists(name) { return name }
        return GameCover.defaultName(gameType: gameType, templateID: templateID)
    }
}

extension SillyStoryTemplate {
    /// The default cover for a game of this template (template, then category, then game cover).
    @MainActor
    var coverName: String? { GameCover.defaultName(gameType: .sillyStory, templateID: id) }
}
