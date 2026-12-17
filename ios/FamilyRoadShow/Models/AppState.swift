import Foundation
import ImageIO
import SwiftUI

/// Central in-memory store for this prototype. Every mutation is applied to
/// the in-memory `soloStories` array first — there's
/// still no real backend — but it is also saved to disk
/// on every change (see `StoryPersistence`), so the library survives
/// quitting and relaunching the app; it just doesn't sync anywhere. AI
/// generation (story text, cover art, titles) is real once `AppConfig
/// .dataMode == .live` — see `AI/AIServiceFactory.swift`.
@MainActor
final class AppState: ObservableObject {
    // Loaded from disk (see `StoryPersistence`) if anything was saved on a
    // previous run; every mutation below saves the changed list right back
    // via the `didSet`s here, so quitting and relaunching the app (no
    // delete/reinstall needed) no longer loses the library. Only when
    // there's nothing persisted yet — a genuinely first launch — does this
    // fall back to MockData in `.mock` mode, or an empty library in `.live`
    // mode, the same seeding behavior as before persistence existed.
    @Published var soloStories: [RoadGame] = AppState.initialSolo() {
        didSet {
            RoadGamePersistence.saveSolo(soloStories)
            CloudSyncManager.shared.libraryChanged()
        }
    }
    /// Stories the reader deleted. They stay here, out of the library, for `recentlyDeletedRetentionDays` days
    /// (restorable from Settings > Recently Deleted) and are then erased everywhere. Each has `deletedAt` set.
    @Published var recentlyDeleted: [RoadGame] = AppState.initialDeleted() {
        didSet {
            RoadGamePersistence.saveDeleted(recentlyDeleted)
            CloudSyncManager.shared.libraryChanged()
        }
    }

    /// How long a deleted story is kept before it is erased for good, here and in iCloud.
    static let recentlyDeletedRetentionDays = 7

    private static func initialDeleted() -> [RoadGame] {
        RoadGamePersistence.loadDeleted() ?? []
    }

    private static func initialSolo() -> [RoadGame] {
        RoadGamePersistence.loadSolo() ?? (AppConfig.dataMode == .mock ? MockData.soloStories : [])
    }

    /// Simple free-text -> proposal used for the "Continue the Story" mock.
    @Published var pendingProposal: String = ""
    /// Set when the reader finishes a story in reading mode; the library then asks for a review if one is due
    /// (`ReviewPrompt`). Not saved: it only lasts until the library is on screen again.
    @Published var reviewAskPending = false

    /// Where every "AI"-generated fragment, cover, and title suggestion
    /// actually comes from. A computed property, deliberately NOT a
    /// stored `let` — rebuilt fresh from `AppConfig.dataMode`/
    /// `AIProviderPreference.selected` on every access, so switching
    /// providers in Settings → AI Provider takes effect on the very next
    /// generation call instead of needing a relaunch. See
    /// `AI/AIServiceFactory.swift`.
    private var services: AIServices { AIServiceFactory.make() }

    /// Set once, right after launch, by `FamilyRoadShowApp` (see its
    /// `.onAppear`) — `weak` because `SubscriptionManager` is owned by
    /// the app root as its own `@StateObject`/`environmentObject`, not
    /// by `AppState`; this is just a back-reference so `createStory`/
    /// `changeFragment` can enforce plan limits without every call site
    /// having to pass a `SubscriptionManager` down manually. `nil` only
    /// very briefly at launch, and gating checks below treat `nil` as
    /// "unrestricted" rather than crashing, so a story can still always
    /// be created even if that wiring is ever missed.
    weak var subscriptionManager: SubscriptionManager?

    /// The fragment cap that applies to one particular story, for its
    /// entire life. Reads the STORY's own recorded `storyType` (a
    /// historical fact captured at creation, see that property's own doc
    /// comment) rather than the reader's currently-owned plans, so a
    /// story already in progress is never affected by plans bought or
    /// dropped afterward. Matt's spec: local/on-device generation is
    /// ALWAYS capped at `AppConfig.freeTierFragmentCap`, regardless of
    /// the story's recorded type — there's no way to charge for
    /// on-device compute the app doesn't meter (`createStory` already
    /// enforces this at creation time by recording `.microfiction` for
    /// any Local story in the first place; this is the belt-and-braces
    /// backstop for anything created before that was true, or by mistake).
    /// `storyType == nil` (a story saved before this field existed) falls
    /// back to Microfiction's cap, same as a Local story would.
    private func effectiveFragmentCap(for story: RoadGame) -> Int {
        if story.aiProviderKind == .local { return AppConfig.freeTierFragmentCap }
        return (story.storyType ?? .microfiction).fragmentCap
    }

    /// The Short or Long Story type whose plan the reader no longer has, when `id`'s story is one of those and no live
    /// plan grants that type any more; `nil` when the story can still be written (Mini Stories always can, and so can
    /// a Short/Long Story while a plan for its type is active, even if every story in it has been used: the story was
    /// already paid for). A story that has been started has to be finished while a plan for its type is active: once
    /// the last such plan lapses the story stays readable and listenable, but it can no longer be continued, extended,
    /// changed or edited. Reads the live entitlement ledger (`SubscriptionManager.granted(for:)`), so it is right even
    /// before an expired grant has been purged.
    func lockedStoryType(for id: RoadGame.ID) -> StoryType? {
        guard let story = story(with: id), story.aiProviderKind != .local,
              let type = story.storyType, type != .microfiction,
              let subscriptionManager else { return nil }
        return (subscriptionManager.granted(for: type) ?? 0) > 0 ? nil : type
    }

    /// True when `id`'s story can't be written to or edited because its plan has ended (see `lockedStoryType(for:)`).
    func isWritingLocked(_ id: RoadGame.ID) -> Bool { lockedStoryType(for: id) != nil }

    /// The hard backstop behind every UI check: throws `StoryEditError.planEnded` before any AI call or edit.
    private func guardPlanActive(for id: RoadGame.ID) throws {
        if let type = lockedStoryType(for: id) {
            subscriptionManager?.auditEvent("usage", "write_blocked_plan_ended", storyType: type, storyID: id,
                                            detail: "no active plan for \(type.displayName)")
            throw StoryEditError.planEnded(type)
        }
    }

    /// True when nothing more can be added to `id`'s story: it has been
    /// ended, it has already written its full fragment allowance
    /// (`effectiveFragmentCap(for:)`), or its plan has ended (`isWritingLocked`).
    /// Audio Mode uses this to stop after the last narration instead of
    /// asking "What happens next?".
    func isStoryFinished(_ id: RoadGame.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return story.isComplete || story.fragmentCount >= effectiveFragmentCap(for: story) || isWritingLocked(id)
    }

    /// True when writing one more part would land `id`'s story on its fragment cap, so the only thing left to
    /// offer is how the story ends (the same rule the Reading Pane applies with `mustEndStoryOnly`). Audio Mode
    /// uses this to offer ending options instead of "what happens next" options.
    func mustEndStoryOnly(_ id: RoadGame.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return story.fragmentCount >= effectiveFragmentCap(for: story) - 1
    }

    /// Throws if `id`'s story has already made
    /// `AppConfig.maxCoverArtGenerationsPerStory` cover-art generation
    /// calls ("Regenerate from Story" and "Upload a Photo" both count —
    /// see `Story.coverArtGenerationCount`'s own doc comment). Checked at
    /// the top of both `generateCoverArtPreview` overloads, the only two
    /// places that ever call the cover-art service, so this can't be
    /// bypassed by any future call site either. Unlike the fragment cap,
    /// this isn't plan-driven — it's a flat cap on worst-case image spend
    /// per story, same reasoning as `AppConfig.maxCoverArtGenerationsPerStory`'s
    /// own doc comment.
    /// How many more cover-art generations this story may make. Normally the story's cap
    /// (`AppConfig.maxCoverArtGenerationsPerStory`) minus the generations counted so far. One exception: a generation is
    /// counted the moment the picture arrives, before it is saved to the story, so if a counted picture never reached the
    /// story (or cannot be shown) the story would be locked out of a cover it does not have. When the cap is used up but
    /// the story has no usable picture, one more generation is allowed. The reader's plan allowance is still charged for
    /// it, so the real spend stays bounded by what they own.
    func coverArtGenerationsRemaining(for id: RoadGame.ID) -> Int {
        guard let story = story(with: id) else { return AppConfig.maxCoverArtGenerationsPerStory }
        return Self.generationsRemaining(counted: story.coverArtGenerationCount, cap: AppConfig.maxCoverArtGenerationsPerStory,
                                         picture: story.coverImageData)
    }

    /// The rule behind `coverArtGenerationsRemaining(for:)`, as a plain function so it can be tested without a library.
    static func generationsRemaining(counted: Int?, cap: Int, picture: Data?) -> Int {
        let left = max(0, cap - (counted ?? 0))
        if left == 0, !hasUsablePicture(picture) { return 1 }
        return left
    }

    /// True when `data` is a picture the app can actually draw (not empty, not corrupt).
    static func hasUsablePicture(_ data: Data?) -> Bool {
        guard let data, !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceCreateImageAtIndex(source, 0, nil) != nil else { return false }
        return true
    }

    private func guardCoverArtCapNotReached(for id: RoadGame.ID) throws {
        guard let story = story(with: id) else { return }
        if coverArtGenerationsRemaining(for: id) <= 0 {
            subscriptionManager?.auditEvent("usage", "cover_art_blocked", storyType: story.storyType, storyID: id,
                                            detail: "one cover per story already generated")
            throw CoverArtGenerationError.perStoryCapReached
        }
        if (story.coverArtGenerationCount ?? 0) >= AppConfig.maxCoverArtGenerationsPerStory {
            // Let through only because the story has no picture it can show (see `coverArtGenerationsRemaining`).
            subscriptionManager?.auditEvent("usage", "cover_art_repair", storyType: story.storyType, storyID: id,
                                            detail: "a cover was counted but the story has no usable picture; allowing another")
        }
        // Bounds total spend against what the reader has actually paid
        // for, across every owned plan's cover-art grant — independent
        // of the per-story cap just above, which only bounds worst-case
        // spend on a SINGLE story. See
        // `SubscriptionManager.coverArtGrantedTotal`'s own doc comment.
        if let subscriptionManager, !subscriptionManager.canGenerateCoverArt {
            subscriptionManager.auditEvent("usage", "cover_art_blocked", storyType: story.storyType, storyID: id,
                                           detail: "no cover art left in the plans")
            subscriptionManager.auditCounters("cover_art_blocked")
            throw CoverArtGenerationError.entitlementExhausted
        }
    }

    func story(with id: RoadGame.ID) -> RoadGame? {
        soloStories.first(where: { $0.id == id })
    }

    /// Every mutation channel (continue, change a fragment, end, rename, new
    /// cover) routes through here, which also stamps the "last updated"
    /// metadata — timestamp, app version, iOS version, and who made the
    /// change — so that stays correct without every caller having to
    /// remember to do it itself.
    private func updateStory(_ id: RoadGame.ID, _ mutate: (inout RoadGame) -> Void) {
        // Changed on a copy and stored back once, so the library is saved (and handed to iCloud Sync) once per change.
        if let i = soloStories.firstIndex(where: { $0.id == id }) {
            var story = soloStories[i]
            finishUpdate(&story, mutate)
            soloStories[i] = story
        }
    }

    /// Applies one change to a story, then stamps the "last updated" metadata, keeps the newest part's OpenAI reply
    /// id in step with `lastResponseID`, and adds the matching entries to the story's history (audit log).
    private func finishUpdate(_ story: inout RoadGame, _ mutate: (inout RoadGame) -> Void) {
        let before = story
        mutate(&story)
        if AppConfig.logCoverArt,
           before.coverImageData?.count != story.coverImageData?.count
            || before.coverImageName != story.coverImageName
            || before.coverArtGenerationCount != story.coverArtGenerationCount {
            CoverArtLog.log("story_cover_state_changed", story: story.id, type: story.storyType,
                            "cover \(CoverArtLog.describePicture(before.coverImageData)) [asset \(before.coverImageName ?? "-")] -> \(CoverArtLog.describePicture(story.coverImageData)) [asset \(story.coverImageName ?? "-")]; generation count \(before.coverArtGenerationCount ?? 0) -> \(story.coverArtGenerationCount ?? 0)")
        }
        stampUpdateMetadata(&story)
        story.attachResponseIDToNewestPart()
        let events = StoryHistory.events(from: before, to: story)
        if !events.isEmpty { story.history = (story.history ?? []) + events }
    }

    private func stampUpdateMetadata(_ story: inout RoadGame) {
        story.updatedAt = Date()
        story.appVersionUpdated = AppEnvironmentInfo.appVersion
        story.iosVersionUpdated = AppEnvironmentInfo.osVersion
        // Multi-user collaboration isn't built yet — every update is
        // attributed to "Solo" until there's an actual signed-in
        // collaborator to credit instead.
        story.lastUpdatedBy = "Solo"
    }

    /// Adds this call's token usage onto a story's running total —
    /// shared by every mutation below that generates text or suggestions,
    /// so `Story.totalTokensUsed` accumulates across every AI call a
    /// story has ever made rather than just tracking the most recent one.
    /// `?? 0` handles both a story saved before this field existed and
    /// one that's simply never had a nonzero total yet — see
    /// `Story.totalTokensUsed`'s own doc comment for why those two cases
    /// are treated identically. A no-op call (0 tokens, e.g. every MLX
    /// call) still writes the same value back — harmless, and simpler
    /// than special-casing it away.
    private func addTokenUsage(_ tokens: Int, usage: TokenUsageBreakdown?, to story: inout RoadGame) {
        story.totalTokensUsed = (story.totalTokensUsed ?? 0) + tokens
        // `usage` is nil for Mock/MLX calls (see `TokenUsageBreakdown`'s
        // own doc comment) — a no-op here, same as `tokens` being 0 for
        // those calls already is, so `Story.totalInputTokens` etc. stay
        // nil until (and unless) a real OpenAI call actually reports one,
        // same nil-means-"never tracked" reasoning as `totalTokensUsed`.
        guard let usage else { return }
        story.totalInputTokens = (story.totalInputTokens ?? 0) + usage.inputTokens
        story.totalCachedTokens = (story.totalCachedTokens ?? 0) + usage.cachedTokens
        story.totalCacheWriteTokens = (story.totalCacheWriteTokens ?? 0) + usage.cacheWriteTokens
    }

    /// Same as `addTokenUsage(_:to:)` above, but for cover-art tokens —
    /// kept in a separate running total (`Story.totalImageTokensUsed`)
    /// since they're priced at a completely different rate. See that
    /// property's doc comment and `TokenCostEstimator.imageBlendedPricePerMillionTokensUSD`.
    private func addImageTokenUsage(_ tokens: Int, costUSD: Double?, to story: inout RoadGame) {
        story.totalImageTokensUsed = (story.totalImageTokensUsed ?? 0) + tokens
        if let costUSD { story.totalImageCostUSD = (story.totalImageCostUSD ?? 0) + costUSD }
        story.coverArtGenerationCount = (story.coverArtGenerationCount ?? 0) + 1
    }

    /// Adds a recap Extra, or replaces the one already saved for the same part (only the ending's recap is ever
    /// replaced, when the ending is rewritten).
    private func storeRecap(_ extra: StoryExtra, in story: inout RoadGame) {
        var list = story.extras ?? []
        if let i = list.firstIndex(where: { $0.id == extra.id }) { list[i] = extra } else { list.append(extra) }
        story.extras = list.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    /// Saves a game that was just played (see `SillyStoryGame.makeGame`) at the top of My Games.
    func addGame(_ game: RoadGame) {
        soloStories.removeAll { $0.id == game.id }
        soloStories.insert(game, at: 0)
    }

    func endStory(_ id: RoadGame.ID) {
        updateStory(id) { $0.isComplete = true }
    }

    /// Permanently removes a story from whichever list it lives in. Unlike
    /// every other mutation here, there's no "undo" — the confirmation
    /// happens up in the UI (an "Are you sure?" alert) before this is ever
    /// called.
    ///
    /// Deleting moves the story to Recently Deleted, where it can be restored for `recentlyDeletedRetentionDays`
    /// days before it is erased everywhere (see `restoreStory`, `eraseDeletedStory`, `purgeExpiredDeletedStories`).
    func deleteStory(_ id: RoadGame.ID) {
        guard var story = soloStories.first(where: { $0.id == id }) else { return }
        let now = Date()
        story.deletedAt = now
        story.updatedAt = now
        story.history = (story.history ?? []) + [StoryEvent(kind: StoryEventKind.storyDeleted, date: now)]
        // Added to Recently Deleted FIRST, so that at no moment is the story missing from every list (iCloud Sync
        // would read that as an erase).
        recentlyDeleted.removeAll { $0.id == id }
        recentlyDeleted.insert(story, at: 0)
        soloStories.removeAll { $0.id == id }
    }

    /// Brings a story back from Recently Deleted into the library.
    func restoreStory(_ id: RoadGame.ID) {
        guard var story = recentlyDeleted.first(where: { $0.id == id }) else { return }
        let now = Date()
        story.deletedAt = nil
        story.updatedAt = now
        story.history = (story.history ?? []) + [StoryEvent(kind: StoryEventKind.storyRestored, date: now)]
        soloStories.removeAll { $0.id == id }
        soloStories.insert(story, at: 0)
        recentlyDeleted.removeAll { $0.id == id }
    }

    /// "Delete Now" in Recently Deleted: erases the story for good, on this device and in iCloud.
    func eraseDeletedStory(_ id: RoadGame.ID) {
        recentlyDeleted.removeAll { $0.id == id }
    }

    /// Erases every story that has been in Recently Deleted for longer than the retention period. There is no
    /// Three Coves server to run this on a timer, so it runs whenever the app opens or comes to the foreground.
    func purgeExpiredDeletedStories(now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-Double(Self.recentlyDeletedRetentionDays) * 86_400)
        let expired = recentlyDeleted.filter { ($0.deletedAt ?? now) < cutoff }
        guard !expired.isEmpty else { return }
        let ids = Set(expired.map(\.id))
        recentlyDeleted.removeAll { ids.contains($0.id) }
    }

    /// Days left before a story in Recently Deleted is erased (at least 0).
    func daysUntilErased(_ story: RoadGame, now: Date = Date()) -> Int {
        guard let deleted = story.deletedAt else { return Self.recentlyDeletedRetentionDays }
        let elapsed = now.timeIntervalSince(deleted) / 86_400
        return max(0, Self.recentlyDeletedRetentionDays - Int(elapsed))
    }

    // MARK: - iCloud Sync hooks

    /// Every story the sync layer cares about: the library plus Recently Deleted. Later lists win when the same id
    /// is briefly in two of them during a move.
    var storiesForSync: [RoadGame] { soloStories + recentlyDeleted }

    func storyForSync(_ id: RoadGame.ID) -> RoadGame? {
        recentlyDeleted.first(where: { $0.id == id })
            ?? soloStories.first(where: { $0.id == id })
    }

    /// Stores a story that iCloud Sync just assembled (a new one, or an updated one from another device). It goes to
    /// Recently Deleted when `deletedAt` is set, otherwise to the library list it belongs to. The story's own
    /// `updatedAt` is kept as it came, and the cached text session is dropped so the next AI request is built from
    /// the story as it is now (including parts another device wrote).
    func applySyncedStory(_ story: RoadGame) {
        if story.deletedAt != nil {
            if let i = recentlyDeleted.firstIndex(where: { $0.id == story.id }) {
                recentlyDeleted[i] = story
            } else {
                recentlyDeleted.insert(story, at: 0)
            }
            soloStories.removeAll { $0.id == story.id }
            return
        }
        if let i = soloStories.firstIndex(where: { $0.id == story.id }) {
            soloStories[i] = story
        } else {
            soloStories.insert(story, at: 0)
        }
        recentlyDeleted.removeAll { $0.id == story.id }
    }

    /// Removes a story because it was erased from iCloud on another device (only a story that was already in
    /// Recently Deleted is removed; a story still in the library is kept and uploaded again).
    func removeDeletedStoryFromSync(_ id: RoadGame.ID) {
        recentlyDeleted.removeAll { $0.id == id }
    }

    /// One-time pass for stories saved before history existed: gives each a first "History starts here" entry.
    func startHistoryForExistingStories() {
        func started(_ list: [RoadGame]) -> [RoadGame]? {
            guard list.contains(where: { $0.history == nil }) else { return nil }
            return list.map { story in
                guard story.history == nil else { return story }
                var copy = story
                copy.history = [StoryEvent(kind: StoryEventKind.historyStarts)]
                return copy
            }
        }
        if let updated = started(soloStories) { soloStories = updated }
        if let updated = started(recentlyDeleted) { recentlyDeleted = updated }
    }

    /// Puts the reader's own author id (see `AuthorIdentity`) on every story and part that has none yet: stories made
    /// before the id was known, and ones made while iCloud was not available. Does not count as a change to a story
    /// (`updatedAt` and the history are left alone). Safe to call again.
    func fillMissingAuthors(_ id: String) {
        func filled(_ list: [RoadGame]) -> [RoadGame]? {
            guard list.contains(where: \.hasMissingAuthor) else { return nil }
            return list.map { story in
                guard story.hasMissingAuthor else { return story }
                var copy = story
                copy.fillMissingAuthors(id)
                return copy
            }
        }
        if let updated = filled(soloStories) { soloStories = updated }
        if let updated = filled(recentlyDeleted) { recentlyDeleted = updated }
    }

    /// Renames one chapter in place. Purely a label change — unlike adding
    /// or changing a fragment, this doesn't revert a "Complete" story back
    /// to Active.
    func renameChapter(_ id: RoadGame.ID, chapterIndex: Int, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        updateStory(id) { story in
            guard story.chapters.indices.contains(chapterIndex) else { return }
            story.chapters[chapterIndex].title = trimmed
        }
    }

    /// Renames a story — reachable from the Cover Art editor, since that's
    /// the sheet the user is most likely to be in right after ending a
    /// story (via "Update Cover Art"), but it also works mid-story from the
    /// Reading Pane's cover art icon.
    func renameStory(_ id: RoadGame.ID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Defense in depth: the Cover Art editor's title field already
        // enforces this live while typing, but this is the one place every
        // rename actually lands, so it's capped here too regardless of
        // where the text came from.
        updateStory(id) { $0.title = String(trimmed.prefix(RoadGame.maxTitleLength)) }
    }

    /// True when the fragment is the last one of the last chapter, the only one that may be changed.
    func isLatestFragment(of story: RoadGame, chapterIndex: Int, fragmentIndex: Int) -> Bool {
        guard chapterIndex == story.chapters.count - 1, let last = story.chapters.last else { return false }
        return fragmentIndex == last.fragments.count - 1
    }

    /// Builds the shared cover-art context for a story: theme/hero/setting
    /// plus wherever `coverArtSource(for:)` says its content should come
    /// from, so a generated cover can reflect what's actually happened
    /// rather than just the initial premise.
    private func artContext(for story: RoadGame) -> StoryArtContext {
        StoryArtContext(
            storyName: story.title,
            theme: story.theme,
            heroName: story.heroName,
            setting: story.setting,
            source: coverArtSource(for: story),
            richDetails: story.richDetails,
            storyType: story.storyType,
            setup: nil,
            fullText: fullText(of: story)
        )
    }

    /// Chains onto this story's own live Open AI Responses state when it
    /// was actually built that way and still has a response id to chain
    /// from; sends the full story text otherwise (every Local story, and
    /// the rare Open AI story missing a `lastResponseID`) — see
    /// `CoverArtSource`'s own doc comment for why this scales better and
    /// why the full-text path deliberately stays reachable for an Open AI
    /// request too. Keyed on `story.aiProviderKind` — a fact recorded
    /// about THIS story at creation time — never on the app's current
    /// global `AIProviderPreference.selected`.
    private func coverArtSource(for story: RoadGame) -> CoverArtSource {
        if story.aiProviderKind == .openAI, let responseID = story.lastResponseID {
            return .previousResponse(id: responseID)
        }
        return .fullSynopsis(fullText(of: story))
    }

    /// The Open AI Responses id `suggestTitles`/`suggestConclusions` should
    /// chain onto instead of resending the story's full text — same
    /// eligibility as `coverArtSource(for:)`'s `.previousResponse` case
    /// (only a story actually built on the Open AI Responses provider,
    /// and only once it has a response id at all). Unlike cover art,
    /// title/conclusion suggestions still get `fullText(of: story)` too
    /// (`StoryTitleContext.fullText` stays populated regardless) — the
    /// services themselves decide whether to chain or replay, the same
    /// way `OpenAIResponsesStoryTextGenerationService.callResponses` picks
    /// between the two for fragment generation.
    private func responseIDToChainFrom(for story: RoadGame) -> String? {
        story.aiProviderKind == .openAI ? story.lastResponseID : nil
    }

    private func fullText(of story: RoadGame) -> String {
        story.chapters.flatMap(\.fragments).map(\.text).joined(separator: "\n\n")
    }

    /// "Regenerate from Story" — generates a brand-new cover from the
    /// story's own context (theme, premise, everything written so far) and
    /// hands the raw image data back WITHOUT touching the story. The
    /// Cover Art editor holds this as a proposed preview, next to the
    /// story's current cover, until the reader reviews it and taps Save —
    /// see `commitCoverArtEdits`, the only thing that actually writes it to
    /// the story.
    ///
    /// When the story's hero is Myself and the reader has a saved selfie they allowed to be shared (see
    /// `coverWouldUseSelfie(for:)`), the cover is painted from the selfie so the hero looks like them, unless
    /// `usingSelfie` is false (the reader turned it off for this cover, or is retrying without their photo).
    func generateCoverArtPreview(for id: RoadGame.ID, usingSelfie: Bool = true) async throws -> Data {
        guard let story = story(with: id) else {
            throw NSError(domain: "AppState", code: 1, userInfo: [NSLocalizedDescriptionKey: "That story couldn't be found."])
        }
        if AppConfig.logCoverArt {
            let selfieNow = selfieForCoverArt(of: story)
            CoverArtLog.log("selfie_decision", story: id, type: story.storyType,
                            "reader asked to use selfie=\(usingSelfie); hero is Myself=\(story.heroIsSelf == true); selfie available for this story=\(selfieNow.map { CoverArtLog.size($0.count) } ?? "NO"); so the cover will be made \(usingSelfie && selfieNow != nil ? "WITH the selfie" : "WITHOUT the selfie"); \(UserProfile.shared.traceSummary)")
        }
        if usingSelfie, let selfie = selfieForCoverArt(of: story) {
            return try await generateCoverArtPreview(for: id, usingPhoto: selfie, detail: "with the reader's selfie")
        }
        CoverArtLog.log("generate_start", story: id, type: story.storyType, essential: true,
                        "path=from-story, no photo; count=\(story.coverArtGenerationCount ?? 0) of cap \(AppConfig.maxCoverArtGenerationsPerStory); story cover now: \(CoverArtLog.describePicture(story.coverImageData)); credits left=\(subscriptionManager?.coverArtRemaining ?? -1)")
        CoverArtLog.beginRequest()
        defer { CoverArtLog.endRequest() }
        let startedAt = Date()
        do { try guardCoverArtCapNotReached(for: id) } catch {
            CoverArtLog.log("generate_refused", story: id, type: story.storyType, essential: true, "guard said no: \(error.localizedDescription)")
            throw error
        }
        let context = artContext(for: story)
        CoverArtLog.log("generate_request_sent", story: id, type: story.storyType, "brief source ready; calling the cover service (from story)")
        let result: GeneratedCoverArt
        do { result = try await services.coverArt.generateCoverArt(context: context) } catch {
            CoverArtLog.log("generate_failed", story: id, type: story.storyType, essential: true,
                            "after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s; nothing counted; \(CoverArtLog.errorText(error))")
            throw error
        }
        CoverArtLog.log("generate_reply", story: id, type: story.storyType, essential: true,
                        "after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s; picture: \(CoverArtLog.describePicture(result.imageData)); tokens=\(result.tokensUsed)")
        try requireUsablePicture(result.imageData, for: story)
        // Tracked at generation time, not at Save (`commitCoverArtEdits`) —
        // the API call already happened and cost whatever it cost, whether
        // or not the reader ends up keeping this particular preview.
        updateStory(id) {
            addImageTokenUsage(result.tokensUsed, costUSD: result.costUSD, to: &$0)
            // Saved straight away (not at Save): it describes the story, not the picture the reader keeps.
            if let synopsis = result.synopsis { $0.storySynopsis = synopsis }
            if let scene = result.scenePrompt { $0.coverScenePrompt = scene }
        }
        subscriptionManager?.recordCoverArtGenerated(storyID: id, storyType: story.storyType,
                                                     detail: "from story; image tokens \(result.tokensUsed)")
        CoverArtLog.log("generate_counted", story: id, type: story.storyType,
                        "counted and charged; story count now \(self.story(with: id)?.coverArtGenerationCount ?? -1); picture NOT saved on the story yet (the caller saves it); credits left=\(subscriptionManager?.coverArtRemaining ?? -1)")
        return result.imageData
    }

    /// "Upload a Photo" — same as above, but the reader's photo is worked
    /// into the generated illustration as a customization, not used as-is.
    /// Also returns a preview only; nothing is committed until Save.
    func generateCoverArtPreview(for id: RoadGame.ID, usingPhoto photo: Data) async throws -> Data {
        try await generateCoverArtPreview(for: id, usingPhoto: photo, detail: "with reference photo")
    }

    /// True when "Regenerate from Story" for this story would use the reader's selfie: the feature is on, the story's
    /// hero is Myself, and the reader has a selfie saved and has tapped Allow on the My Profile screen. The Cover Art
    /// screen shows its "your selfie will be used" line (and the switch to turn it off for this cover) from this.
    func coverWouldUseSelfie(for id: RoadGame.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return selfieForCoverArt(of: story) != nil
    }

    /// The reader's selfie for this story's cover, or nil when it must not be used (feature off, hero is someone else,
    /// no selfie, or sharing not allowed).
    private func selfieForCoverArt(of story: RoadGame) -> Data? {
        UserProfile.shared.selfie(forCoverOf: story)
    }

    private func generateCoverArtPreview(for id: RoadGame.ID, usingPhoto photo: Data, detail: String) async throws -> Data {
        guard let story = story(with: id) else {
            throw NSError(domain: "AppState", code: 1, userInfo: [NSLocalizedDescriptionKey: "That story couldn't be found."])
        }
        CoverArtLog.log("generate_start", story: id, type: story.storyType, essential: true,
                        "path=\(detail); photo sent: \(CoverArtLog.describePicture(photo)); count=\(story.coverArtGenerationCount ?? 0) of cap \(AppConfig.maxCoverArtGenerationsPerStory); story cover now: \(CoverArtLog.describePicture(story.coverImageData)); credits left=\(subscriptionManager?.coverArtRemaining ?? -1)")
        CoverArtLog.beginRequest()
        defer { CoverArtLog.endRequest() }
        let startedAt = Date()
        do { try guardCoverArtCapNotReached(for: id) } catch {
            CoverArtLog.log("generate_refused", story: id, type: story.storyType, essential: true, "guard said no: \(error.localizedDescription)")
            throw error
        }
        let context = artContext(for: story)
        CoverArtLog.log("generate_request_sent", story: id, type: story.storyType, "brief source ready; calling the cover service (with photo)")
        let result: GeneratedCoverArt
        do { result = try await services.coverArt.generateCoverArt(context: context, referencePhoto: photo) } catch {
            CoverArtLog.log("generate_failed", story: id, type: story.storyType, essential: true,
                            "after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s; nothing counted; \(CoverArtLog.errorText(error))")
            throw error
        }
        CoverArtLog.log("generate_reply", story: id, type: story.storyType, essential: true,
                        "after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s; picture: \(CoverArtLog.describePicture(result.imageData)); tokens=\(result.tokensUsed)")
        try requireUsablePicture(result.imageData, for: story)
        updateStory(id) {
            addImageTokenUsage(result.tokensUsed, costUSD: result.costUSD, to: &$0)
            // Saved straight away (not at Save): it describes the story, not the picture the reader keeps.
            if let synopsis = result.synopsis { $0.storySynopsis = synopsis }
            if let scene = result.scenePrompt { $0.coverScenePrompt = scene }
        }
        subscriptionManager?.recordCoverArtGenerated(storyID: id, storyType: story.storyType,
                                                     detail: "\(detail); image tokens \(result.tokensUsed)")
        CoverArtLog.log("generate_counted", story: id, type: story.storyType,
                        "counted and charged; story count now \(self.story(with: id)?.coverArtGenerationCount ?? -1); picture NOT saved on the story yet (the caller saves it); credits left=\(subscriptionManager?.coverArtRemaining ?? -1)")
        return result.imageData
    }

    /// A generation whose picture cannot be drawn is not counted against the story or the reader's plan and is never
    /// saved: it throws, so the reader can simply try again.
    private func requireUsablePicture(_ data: Data, for story: RoadGame) throws {
        let usable = Self.hasUsablePicture(data)
        CoverArtLog.log("decode_check", story: story.id, type: story.storyType, essential: !usable,
                        "full decode of the returned picture: \(usable ? "OK, it can be drawn" : "FAILED, it cannot be drawn"); \(CoverArtLog.describePicture(data))")
        guard usable else {
            subscriptionManager?.auditEvent("usage", "cover_art_unusable", storyType: story.storyType, storyID: story.id,
                                            detail: "the picture could not be read; not counted")
            throw CoverArtGenerationError.unusablePicture
        }
    }

    /// Commits a proposed title and/or a proposed cover image together as
    /// ONE mutation (one `updatedAt` stamp) — called only from the Cover
    /// Art editor's Save button, once the reader has compared the proposed
    /// preview against the story's current title/cover and decided to keep
    /// it. Pass `nil` for either to leave that half of the story untouched;
    /// generating a preview (via `generateCoverArtPreview`) or picking a
    /// suggested title never reaches the story itself until this runs.
    func commitCoverArtEdits(_ id: RoadGame.ID, title: String?, coverImageData: Data?) {
        let existing = story(with: id)
        CoverArtLog.log("commit_start", story: id, type: existing?.storyType,
                        "story found=\(existing != nil); new picture: \(CoverArtLog.describePicture(coverImageData)); new title given=\(title != nil); cover before: \(CoverArtLog.describePicture(existing?.coverImageData))")
        defer {
            let after = story(with: id)
            CoverArtLog.log("commit_done", story: id, type: after?.storyType, essential: coverImageData != nil,
                            "cover after: \(CoverArtLog.describePicture(after?.coverImageData)); saved to library (the display, Now Playing and the CarPlay lists redraw from this)")
        }
        updateStory(id) { story in
            if let title {
                let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    story.title = String(trimmed.prefix(RoadGame.maxTitleLength))
                }
            }
            if let coverImageData {
                story.coverImageData = coverImageData
                story.coverImageName = nil
            }
        }
    }

    /// Asks for up to three title suggestions grounded in the story's
    /// premise and everything written in it so far. Doesn't rename the
    /// story itself — the caller (the Cover Art editor's title field) does
    /// that only once the reader picks one.
    ///
    /// OpenAI titles are requested at most once per story: the first result
    /// is saved on the story (`Story.generatedTitleSuggestions`) and every
    /// later call just returns it, with no network request and no cost. A
    /// failed request saves nothing, so it can be retried. Titles always come from the OpenAI title service (kept for a
    /// possible upgrade on finished games).
    func suggestTitles(for id: RoadGame.ID) async throws -> [String] {
        guard let story = story(with: id) else { return [] }
        if let saved = story.generatedTitleSuggestions, !saved.isEmpty { return saved }
        let context = StoryTitleContext(
            storyName: story.title,
            theme: story.theme,
            heroName: story.heroName,
            setting: story.setting,
            genreName: story.richDetails?.primaryGenre.category.rawValue,
            fullText: fullText(of: story),
            storyType: story.storyType
        )
        let result = try await AIServiceFactory.makeCloudTitleService().generateTitleSuggestions(context: context)
        updateStory(id) {
            addTokenUsage(result.tokensUsed, usage: result.usage, to: &$0)
            if !result.suggestions.isEmpty { $0.generatedTitleSuggestions = result.suggestions }
        }
        return result.suggestions
    }

}

/// Thrown by `AppState.createStory` when the reader's plan has no more
/// stories left for the current period — see `SubscriptionManager
/// .canCreateStory`. `StoryLibraryView` is expected to catch this same
/// condition earlier and route to the paywall before even attempting
/// creation, but this is the backstop for any other call site.
/// Thrown by `continueStory`, `startNewChapter`, and
/// `endStory(_:withPrompt:)` when the story has already reached the
/// fragment cap that applies to it — see
/// `AppState.guardFragmentCapNotReached(for:)`.
enum FragmentLimitError: LocalizedError {
    case capReached

    var errorDescription: String? {
        switch self {
        case .capReached:
            return "This story has already reached its plan's part limit and can't be extended further."
        }
    }
}

/// Thrown by every action that writes to or edits a Short or Long Story (`continueStory`, `endStory(_:withPrompt:)`,
/// `startNewChapter`, `changeFragment`, `setFragmentText`, `suggestAdjustments`, `suggestConclusions`) when no live plan
/// grants that story's type any more. See `AppState.lockedStoryType(for:)`. Reading and listening are never blocked.
enum StoryEditError: LocalizedError {
    case planEnded(StoryType)

    var errorDescription: String? {
        switch self {
        case .planEnded(let type):
            return PlanEndedNotice.message(for: type)
        }
    }
}

enum StoryCreationError: LocalizedError {
    /// Carries which `StoryType` ran out, so the message can name it —
    /// e.g. "Short Story" rather than a generic "your plan."
    case storyCapReached(StoryType)

    var errorDescription: String? {
        switch self {
        case .storyCapReached(let type):
            return "You've used every \(type.displayName.lowercased()) entitlement you own for this period. Add or upgrade a plan to start another, or wait for it to renew."
        }
    }
}

/// Thrown by `AppState.changeFragment` when that specific fragment has
/// already used its one allowed AI-driven change.
enum FragmentChangeError: LocalizedError {
    case alreadyChanged
    case notLatestPart

    var errorDescription: String? {
        switch self {
        case .alreadyChanged:
            return "This part of the story has already been changed once, and each part can only be changed once."
        case .notLatestPart:
            return "Only the most recent part of the story can be changed."
        }
    }
}

/// Thrown by `AppState.generateCoverArtPreview` (either overload) — see
/// `AppState.guardCoverArtCapNotReached(for:)` for the two independent
/// limits these two cases correspond to.
enum CoverArtGenerationError: LocalizedError {
    /// This ONE story has hit `AppConfig.maxCoverArtGenerationsPerStory`
    /// — a flat per-story ceiling, regardless of how much entitlement
    /// remains overall.
    case perStoryCapReached
    /// The reader's shared cover-art entitlement pool
    /// (`SubscriptionManager.coverArtRemaining`) is at 0 — this
    /// particular story could still generate more, but nothing's left
    /// to spend.
    case entitlementExhausted
    /// OpenAI answered, but the picture could not be read. Not counted and not saved.
    case unusablePicture

    var errorDescription: String? {
        switch self {
        case .perStoryCapReached:
            return "This story has used all \(AppConfig.maxCoverArtGenerationsPerStory) of its cover art generations. Save your favorite from what you've already made."
        case .entitlementExhausted:
            return "You've used all the cover art generations included in your plans for this period. Add Cover Art Only or another plan to get more, or wait for your plans to renew."
        case .unusablePicture:
            return "We couldn't make a usable cover this time. It did not use up your cover art, so please try again."
        }
    }
}
