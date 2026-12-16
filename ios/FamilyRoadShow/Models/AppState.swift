import Foundation
import ImageIO
import SwiftUI

/// Central in-memory store for this prototype. Every mutation is applied to
/// the in-memory `soloStories`/`togetherStories` arrays first — there's
/// still no real backend — but those two arrays are now also saved to disk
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
    @Published var soloStories: [Story] = AppState.initialSolo() {
        didSet {
            StoryPersistence.saveSolo(soloStories)
            CloudSyncManager.shared.libraryChanged()
        }
    }
    @Published var togetherStories: [Story] = AppState.initialTogether() {
        didSet {
            StoryPersistence.saveTogether(togetherStories)
            CloudSyncManager.shared.libraryChanged()
        }
    }
    /// Stories the reader deleted. They stay here, out of the library, for `recentlyDeletedRetentionDays` days
    /// (restorable from Settings > Recently Deleted) and are then erased everywhere. Each has `deletedAt` set.
    @Published var recentlyDeleted: [Story] = AppState.initialDeleted() {
        didSet {
            StoryPersistence.saveDeleted(recentlyDeleted)
            CloudSyncManager.shared.libraryChanged()
        }
    }

    /// How long a deleted story is kept before it is erased for good, here and in iCloud.
    static let recentlyDeletedRetentionDays = 7

    private static func initialDeleted() -> [Story] {
        StoryPersistence.loadDeleted() ?? []
    }

    private static func initialSolo() -> [Story] {
        StoryPersistence.loadSolo() ?? (AppConfig.dataMode == .mock ? MockData.soloStories : [])
    }

    private static func initialTogether() -> [Story] {
        StoryPersistence.loadTogether() ?? (AppConfig.dataMode == .mock ? MockData.togetherStories : [])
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

    /// One conversational session per story, so `StoryTextGenerationService`
    /// calls always see the full history for that story — see
    /// `StoryGenerationSession`. Created lazily (`session(for:)`) rather
    /// than eagerly for every story, since a story that already existed
    /// before this session object was introduced (every seeded mock story,
    /// or anything from a previous app launch) doesn't have one yet.
    private var textSessions: [Story.ID: StoryGenerationSession] = [:]

    /// The stories whose podcast episode is being written right now (hidden test feature, see `generatePodcast`).
    /// Published so the Podcast sheet shows "recording" if it is closed and opened again while the request runs.
    @Published private(set) var podcastGenerating: Set<Story.ID> = []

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

    /// Throws if `id`'s story has already reached the fragment cap that
    /// applies to it (see `effectiveFragmentCap(for:)`) — the hard
    /// technical limit behind the UI's own gating in
    /// `StoryReadingView`/`AddInputSheet`. Checked at the top of every
    /// fragment-adding action (`continueStory`, `startNewChapter`,
    /// `endStory(_:withPrompt:)`), not just relied on client-side, so
    /// paging back into an already-capped story later — or any other
    /// call site added in the future — can't add past the limit.
    private func guardFragmentCapNotReached(for id: Story.ID) throws {
        guard let story = story(with: id) else { return }
        if story.fragmentCount >= effectiveFragmentCap(for: story) {
            throw FragmentLimitError.capReached
        }
    }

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
    private func effectiveFragmentCap(for story: Story) -> Int {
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
    func lockedStoryType(for id: Story.ID) -> StoryType? {
        guard let story = story(with: id), story.aiProviderKind != .local,
              let type = story.storyType, type != .microfiction,
              let subscriptionManager else { return nil }
        return (subscriptionManager.granted(for: type) ?? 0) > 0 ? nil : type
    }

    /// True when `id`'s story can't be written to or edited because its plan has ended (see `lockedStoryType(for:)`).
    func isWritingLocked(_ id: Story.ID) -> Bool { lockedStoryType(for: id) != nil }

    /// The hard backstop behind every UI check: throws `StoryEditError.planEnded` before any AI call or edit.
    private func guardPlanActive(for id: Story.ID) throws {
        if let type = lockedStoryType(for: id) {
            subscriptionManager?.auditEvent("usage", "write_blocked_plan_ended", storyType: type, storyID: id,
                                            detail: "no active plan for \(type.displayName)")
            throw StoryEditError.planEnded(type)
        }
    }

    /// Support audit log: one row each time a part is added to a story (continue, ending or new chapter).
    private func auditPartAdded(_ id: Story.ID, kind: String) {
        guard let story = story(with: id) else { return }
        subscriptionManager?.auditEvent("usage", "story_part_added", storyType: story.storyType, storyID: id,
                                        detail: "\(kind); part \(story.fragmentCount) of \(effectiveFragmentCap(for: story))")
    }

    /// True when nothing more can be added to `id`'s story: it has been
    /// ended, it has already written its full fragment allowance
    /// (`effectiveFragmentCap(for:)`), or its plan has ended (`isWritingLocked`).
    /// Audio Mode uses this to stop after the last narration instead of
    /// asking "What happens next?".
    func isStoryFinished(_ id: Story.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return story.isComplete || story.fragmentCount >= effectiveFragmentCap(for: story) || isWritingLocked(id)
    }

    /// True when writing one more part would land `id`'s story on its fragment cap, so the only thing left to
    /// offer is how the story ends (the same rule the Reading Pane applies with `mustEndStoryOnly`). Audio Mode
    /// uses this to offer ending options instead of "what happens next" options.
    func mustEndStoryOnly(_ id: Story.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return story.fragmentCount >= effectiveFragmentCap(for: story) - 1
    }

    /// The chapter title the model proposed with the latest part (`GeneratedFragment.nextChapterTitle`), when it gave one
    /// and it is not a title the story already has; nil otherwise. The New Chapter box and Audio Mode prefer this to the
    /// flow's own code-written names (`StoryFlowKind.suggestedChapterTitle`), which stay as the fallback.
    func modelSuggestedChapterTitle(for id: Story.ID) -> String? {
        guard let story = story(with: id), let raw = textSessions[id]?.suggestedNextChapterTitle else { return nil }
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let used = Set(story.chapters.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return used.contains(title.lowercased()) ? nil : title
    }

    /// The chapter name to offer when the NEXT part of `id`'s story begins a new phase of its story flow (the point where
    /// a new chapter fits best), or nil when the next part belongs in the current chapter. The same rule the Reading
    /// Pane's sheet uses to preselect "New Chapter" (`AddInputSheet.phaseChange`): the story has a flow (Short and Long
    /// Story), at least one part is written, the next part is not the story's last (only ways to end it are offered
    /// then), the story is not written from code-made choices (Mode 2), and the next part starts a new phase. Audio
    /// Mode uses it to announce and create the chapter without a screen to tap.
    func suggestedNewChapterTitle(for id: Story.ID) -> String? {
        guard let story = story(with: id), story.fragmentCount > 0, !mustEndStoryOnly(id),
              !(AppConfig.localLLMMode == .template && story.templateState != nil),
              let flow = story.richDetails?.storyFlow,
              let fragmentCap = story.storyType?.fragmentCap else { return nil }
        let next = story.fragmentCount + 1
        guard flow.beginsNewPhase(atFragmentNumber: next, fragmentCap: fragmentCap) else { return nil }
        let phase = flow.phase(forFragmentNumber: next, fragmentCap: fragmentCap)
        if let modelTitle = modelSuggestedChapterTitle(for: id) { return modelTitle }
        let title = flow.suggestedChapterTitle(for: phase, heroName: story.heroName, existingTitles: story.chapters.map { $0.title })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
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
    func coverArtGenerationsRemaining(for id: Story.ID) -> Int {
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

    private func guardCoverArtCapNotReached(for id: Story.ID) throws {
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

    func story(with id: Story.ID) -> Story? {
        soloStories.first(where: { $0.id == id }) ?? togetherStories.first(where: { $0.id == id })
    }

    /// Every mutation channel (continue, change a fragment, end, rename, new
    /// cover) routes through here, which also stamps the "last updated"
    /// metadata — timestamp, app version, iOS version, and who made the
    /// change — so that stays correct without every caller having to
    /// remember to do it itself.
    private func updateStory(_ id: Story.ID, _ mutate: (inout Story) -> Void) {
        // Changed on a copy and stored back once, so the library is saved (and handed to iCloud Sync) once per change.
        if let i = soloStories.firstIndex(where: { $0.id == id }) {
            var story = soloStories[i]
            finishUpdate(&story, mutate)
            soloStories[i] = story
        } else if let i = togetherStories.firstIndex(where: { $0.id == id }) {
            var story = togetherStories[i]
            finishUpdate(&story, mutate)
            togetherStories[i] = story
        }
    }

    /// Applies one change to a story, then stamps the "last updated" metadata, keeps the newest part's OpenAI reply
    /// id in step with `lastResponseID`, and adds the matching entries to the story's history (audit log).
    private func finishUpdate(_ story: inout Story, _ mutate: (inout Story) -> Void) {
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

    private func stampUpdateMetadata(_ story: inout Story) {
        story.updatedAt = Date()
        story.appVersionUpdated = AppEnvironmentInfo.appVersion
        story.iosVersionUpdated = AppEnvironmentInfo.osVersion
        // Multi-user collaboration isn't built yet — every update is
        // attributed to "Solo" until there's an actual signed-in
        // collaborator to credit instead.
        story.lastUpdatedBy = "Solo"
    }

    /// Returns the running text-generation session for a story, creating
    /// one if this is the first generation call this story has ever gone
    /// through in this app launch.
    ///
    /// A brand-new story (via `newStory`) always already has one — it's
    /// created up front, before the opening line even exists, so the
    /// opening itself becomes the session's first turn. This lazy path is
    /// for everything else: every seeded mock story, and any story from
    /// before this session mechanism existed. For those, the story's
    /// existing text (every fragment written so far) is backfilled in as a
    /// single assistant turn, so the very next generated fragment still
    /// has the whole story as context instead of picking up with no memory
    /// of what's already happened.
    private func session(for id: Story.ID) -> StoryGenerationSession {
        let story = story(with: id)
        if let existing = textSessions[id] {
            // Refreshed on every call, cache hit or not — this is read
            // fresh from the real `Story.fragmentCount` (never
            // reconstructed from `turns`, which collapse every
            // already-written fragment into a single assistant turn on
            // the backfill path just below) right before the next
            // generation call, so `StoryFlowKind.phase(forFragmentNumber
            // :fragmentCap:)` always sees the true count of whatever's
            // ALREADY written, not a stale one from this session's
            // creation. See `StoryGenerationSession.fragmentsWrittenSoFar`.
            existing.fragmentsWrittenSoFar = story?.fragmentCount ?? 0
            return existing
        }
        let setup = StorySetupContext(
            theme: story?.theme ?? .fantasy,
            tone: story?.tone ?? StoryTone.defaultTone,
            heroName: story?.heroName ?? "",
            setting: story?.setting ?? "",
            richDetails: story?.richDetails,
            storyType: story?.storyType,
            romanticInterest: story?.romanticInterest
        )
        if AppConfig.logPlotPrompts, let rich = story?.richDetails, rich.usesThreeJobSuggestions {
            print("[PlotPlan] session rebuilt for \(story?.title ?? "?"): flowPlan \(rich.flowPlan != nil ? "kept" : "missing")")
        }
        let created = StoryGenerationSession(setup: setup, lastResponseID: story?.lastResponseID, storyName: story?.title ?? "Untitled Story")
        created.fragmentsWrittenSoFar = story?.fragmentCount ?? 0
        created.templateState = story?.templateState
        if let pool = story?.namePool { created.restoreNamePool(pool) }
        if let story, !story.chapters.isEmpty {
            let existingText = story.chapters.flatMap(\.fragments).map(\.text).joined(separator: "\n\n")
            // A synthetic leading `.user` turn -- see
            // MLXStoryTextGenerationService.generateOpening's matching
            // fix for the full reasoning. Without this, the very first
            // generation call for a REOPENED Local (MLX) story (app
            // relaunch mid-story, or this session cache simply getting
            // evicted) replayed `turns` starting with a lone `.assistant`
            // entry, which the local model's chat template rejects with
            // "Conversation roles must alternate user/assistant/user/
            // assistant/...". Harmless for an OpenAI-backed story --
            // `OpenAIResponsesStoryTextGenerationService.replayInput`
            // has no such ordering requirement -- so this is a universal
            // fix, not a Local-only special case.
            created.record(.user, "(Begin the story.)")
            created.record(.assistant, existingText)
        }
        textSessions[id] = created
        return created
    }

    /// Last-resort guard against a generation call that technically
    /// succeeds (no thrown error) but comes back with nothing worth
    /// appending — `OpenAIStoryTextGenerationService` already throws with a
    /// full diagnostic before ever returning a blank or malformed
    /// `GeneratedFragment` (see its `decodeGeneration(_:callSite:)`), so in
    /// the normal live-mode path this should never actually fire. It stays
    /// here anyway as a second, provider-agnostic backstop — the rule this
    /// enforces ("never let a blank or bracket-only result reach the
    /// story") shouldn't depend on every current and future
    /// `StoryTextGenerationService` implementation remembering to check it
    /// itself. Catches both plain empty text and the degenerate case
    /// reported in testing — a reply that's technically non-empty but is
    /// just leftover JSON punctuation (`{}`, `[]`, `{ }`) with no actual
    /// prose in it.
    private func requireNonEmptyText(_ generated: GeneratedFragment) throws -> GeneratedFragment {
        let trimmed = generated.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let strippedOfJSONPunctuation = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "{}[]\"',: \t\n"))
        guard !trimmed.isEmpty, !strippedOfJSONPunctuation.isEmpty else {
            print("\(OpenAIDiagnostics.logTag) AppState.requireNonEmptyText: rejected a generated fragment with no real text. Raw text field: \(generated.text)")
            // Same fixed reader-facing message every AI/network failure
            // uses (see `OpenAIClient.ClientError`) — this is still a
            // "reached the server, but the reply was unusable" case, not a
            // connectivity one, even though it's a plain `NSError` rather
            // than a `ClientError` since it can in principle come from any
            // `StoryTextGenerationService`, not just the OpenAI one.
            throw NSError(domain: "AppState", code: 2, userInfo: [NSLocalizedDescriptionKey: "AI Server Unavailable. Try Again Later."])
        }
        return generated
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
    private func addTokenUsage(_ tokens: Int, usage: TokenUsageBreakdown?, to story: inout Story) {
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
    private func addImageTokenUsage(_ tokens: Int, costUSD: Double?, to story: inout Story) {
        story.totalImageTokensUsed = (story.totalImageTokensUsed ?? 0) + tokens
        if let costUSD { story.totalImageCostUSD = (story.totalImageCostUSD ?? 0) + costUSD }
        story.coverArtGenerationCount = (story.coverArtGenerationCount ?? 0) + 1
    }

    /// Keeps the recap and part line that came back with a brand-new part as that part's own "recap" Extra. Called
    /// inside the same change that adds the part, so the part and its recap are saved (and synced) together. Does
    /// nothing when the reply had no usable recap (Mini Story, another provider, a blank or malformed recap): the
    /// part is saved normally and the recap is simply missing, which every screen tolerates. A recap failure never
    /// blocks a part. No history line is written for it (see `StoryHistory`).
    private func saveRecap(from generated: GeneratedFragment, forNewPart part: Fragment, isEnding: Bool, in story: inout Story) {
        if AppConfig.logRecap { Self.logRecapResult(generated, part: part, partNumber: story.fragmentCount, isEnding: isEnding) }
        guard let text = StoryExtra.usableRecap(generated.recap) else { return }
        storeRecap(StoryExtra.recap(forPart: part, partNumber: story.fragmentCount, text: text,
                                    line: StoryExtra.usablePartLine(generated.partLine), isEnding: isEnding), in: &story)
    }

    /// `AppConfig.logRecap`: the new part's text, the recap and part line OpenAI returned with it, word counts, and
    /// whether the recap was kept or dropped (and why). Copy these blocks out of the console to share a run.
    private static func logRecapResult(_ generated: GeneratedFragment, part: Fragment, partNumber: Int, isEnding: Bool) {
        func words(_ text: String) -> Int { text.split(whereSeparator: { $0.isWhitespace }).count }
        let recap = (generated.recap ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let status: String
        if recap.isEmpty {
            status = "NONE RETURNED"
        } else if StoryExtra.usableRecap(generated.recap) == nil {
            status = "DROPPED (\(words(recap)) words, outside \(StoryExtra.usableRecapWordRange))"
        } else {
            status = "kept"
        }
        print("[FamilyRoadShow/Recap] ===== PART \(partNumber)\(isEnding ? " (ending)" : "") =====")
        print("[FamilyRoadShow/Recap] PART TEXT (\(words(part.text)) words): \(part.text)")
        print("[FamilyRoadShow/Recap] RECAP (\(words(recap)) words, \(status)): \(recap)")
        print("[FamilyRoadShow/Recap] PART LINE (\(words(generated.partLine ?? "")) words): \(generated.partLine ?? "")")
    }

    /// Adds a recap Extra, or replaces the one already saved for the same part (only the ending's recap is ever
    /// replaced, when the ending is rewritten).
    private func storeRecap(_ extra: StoryExtra, in story: inout Story) {
        var list = story.extras ?? []
        if let i = list.firstIndex(where: { $0.id == extra.id }) { list[i] = extra } else { list.append(extra) }
        story.extras = list.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    /// "AI continues the story" — appends a generated fragment built from
    /// whatever idea (possibly empty) the reader gave, to the last chapter.
    func continueStory(_ id: Story.ID, withPrompt prompt: String, moderateInput: Bool = true) async throws {
        try guardPlanActive(for: id)
        try guardFragmentCapNotReached(for: id)
        if moderateInput {
            try await moderateReaderInput([ModerationField(id: .nextIdea, label: "What happens next", text: prompt)])
        }
        let genSession = session(for: id)
        let offeredIdeas = story(with: id)?.suggestedNextIdeas
        let generated = try requireNonEmptyText(try await services.text.generateContinuation(session: genSession, idea: prompt))
        updateStory(id) { story in
            guard var last = story.chapters.last else { return }
            let newPart = Fragment(text: generated.text, authorID: AuthorIdentity.current)
            last.fragments.append(newPart)
            story.chapters[story.chapters.count - 1] = last
            saveRecap(from: generated, forNewPart: newPart, isEnding: false, in: &story)
            // Kept for the Change dialog's "Rewrite" (see `Story.lastIdeaOptions`).
            story.lastIdeaOptions = offeredIdeas
            story.lastChosenIdea = prompt
            // Adding on to a "Complete" story means it's being continued —
            // it's not finished anymore.
            story.isComplete = false
            story.suggestedNextIdeas = generated.suggestions
            // Only ever non-nil under the Responses provider — see
            // `Story.lastResponseID`; the Chat Completions provider never
            // touches `genSession.lastResponseID`, so this is a harmless
            // no-op write of `nil` there.
            story.lastResponseID = genSession.lastResponseID
            story.namePool = genSession.namePool
            story.templateState = genSession.templateState
            addTokenUsage(generated.tokensUsed, usage: generated.usage, to: &story)
        }
        auditPartAdded(id, kind: "continue")
    }

    func endStory(_ id: Story.ID) {
        updateStory(id) { $0.isComplete = true }
    }

    /// "AI writes a conclusion" — appends a generated closing fragment to
    /// the last chapter, built from the reader's chosen ending idea, and
    /// marks the story Complete in the same step. This is the "End the
    /// Story" segment of the Reading Pane's "Continue the Story" sheet;
    /// the plain `endStory(_:)` above is a separate, simpler action (still
    /// used by the Outline's "Finish Story" flow) that just flips the flag
    /// on whatever's already been written, with no new text generated.
    func endStory(_ id: Story.ID, withPrompt prompt: String, moderateInput: Bool = true) async throws {
        try guardPlanActive(for: id)
        try guardFragmentCapNotReached(for: id)
        if moderateInput {
            try await moderateReaderInput([ModerationField(id: .endingIdea, label: "How the story ends", text: prompt)])
        }
        let genSession = session(for: id)
        let offeredEndings = story(with: id)?.conclusionIdeas
        let generated = try requireNonEmptyText(try await services.text.generateEnding(session: genSession, idea: prompt))
        updateStory(id) { story in
            guard var last = story.chapters.last else { return }
            let newPart = Fragment(text: generated.text, authorID: AuthorIdentity.current)
            last.fragments.append(newPart)
            story.chapters[story.chapters.count - 1] = last
            saveRecap(from: generated, forNewPart: newPart, isEnding: true, in: &story)
            story.lastIdeaOptions = offeredEndings
            story.lastChosenIdea = prompt
            story.isComplete = true
            // No "what happens next" once the story's over.
            story.suggestedNextIdeas = nil
            story.lastResponseID = genSession.lastResponseID
            story.namePool = genSession.namePool
            story.templateState = genSession.templateState
            addTokenUsage(generated.tokensUsed, usage: generated.usage, to: &story)
        }
        auditPartAdded(id, kind: "ending")
    }

    /// Permanently removes a story from whichever list it lives in. Unlike
    /// every other mutation here, there's no "undo" — the confirmation
    /// happens up in the UI (an "Are you sure?" alert) before this is ever
    /// called.
    ///
    /// Deleting moves the story to Recently Deleted, where it can be restored for `recentlyDeletedRetentionDays`
    /// days before it is erased everywhere (see `restoreStory`, `eraseDeletedStory`, `purgeExpiredDeletedStories`).
    func deleteStory(_ id: Story.ID) {
        textSessions.removeValue(forKey: id)
        guard var story = soloStories.first(where: { $0.id == id }) ?? togetherStories.first(where: { $0.id == id }) else { return }
        let now = Date()
        story.deletedAt = now
        story.updatedAt = now
        story.history = (story.history ?? []) + [StoryEvent(kind: StoryEventKind.storyDeleted, date: now)]
        // Added to Recently Deleted FIRST, so that at no moment is the story missing from every list (iCloud Sync
        // would read that as an erase).
        recentlyDeleted.removeAll { $0.id == id }
        recentlyDeleted.insert(story, at: 0)
        soloStories.removeAll { $0.id == id }
        togetherStories.removeAll { $0.id == id }
    }

    /// Brings a story back from Recently Deleted into the library.
    func restoreStory(_ id: Story.ID) {
        guard var story = recentlyDeleted.first(where: { $0.id == id }) else { return }
        let now = Date()
        story.deletedAt = nil
        story.updatedAt = now
        story.history = (story.history ?? []) + [StoryEvent(kind: StoryEventKind.storyRestored, date: now)]
        if story.isMultiUser {
            togetherStories.removeAll { $0.id == id }
            togetherStories.insert(story, at: 0)
        } else {
            soloStories.removeAll { $0.id == id }
            soloStories.insert(story, at: 0)
        }
        recentlyDeleted.removeAll { $0.id == id }
    }

    /// "Delete Now" in Recently Deleted: erases the story for good, on this device and in iCloud.
    func eraseDeletedStory(_ id: Story.ID) {
        recentlyDeleted.removeAll { $0.id == id }
        textSessions.removeValue(forKey: id)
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
    func daysUntilErased(_ story: Story, now: Date = Date()) -> Int {
        guard let deleted = story.deletedAt else { return Self.recentlyDeletedRetentionDays }
        let elapsed = now.timeIntervalSince(deleted) / 86_400
        return max(0, Self.recentlyDeletedRetentionDays - Int(elapsed))
    }

    // MARK: - iCloud Sync hooks

    /// Every story the sync layer cares about: the library plus Recently Deleted. Later lists win when the same id
    /// is briefly in two of them during a move.
    var storiesForSync: [Story] { soloStories + togetherStories + recentlyDeleted }

    func storyForSync(_ id: Story.ID) -> Story? {
        recentlyDeleted.first(where: { $0.id == id })
            ?? soloStories.first(where: { $0.id == id })
            ?? togetherStories.first(where: { $0.id == id })
    }

    /// Stores a story that iCloud Sync just assembled (a new one, or an updated one from another device). It goes to
    /// Recently Deleted when `deletedAt` is set, otherwise to the library list it belongs to. The story's own
    /// `updatedAt` is kept as it came, and the cached text session is dropped so the next AI request is built from
    /// the story as it is now (including parts another device wrote).
    func applySyncedStory(_ story: Story) {
        textSessions.removeValue(forKey: story.id)
        if story.deletedAt != nil {
            if let i = recentlyDeleted.firstIndex(where: { $0.id == story.id }) {
                recentlyDeleted[i] = story
            } else {
                recentlyDeleted.insert(story, at: 0)
            }
            soloStories.removeAll { $0.id == story.id }
            togetherStories.removeAll { $0.id == story.id }
            return
        }
        if story.isMultiUser {
            if let i = togetherStories.firstIndex(where: { $0.id == story.id }) {
                togetherStories[i] = story
            } else {
                togetherStories.insert(story, at: 0)
            }
            soloStories.removeAll { $0.id == story.id }
        } else {
            if let i = soloStories.firstIndex(where: { $0.id == story.id }) {
                soloStories[i] = story
            } else {
                soloStories.insert(story, at: 0)
            }
            togetherStories.removeAll { $0.id == story.id }
        }
        recentlyDeleted.removeAll { $0.id == story.id }
    }

    /// Removes a story because it was erased from iCloud on another device (only a story that was already in
    /// Recently Deleted is removed; a story still in the library is kept and uploaded again).
    func removeDeletedStoryFromSync(_ id: Story.ID) {
        recentlyDeleted.removeAll { $0.id == id }
    }

    /// One-time pass for stories saved before history existed: gives each a first "History starts here" entry.
    func startHistoryForExistingStories() {
        func started(_ list: [Story]) -> [Story]? {
            guard list.contains(where: { $0.history == nil }) else { return nil }
            return list.map { story in
                guard story.history == nil else { return story }
                var copy = story
                copy.history = [StoryEvent(kind: StoryEventKind.historyStarts)]
                return copy
            }
        }
        if let updated = started(soloStories) { soloStories = updated }
        if let updated = started(togetherStories) { togetherStories = updated }
        if let updated = started(recentlyDeleted) { recentlyDeleted = updated }
    }

    /// Puts the reader's own author id (see `AuthorIdentity`) on every story and part that has none yet: stories made
    /// before the id was known, and ones made while iCloud was not available. Does not count as a change to a story
    /// (`updatedAt` and the history are left alone). Safe to call again.
    func fillMissingAuthors(_ id: String) {
        func filled(_ list: [Story]) -> [Story]? {
            guard list.contains(where: \.hasMissingAuthor) else { return nil }
            return list.map { story in
                guard story.hasMissingAuthor else { return story }
                var copy = story
                copy.fillMissingAuthors(id)
                return copy
            }
        }
        if let updated = filled(soloStories) { soloStories = updated }
        if let updated = filled(togetherStories) { togetherStories = updated }
        if let updated = filled(recentlyDeleted) { recentlyDeleted = updated }
    }

    /// Appends a brand-new chapter. The reader's typed idea for how it
    /// starts is "AI"-generated into the opening fragment the same way
    /// `continueStory` generates a continuation — it's a prompt/cue, not
    /// the literal final text — so this stays consistent with how every
    /// other generation in the app works. Jumps the story back to Active,
    /// same reasoning as any other addition.
    func startNewChapter(_ id: Story.ID, title: String, openingPrompt: String, moderateInput: Bool = true) async throws {
        try guardPlanActive(for: id)
        try guardFragmentCapNotReached(for: id)
        // The chapter name is always typed; the opening idea only needs checking when it was typed or spoken.
        var typed = [ModerationField(id: .chapterTitle, label: "Chapter name", text: title)]
        if moderateInput { typed.append(ModerationField(id: .nextIdea, label: "How the chapter begins", text: openingPrompt)) }
        try await moderateReaderInput(typed)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let genSession = session(for: id)
        let offeredIdeas = story(with: id)?.suggestedNextIdeas
        let opening = try requireNonEmptyText(try await services.text.generateNewChapterOpening(session: genSession, idea: openingPrompt))
        // The reader's own typed title always wins when they gave one;
        // otherwise prefer what the AI generated for this chapter (see
        // `GeneratedFragment.chapterTitle`), and only fall back to a
        // randomized stand-in if neither is available — never a single
        // fixed default every blank-titled chapter used to share.
        let chapterTitle = trimmedTitle.isEmpty
            ? (opening.chapterTitle ?? Chapter.randomOpeningTitleFallback())
            : trimmedTitle
        updateStory(id) { story in
            let newPart = Fragment(text: opening.text, authorID: AuthorIdentity.current)
            story.chapters.append(Chapter(title: chapterTitle, fragments: [newPart]))
            saveRecap(from: opening, forNewPart: newPart, isEnding: false, in: &story)
            story.lastIdeaOptions = offeredIdeas
            story.lastChosenIdea = openingPrompt
            story.isComplete = false
            story.suggestedNextIdeas = opening.suggestions
            story.lastResponseID = genSession.lastResponseID
            story.namePool = genSession.namePool
            story.templateState = genSession.templateState
            addTokenUsage(opening.tokensUsed, usage: opening.usage, to: &story)
        }
        auditPartAdded(id, kind: "new chapter")
    }

    /// Renames one chapter in place. Purely a label change — unlike adding
    /// or changing a fragment, this doesn't revert a "Complete" story back
    /// to Active.
    func renameChapter(_ id: Story.ID, chapterIndex: Int, title: String) {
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
    func renameStory(_ id: Story.ID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Defense in depth: the Cover Art editor's title field already
        // enforces this live while typing, but this is the one place every
        // rename actually lands, so it's capped here too regardless of
        // where the text came from.
        updateStory(id) { $0.title = String(trimmed.prefix(Story.maxTitleLength)) }
    }

    /// "AI changes an existing part of the story" — replaces the text of
    /// one already-written fragment in place, rather than appending a new
    /// one. Used when the reader has paged back to an earlier fragment and
    /// asks to change it, as opposed to continuing at the end.
    func changeFragment(_ id: Story.ID, chapterIndex: Int, fragmentIndex: Int, withPrompt prompt: String, moderateInput: Bool = true, asAdjustments: Bool = false) async throws {
        try guardPlanActive(for: id)
        // One AI-driven change per fragment, on every plan — checked
        // before spending an API call. Manual editing
        // (`setFragmentText`, below) is a completely separate path and
        // stays available regardless of this flag.
        // Only the LATEST part can be changed: once another part is added, the earlier ones are fixed, because
        // changing them can seriously damage the plot that was built on them.
        if let story = story(with: id), !isLatestFragment(of: story, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex) {
            throw FragmentChangeError.notLatestPart
        }
        if let story = story(with: id),
           story.chapters.indices.contains(chapterIndex),
           story.chapters[chapterIndex].fragments.indices.contains(fragmentIndex),
           story.chapters[chapterIndex].fragments[fragmentIndex].hasBeenChanged {
            throw FragmentChangeError.alreadyChanged
        }

        if moderateInput {
            try await moderateReaderInput([ModerationField(id: .changeIdea, label: "How to change this part", text: prompt)])
        }
        let genSession = session(for: id)
        // A rewrite asks for no new recap and the part keeps the one it was first given, except for the ending: it has
        // no later part to fix the story so far, so its recap (of the whole story) is written again.
        let changedPartID = story(with: id).flatMap { story -> UUID? in
            guard story.chapters.indices.contains(chapterIndex),
                  story.chapters[chapterIndex].fragments.indices.contains(fragmentIndex) else { return nil }
            return story.chapters[chapterIndex].fragments[fragmentIndex].id
        }
        let rewritesEnding = changedPartID.flatMap { story(with: id)?.recapExtra(forPart: $0)?.isEndingRecap } ?? false
        genSession.rewritingEnding = rewritesEnding
        defer { genSession.rewritingEnding = false }
        // `asAdjustments`: the prompt is a list of small changes from the Adjustments tab, so everything else stays.
        let rewritten: GeneratedFragment
        if asAdjustments {
            rewritten = try await services.text.generateAdjustedFragment(session: genSession, adjustments: prompt)
        } else {
            rewritten = try await services.text.generateChangedFragment(session: genSession, idea: prompt)
        }
        let generated = try requireNonEmptyText(rewritten)
        updateStory(id) { story in
            guard story.chapters.indices.contains(chapterIndex),
                  story.chapters[chapterIndex].fragments.indices.contains(fragmentIndex) else { return }
            story.chapters[chapterIndex].fragments[fragmentIndex].text = generated.text
            story.chapters[chapterIndex].fragments[fragmentIndex].hasBeenChanged = true
            if rewritesEnding {
                let endingPart = story.chapters[chapterIndex].fragments[fragmentIndex]
                saveRecap(from: generated, forNewPart: endingPart, isEnding: true, in: &story)
            }
            // The idea behind this part is now the rewrite request (the offered ideas stay as they were).
            story.lastChosenIdea = prompt
            // Changing a "Complete" story means it's being continued too —
            // same reasoning as continueStory above.
            story.isComplete = false
            story.suggestedNextIdeas = generated.suggestions
            story.lastResponseID = genSession.lastResponseID
            story.namePool = genSession.namePool
            story.templateState = genSession.templateState
            addTokenUsage(generated.tokensUsed, usage: generated.usage, to: &story)
        }
        // The rewritten piece replaced the old one in the story; the session
        // holds both, so it is rebuilt from the story's text next time.
        forgetCachedTextSession(for: id)
    }

    /// Up to three small changes the reader could ask for in the latest part (Short and Long Story, Change dialog ->
    /// Adjustments). Fetched the first time the tab is opened and kept on the story, so closing and reopening the
    /// dialog does not ask again; the saved ideas are only valid while the story still has the same number of parts.
    /// Not part of the story's OpenAI chain, so later parts never see this call.
    func suggestAdjustments(for id: Story.ID) async throws -> [String] {
        try guardPlanActive(for: id)
        guard let current = story(with: id), current.richDetails != nil else { return [] }
        let partCount = current.fragmentCount
        if let saved = current.adjustmentIdeas, !saved.isEmpty, current.adjustmentIdeasPartCount == partCount {
            return saved
        }
        let genSession = session(for: id)
        guard let result = try await services.text.suggestAdjustments(session: genSession) else { return [] }
        updateStory(id) { story in
            story.adjustmentIdeas = result.options
            story.adjustmentIdeasPartCount = partCount
            addTokenUsage(result.tokensUsed, usage: result.usage, to: &story)
        }
        return result.options
    }

    // MARK: Renaming characters (Mini Story, Mode 2)

    /// All the text of a story that can mention a character: every part and the offered choices.
    private func storyTexts(of story: Story) -> [String] {
        story.chapters.flatMap { $0.fragments.map(\.text) } + (story.suggestedNextIdeas ?? [])
    }

    /// Whether the Change dialog's Adjustments tab should offer renaming: a Mode 2 Mini Story with a saved state.
    func canRenameCharacters(in id: Story.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return story.richDetails == nil && story.templateState != nil && AppConfig.localLLMMode == .template
    }

    /// The characters (never the hero) who have appeared so far and can be given a new name.
    func renameCandidates(for id: Story.ID) -> [TemplateCharacterRenamer.Candidate] {
        guard canRenameCharacters(in: id), let story = story(with: id), let state = story.templateState else { return [] }
        return TemplateCharacterRenamer.candidates(in: state, storyText: story.chapters.flatMap { $0.fragments.map(\.text) })
    }

    /// nil when `name` can be used for `old`, else what to tell the reader.
    func renameProblem(for id: Story.ID, name: String, replacing old: String, otherNewNames: [String]) -> String? {
        guard let story = story(with: id), let state = story.templateState else { return CharacterRenameError.notAvailable.errorDescription }
        // A full name (first name + surname) must never get through; titles and places are fine.
        if let problem = NameCheck.problem(forName: name) { return problem }
        return TemplateCharacterRenamer.problem(with: name, replacing: old, state: state, storyText: storyTexts(of: story), otherNewNames: otherNewNames)
    }

    /// A built-in name of the same gender as `old` that nothing in the story uses.
    func suggestedName(for id: Story.ID, replacing old: TemplateCharacterRenamer.Candidate, excluding: [String]) -> String? {
        guard let story = story(with: id), let state = story.templateState else { return nil }
        let used = [state.mystery.hero, state.mystery.ally, state.mystery.decoy, state.mystery.culprit] + excluding
        return TemplateCharacterRenamer.suggestion(gender: old.gender, storyText: storyTexts(of: story), excluding: used)
    }

    /// Gives characters new names everywhere in the story, with no AI call: the saved story state (so every part written
    /// from now on uses them), all finished parts and chapter titles, the story title and the offered choices. Only on
    /// the latest part, and it uses up that part's one change like every other kind of change.
    func renameCharacters(_ id: Story.ID, chapterIndex: Int, fragmentIndex: Int, renames: [(old: String, new: String)]) throws {
        guard !renames.isEmpty, canRenameCharacters(in: id), let current = story(with: id), let state = current.templateState,
              current.chapters.indices.contains(chapterIndex),
              current.chapters[chapterIndex].fragments.indices.contains(fragmentIndex) else {
            throw CharacterRenameError.notAvailable
        }
        if !isLatestFragment(of: current, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex) { throw FragmentChangeError.notLatestPart }
        if current.chapters[chapterIndex].fragments[fragmentIndex].hasBeenChanged { throw FragmentChangeError.alreadyChanged }

        // Check everything again; nothing is changed unless all of it passes.
        let allowed = Set(TemplateCharacterRenamer.candidates(in: state, storyText: current.chapters.flatMap { $0.fragments.map(\.text) }).map(\.name))
        let texts = storyTexts(of: current)
        for (index, rename) in renames.enumerated() {
            guard allowed.contains(rename.old) else { throw CharacterRenameError.notAvailable }
            if let message = NameCheck.problem(forName: rename.new) { throw CharacterRenameError.invalid(message) }
            let others = renames.enumerated().filter { $0.offset != index }.map { $0.element.new }
            if let message = TemplateCharacterRenamer.problem(with: rename.new, replacing: rename.old, state: state, storyText: texts, otherNewNames: others) {
                throw CharacterRenameError.invalid(message)
            }
        }
        guard let newState = TemplateCharacterRenamer.renamed(state, renames: renames) else { throw CharacterRenameError.failed }

        func renamedText(_ text: String) -> String { TemplateCharacterRenamer.replacing(renames, in: text) }
        updateStory(id) { story in
            story.templateState = newState
            for c in story.chapters.indices {
                story.chapters[c].title = renamedText(story.chapters[c].title)
                for f in story.chapters[c].fragments.indices {
                    story.chapters[c].fragments[f].text = renamedText(story.chapters[c].fragments[f].text)
                }
            }
            story.title = renamedText(story.title)
            story.suggestedNextIdeas = story.suggestedNextIdeas?.map(renamedText)
            story.lastIdeaOptions = story.lastIdeaOptions?.map(renamedText)
            story.lastChosenIdea = story.lastChosenIdea.map(renamedText)
            story.conclusionIdeas = story.conclusionIdeas?.map(renamedText)
            story.generatedTitleSuggestions = story.generatedTitleSuggestions?.map(renamedText)
            story.romanticInterest = story.romanticInterest.map(renamedText)
            story.chapters[chapterIndex].fragments[fragmentIndex].hasBeenChanged = true
        }
        // The cached writing session still holds the old state; it is rebuilt from the story next time.
        forgetCachedTextSession(for: id)
    }

    /// True when the fragment is the last one of the last chapter, the only one that may be changed.
    func isLatestFragment(of story: Story, chapterIndex: Int, fragmentIndex: Int) -> Bool {
        guard chapterIndex == story.chapters.count - 1, let last = story.chapters.last else { return false }
        return fragmentIndex == last.fragments.count - 1
    }

    /// Directly overwrites a fragment's text with exactly what the reader
    /// typed — unlike `changeFragment`, this never goes through AI
    /// generation at all. This is the manual-edit escape hatch offered
    /// alongside "Change this Part of the Story": for when the reader knows
    /// precisely what they want changed (a name, a typo, a line that just
    /// isn't landing) and would rather write it themselves than describe it
    /// as a prompt and wait for it to be regenerated.
    ///
    /// Everything the reader types here is checked first, and nothing is saved when a check fails: Open AI stories
    /// use OpenAI's moderation, on-device stories use `LocalLLMGuard`. For an Open AI story the edited text is then
    /// sent to the story's chain (`syncEditedFragment`) so later parts are written from it; if that call fails
    /// nothing is saved and the reader can try again. On-device stories just update the saved text. Text that is
    /// the same as what is already there changes nothing and does not use up the part's one change.
    func setFragmentText(_ id: Story.ID, chapterIndex: Int, fragmentIndex: Int, to text: String) async throws {
        try guardPlanActive(for: id)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let current = story(with: id),
              current.chapters.indices.contains(chapterIndex),
              current.chapters[chapterIndex].fragments.indices.contains(fragmentIndex) else { return }
        // Same rule as `changeFragment`: only the latest part can be edited.
        if !isLatestFragment(of: current, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex) {
            throw FragmentChangeError.notLatestPart
        }
        // One change per part, whichever kind: a part that was already rewritten or edited stays as it is.
        let fragment = current.chapters[chapterIndex].fragments[fragmentIndex]
        if fragment.hasBeenChanged { throw FragmentChangeError.alreadyChanged }
        if trimmed == fragment.text.trimmingCharacters(in: .whitespacesAndNewlines) { return }

        try await moderateEditedText(trimmed, for: current)

        var sync: EditSyncResult?
        var genSession: StoryGenerationSession?
        if current.aiProviderKind == .openAI {
            let sessionForSync = session(for: id)
            sync = try await services.text.syncEditedFragment(session: sessionForSync, text: trimmed)
            genSession = sessionForSync
        }

        updateStory(id) { story in
            guard story.chapters.indices.contains(chapterIndex),
                  story.chapters[chapterIndex].fragments.indices.contains(fragmentIndex) else { return }
            story.chapters[chapterIndex].fragments[fragmentIndex].text = trimmed
            // A manual edit uses up the part's one change, like a rewrite does.
            story.chapters[chapterIndex].fragments[fragmentIndex].hasBeenChanged = true
            // Same reasoning as changeFragment/continueStory: touching a
            // "Complete" story's text means it's being worked on again.
            story.isComplete = false
            if let sync, let genSession {
                story.lastResponseID = genSession.lastResponseID
                addTokenUsage(sync.tokensUsed, usage: sync.usage, to: &story)
            }
        }
        forgetCachedTextSession(for: id)
    }

    /// Safety check for text the reader wrote by hand in the Change dialog's Manual Edit tab. Open AI stories go
    /// through OpenAI's moderation (a stand-in in mock mode); on-device stories go through `LocalLLMGuard`, the same
    /// screen their typed ideas get. Throws, and the edit is not saved, when the text can't be used.
    private func moderateEditedText(_ text: String, for story: Story) async throws {
        if story.aiProviderKind == .local, case .live = AppConfig.dataMode {
            if LocalLLMGuard.screenInput(text) != nil {
                throw LocalLLMGuard.blockedError(LocalLLMGuard.blockedEditMessage)
            }
            return
        }
        try await AIServiceFactory.makeModerationService().validate([ModerationField(id: .manualEdit, label: "Your edited text", text: text)])
    }

    /// Drops the cached generation session of an on-device story so the next
    /// call rebuilds it from the story's CURRENT text. Without this, a manual
    /// edit (or an AI change to an earlier piece) was invisible to every later
    /// piece, suggestion and ending until the app was relaunched. Open AI
    /// stories keep theirs: their state lives in the server-side chain.
    private func forgetCachedTextSession(for id: Story.ID) {
        guard let story = story(with: id), story.aiProviderKind != .openAI else { return }
        textSessions.removeValue(forKey: id)
    }

    /// Builds the shared cover-art context for a story: theme/hero/setting
    /// plus wherever `coverArtSource(for:)` says its content should come
    /// from, so a generated cover can reflect what's actually happened
    /// rather than just the initial premise.
    private func artContext(for story: Story) -> StoryArtContext {
        StoryArtContext(
            storyName: story.title,
            theme: story.theme,
            heroName: story.heroName,
            setting: story.setting,
            source: coverArtSource(for: story),
            richDetails: story.richDetails,
            storyType: story.storyType,
            setup: chainedSetup(for: story),
            fullText: fullText(of: story)
        )
    }

    /// `artContext(for:)`, plus -- only when `AppConfig.coverBriefOnDevice` is on, for a story written on the device (a
    /// Mini Story) -- the cover-art "brief" (teaser synopsis and picture scene) written by the on-device model. It is
    /// off by default: OpenAI writes the brief for every story (the cover-art service does it when `prewrittenBrief`
    /// is nil), reading the story from the prompt cache where there is one.
    private func artContextWithLocalBrief(for story: Story) async -> StoryArtContext {
        var context = artContext(for: story)
        if AppConfig.coverBriefOnDevice, story.aiProviderKind == .local, case .live = AppConfig.dataMode {
            context.prewrittenBrief = await MLXCoverBriefService().writeBrief(context: context)
        }
        return context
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
    private func coverArtSource(for story: Story) -> CoverArtSource {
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
    private func responseIDToChainFrom(for story: Story) -> String? {
        story.aiProviderKind == .openAI ? story.lastResponseID : nil
    }

    /// The story's setup (the same one its story-writing calls use), only when `responseIDToChainFrom` has an id:
    /// lets the title and ending-idea calls send the story's own instructions and reply schema so OpenAI reuses
    /// the story's prompt cache.
    private func chainedSetup(for story: Story) -> StorySetupContext? {
        responseIDToChainFrom(for: story) != nil ? session(for: story.id).setup : nil
    }

    private func fullText(of story: Story) -> String {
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
    func generateCoverArtPreview(for id: Story.ID, usingSelfie: Bool = true) async throws -> Data {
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
        let context = await artContextWithLocalBrief(for: story)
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
    func generateCoverArtPreview(for id: Story.ID, usingPhoto photo: Data) async throws -> Data {
        try await generateCoverArtPreview(for: id, usingPhoto: photo, detail: "with reference photo")
    }

    /// True when "Regenerate from Story" for this story would use the reader's selfie: the feature is on, the story's
    /// hero is Myself, and the reader has a selfie saved and has tapped Allow on the My Profile screen. The Cover Art
    /// screen shows its "your selfie will be used" line (and the switch to turn it off for this cover) from this.
    func coverWouldUseSelfie(for id: Story.ID) -> Bool {
        guard let story = story(with: id) else { return false }
        return selfieForCoverArt(of: story) != nil
    }

    /// The reader's selfie for this story's cover, or nil when it must not be used (feature off, hero is someone else,
    /// no selfie, or sharing not allowed).
    private func selfieForCoverArt(of story: Story) -> Data? {
        UserProfile.shared.selfie(forCoverOf: story)
    }

    private func generateCoverArtPreview(for id: Story.ID, usingPhoto photo: Data, detail: String) async throws -> Data {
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
        let context = await artContextWithLocalBrief(for: story)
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
    private func requireUsablePicture(_ data: Data, for story: Story) throws {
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
    func commitCoverArtEdits(_ id: Story.ID, title: String?, coverImageData: Data?) {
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
                    story.title = String(trimmed.prefix(Story.maxTitleLength))
                    // Keeps an already-in-memory session's `storyName` (used
                    // only for `AppConfig.logAIUsageCSV`'s CSV logging) from
                    // going stale after a rename — without this, every later
                    // call in the same app launch would keep logging under
                    // whatever title the story had when its session was
                    // first created.
                    textSessions[id]?.storyName = story.title
                }
            }
            if let coverImageData {
                story.coverImageData = coverImageData
                story.coverImageName = nil
            }
        }
    }

    /// True for a Microfiction/Local story whose reader has cover art
    /// (an entitlement to it, or art already generated for this story):
    /// those readers get title suggestions from OpenAI, which writes better
    /// titles than the on-device model, instead of the on-device model.
    /// Free readers keep on-device titles at no API cost. Stories written
    /// on OpenAI already get OpenAI titles through `services.title`.
    private func usesCloudTitles(for story: Story) -> Bool {
        guard story.aiProviderKind == .local else { return false }
        return (story.coverArtGenerationCount ?? 0) > 0 || (subscriptionManager?.coverArtGrantedTotal ?? 0) > 0
    }

    /// Asks for up to three title suggestions grounded in the story's
    /// premise and everything written in it so far. Doesn't rename the
    /// story itself — the caller (the Cover Art editor's title field) does
    /// that only once the reader picks one.
    ///
    /// OpenAI titles are requested at most once per story: the first result
    /// is saved on the story (`Story.generatedTitleSuggestions`) and every
    /// later call just returns it, with no network request and no cost. A
    /// failed request saves nothing, so it can be retried. On-device titles
    /// are free, so they are neither saved nor reused.
    func suggestTitles(for id: Story.ID) async throws -> [String] {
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
        let titleService: TitleGenerationService = usesCloudTitles(for: story) ? AIServiceFactory.makeCloudTitleService() : services.title
        let result = try await titleService.generateTitleSuggestions(context: context)
        let usesOpenAITitles = usesCloudTitles(for: story) || AIProviderPreference.selected == .openAI
        updateStory(id) {
            addTokenUsage(result.tokensUsed, usage: result.usage, to: &$0)
            if usesOpenAITitles, !result.suggestions.isEmpty { $0.generatedTitleSuggestions = result.suggestions }
        }
        return result.suggestions
    }

    /// Asks for up to three distinct ways a story could conclude, grounded
    /// in its premise and everything written so far — fetched fresh when
    /// the reader switches the "Continue the Story" sheet to "End the
    /// Story" mode. Doesn't end the story itself — that only happens once
    /// the reader picks (or writes) an idea and submits, via
    /// `endStory(_:withPrompt:)`.
    func suggestConclusions(for id: Story.ID) async throws -> [String] {
        try guardPlanActive(for: id)
        guard let story = story(with: id) else { return [] }
        let context = StoryTitleContext(
            storyName: story.title,
            theme: story.theme,
            heroName: story.heroName,
            setting: story.setting,
            genreName: story.richDetails?.primaryGenre.category.rawValue,
            fullText: fullText(of: story),
            previousResponseID: responseIDToChainFrom(for: story),
            storyType: story.storyType,
            romanticInterest: story.romanticInterest ?? story.richDetails?.romanticInterest,
            templateState: story.templateState,
            setup: chainedSetup(for: story)
        )
        let result = try await services.conclusions.generateConclusionSuggestions(context: context)
        updateStory(id) {
            addTokenUsage(result.tokensUsed, usage: result.usage, to: &$0)
            $0.conclusionIdeas = result.suggestions
        }
        return result.suggestions
    }

    // MARK: Podcast (hidden test feature)

    /// True when the Podcast button shows for this story: the feature is switched on (`AppConfig.podcastEnabled`),
    /// the story is finished, and it is a Short or Long Story. Never a Mini Story.
    func podcastAvailable(for id: Story.ID) -> Bool {
        guard AppConfig.podcastEnabled, let story = story(with: id), story.isComplete else { return false }
        return story.storyType == .shortStory || story.storyType == .novelette
    }

    /// The story's finished podcast episode, or nil while none has been made.
    func savedPodcast(for id: Story.ID) -> StoryExtra? {
        story(with: id)?.podcasts.first { !$0.isEmpty }
    }

    /// Writes the story's podcast episode with OpenAI and keeps it on the story (as its podcast extra, which iCloud
    /// Sync and `.wander` files already carry). One episode per story: when one exists it is returned and nothing is
    /// sent. The request rides the story's own OpenAI response chain, so the story itself is not sent again.
    @discardableResult
    func generatePodcast(for id: Story.ID) async throws -> StoryExtra {
        if let saved = savedPodcast(for: id) { return saved }
        guard podcastAvailable(for: id), let story = story(with: id) else { throw PodcastError.notAvailable }
        try guardPlanActive(for: id)
        guard !podcastGenerating.contains(id) else { throw PodcastError.alreadyRunning }
        podcastGenerating.insert(id)
        defer { podcastGenerating.remove(id) }

        let context = PodcastContext(
            storyName: story.title,
            heroName: story.heroName,
            fullText: fullText(of: story),
            previousResponseID: responseIDToChainFrom(for: story),
            setup: chainedSetup(for: story),
            storyType: story.storyType
        )
        let episode = try await AIServiceFactory.makePodcastService().generateEpisode(context: context)

        // The id every device derives for this story's podcast, so a podcast made on two devices is one record.
        let extraID = SyncHash.derivedUUID("extraPlaceholder", id.uuidString, StoryExtra.kindPodcast)
        var kept: StoryExtra?
        updateStory(id) { story in
            addTokenUsage(episode.totalTokens, usage: episode.usage, to: &story)
            var list = story.extras ?? []
            // Another device may have saved an episode while this one was being written: that one stays.
            if let existing = list.first(where: { $0.kind == StoryExtra.kindPodcast && !$0.isEmpty }) {
                kept = existing
                return
            }
            var extra = list.first(where: { $0.id == extraID })
                ?? StoryExtra(id: extraID, kind: StoryExtra.kindPodcast, createdAt: story.createdAt)
            extra.title = episode.title
            extra.text = episode.transcript
            extra.creatorID = AuthorIdentity.current
            extra.builtFromPartCount = story.fragmentCount
            extra.builtFromPartID = story.chapters.flatMap(\.fragments).last?.id
            extra.details = episode.details.jsonString
            if let i = list.firstIndex(where: { $0.id == extraID }) { list[i] = extra } else { list.append(extra) }
            story.extras = list.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
            kept = extra
        }
        guard let kept else { throw PodcastError.notAvailable }
        return kept
    }

    /// Test builds only (`AppConfig.logPodcast`): empties the story's podcast so a new episode can be made, to compare
    /// prompt changes on the same story. The extra stays (same id), it is just empty again, like a new story's.
    func clearPodcastForTesting(for id: Story.ID) {
        guard AppConfig.logPodcast else { return }
        updateStory(id) { story in
            story.extras = (story.extras ?? []).map { extra in
                guard extra.kind == StoryExtra.kindPodcast else { return extra }
                var cleared = extra
                cleared.title = nil
                cleared.text = nil
                cleared.details = nil
                cleared.creatorID = nil
                cleared.builtFromPartCount = nil
                cleared.builtFromPartID = nil
                return cleared
            }
        }
    }

    /// Checks text the reader typed or spoke with OpenAI's moderation endpoint before it is used. Cloud
    /// stories only: the on-device (Local) provider has its own `LocalLLMGuard` screens and works offline.
    /// Throws `ModerationBlockedError` when something can't be used. Mock mode uses a stand-in service.
    private func moderateReaderInput(_ fields: [ModerationField]) async throws {
        if case .live = AppConfig.dataMode, AIProviderPreference.selected != .openAI { return }
        try await AIServiceFactory.makeModerationService().validate(fields)
    }

    /// The plain, Local-and-Open-AI-alike story creation path — unchanged
    /// by the richer Open AI setup flow existing. `StorySetupView` (used
    /// by `.local` always, and still available as-is) calls this directly.
    func newStory(theme: StoryTheme, tone: StoryTone, heroName: String, romanticInterest: String? = nil, setting: String, isMultiUser: Bool, heroIsSelf: Bool = false) async throws -> Story {
        let resolvedHero = heroName.isEmpty ? "A New Wanderer" : heroName
        let resolvedSetting = setting.isEmpty ? "a place not yet named" : setting
        let trimmedInterest = romanticInterest?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let setup = StorySetupContext(
            theme: theme, tone: tone, heroName: resolvedHero, setting: resolvedSetting,
            romanticInterest: (theme == .romance && !trimmedInterest.isEmpty) ? trimmedInterest : nil
        )
        // Cloud stories only (see `moderateReaderInput`): one check of everything the reader typed.
        try await moderateReaderInput([
            ModerationField(id: .heroName, label: "Hero", text: heroName),
            ModerationField(id: .romanticInterest, label: "Romantic interest", text: trimmedInterest),
            ModerationField(id: .setting, label: "Setting", text: setting)
        ])
        // Always Microfiction — this is `.local`'s only flow (see this
        // function's own doc comment above), and `createStory` forces
        // Microfiction for any Local-provider story regardless of what's
        // passed here anyway; passing it explicitly just keeps this call
        // site honest about what it's actually creating.
        return try await createStory(
            setup: setup, theme: theme, tone: tone,
            heroName: resolvedHero, setting: resolvedSetting,
            richDetails: nil, isMultiUser: isMultiUser, storyType: .microfiction, heroIsSelf: heroIsSelf
        )
    }

    /// Creates a new story from the richer Open AI setup flow's answers
    /// (`OpenAIStorySetupFlow`) — see `StoryRichSetupDetails`'s own doc
    /// comment for what it captures. The legacy `theme`/`tone` fields
    /// (still read by cover art and anything else that hasn't been taught
    /// about `richDetails` yet) are DERIVED from the richer answers —
    /// `richDetails.primaryGenre.nearestStoryTheme`/the first tone
    /// descriptor's `nearestStoryTone` — rather than asked separately; see
    /// those properties' own doc comments for why that mapping is a
    /// judgment call, not a precise one. Defaulting to `.epic` when no
    /// tone descriptor was picked at all matches `StorySetupView`'s
    /// closest analogue (`.heartwarming` is the plain flow's own default,
    /// but `.epic` reads as the more neutral of the two for a story this
    /// flow otherwise treats as more serious by default).
    func newStory(richDetails: StoryRichSetupDetails, heroName: String, setting: String, isMultiUser: Bool, storyType: StoryType, heroIsSelf: Bool = false) async throws -> Story {
        let resolvedHero = heroName.isEmpty ? "A New Wanderer" : heroName
        let resolvedSetting = setting.isEmpty ? "a place not yet named" : setting
        let theme = richDetails.primaryGenre.nearestStoryTheme
        let tone = richDetails.toneDescriptors.first?.nearestStoryTone ?? .epic
        let setup = StorySetupContext(
            theme: theme, tone: tone, heroName: resolvedHero, setting: resolvedSetting,
            richDetails: richDetails
        )
        // The one check at the end of story setup: every typed answer in a single request. A failure throws
        // `ModerationBlockedError`, which the setup flow shows as a "We can't use this yet" alert.
        try await moderateReaderInput([
            ModerationField(id: .heroName, label: "Hero's name", text: heroName),
            ModerationField(id: .romanticInterest, label: "Romantic interest", text: richDetails.romanticInterest ?? ""),
            ModerationField(id: .heroMotivation, label: "Hero's motivation", text: richDetails.heroMotivation),
            ModerationField(id: .heroFlaw, label: "Hero's flaw", text: richDetails.heroFlaw),
            ModerationField(id: .setting, label: "Setting", text: setting),
            ModerationField(id: .timeframe, label: "Time period", text: richDetails.timeframe ?? ""),
            ModerationField(id: .worldDetails, label: "World details", text: richDetails.worldDetails ?? ""),
            ModerationField(id: .literaryTheme, label: "Theme", text: richDetails.literaryTheme)
        ])
        return try await createStory(
            setup: setup, theme: theme, tone: tone,
            heroName: resolvedHero, setting: resolvedSetting,
            richDetails: richDetails, isMultiUser: isMultiUser, storyType: storyType, heroIsSelf: heroIsSelf
        )
    }

    /// Shared tail for both `newStory` overloads above: generate the
    /// opening line from `setup`, build the `Story`, and record it. The
    /// session is created up front, before the story itself exists, so the
    /// opening line generated from it becomes the session's first turn —
    /// every later call for this story already has it as context.
    private func createStory(
        setup: StorySetupContext, theme: StoryTheme, tone: StoryTone,
        heroName: String, setting: String,
        richDetails: StoryRichSetupDetails?, isMultiUser: Bool, storyType: StoryType, heroIsSelf: Bool = false
    ) async throws -> Story {
        // `.mock`-mode stories record no provider at all — `AIProviderKind`
        // only has the two real choices, and `AIProviderPreference.selected`
        // isn't even consulted to build `services` in that mode (see
        // `AIServiceFactory.make()`), so recording it here would just be
        // wrong. `aiModelName` stays accurate either way — `services.text
        // .modelName` already reads "Mock" for the mock provider itself.
        // Determined up front, before any async work, because the
        // entitlement check right below needs it: local generation is
        // ALWAYS Microfiction regardless of which type was requested —
        // see `Story.storyType`'s own doc comment.
        let providerKind: AIProviderKind?
        if case .live = AppConfig.dataMode {
            providerKind = AIProviderPreference.selected
        } else {
            providerKind = nil
        }
        let effectiveType: StoryType = providerKind == .local ? .microfiction : storyType

        // Entitlement cap — checked BEFORE spending an API call on the
        // opening line, not after, so a reader who's out of this type's
        // pool never pays generation cost for a story that can't be
        // kept. Microfiction's pool is unlimited, so this only ever fires
        // for Short Story/Novelette once every owned plan granting that
        // type is exhausted — see `StoryLibraryView`, which is expected
        // to catch this same condition earlier and route to the paywall
        // instead of even reaching this call, but guards here too in
        // case some other call site is added later.
        if let subscriptionManager, !subscriptionManager.canCreateStory(of: effectiveType) {
            subscriptionManager.auditEvent("usage", "story_blocked", storyType: effectiveType,
                                           detail: "no \(effectiveType.pluralDisplayName) left in the plans")
            subscriptionManager.auditCounters("story_blocked")
            throw StoryCreationError.storyCapReached(effectiveType)
        }

        // `setup` was already built by whichever `newStory` overload
        // called this — before `effectiveType` above (which folds in
        // "Local always means Microfiction") existed. Refreshed here so
        // `StoryGenerationSession`'s very first call (`generateOpening`,
        // right below) already carries the STORY'S actual committed type,
        // not whatever `storyType` was originally passed in.
        var setup = setup
        setup.storyType = effectiveType
        // A Short or Long Story gets its flow plan now, once, and keeps it for its whole life (it is saved in the story's
        // `richDetails`, so every later prompt is built from it). A Mystery story gets an opening situation and a reveal
        // kind; a story in any other genre gets the genre-flow marker. Nothing is chosen for a Mini Story.
        var richDetails = richDetails
        if var rich = richDetails, effectiveType != .microfiction {
            let flowChosenInPicker = rich.storyFlow
            if AppConfig.mysteryFlowsEnabled, rich.primaryGenre.category == .mystery {
                // A Mystery story always uses one of the Mystery flows (Surprise Me and any older setup arrive with a general
                // flow, and get a random one that fits the sub-genre). It gets its own opening situation and reveal kind.
                var flow = rich.storyFlow ?? .risingTension
                if !flow.isMysteryFlow || MysteryFlowLibrary.fit(flow, subgenre: rich.primaryGenre.subgenre) == .no {
                    flow = MysteryFlowLibrary.randomFlow(subgenre: rich.primaryGenre.subgenre)
                }
                rich.storyFlow = flow
                rich.flowPlan = MysteryFlowPlanner.makePlan(for: rich, flow: flow)
            } else if AppConfig.genreFlowsEnabled, !GenreFlowLibrary.flows(for: rich.primaryGenre).isEmpty {
                // A story in any other genre that has its own flows always uses one of them (Surprise Me and any older setup
                // arrive with a general flow, and get a random one that fits the sub-genre). Its flow carries its own turn, so
                // the plan only marks it as a flow story.
                let allowed = GenreFlowLibrary.flows(for: rich.primaryGenre)
                var flow = rich.storyFlow ?? .risingTension
                if !allowed.contains(flow) {
                    flow = GenreFlowLibrary.randomFlow(for: rich.primaryGenre) ?? .risingTension
                }
                rich.storyFlow = flow
                // Plus the central trouble drawn for its genre and flow (GenreSeedPlanner), when it has a fitting one.
                rich.flowPlan = GenreSeedPlanner.makePlan(for: rich, flow: flow)
            } else {
                // A Mystery or genre flow only belongs to a story of its own genre (and only while its switch is on); any other
                // story is written with the general flows and no plan.
                if let flow = rich.storyFlow, flow.isGenreFlow { rich.storyFlow = .risingTension }
            }
            if AppConfig.logPlotPrompts {
                // TEST LOGGING: one header line per Short or Long Story saying what was set up and which flow it really
                // got (the picker's choice is replaced by a fitting one when it does not belong to the genre).
                let usedFlow = rich.storyFlow ?? .risingTension
                let picked = flowChosenInPicker.map { $0.displayName } ?? "none"
                let genre = rich.primaryGenre.category.rawValue + (rich.primaryGenre.subgenre.map { ": \($0)" } ?? "")
                print("[PlotPlan] story setup: \(effectiveType) | \(genre) | flow used \(usedFlow.displayName) (\(usedFlow.rawValue)), picker had \(picked)\(picked == usedFlow.displayName ? "" : " -- REPLACED") | flaw box \(rich.heroFlaw.trimmingCharacters(in: .whitespaces).isEmpty ? "blank" : "filled") | theme \(rich.literaryTheme.trimmingCharacters(in: .whitespaces).isEmpty ? "blank" : "filled") | tones \(rich.toneDescriptors.count) | style \(rich.style) | secondary genres \(rich.secondaryGenres.count) | flow plan \(rich.flowPlan == nil ? "none" : "set")")
            }
            richDetails = rich
            setup.richDetails = rich
        }

        // Word-boundary trimmed, not just cut off, since an unconstrained
        // hero name could otherwise push the synthesized default past the
        // 40-character limit every title in the app is held to. Computed
        // up front (not just inline in `Story(title:...)` below) so
        // `session` already carries the real title for
        // `AppConfig.logAIUsageCSV`'s CSV logging — otherwise even the
        // opening call, which happens before `Story` itself exists, would
        // log under a generic placeholder for no reason.
        let title = "\(heroName.trimmingCharacters(in: .whitespacesAndNewlines))'s Story".truncatedTitle()
        let session = StoryGenerationSession(setup: setup, storyName: title)
        let opening = try requireNonEmptyText(try await services.text.generateOpening(session: session))

        var story = Story(
            title: title,
            theme: theme,
            tone: tone,
            heroName: heroName,
            setting: setting,
            // The AI grounds this in what it actually just wrote (see
            // `GeneratedFragment.chapterTitle`) rather than every story
            // opening on the same fixed "The Departure" title; a provider
            // or call that doesn't supply one falls back to a randomized
            // stand-in instead of reintroducing that same staleness.
            chapters: [Chapter(title: opening.chapterTitle ?? Chapter.randomOpeningTitleFallback(), fragments: [Fragment(text: opening.text, authorID: AuthorIdentity.current)])],
            isMultiUser: isMultiUser,
            coverPalette: CoverPalette.allCases.randomElement() ?? .duskBlue,
            // Every new story starts out with its theme's default
            // illustrated cover — see StoryTheme.coverArtAssetName. The
            // reader can replace it with an AI-generated one afterward via
            // the Cover Art editor.
            coverImageName: theme.coverArtAssetName,
            suggestedNextIdeas: opening.suggestions,
            lastResponseID: session.lastResponseID,
            totalTokensUsed: opening.tokensUsed,
            totalInputTokens: opening.usage?.inputTokens,
            totalCachedTokens: opening.usage?.cachedTokens,
            totalCacheWriteTokens: opening.usage?.cacheWriteTokens,
            richDetails: richDetails,
            romanticInterest: setup.romanticInterest,
            aiProviderKind: providerKind,
            storyType: effectiveType,
            aiModelName: services.text.modelName
        )
        // Saved with the story so a relaunch keeps the same name pool.
        story.namePool = session.namePool
        story.templateState = session.templateState
        story.authorID = AuthorIdentity.current
        // "Myself" as the hero (see `Story.heroIsSelf`): only recorded when the feature is on and the reader chose it.
        story.heroIsSelf = (AppConfig.heroSelfEnabled && heroIsSelf) ? true : nil
        story.attachResponseIDToNewestPart()
        story.history = [StoryEvent(kind: StoryEventKind.storyStarted)]
        // An empty podcast and an empty recap, to be filled in by a later release (see `StoryExtra.placeholders`).
        story.extras = StoryExtra.placeholders(for: story)
        // The opening part's own recap, when OpenAI wrote one (Short and Long Story).
        if let openingPart = story.newestPart {
            saveRecap(from: opening, forNewPart: openingPart, isEnding: false, in: &story)
        }
        // The story's one player so far: its author (see `StoryPlayer`).
        story.players = [StoryPlayer.owner(of: story)]
        // And whose turn it is: the author's (see `TurnAssignment`).
        story.turn = TurnAssignment.start(of: story)
        textSessions[story.id] = session
        if let flowPlan = richDetails?.flowPlan, let flow = richDetails?.storyFlow {
            MysteryFlowPlanner.recordUse(of: flowPlan, flow: flow)
            if let category = richDetails?.primaryGenre.category {
                GenreSeedPlanner.recordUse(of: flowPlan, category: category)
            }
        }
        if isMultiUser {
            togetherStories.insert(story, at: 0)
        } else {
            soloStories.insert(story, at: 0)
        }
        // Only counted once the story is actually created and saved —
        // never speculatively before, so a failed generation (caught
        // above via `requireNonEmptyText`/a thrown network error) never
        // consumes the reader's allowance.
        subscriptionManager?.recordStoryCreated(of: effectiveType, storyID: story.id, detail: "provider \(providerKind.map { String(describing: $0) } ?? "unknown")")
        // A story whose hero is Myself gets its likeness cover now, in the background, while the first scene is narrated.
        CoverArtLog.log("story_created", story: story.id, type: story.storyType,
                        "caller said hero is Myself=\(heroIsSelf); saved on the story=\(story.heroIsSelf == true); default cover asset \(story.coverImageName ?? "-"); about to decide on the automatic cover")
        startLikenessCoverIfNeeded(for: story)
        return story
    }

    // MARK: - Automatic cover for a Myself story

    /// Stories whose automatic cover is being made right now, so it is never started twice for one story.
    private var automaticCoversInFlight = Set<Story.ID>()

    /// Right after the first scene of a story whose hero is Myself is written, starts making its cover from the reader's
    /// selfie, in the background (nothing waits for it: narration starts at once and the cover appears in Audio Mode, the
    /// library and CarPlay when it is ready). It is the story's one cover (`AppConfig.maxCoverArtGenerationsPerStory`) and
    /// uses one cover-art credit, like a cover made by hand. It starts only when: the hero is Myself, a name and a selfie are
    /// saved, the reader allowed the selfie to be shared, a cover-art credit is left, and no cover has been made for the
    /// story yet. Otherwise nothing happens and the cover stays as it is (the reader can still make one by hand).
    private func startLikenessCoverIfNeeded(for story: Story) {
        UserProfile.shared.reloadSelfieIfMissing()
        let profile = UserProfile.shared
        let selfieNow = selfieForCoverArt(of: story)
        CoverArtLog.log("auto_cover_check", story: story.id, type: story.storyType, essential: true,
                        "heroIsSelf=\(story.heroIsSelf == true); profile ready=\(profile.isReadyToBeHero) (name=\(profile.hasName) selfie=\(profile.hasSelfie) allowed=\(profile.selfieSharingAllowed)); selfie for this story=\(selfieNow.map { CoverArtLog.size($0.count) } ?? "NONE"); generation count=\(story.coverArtGenerationCount ?? 0); credits left=\(subscriptionManager?.coverArtRemaining ?? -1) canGenerate=\(subscriptionManager?.canGenerateCoverArt == true); already running=\(automaticCoversInFlight.contains(story.id))")
        guard story.heroIsSelf == true,
              UserProfile.shared.isReadyToBeHero,
              let selfie = selfieForCoverArt(of: story),
              (story.coverArtGenerationCount ?? 0) == 0,
              subscriptionManager?.canGenerateCoverArt == true,
              !automaticCoversInFlight.contains(story.id) else { return }
        let id = story.id
        automaticCoversInFlight.insert(id)
        CoverArtLog.log("auto_cover_started", story: id, type: story.storyType, "all conditions met; starting the automatic cover in the background")
        Task { [weak self] in
            guard let self else { return }
            await self.makeLikenessCover(for: id, selfie: selfie)
            self.automaticCoversInFlight.remove(id)
            CoverArtLog.log("auto_cover_finished", story: id, type: self.story(with: id)?.storyType, "automatic cover task ended; cover now: \(CoverArtLog.describePicture(self.story(with: id)?.coverImageData))")
        }
    }

    /// Generates the cover from the selfie and saves it on the story as soon as it arrives (no preview to approve). A
    /// failure (no network, an OpenAI error) leaves the story as it is and costs no credit, so the reader can still make a
    /// cover by hand from the Cover Art screen.
    ///
    /// The title is asked for at the same time: the first of the three suggestions replaces the placeholder "<name>'s Story"
    /// (only while the reader has not renamed the story meanwhile). All three are saved on the story
    /// (`generatedTitleSuggestions`), so the Cover Art & Title editor still offers the three, or the reader's own text.
    private func makeLikenessCover(for id: Story.ID, selfie: Data) async {
        async let firstTitle = firstSuggestedTitleForAutomaticCover(of: id)
        do {
            let image = try await generateCoverArtPreview(for: id, usingPhoto: selfie, detail: "automatic, after the first scene, with the reader's selfie")
            CoverArtLog.log("auto_cover_picture_back", story: id, type: story(with: id)?.storyType, "saving the automatic cover on the story now; \(CoverArtLog.describePicture(image))")
            commitCoverArtEdits(id, title: nil, coverImageData: image)
        } catch {
            print("AppState: the automatic cover for a Myself story could not be made: \(error)")
            subscriptionManager?.auditEvent("usage", "cover_art_automatic_failed", storyType: story(with: id)?.storyType, storyID: id,
                                            detail: error.localizedDescription)
        }
        if let title = await firstTitle, let story = story(with: id), story.title == placeholderTitle(for: story) {
            commitCoverArtEdits(id, title: title, coverImageData: nil)
        }
    }

    /// The first title suggestion for a story, or nil when the request fails (the placeholder title then stays).
    private func firstSuggestedTitleForAutomaticCover(of id: Story.ID) async -> String? {
        do {
            return try await suggestTitles(for: id).first
        } catch {
            print("AppState: the automatic title for a Myself story could not be made: \(error)")
            return nil
        }
    }

    /// The title every new story starts with (see `createStory`), so the automatic title never overwrites a rename.
    private func placeholderTitle(for story: Story) -> String {
        "\(story.heroName.trimmingCharacters(in: .whitespacesAndNewlines))'s Story".truncatedTitle()
    }

    // MARK: - Import (.wander files)

    /// Reads and restores a `.wander` file (see `StoryPortableFile`) picked
    /// via `StoryLibraryView`'s Import button, and adds it to the library —
    /// `togetherStories` if the exported story itself is marked
    /// `isMultiUser`, `soloStories` otherwise, regardless of which of the
    /// two library tabs the reader happened to tap Import from.
    ///
    /// Deliberately does NOT touch `textSessions` — an imported story is
    /// left exactly the way every OTHER story with no in-memory session
    /// yet already is (every seeded mock story, and any story left over
    /// from a previous app launch): the next time the reader continues it,
    /// `session(for:)`'s existing lazy path rebuilds one from the story's
    /// own `chapters` and `lastResponseID`. No separate import-time
    /// reconstruction step exists because none is needed.
    @discardableResult
    func importStory(from url: URL) throws -> Story {
        // `url` comes from a `.fileImporter` picker outside this app's own
        // sandbox — this security-scoped access call is what actually
        // allows `Data(contentsOf:)` below to read its bytes at all, not
        // just resolve its path.
        let didStartAccessing = url.startAccessingSecurityScopedResource()
        defer { if didStartAccessing { url.stopAccessingSecurityScopedResource() } }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw StoryImportError.unreadableFile
        }

        let file: StoryPortableFile
        do {
            file = try StoryPortableFile.decode(from: data)
        } catch {
            throw StoryImportError.invalidFormat
        }

        guard file.formatVersion <= StoryPortableFile.currentFormatVersion else {
            throw StoryImportError.unsupportedFormatVersion(file.formatVersion)
        }

        // Always a fresh id — an import is a COPY, never a live link back
        // to wherever it was exported from (including this same device,
        // if the reader is restoring a manual backup) — see
        // `Story.withFreshID()`'s own doc comment.
        var imported = file.story.withFreshID()
        // Stamped the same way any other change to a story is (see
        // `stampUpdateMetadata(_:)`) — a freshly imported copy is its own
        // thing from this point on, not still carrying the exporting
        // device's own "last updated" metadata forward as if it were
        // current here.
        stampUpdateMetadata(&imported)

        let targetList = imported.isMultiUser ? togetherStories : soloStories
        // Disambiguated against whichever list it's actually landing in —
        // re-importing the same story (or a story that happens to share a
        // title with one already in the library) shouldn't read as if it
        // silently replaced or merged with the existing one; a distinct
        // title makes it obvious the library now holds two separate
        // copies.
        imported.title = uniqueImportTitle(imported.title, avoiding: targetList)
        // A .wander file does not carry the history or the deleted date: an imported story is a new story with its
        // own log.
        imported.deletedAt = nil
        // A .wander file carries no author ids either: an imported story is a new story that belongs to the reader
        // who imported it (not a shared story), so the story, its parts and its extras all name this reader.
        imported.makeMine(AuthorIdentity.current)
        imported.history = [StoryEvent(kind: StoryEventKind.storyImported)]

        if imported.isMultiUser {
            togetherStories.insert(imported, at: 0)
        } else {
            soloStories.insert(imported, at: 0)
        }
        return imported
    }

    /// Returns `title` unchanged if nothing in `existing` already uses it,
    /// or the first "`title` (1)", "`title` (2)", … that doesn't — the
    /// same disambiguation shape Finder/Files uses for a duplicate
    /// filename. Trims `title` itself first, reserving room for the " (n)"
    /// suffix, so the result never exceeds `Story.maxTitleLength` the way
    /// simply appending the suffix to an already-maximum-length title
    /// could.
    private func uniqueImportTitle(_ title: String, avoiding existing: [Story]) -> String {
        let existingTitles = Set(existing.map(\.title))
        guard existingTitles.contains(title) else { return title }
        var suffixNumber = 1
        while true {
            let suffix = " (\(suffixNumber))"
            let candidate = title.truncatedTitle(to: Story.maxTitleLength - suffix.count) + suffix
            if !existingTitles.contains(candidate) { return candidate }
            suffixNumber += 1
        }
    }
}

/// Reader-facing failures from `AppState.importStory(from:)` — deliberately
/// as few, plain-language cases as `OpenAIClient.ClientError` collapses its
/// own failures into, for the same reason: the reader needs to know what to
/// do next (try a different file, or nothing — this file's just too new),
/// not a technical decoding error message.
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

enum StoryImportError: LocalizedError {
    case unreadableFile
    case invalidFormat
    case unsupportedFormatVersion(Int)

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "Couldn't read that file."
        case .invalidFormat:
            return "That doesn't look like a Family Road Show file."
        case .unsupportedFormatVersion:
            return "This file was exported by a newer version of Family Road Show and can't be opened here yet."
        }
    }
}
