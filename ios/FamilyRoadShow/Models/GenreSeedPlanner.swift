import Foundation

// Chooses the central trouble for a new Short or Long Story that uses one of the genre flows (GenreFlowLibrary.swift). The
// seeds are in GenreSeeds.swift; the wording of the premise line is in `MysteryFlowPromptText.premiseLines`. See
// `other/genre-seeds-pack-v1.md`.
//
// The seed is drawn ONCE, when the story is created, and saved in the story's flow plan (`StoryRichSetupDetails.flowPlan`),
// so every later prompt for that story carries the same text and the cached prompt prefix never changes.
//
// Variety: the device remembers the last three seeds drawn for each genre and avoids them. If that leaves nothing (it
// cannot with the shipped seeds, but a flow could have too few), it avoids only the last one, and then anything at all, so a
// story always gets a seed when the flow has any.

enum GenreSeedPlanner {
    /// How many recent seeds per genre are avoided.
    static let rememberCount = 3

    /// The plan for a new Short or Long story in a genre-flow genre: the genre-flow marker with a central trouble when the
    /// flow has a fitting seed, and the plain marker when it has none (or the seeds are switched off).
    static func makePlan(for rich: StoryRichSetupDetails, flow: StoryFlowKind) -> StoryFlowPlan {
        var generator = SystemRandomNumberGenerator()
        return makePlan(for: rich, flow: flow, recentIDs: recentIDs(for: rich.primaryGenre.category), using: &generator)
    }

    /// Same, with the recent ids (oldest first) and the random source passed in so a test can fix both.
    static func makePlan<G: RandomNumberGenerator>(
        for rich: StoryRichSetupDetails,
        flow: StoryFlowKind,
        recentIDs: [String],
        using generator: inout G
    ) -> StoryFlowPlan {
        guard AppConfig.genreSeedsEnabled,
              let seed = pick(flow: flow, category: rich.primaryGenre.category, childrens: rich.isChildrens, recentIDs: recentIDs, using: &generator)
        else { return StoryFlowPlan.genreFlow }
        if AppConfig.logPlotPrompts {
            print("[PlotPlan] new genre-flow story: \(flow.displayName) | seed \(seed.id) \"\(seed.text)\"")
        }
        return StoryFlowPlan.genreFlow(seedID: seed.id, seedText: seed.text)
    }

    /// The seed for this flow, or nil when the flow has none that suits. A Children's story whose primary genre is not
    /// Children's Fiction (a Children's secondary genre) only draws gentle seeds, and a genre with no gentle seeds draws none.
    static func pick<G: RandomNumberGenerator>(
        flow: StoryFlowKind,
        category: StoryGenreCategory,
        childrens: Bool,
        recentIDs: [String],
        using generator: inout G
    ) -> GenreSeed? {
        var eligible = GenreSeedLibrary.seeds(for: flow)
        if childrens, category != .childrens {
            eligible = eligible.filter { $0.isGentle }
        }
        guard !eligible.isEmpty else { return nil }
        if let forcedID = AppConfig.genreSeedTestForcedID, let forced = eligible.first(where: { $0.id == forcedID }) {
            return forced
        }
        // Avoid the last three, then only the last one, then nothing.
        for avoidCount in [rememberCount, 1, 0] {
            let avoid = Set(recentIDs.suffix(avoidCount))
            let candidates = eligible.filter { !avoid.contains($0.id) }
            if let picked = candidates.randomElement(using: &generator) { return picked }
        }
        return nil
    }

    // MARK: Remembering the recent seeds

    private static func recentKey(for category: StoryGenreCategory) -> String {
        "genreSeedRecent.\(category.rawValue)"
    }

    /// The seeds drawn most recently for this genre on this device, oldest first, at most `rememberCount`.
    static func recentIDs(for category: StoryGenreCategory) -> [String] {
        (UserDefaults.standard.stringArray(forKey: recentKey(for: category)) ?? []).suffix(rememberCount).map { $0 }
    }

    /// The list after this seed has been used: the seed last, no repeats, at most `rememberCount` kept.
    static func updatedRecentIDs(_ recent: [String], adding id: String) -> [String] {
        Array((recent.filter { $0 != id } + [id]).suffix(rememberCount))
    }

    /// Called once the story has been created and saved, so a failed creation never uses up a seed.
    static func recordUse(of plan: StoryFlowPlan, category: StoryGenreCategory) {
        guard plan.hasGenreSeed else { return }
        let updated = updatedRecentIDs(recentIDs(for: category), adding: plan.seedID)
        UserDefaults.standard.set(updated, forKey: recentKey(for: category))
    }
}
