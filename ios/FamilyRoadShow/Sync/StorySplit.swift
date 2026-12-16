import Foundation

// MARK: - A story's details, in three groups
//
// The story's details (everything about a story except its text, pictures, extras and history) used to travel as one
// block in iCloud, so anything that changed with every part (the ideas on screen, the OpenAI reply id, the cost
// totals) rewrote the setup choices with it. That is fine for one reader, but with a story shared among friends
// the last person to write would overwrite everyone's copy of the setup. So the details are now three groups, each
// in its own record of the story's zone and each changing for its own reasons:
//
//   StorySetup  (record "setup", WSSetup)  What the author chose when starting: theme, tone, hero, setting, the
//                                          rich setup details, the AI provider, who started it. Written when the
//                                          story is created and almost never again, so ordinary turns never touch
//                                          it. A friend continuing the story reads it from here, with no need for the
//                                          OpenAI reply id.
//   StoryState  (record "story", WSStory)  What every reader should see the same: title, finished or not, cover
//                                          choice, synopsis, last update.
//   StoryWork   (record "work", WSWork)    What belongs to the person writing right now: the ideas on screen, the OpenAI
//                                          reply id, the Mini Story template position, and the token and cost totals.
//                                          Today one record per story; for shared stories each player gets their own
//                                          (and the cost totals move to the player's private area).
//
// Every new field must be optional (or have a default when decoding), so a story saved by an older version still
// reads, and an older version ignores what a newer one adds.

struct StorySetup: Codable, Equatable {
    var theme: StoryTheme
    var tone: StoryTone
    var heroName: String
    var setting: String
    var richDetails: StoryRichSetupDetails?
    var romanticInterest: String?
    var namePool: [String]?
    var aiProviderKind: AIProviderKind?
    var storyType: StoryType?
    var aiModelName: String?
    var createdAt: Date
    var schemaVersion: String
    var appVersionCreated: String
    var iosVersionCreated: String
    /// Whoever started the story.
    var authorID: String?
    var gameType: GameType
    var tripID: UUID?
    var playerIDs: [UUID]
    var templateID: String?

    init(of story: RoadGame) {
        theme = story.theme
        tone = story.tone
        heroName = story.heroName
        setting = story.setting
        richDetails = story.richDetails
        romanticInterest = story.romanticInterest
        namePool = story.namePool
        aiProviderKind = story.aiProviderKind
        storyType = story.storyType
        aiModelName = story.aiModelName
        createdAt = story.createdAt
        schemaVersion = story.schemaVersion
        appVersionCreated = story.appVersionCreated
        iosVersionCreated = story.iosVersionCreated
        authorID = story.authorID
        gameType = story.gameType
        tripID = story.tripID
        playerIDs = story.playerIDs
        templateID = story.templateID
    }

    func apply(to story: inout RoadGame) {
        story.theme = theme
        story.tone = tone
        story.heroName = heroName
        story.setting = setting
        story.richDetails = richDetails
        story.romanticInterest = romanticInterest
        story.namePool = namePool
        story.aiProviderKind = aiProviderKind
        story.storyType = storyType
        story.aiModelName = aiModelName
        story.createdAt = createdAt
        story.schemaVersion = schemaVersion
        story.appVersionCreated = appVersionCreated
        story.iosVersionCreated = iosVersionCreated
        story.authorID = authorID
        story.gameType = gameType
        story.tripID = tripID
        story.playerIDs = playerIDs
        story.templateID = templateID
    }
}

struct StoryState: Codable, Equatable {
    var title: String
    var isComplete: Bool
    var updatedAt: Date
    var deletedAt: Date?
    var coverPalette: CoverPalette
    var coverImageName: String?
    var storySynopsis: String?
    var coverScenePrompt: String?
    var appVersionUpdated: String
    var iosVersionUpdated: String
    var lastUpdatedBy: String

    init(of story: RoadGame) {
        title = story.title
        isComplete = story.isComplete
        updatedAt = story.updatedAt
        deletedAt = story.deletedAt
        coverPalette = story.coverPalette
        coverImageName = story.coverImageName
        storySynopsis = story.storySynopsis
        coverScenePrompt = story.coverScenePrompt
        appVersionUpdated = story.appVersionUpdated
        iosVersionUpdated = story.iosVersionUpdated
        lastUpdatedBy = story.lastUpdatedBy
    }

    func apply(to story: inout RoadGame) {
        story.title = title
        story.isComplete = isComplete
        story.updatedAt = updatedAt
        story.deletedAt = deletedAt
        story.coverPalette = coverPalette
        story.coverImageName = coverImageName
        story.storySynopsis = storySynopsis
        story.coverScenePrompt = coverScenePrompt
        story.appVersionUpdated = appVersionUpdated
        story.iosVersionUpdated = iosVersionUpdated
        story.lastUpdatedBy = lastUpdatedBy
    }
}

struct StoryWork: Codable, Equatable {
    var suggestedNextIdeas: [String]?
    var lastIdeaOptions: [String]?
    var lastChosenIdea: String?
    var conclusionIdeas: [String]?
    var adjustmentIdeas: [String]?
    var adjustmentIdeasPartCount: Int?
    var generatedTitleSuggestions: [String]?
    var lastResponseID: String?
    var templateState: TemplateStoryState?
    var totalTokensUsed: Int?
    var totalImageTokensUsed: Int?
    var totalImageCostUSD: Double?
    var coverArtGenerationCount: Int?
    var totalInputTokens: Int?
    var totalCachedTokens: Int?
    var totalCacheWriteTokens: Int?

    init(of story: RoadGame) {
        suggestedNextIdeas = story.suggestedNextIdeas
        lastIdeaOptions = story.lastIdeaOptions
        lastChosenIdea = story.lastChosenIdea
        conclusionIdeas = story.conclusionIdeas
        adjustmentIdeas = story.adjustmentIdeas
        adjustmentIdeasPartCount = story.adjustmentIdeasPartCount
        generatedTitleSuggestions = story.generatedTitleSuggestions
        lastResponseID = story.lastResponseID
        templateState = story.templateState
        totalTokensUsed = story.totalTokensUsed
        totalImageTokensUsed = story.totalImageTokensUsed
        totalImageCostUSD = story.totalImageCostUSD
        coverArtGenerationCount = story.coverArtGenerationCount
        totalInputTokens = story.totalInputTokens
        totalCachedTokens = story.totalCachedTokens
        totalCacheWriteTokens = story.totalCacheWriteTokens
    }

    func apply(to story: inout RoadGame) {
        story.suggestedNextIdeas = suggestedNextIdeas
        story.lastIdeaOptions = lastIdeaOptions
        story.lastChosenIdea = lastChosenIdea
        story.conclusionIdeas = conclusionIdeas
        story.adjustmentIdeas = adjustmentIdeas
        story.adjustmentIdeasPartCount = adjustmentIdeasPartCount
        story.generatedTitleSuggestions = generatedTitleSuggestions
        story.lastResponseID = lastResponseID
        story.templateState = templateState
        story.totalTokensUsed = totalTokensUsed
        story.totalImageTokensUsed = totalImageTokensUsed
        story.totalImageCostUSD = totalImageCostUSD
        story.coverArtGenerationCount = coverArtGenerationCount
        story.totalInputTokens = totalInputTokens
        story.totalCachedTokens = totalCachedTokens
        story.totalCacheWriteTokens = totalCacheWriteTokens
    }

    /// Running totals only ever grow, so when two devices both changed the record each total takes the larger number.
    /// Everything else comes from `newer`.
    static func merged(local: StoryWork, remote: StoryWork, remoteIsNewer: Bool) -> StoryWork {
        func larger(_ a: Int?, _ b: Int?) -> Int? { (a == nil && b == nil) ? nil : max(a ?? 0, b ?? 0) }
        var out = remoteIsNewer ? remote : local
        out.totalTokensUsed = larger(local.totalTokensUsed, remote.totalTokensUsed)
        out.totalImageTokensUsed = larger(local.totalImageTokensUsed, remote.totalImageTokensUsed)
        out.totalInputTokens = larger(local.totalInputTokens, remote.totalInputTokens)
        out.totalCachedTokens = larger(local.totalCachedTokens, remote.totalCachedTokens)
        out.totalCacheWriteTokens = larger(local.totalCacheWriteTokens, remote.totalCacheWriteTokens)
        out.coverArtGenerationCount = larger(local.coverArtGenerationCount, remote.coverArtGenerationCount)
        if local.totalImageCostUSD != nil || remote.totalImageCostUSD != nil {
            out.totalImageCostUSD = max(local.totalImageCostUSD ?? 0, remote.totalImageCostUSD ?? 0)
        }
        return out
    }
}

extension StoryState {
    /// Both devices changed the story's state: the newer one is the base, a story finished anywhere is finished, and
    /// the update time is the later of the two.
    static func merged(local: StoryState, remote: StoryState) -> (state: StoryState, remoteIsNewer: Bool) {
        let remoteIsNewer = remote.updatedAt >= local.updatedAt
        var out = remoteIsNewer ? remote : local
        out.isComplete = local.isComplete || remote.isComplete
        out.updatedAt = max(local.updatedAt, remote.updatedAt)
        return (out, remoteIsNewer)
    }
}
