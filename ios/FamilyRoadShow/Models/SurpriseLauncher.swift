import Foundation

/// Starts Surprise Me stories: picks one (for the card, Shuffle and CarPlay alike) and creates it exactly as the setup
/// screens would. Used by the Surprise Me card in the app and by the CarPlay Surprise Me tab.
@MainActor
enum SurpriseLauncher {
    /// How many times a seed is swapped for another when the moderation check turns its text away (it is our own text, so
    /// this should be rare; the story simply gets another seed instead of showing the reader an alert about words they
    /// never typed).
    private static let moderationRetries = 2

    /// The reader's first name when they can be the hero (name, selfie and the Allow switch all set), else nil.
    static var myselfFirstName: String? {
        UserProfile.shared.reloadSelfieIfMissing()
        guard AppConfig.heroSelfEnabled, UserProfile.shared.isReadyToBeHero else { return nil }
        return UserProfile.shared.firstName
    }

    /// Picks a story of `type` inside `scope`, or nil when the scope holds no seed for it (for example a Children's-only
    /// scope for a Mini Story, which has no Children's theme).
    static func pick(type: StoryType, scope: SurpriseScope, avoiding: [String] = []) -> SurpriseStory? {
        var rng = SystemRandomNumberGenerator()
        let first = myselfFirstName
        let picked = SurprisePicker.pick(
            for: type, scope: scope, myselfFirstName: first,
            recent: SurpriseHistory.shared.recentSeedIDs, avoiding: avoiding, using: &rng
        )
        CoverArtLog.log("surprise_pick", type: type, essential: true,
                        "Surprise Me picked a \(AuditLog.label(for: type)) story: hero is Myself=\(picked?.heroIsMyself == true); the reader could be the hero=\(first != nil); feature on=\(AppConfig.heroSelfEnabled); \(UserProfile.shared.traceSummary)")
        return picked
    }

    /// Creates the story for `first`. If the moderation check turns its text away, another seed from the same scope is used
    /// (up to `moderationRetries` times). A seed is remembered as used only once its story exists.
    ///
    /// The caller has already checked the plan (`StoryLengthState.canStart`) and, for a Short or Long Story, OpenAI consent.
    static func create(
        _ first: SurpriseStory,
        scope: SurpriseScope,
        isMultiUser: Bool = false,
        appState: AppState
    ) async throws -> Story {
        var current = first
        var tried = [first.seedID]
        var attempt = 0
        while true {
            do {
                let story = try await createExactly(current, isMultiUser: isMultiUser, appState: appState)
                SurpriseHistory.shared.noteUsed(current.seedID)
                return story
            } catch let blocked as ModerationBlockedError {
                attempt += 1
                guard attempt <= moderationRetries,
                      let next = pick(type: first.storyType, scope: scope, avoiding: tried) else { throw blocked }
                tried.append(next.seedID)
                current = next
            }
        }
    }

    /// Creates the story for exactly this pick: the same calls the setup screens make, with the AI provider set the way the
    /// story-length picker sets it.
    static func createExactly(_ pick: SurpriseStory, isMultiUser: Bool, appState: AppState) async throws -> Story {
        let isSelf = pick.heroIsMyself && AppConfig.heroSelfEnabled
        CoverArtLog.log("surprise_create", type: pick.storyType,
                        "creating the story: heroIsSelf=\(isSelf) (pick said Myself=\(pick.heroIsMyself)); \(UserProfile.shared.traceSummary)")
        switch pick.storyType {
        case .microfiction:
            AIProviderPreference.selected = .local
            return try await appState.newStory(
                theme: pick.theme,
                tone: StoryTone.defaultTone,
                heroName: pick.composedHero,
                romanticInterest: pick.composedInterest,
                setting: pick.settingForStory,
                isMultiUser: isMultiUser,
                heroIsSelf: isSelf
            )
        case .shortStory, .novelette:
            AIProviderPreference.selected = .openAI
            return try await appState.newStory(
                richDetails: pick.richDetails,
                heroName: pick.composedHero,
                setting: pick.settingForStory,
                isMultiUser: isMultiUser,
                storyType: pick.storyType,
                heroIsSelf: isSelf
            )
        }
    }
}
