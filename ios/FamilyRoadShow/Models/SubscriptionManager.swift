import Foundation
import Security
import StoreKit
import UIKit

/// One block of entitlement that a single subscription period paid for, with its own start and expiry dates and its
/// own usage. Buying Starter on Jan 1 creates one grant that expires the next Jan 1; buying Short Story Writer on
/// Feb 1 creates a second grant that expires the next Feb 1. Each renewal of a subscription is a new grant. When a
/// grant's `expiryDate` passes it is dropped, and only it: the allowances, and what was used from them, of every
/// other grant are untouched. See `SubscriptionManager` and design/subscription-entitlement-ledger-v1.md.
struct EntitlementGrant: Codable, Identifiable, Equatable {
    /// "sk-<StoreKit transaction id>" for a real purchase or renewal; "test-<uuid>" for Developer Testing.
    let id: String
    let planID: PlanID
    let startDate: Date
    var expiryDate: Date
    var storiesUsed: Int
    var coverArtUsed: Int
    /// True when Developer Testing created it (no StoreKit involved); StoreKit syncing never removes these.
    let isTest: Bool
}

/// Tracks every subscription period the reader has paid for (a ledger of `EntitlementGrant`s) and answers every
/// "am I allowed to ..." gating question the rest of the app asks (`AppState`, `AddInputSheet`, `StoryReadingView`,
/// `StoryLibraryView`). Owns no story data itself; it only counts and limits, reading each plan's allowance from
/// `PlanCatalog`.
///
/// **Plans stack, and each purchase expires on its own date.** The totals the UI shows (`granted(for:)`,
/// `remaining(for:)`, `coverArtGrantedTotal`, `coverArtRemaining`) are sums over the grants that have not expired
/// yet, so an expired grant simply stops counting, even if nothing ran at that moment. When a story or a cover is
/// used, it is charged to the live grant that expires SOONEST that still has room, so allowances that are about to
/// lapse are used before ones that last longer. Unused allowance never carries over: a renewal is a new grant with a
/// fresh allowance.
///
/// **Where the ledger is checked.** (1) Every total above filters on the current date, so gating is always right,
/// online or offline. (2) `purgeExpired()` deletes lapsed grants from storage; it runs on launch, whenever the app
/// comes to the foreground, and from a timer set for the next expiry while the app is open. (3) `syncWithStoreKit()`
/// asks StoreKit which subscriptions are really active (renewals, cancellations that have run out, refunds) and
/// brings the ledger in line; it runs on launch, on foreground, after a purchase or restore, and
/// `Transaction.updates` is listened to for the life of the app.
///
/// **Simulator / device testing without an Apple account**: DEBUG builds can add a plan with a short "test
/// subscription length" (1 minute to 1 year) and move a test clock forward; see `debugGrantPlan(_:)` and
/// `debugAdvanceClock(by:)`. Real purchases also work once `Resources/FamilyRoadShow.storekit` is attached to the Xcode
/// scheme (Product > Scheme > Edit Scheme > Run > Options > StoreKit Configuration).
@MainActor
final class SubscriptionManager: ObservableObject {
    private enum Keys {
        static let grants = "SubscriptionManager.grants.v2"
        static let testGrantSeconds = "SubscriptionManager.testGrantSeconds"
        static let testClockOffset = "SubscriptionManager.testClockOffset"
        /// Usage (stories, covers) remembered per StoreKit grant id, so a grant StoreKit re-reports after a hiccup
        /// gets its counters back instead of a fresh allowance.
        static let usageMemory = "SubscriptionManager.usageMemory.v1"
        /// Set the first time this install runs. UserDefaults is wiped when the app is deleted, the Keychain is not, so
        /// "Keychain says we have run before, but this flag is missing" means the app was deleted and installed again.
        static let installSeen = "SubscriptionManager.installSeen.v1"
    }

    /// Master switch for the Developer Testing panels (fake plans, short test lengths, the test clock). OFF now that
    /// plans are tested with the real App Store subscriptions (sandbox). While it is false the panels are hidden and
    /// any test grant or test-clock offset left over from earlier runs is discarded at launch, so only real purchases
    /// count. Set it to true to bring the panels (and the old behaviour) back in a DEBUG build.
    static let developerTestingEnabled = false

    /// Switch for the "In-App Purchase Debug" panel on the Upgrade screen and the upgrade sheet (DEBUG builds only).
    /// OFF for TestFlight and App Review. Set it to true (with `iapLoggingEnabled`) in a DEBUG build to see the App
    /// Store products, environment, subscriptions, ledger and log in the app. A Release build never has the panel.
    static let iapDebugPanelEnabled = false

    /// Switch for the `[FamilyRoadShow/IAP]` console logging and the log kept for the debug panel (DEBUG builds only;
    /// a Release build never logs). OFF now. Independent of the support audit log (Help & Support), which is a
    /// product feature and always records purchase events, usage events and counters.
    static let iapLoggingEnabled = false

    /// Every grant, including ones that have expired but have not been purged from storage yet.
    @Published private(set) var grants: [EntitlementGrant] {
        didSet {
            persistGrants()
            scheduleExpiryTimer()
        }
    }

    /// Real, localized prices from the App Store ("$14.99", "£12.99", ...), keyed by plan. Empty until the products
    /// have loaded (or when they cannot, for example with no App Store Connect product yet); `priceLabel(for:)` then
    /// falls back to the catalog's US price.
    @Published private(set) var displayPrices: [PlanID: String] = [:]

    /// Whether each owned plan will renew by itself, as the App Store last reported it (`willAutoRenew`). A plan is
    /// missing here until the App Store has answered (and for Developer Testing plans, which have no subscription).
    /// Turning auto-renew off in the Settings app changes this the next time the app comes to the foreground.
    @Published private(set) var autoRenewByPlan: [PlanID: Bool] = [:]

    /// Developer Testing only: how far the test clock has been moved forward. Always 0 in a Release build.
    @Published private(set) var testClockOffset: TimeInterval = 0
    /// Developer Testing only: how long a plan added with `debugGrantPlan` lasts. Default 1 day.
    @Published private(set) var testGrantSeconds: TimeInterval = 86_400

    private var expiryTask: Task<Void, Never>?
    private var updatesTask: Task<Void, Never>?

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Keys.grants),
           let stored = try? JSONDecoder().decode([EntitlementGrant].self, from: data) {
            grants = stored
        } else {
            grants = []
        }
        #if DEBUG
        if Self.developerTestingEnabled {
            testClockOffset = defaults.double(forKey: Keys.testClockOffset)
            if defaults.object(forKey: Keys.testGrantSeconds) != nil {
                testGrantSeconds = defaults.double(forKey: Keys.testGrantSeconds)
            }
        } else {
            // Developer Testing is off: forget a test clock left over from earlier runs.
            defaults.removeObject(forKey: Keys.testClockOffset)
        }
        #endif
        if !Self.developerTestingEnabled {
            let testGrants = grants.filter(\.isTest).count
            if testGrants > 0 {
                grants.removeAll { $0.isTest }
                IAPDebug.log("Discarded \(testGrants) leftover Developer Testing grant(s)")
            }
        }
        auditEvent("system", "app_launch", detail: "grants on disk: \(grants.count)")
        checkForReinstall()
        purgeExpired()
        scheduleExpiryTimer()
        IAPDebug.log("Launched with \(ledgerSummary())")
        auditCounters("app_launch")
    }

    // MARK: - Time

    /// The current time as the ledger sees it. Same as `Date()` except in DEBUG builds, where the test clock can be
    /// moved forward to check expiry without waiting.
    var now: Date {
        #if DEBUG
        return Date().addingTimeInterval(testClockOffset)
        #else
        return Date()
        #endif
    }

    // MARK: - The ledger

    /// Grants that have not expired yet.
    var liveGrants: [EntitlementGrant] {
        let current = now
        return grants.filter { $0.expiryDate > current }
    }

    private func persistGrants() {
        if let data = try? JSONEncoder().encode(grants) {
            UserDefaults.standard.set(data, forKey: Keys.grants)
        }
        rememberUsage()
    }

    /// Writes each real (StoreKit) grant's usage to a side table keyed by its id. `syncWithStoreKit()` deletes a grant
    /// StoreKit does not report (a refund), and could in principle do so after a transient empty answer; when the
    /// same transaction is reported again `apply(_:)` restores its counters from here, so a story or cover that was
    /// already used is never handed back.
    private func rememberUsage() {
        var memory = (UserDefaults.standard.dictionary(forKey: Keys.usageMemory) as? [String: [Int]]) ?? [:]
        for grant in grants where !grant.isTest {
            memory[grant.id] = [grant.storiesUsed, grant.coverArtUsed]
        }
        UserDefaults.standard.set(memory, forKey: Keys.usageMemory)
        // The same numbers go to the Keychain, which survives deleting the app. Without this a reader could delete the
        // app, reinstall and tap Restore Purchases (or just reopen the app) to get a full allowance again.
        UsageKeychain.remember(grants.filter { !$0.isTest })
    }

    /// The usage to give a grant StoreKit reports. Takes the larger of what UserDefaults and the Keychain remember for
    /// each counter, so usage can only go up. `fromKeychain` is true when the Keychain knew more than UserDefaults,
    /// which happens after the app was deleted and installed again.
    private func rememberedUsage(for id: String) -> (stories: Int, covers: Int, fromKeychain: Bool) {
        let memory = (UserDefaults.standard.dictionary(forKey: Keys.usageMemory) as? [String: [Int]]) ?? [:]
        var stories = 0
        var covers = 0
        if let pair = memory[id], pair.count == 2 {
            stories = pair[0]
            covers = pair[1]
        }
        guard let vault = UsageKeychain.usage(for: id) else { return (stories, covers, false) }
        let raised = vault.storiesUsed > stories || vault.coversUsed > covers
        return (max(stories, vault.storiesUsed), max(covers, vault.coversUsed), raised)
    }

    /// Notes in the audit log when the app was deleted and installed again (the install counter lives in the Keychain,
    /// the "seen" flag in UserDefaults). It changes nothing by itself; the counters come back through `rememberedUsage`.
    private func checkForReinstall() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Keys.installSeen) else { return }
        defaults.set(true, forKey: Keys.installSeen)
        let record = UsageKeychain.registerInstall()
        guard record.installs > 1 else { return }
        let first = record.firstInstall.formatted(.iso8601)
        IAPDebug.log("Reinstall detected: install #\(record.installs), first install \(first)")
        auditEvent("system", "reinstall_detected", detail: "install #\(record.installs); first install \(first)")
    }

    /// iCloud Sync raised the remembered usage (another device used a story or cover). Brings the live grants up to
    /// the same numbers; counts only go up.
    func applySyncedUsage() {
        var updated = grants
        var changed = false
        for index in updated.indices where !updated[index].isTest {
            guard let vault = UsageKeychain.usage(for: updated[index].id) else { continue }
            if vault.storiesUsed > updated[index].storiesUsed { updated[index].storiesUsed = vault.storiesUsed; changed = true }
            if vault.coversUsed > updated[index].coverArtUsed { updated[index].coverArtUsed = vault.coversUsed; changed = true }
        }
        if changed { grants = updated }
    }

    /// Deletes every grant whose expiry has passed, and nothing else. Safe to call at any time.
    func purgeExpired() {
        let current = now
        let before = grants.count
        let expired = grants.filter { $0.expiryDate <= current }
        grants.removeAll { $0.expiryDate <= current }
        if grants.count == before {
            scheduleExpiryTimer()
        } else {
            IAPDebug.log("Purged \(before - grants.count) expired grant(s). \(ledgerSummary())")
            for grant in expired {
                auditEvent("entitlement", "grant_expired", plan: grant.planID, transaction: grant.id,
                           detail: "stories used \(grant.storiesUsed), covers used \(grant.coverArtUsed)", expires: grant.expiryDate)
            }
            auditCounters("after_expiry")
        }
    }

    /// Wakes the app's ledger at the next expiry so screens that are open update on their own.
    private func scheduleExpiryTimer() {
        expiryTask?.cancel()
        let current = now
        guard let next = grants.map(\.expiryDate).filter({ $0 > current }).min() else { return }
        let wait = max(next.timeIntervalSince(current), 0) + 0.5
        expiryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.purgeExpired()
        }
    }

    /// Called when the app launches and each time it comes to the foreground.
    func refresh() async {
        IAPDebug.log("Refreshing (launch or foreground)")
        purgeExpired()
        await syncWithStoreKit()
        if displayPrices.isEmpty { await loadProducts() }
    }

    /// Called once at launch (from `FamilyRoadShowApp`): sync now, and keep listening for renewals, refunds and
    /// purchases made outside the app (for example from the App Store's Subscriptions screen).
    func start() async {
        IAPDebug.log("Starting: listening for transaction updates")
        listenForTransactionUpdates()
        #if DEBUG
        if Self.iapLoggingEnabled { await debugLogEnvironment() }
        #endif
        await refresh()
    }

    /// Loads the four subscription products from the App Store so the paywalls can show the price in the reader's own
    /// currency (prices differ by country; showing a hard-coded US price would be wrong and can fail App Review).
    /// Every product the App Store returns, and every one it does not, is written to the IAP debug log (DEBUG).
    func loadProducts() async {
        let ids = PlanCatalog.paidPlans.compactMap(\.storeKitProductID)
        IAPDebug.log("Fetching \(ids.count) product(s) from the App Store: \(ids.joined(separator: ", "))")
        let products: [Product]
        do {
            products = try await Product.products(for: ids)
        } catch {
            IAPDebug.log("Product fetch FAILED: \(error.localizedDescription) [\(error)]")
            #if DEBUG
            IAPDebugStore.shared.setFetch(requested: ids, rows: [], missing: ids, summary: "Fetch failed: \(error.localizedDescription)")
            #endif
            return
        }
        var prices: [PlanID: String] = [:]
        for product in products {
            if let plan = planID(forProductID: product.id) { prices[plan] = product.displayPrice }
        }
        let returned = Set(products.map(\.id))
        for id in ids where !returned.contains(id) {
            IAPDebug.log("NOT RETURNED by the App Store: \(id)")
        }
        IAPDebug.log("App Store returned \(products.count) of \(ids.count) product(s)")
        #if DEBUG
        if Self.iapLoggingEnabled { await debugRecordProducts(requested: ids, products: products) }
        #endif
        if !prices.isEmpty { displayPrices = prices }
    }

    /// "$14.99 / year" using the App Store's price when it is known, otherwise the catalog's placeholder.
    func priceLabel(for plan: SubscriptionPlan) -> String {
        guard !plan.isFree else { return "Free" }
        if let price = displayPrices[plan.id] { return "\(price) / \(plan.billingPeriod.noun)" }
        return plan.priceDescription
    }

    // MARK: - Reading the ledger (all of these filter on the current date)

    /// Plans with at least one live grant. Free is never in here: it is not purchased.
    var activePlanIDs: Set<PlanID> { Set(liveGrants.map(\.planID)) }

    /// Free first, then every plan with a live grant in `PlanCatalog`'s order (so the list never reshuffles).
    var activePlans: [SubscriptionPlan] {
        let owned = activePlanIDs
        return [PlanCatalog.free] + PlanCatalog.paidPlans.filter { owned.contains($0.id) }
    }

    /// The latest expiry among the live grants of `id`, or nil if the plan is not owned.
    func expiryDate(for id: PlanID) -> Date? {
        liveGrants.filter { $0.planID == id }.map(\.expiryDate).max()
    }

    /// "through Jan 1, 2027" for display. Within three days of the end it adds the time, which also makes short
    /// Developer Testing subscriptions readable.
    func expiryLabel(for id: PlanID) -> String? {
        guard let end = expiryDate(for: id) else { return nil }
        if end.timeIntervalSince(now) < 3 * 86_400 {
            return "through " + end.formatted(date: .abbreviated, time: .shortened)
        }
        return "through " + end.formatted(date: .abbreviated, time: .omitted)
    }

    /// "Auto-renew: On (renews Jan 1, 2027)" or "Auto-renew: Off (will not renew)" for an owned plan, or nil when the
    /// App Store has not said yet.
    func autoRenewLabel(for id: PlanID) -> String? {
        guard let on = autoRenewByPlan[id], let end = expiryDate(for: id) else { return nil }
        if on { return "Auto-renew: On (renews \(end.formatted(date: .abbreviated, time: .omitted)))" }
        return "Auto-renew: Off (will not renew)"
    }

    /// Reads the auto-renew setting of each owned plan from its subscription group. A plan whose answer could not be
    /// fetched keeps its last known value; a plan that is no longer owned is dropped. A change is noted in the audit log.
    private func refreshAutoRenew(groups: [PlanID: String]) async {
        var latest: [PlanID: Bool] = [:]
        for (plan, groupID) in groups {
            guard let statuses = try? await Product.SubscriptionInfo.status(for: groupID) else { continue }
            for status in statuses {
                guard case .verified(let renewal) = status.renewalInfo,
                      case .verified(let transaction) = status.transaction,
                      planID(forProductID: transaction.productID) == plan else { continue }
                latest[plan] = renewal.willAutoRenew
            }
        }
        var merged = autoRenewByPlan.filter { groups.keys.contains($0.key) }
        for (plan, on) in latest {
            if let old = merged[plan], old != on {
                IAPDebug.log("Auto-renew for \(plan.rawValue) changed: now \(on ? "on" : "off")")
                auditEvent("entitlement", "auto_renew_changed", plan: plan,
                           detail: "auto-renew now \(on ? "on" : "off")", expires: expiryDate(for: plan))
            }
            merged[plan] = on
        }
        if merged != autoRenewByPlan { autoRenewByPlan = merged }
    }

    private func storiesGranted(by grant: EntitlementGrant, of type: StoryType) -> Int {
        let plan = PlanCatalog.plan(for: grant.planID)
        return plan.storyType == type ? (plan.storiesPerPeriod ?? 0) : 0
    }

    // MARK: - Story-type entitlements

    /// Total entitlement for `type` across every live grant; `nil` means unlimited (Mini Stories, via Free).
    func granted(for type: StoryType) -> Int? {
        if type == .microfiction { return nil }
        return liveGrants.reduce(0) { $0 + storiesGranted(by: $1, of: type) }
    }

    func used(for type: StoryType) -> Int {
        guard type != .microfiction else { return 0 }
        return liveGrants.filter { storiesGranted(by: $0, of: type) > 0 }.reduce(0) { $0 + $1.storiesUsed }
    }

    /// Stories of `type` the reader can still start; `nil` means unlimited. Summed per grant, so allowance left on
    /// one grant is never offset by overuse on another.
    func remaining(for type: StoryType) -> Int? {
        if type == .microfiction { return nil }
        return liveGrants.reduce(0) { $0 + max(0, storiesGranted(by: $1, of: type) - $1.storiesUsed) }
    }

    func canCreateStory(of type: StoryType) -> Bool {
        guard let remaining = remaining(for: type) else { return true }
        return remaining > 0
    }

    /// Called once a new story has actually been created and saved (see `AppState.createStory`); never call it
    /// speculatively. Charges the live grant of this type that expires soonest and still has room.
    func recordStoryCreated(of type: StoryType, storyID: RoadGame.ID? = nil, detail: String = "") {
        var chargedPlan: PlanID?
        var chargedGrant = ""
        var note = detail
        if type != .microfiction {
            let current = now
            let candidates = grants.indices.filter {
                grants[$0].expiryDate > current
                    && grants[$0].storiesUsed < storiesGranted(by: grants[$0], of: type)
            }
            if let pick = candidates.min(by: { grants[$0].expiryDate < grants[$1].expiryDate }) {
                grants[pick].storiesUsed += 1
                IAPDebug.log("Story counted against \(grants[pick].planID.rawValue) grant: \(grants[pick].storiesUsed) used")
                chargedPlan = grants[pick].planID
                chargedGrant = grants[pick].id
                note += "\(note.isEmpty ? "" : "; ")grant stories used \(grants[pick].storiesUsed) of \(storiesGranted(by: grants[pick], of: type))"
            } else {
                note += "\(note.isEmpty ? "" : "; ")no grant had room"
            }
        }
        auditEvent("usage", "story_created", plan: chargedPlan, transaction: chargedGrant, storyType: type, storyID: storyID, detail: note)
        auditCounters("after_story_created")
    }

    /// What is left on one plan's live grants, for the "Owned" card on the Upgrade screen: stories (0 granted for a
    /// plan with no story allowance, such as Cover Art Only) and cover art, each as "left" and "granted". Nil when the
    /// plan is not owned right now. A plan with two live grants (for example a renewal that overlaps the old period)
    /// is summed.
    func planUsage(for id: PlanID) -> (storiesLeft: Int, storiesGranted: Int, coversLeft: Int, coversGranted: Int)? {
        let mine = liveGrants.filter { $0.planID == id }
        guard !mine.isEmpty else { return nil }
        let plan = PlanCatalog.plan(for: id)
        let perGrantStories = plan.storyType == nil ? 0 : (plan.storiesPerPeriod ?? 0)
        let storiesGranted = perGrantStories * mine.count
        let storiesLeft = mine.reduce(0) { $0 + max(0, perGrantStories - $1.storiesUsed) }
        let coversGranted = plan.coverArtGranted * mine.count
        let coversLeft = mine.reduce(0) { $0 + max(0, plan.coverArtGranted - $1.coverArtUsed) }
        return (storiesLeft, storiesGranted, coversLeft, coversGranted)
    }

    /// Every `StoryType` the reader currently has any entitlement for.
    var availableStoryTypes: [StoryType] {
        StoryType.allCases.filter { remaining(for: $0) == nil || (remaining(for: $0) ?? 0) > 0 }
    }

    // MARK: - Cover-art entitlement (one shared pool, independent of story type)

    /// Cover-art generations granted by every live grant, Cover Art Only included.
    var coverArtGrantedTotal: Int {
        liveGrants.reduce(0) { $0 + PlanCatalog.plan(for: $1.planID).coverArtGranted }
    }

    var coverArtRemaining: Int {
        liveGrants.reduce(0) { $0 + max(0, PlanCatalog.plan(for: $1.planID).coverArtGranted - $1.coverArtUsed) }
    }

    var canGenerateCoverArt: Bool { coverArtRemaining > 0 }

    /// Called once a cover-art generation call has actually been made (see `AppState.generateCoverArtPreview`).
    /// Charges the live grant that expires soonest and still has a cover left.
    func recordCoverArtGenerated(storyID: RoadGame.ID? = nil, storyType: StoryType? = nil, detail: String = "") {
        let current = now
        let candidates = grants.indices.filter {
            grants[$0].expiryDate > current
                && grants[$0].coverArtUsed < PlanCatalog.plan(for: grants[$0].planID).coverArtGranted
        }
        var chargedPlan: PlanID?
        var chargedGrant = ""
        var note = detail
        if let pick = candidates.min(by: { grants[$0].expiryDate < grants[$1].expiryDate }) {
            grants[pick].coverArtUsed += 1
            IAPDebug.log("Cover art counted against \(grants[pick].planID.rawValue) grant: \(grants[pick].coverArtUsed) used")
            chargedPlan = grants[pick].planID
            chargedGrant = grants[pick].id
            note += "\(note.isEmpty ? "" : "; ")grant covers used \(grants[pick].coverArtUsed) of \(PlanCatalog.plan(for: grants[pick].planID).coverArtGranted)"
        } else {
            note += "\(note.isEmpty ? "" : "; ")no grant had room"
        }
        auditEvent("usage", "cover_art_generated", plan: chargedPlan, transaction: chargedGrant, storyType: storyType, storyID: storyID, detail: note)
        auditCounters("after_cover_art")
    }

    // MARK: - Audit log

    /// A fingerprint of the ledger (which grants exist and when each ends), used to tell whether a sync changed anything.
    private var ledgerSignature: String {
        grants.map { "\($0.id)|\($0.expiryDate.timeIntervalSince1970)" }.sorted().joined(separator: ",")
    }

    /// Writes one row to the support audit log (`AuditLog`, Help & Support > Send Audit Log to Support). Never put story
    /// text or anything the reader typed in `detail`.
    func auditEvent(_ category: String, _ event: String, plan: PlanID? = nil, product: String = "", transaction: String = "",
                    storyType: StoryType? = nil, storyID: RoadGame.ID? = nil, detail: String = "", expires: Date? = nil) {
        AuditLog.shared.record(
            category: category, event: event, plan: plan?.rawValue ?? "", product: product, transaction: transaction,
            storyType: AuditLog.label(for: storyType), story: storyID.map { String($0.uuidString.prefix(8)) } ?? "",
            detail: detail, expires: expires)
    }

    /// Writes a "counters" row: what the reader is entitled to and what is left, for every counted allowance. Written
    /// after every usage event and every entitlement change so the progression can be followed row by row.
    func auditCounters(_ reason: String) {
        let plans = activePlanIDs.map(\.rawValue).sorted().joined(separator: "+")
        AuditLog.shared.record(
            category: "counters", event: reason, detail: "active plans: \(plans.isEmpty ? "none (Free)" : plans)",
            counters: AuditLog.Counters(
                shortLeft: remaining(for: .shortStory) ?? 0, shortTotal: granted(for: .shortStory) ?? 0,
                longLeft: remaining(for: .novelette) ?? 0, longTotal: granted(for: .novelette) ?? 0,
                coversLeft: coverArtRemaining, coversTotal: coverArtGrantedTotal))
    }

    // MARK: - StoreKit

    private static func grantID(for transaction: Transaction) -> String { "sk-\(transaction.id)" }

    private func planID(forProductID productID: String) -> PlanID? {
        PlanCatalog.paidPlans.first { $0.storeKitProductID == productID }?.id
    }

    /// Turns one verified subscription transaction (a purchase or a renewal) into a grant, or updates the one it
    /// already has. A refunded or revoked transaction removes its grant. Usage on an existing grant is kept.
    private func apply(_ transaction: Transaction, source: String) {
        let id = Self.grantID(for: transaction)
        if transaction.revocationDate != nil {
            IAPDebug.log("Revoked or refunded: removing grant \(id)")
            if let existing = grants.first(where: { $0.id == id }) {
                auditEvent("entitlement", "grant_revoked", plan: existing.planID, transaction: id,
                           detail: "refunded or revoked by Apple; source \(source)", expires: existing.expiryDate)
            }
            grants.removeAll { $0.id == id }
            return
        }
        guard let plan = planID(forProductID: transaction.productID) else {
            IAPDebug.log("Ignoring a transaction for an unknown product: \(transaction.productID)")
            return
        }
        let fallbackEnd = transaction.purchaseDate.addingTimeInterval(
            Double(PlanCatalog.plan(for: plan).billingPeriod.days) * 86_400)
        let expiry = transaction.expirationDate ?? fallbackEnd
        if let index = grants.firstIndex(where: { $0.id == id }) {
            if grants[index].expiryDate != expiry {
                IAPDebug.log("Updated grant \(id): now ends \(Self.stamp(expiry))")
                auditEvent("entitlement", "grant_updated", plan: plan, transaction: id,
                           detail: "expiry changed; source \(source)", expires: expiry)
                grants[index].expiryDate = expiry
            }
        } else {
            let used = rememberedUsage(for: id)
            IAPDebug.log("Added grant \(id) for \(plan.rawValue), ends \(Self.stamp(expiry)), restored usage \(used.stories) stories / \(used.covers) covers")
            let isRenewal = transaction.id != transaction.originalID
            auditEvent("entitlement", isRenewal ? "renewal" : "grant_added", plan: plan, transaction: id,
                       detail: "source \(source); original txn \(transaction.originalID); env \(transaction.environment.rawValue); usage restored \(used.stories) stories / \(used.covers) covers\(used.fromKeychain ? " (from Keychain, counters survived a reinstall)" : "")",
                       expires: expiry)
            if used.fromKeychain {
                auditEvent("entitlement", "usage_restored_from_keychain", plan: plan, transaction: id,
                           detail: "\(used.stories) stories / \(used.covers) covers already used this period", expires: expiry)
            }
            grants.append(EntitlementGrant(
                id: id, planID: plan, startDate: transaction.purchaseDate, expiryDate: expiry,
                storiesUsed: used.stories, coverArtUsed: used.covers, isTest: false))
        }
    }

    private static func stamp(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .standard) }

    /// One line describing a StoreKit transaction, for the IAP debug log.
    private static func describe(_ t: Transaction) -> String {
        var text = "\(t.productID), txn \(t.id) (original \(t.originalID)), bought \(stamp(t.purchaseDate))"
        text += ", ends " + (t.expirationDate.map { stamp($0) } ?? "n/a")
        text += ", env \(t.environment.rawValue), \(t.ownershipType.rawValue)"
        if t.revocationDate != nil { text += ", REVOKED" }
        if t.isUpgraded { text += ", upgraded" }
        return text
    }

    /// One line per grant, for the IAP debug log.
    private func ledgerSummary() -> String {
        if grants.isEmpty { return "Ledger: no grants (Free plan only)." }
        let lines = grants.map { g in
            "\(g.planID.rawValue)\(g.isTest ? " [test]" : "") ends \(Self.stamp(g.expiryDate)), stories used \(g.storiesUsed), covers used \(g.coverArtUsed)"
        }
        return "Ledger: " + lines.joined(separator: "; ")
    }

    /// Asks StoreKit for the subscriptions that are active right now and brings the ledger in line: adds renewals,
    /// updates expiry dates, and removes StoreKit grants that StoreKit no longer reports (refunded, revoked).
    /// Developer Testing grants are never touched. Nothing here needs the grant to be near expiry, so it is safe to
    /// run often.
    func syncWithStoreKit() async {
        IAPDebug.log("Syncing with StoreKit (Transaction.currentEntitlements)")
        let signatureBefore = ledgerSignature
        var seen = Set<String>()
        var groups: [PlanID: String] = [:]
        #if DEBUG
        var rows: [String] = []
        #endif
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else {
                IAPDebug.log("Entitlement skipped, could not be verified: \(result.unsafePayloadValue.productID)")
                continue
            }
            guard transaction.productType == .autoRenewable else {
                IAPDebug.log("Entitlement skipped, not an auto-renewable subscription: \(transaction.productID)")
                continue
            }
            IAPDebug.log("Entitlement: \(Self.describe(transaction))")
            #if DEBUG
            rows.append(Self.describe(transaction))
            #endif
            apply(transaction, source: "sync")
            if transaction.revocationDate == nil {
                seen.insert(Self.grantID(for: transaction))
                if let plan = planID(forProductID: transaction.productID), let group = transaction.subscriptionGroupID {
                    groups[plan] = group
                }
            }
        }
        for grant in grants where !grant.isTest && !seen.contains(grant.id) {
            IAPDebug.log("Removing grant StoreKit no longer reports: \(grant.id) (\(grant.planID.rawValue))")
            auditEvent("entitlement", "grant_removed", plan: grant.planID, transaction: grant.id,
                       detail: "no longer reported by the App Store (refund or revoked); stories used \(grant.storiesUsed), covers used \(grant.coverArtUsed)",
                       expires: grant.expiryDate)
        }
        grants.removeAll { !$0.isTest && !seen.contains($0.id) }
        await refreshAutoRenew(groups: groups)
        IAPDebug.log("Sync done. \(ledgerSummary())")
        if ledgerSignature != signatureBefore { auditCounters("after_sync_changes") }
        #if DEBUG
        IAPDebugStore.shared.setEntitlements(rows)
        #endif
    }

    private func listenForTransactionUpdates() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                switch result {
                case .verified(let transaction):
                    IAPDebug.log("Transaction update: \(Self.describe(transaction))")
                    let signatureBefore = self.ledgerSignature
                    self.apply(transaction, source: "update")
                    await transaction.finish()
                    if self.ledgerSignature != signatureBefore { self.auditCounters("after_store_update") }
                case .unverified(let transaction, let error):
                    IAPDebug.log("Transaction update NOT verified (ignored): \(transaction.productID) [\(error)]")
                }
            }
        }
    }

    /// Restores purchases made with this Apple ID (required by App Review): asks the App Store to sync, then
    /// reads the active subscriptions.
    func restorePurchases() async throws {
        IAPDebug.log("Restore Purchases: asking the App Store to sync")
        auditEvent("purchase", "restore_started")
        do {
            try await AppStore.sync()
        } catch {
            IAPDebug.log("Restore Purchases FAILED: \(error.localizedDescription) [\(error)]")
            auditEvent("purchase", "restore_failed", detail: error.localizedDescription)
            throw error
        }
        await syncWithStoreKit()
        IAPDebug.log("Restore Purchases finished")
        auditEvent("purchase", "restore_finished", detail: "active plans: \(activePlanIDs.map(\.rawValue).sorted().joined(separator: "+"))")
        auditCounters("after_restore")
    }

    /// Opens Apple's Redeem Code sheet, for an offer code made in App Store Connect (friends and family, a creator).
    /// The App Store reports the redeemed subscription through `Transaction.updates`, which is already listened to, so
    /// the plan and its allowances appear by themselves; the ledger is also read again a few seconds after the sheet
    /// closes in case that report is slow. Throws when there is no window to show the sheet in.
    func presentOfferCodeRedemption() async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            throw SubscriptionError.productNotAvailable
        }
        auditEvent("purchase", "redeem_code_sheet_opened")
        try await AppStore.presentOfferCodeRedeemSheet(in: scene)
        try? await Task.sleep(nanoseconds: 3_000_000_000)
        await syncWithStoreKit()
        auditCounters("after_redeem_code")
    }

    /// Loads and purchases the StoreKit product backing `plan`, then adds a grant for it on a verified
    /// transaction. It never replaces what the reader already owns: each plan is its own subscription group, so
    /// plans stack. With no App Store Connect product, sandbox account or attached StoreKit Configuration file,
    /// `Product.products(for:)` returns nothing and this throws `.productNotAvailable`.
    /// Returns true when the purchase went through, false when the reader cancelled. A purchase that needs someone
    /// else's approval (Ask to Buy) throws `.pendingApproval`; it unlocks by itself through `Transaction.updates`.
    @discardableResult
    func purchase(_ plan: SubscriptionPlan) async throws -> Bool {
        do {
            return try await performPurchase(plan)
        } catch {
            IAPDebug.log("Purchase error: \(error.localizedDescription) [\(error)]")
            if let known = error as? SubscriptionError, case .pendingApproval = known {
                auditEvent("purchase", "purchase_pending", plan: plan.id, product: plan.storeKitProductID ?? "", detail: "waiting for approval (Ask to Buy or similar)")
            } else {
                auditEvent("purchase", "purchase_failed", plan: plan.id, product: plan.storeKitProductID ?? "", detail: error.localizedDescription)
            }
            throw error
        }
    }

    private func performPurchase(_ plan: SubscriptionPlan) async throws -> Bool {
        guard let productID = plan.storeKitProductID else {
            throw SubscriptionError.planNotPurchasable
        }
        IAPDebug.log("Purchase requested: \(plan.displayName) (\(productID))")
        auditEvent("purchase", "purchase_started", plan: plan.id, product: productID)
        let products = try await Product.products(for: [productID])
        guard let product = products.first else {
            IAPDebug.log("The App Store did not return \(productID). Check its App Store Connect status and metadata, and that no .storekit file is attached to the Run scheme.")
            throw SubscriptionError.productNotAvailable
        }
        IAPDebug.log("Showing the purchase sheet for \(product.id) at \(product.displayPrice)")
        let result = try await product.purchase()
        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                IAPDebug.log("Purchase succeeded: \(Self.describe(transaction))")
                auditEvent("purchase", "purchase_success", plan: plan.id, product: productID, transaction: String(transaction.id),
                           detail: "env \(transaction.environment.rawValue); price \(product.displayPrice)", expires: transaction.expirationDate)
                apply(transaction, source: "purchase")
                await transaction.finish()
                IAPDebug.log("Transaction finished. \(ledgerSummary())")
                auditCounters("after_purchase")
                return true
            case .unverified(_, let error):
                IAPDebug.log("Purchase came back NOT verified: \(error)")
                throw SubscriptionError.unverifiedTransaction
            }
        case .pending:
            IAPDebug.log("Purchase pending approval (Ask to Buy or similar)")
            throw SubscriptionError.pendingApproval
        case .userCancelled:
            IAPDebug.log("Purchase cancelled by the reader")
            auditEvent("purchase", "purchase_cancelled", plan: plan.id, product: productID)
            return false
        @unknown default:
            IAPDebug.log("Purchase returned an unknown result")
            return false
        }
    }

    // MARK: - Developer Testing (DEBUG builds only)

    #if DEBUG
    /// The lengths offered for a test subscription.
    static let testLengthOptions: [(label: String, seconds: TimeInterval)] = [
        ("1 minute", 60), ("10 minutes", 600), ("1 hour", 3_600), ("1 day", 86_400), ("1 year", 31_536_000)
    ]

    func debugSetTestGrantSeconds(_ seconds: TimeInterval) {
        testGrantSeconds = seconds
        UserDefaults.standard.set(seconds, forKey: Keys.testGrantSeconds)
    }

    /// Adds a grant for `id` that starts now (on the test clock) and lasts `testGrantSeconds`, with no StoreKit
    /// involved. Doing it again for the same plan adds another grant, like a second purchase.
    func debugGrantPlan(_ id: PlanID) {
        let start = now
        grants.append(EntitlementGrant(
            id: "test-\(UUID().uuidString)", planID: id, startDate: start,
            expiryDate: start.addingTimeInterval(testGrantSeconds),
            storiesUsed: 0, coverArtUsed: 0, isTest: true))
    }

    /// Removes every grant, live or expired, and leaves the reader on the Free plan.
    func debugClearAllGrants() {
        grants.removeAll()
    }

    /// Removes every grant of `id`, live or not.
    func debugRemovePlan(_ id: PlanID) {
        grants.removeAll { $0.planID == id }
    }

    /// Adds the plan if it is not owned right now, removes it if it is. Kept for the paywall's other test buttons.
    func debugTogglePlan(_ id: PlanID) {
        if activePlanIDs.contains(id) { debugRemovePlan(id) } else { debugGrantPlan(id) }
    }

    /// Moves the test clock forward and drops whatever has expired as a result.
    func debugAdvanceClock(by seconds: TimeInterval) {
        testClockOffset += seconds
        UserDefaults.standard.set(testClockOffset, forKey: Keys.testClockOffset)
        purgeExpired()
    }

    func debugResetClock() {
        testClockOffset = 0
        UserDefaults.standard.set(0.0, forKey: Keys.testClockOffset)
        scheduleExpiryTimer()
    }

    /// Resets every grant's usage without changing which grants exist.
    func debugResetUsage() {
        UsageKeychain.debugClear()
        for index in grants.indices {
            grants[index].storiesUsed = 0
            grants[index].coverArtUsed = 0
        }
    }

    // MARK: IAP debug (DEBUG builds only): what the App Store told us

    private static func describe(_ period: Product.SubscriptionPeriod) -> String {
        let unit: String
        switch period.unit {
        case .day: unit = "day"
        case .week: unit = "week"
        case .month: unit = "month"
        case .year: unit = "year"
        @unknown default: unit = "?"
        }
        return "\(period.value) \(unit)"
    }

    private static func describe(_ state: Product.SubscriptionInfo.RenewalState) -> String {
        switch state {
        case .subscribed: return "subscribed"
        case .expired: return "expired"
        case .inBillingRetryPeriod: return "in billing retry"
        case .inGracePeriod: return "in grace period"
        case .revoked: return "revoked"
        default: return "other (\(state.rawValue))"
        }
    }

    /// Where this build is running and which App Store environment it talks to. An environment of "Sandbox" means
    /// sandbox purchases; "Xcode" means a local .storekit file is attached to the
    /// scheme (real App Store Connect products are not used then); "Production" is a live App Store build.
    func debugLogEnvironment() async {
        var rows: [String] = []
        rows.append("Bundle ID: \(Bundle.main.bundleIdentifier ?? "unknown")")
        rows.append("Can make payments: \(AppStore.canMakePayments)")
        let storefront = await Storefront.current
        rows.append("Storefront country: \(storefront?.countryCode ?? "unknown")")
        do {
            switch try await AppTransaction.shared {
            case .verified(let app):
                rows.append("App Store environment: \(app.environment.rawValue) (verified), app version \(app.appVersion)")
            case .unverified(let app, let error):
                rows.append("App Store environment: \(app.environment.rawValue) (NOT verified: \(error))")
            }
        } catch {
            rows.append("App transaction unavailable: \(error.localizedDescription)")
        }
        rows.append("Developer Testing panels: \(Self.developerTestingEnabled ? "ON" : "off")")
        for row in rows { IAPDebug.log(row) }
        IAPDebugStore.shared.setEnvironment(rows)
    }

    /// Fills the debug panel with every product the App Store returned: name, price, period, group and status.
    func debugRecordProducts(requested: [String], products: [Product]) async {
        let returned = Set(products.map(\.id))
        let missing = requested.filter { !returned.contains($0) }
        var rows: [IAPDebugStore.ProductRow] = []
        for product in products.sorted(by: { $0.id < $1.id }) {
            let catalogName = planID(forProductID: product.id).map { PlanCatalog.plan(for: $0).displayName } ?? "unknown plan"
            var details: [String] = [
                "Product ID: \(product.id)",
                "App Store name: \(product.displayName)",
                "Price: \(product.displayPrice) (\(product.price), locale \(product.priceFormatStyle.locale.identifier))",
                "Description: \(product.description)",
                "Type: \(product.type.rawValue), family shareable: \(product.isFamilyShareable)"
            ]
            if let info = product.subscription {
                details.append("Period: \(Self.describe(info.subscriptionPeriod)), group ID: \(info.subscriptionGroupID)")
                let statuses = (try? await info.status) ?? []
                if statuses.isEmpty { details.append("Status: not subscribed") }
                for status in statuses {
                    var line = "Status: \(Self.describe(status.state))"
                    if case .verified(let renewal) = status.renewalInfo {
                        line += ", auto-renew \(renewal.willAutoRenew ? "on" : "off")"
                    }
                    if case .verified(let txn) = status.transaction, let end = txn.expirationDate {
                        line += ", ends \(Self.stamp(end))"
                    }
                    details.append(line)
                }
            }
            for line in details { IAPDebug.log("  \(product.id): \(line)") }
            rows.append(IAPDebugStore.ProductRow(id: product.id, title: catalogName, details: details))
        }
        let summary = "Asked for \(requested.count), the App Store returned \(products.count) at \(Date().formatted(date: .omitted, time: .standard))"
        IAPDebugStore.shared.setFetch(requested: requested, rows: rows, missing: missing, summary: summary)
    }

    /// Every transaction StoreKit knows about for this Apple ID and app, expired ones included.
    func debugDumpAllTransactions() async {
        var rows: [String] = []
        for await result in Transaction.all {
            switch result {
            case .verified(let t): rows.append(Self.describe(t))
            case .unverified(let t, let error): rows.append("NOT VERIFIED " + Self.describe(t) + " [\(error)]")
            }
        }
        IAPDebug.log("Transaction history: \(rows.count) transaction(s)")
        for row in rows { IAPDebug.log("  \(row)") }
        IAPDebugStore.shared.setHistory(rows)
    }
    #endif
}

enum SubscriptionError: LocalizedError {
    case planNotPurchasable
    case productNotAvailable
    case unverifiedTransaction
    case pendingApproval

    var errorDescription: String? {
        switch self {
        case .planNotPurchasable:
            return "This plan can't be purchased directly."
        case .productNotAvailable:
            return "This plan isn't available from the App Store right now. Please try again in a little while."
        case .unverifiedTransaction:
            return "We couldn't verify that purchase. Please try again."
        case .pendingApproval:
            return "Your purchase is waiting for approval, for example from a family organizer. It will unlock on its own once it is approved."
        }
    }
}


// MARK: - In-app purchase debug log

/// Everything the in-app purchase code does is written here: the products the App Store returned (and the ones it did
/// not), entitlements, transaction updates, purchases, restores and ledger changes. DEBUG builds print each line to
/// the Xcode console with the prefix "[FamilyRoadShow/IAP]" and keep it for the "In-App Purchase Debug" panel on the
/// Upgrade screen; in a Release build `log` does nothing and the message is never even built.
@MainActor
enum IAPDebug {
    static func log(_ message: @autoclosure () -> String) {
        #if DEBUG
        guard SubscriptionManager.iapLoggingEnabled else { return }
        IAPDebugStore.shared.append(message())
        #endif
    }
}

#if DEBUG
@MainActor
final class IAPDebugStore: ObservableObject {
    static let shared = IAPDebugStore()

    struct ProductRow: Identifiable {
        let id: String
        let title: String
        let details: [String]
    }

    @Published private(set) var lines: [String] = []
    @Published private(set) var environment: [String] = []
    @Published private(set) var requestedProductIDs: [String] = []
    @Published private(set) var products: [ProductRow] = []
    @Published private(set) var missingProductIDs: [String] = []
    @Published private(set) var lastFetch: String = "Products not fetched yet."
    @Published private(set) var entitlements: [String] = []
    @Published private(set) var transactionHistory: [String] = []

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    var logText: String { lines.joined(separator: "\n") }

    func append(_ message: String) {
        print("[FamilyRoadShow/IAP] \(message)")
        lines.append("\(Self.clock.string(from: Date())) \(message)")
        if lines.count > 400 { lines.removeFirst(lines.count - 400) }
    }

    func clearLog() { lines.removeAll() }
    func setEnvironment(_ rows: [String]) { environment = rows }
    func setEntitlements(_ rows: [String]) { entitlements = rows }
    func setHistory(_ rows: [String]) { transactionHistory = rows }

    func setFetch(requested: [String], rows: [ProductRow], missing: [String], summary: String) {
        requestedProductIDs = requested
        products = rows
        missingProductIDs = missing
        lastFetch = summary
    }
}
#endif


// MARK: - Support audit log (CSV)

/// A plain CSV record of purchases, entitlement changes, usage and counters, kept on the device and sent to support
/// only when the reader taps "Send Audit Log to Support" (Settings > Help & Support). It never contains story text,
/// titles or anything the reader typed. Every row carries the same obfuscated device code the app sends to OpenAI
/// (`DeviceIdentity.identifier`), so a support case can be matched to OpenAI activity.
///
/// Columns (one header row; times are UTC, ISO 8601):
/// `timestamp_utc, device_id, app_version, build, category, event, plan_id, product_id, transaction_id, story_type,
/// story_ref, detail, expires_utc, short_left, short_total, long_left, long_total, covers_left, covers_total`.
///
/// Categories: `system` (app launch), `purchase` (purchase and restore attempts), `entitlement` (a plan starting,
/// renewing, changing, expiring, refunded), `usage` (a story or cover created, parts added, actions blocked) and
/// `counters` (what the reader is entitled to and what is left; written after every usage event and every entitlement
/// change, with the `*_left` and `*_total` columns filled in). `story_ref` is the first 8 characters of the story's
/// random id, only there to group rows of one story. The file is kept to roughly the last 6,000 rows.
final class AuditLog: @unchecked Sendable {
    static let shared = AuditLog()

    struct Counters {
        var shortLeft: Int, shortTotal: Int
        var longLeft: Int, longTotal: Int
        var coversLeft: Int, coversTotal: Int
    }

    static let columns = [
        "timestamp_utc", "device_id", "app_version", "build", "category", "event", "plan_id", "product_id",
        "transaction_id", "story_type", "story_ref", "detail", "expires_utc",
        "short_left", "short_total", "long_left", "long_total", "covers_left", "covers_total"
    ]

    /// "mini", "short" or "long" (blank when unknown).
    static func label(for type: StoryType?) -> String {
        switch type {
        case .microfiction: return "mini"
        case .shortStory: return "short"
        case .novelette: return "long"
        case .none: return ""
        }
    }

    private let queue = DispatchQueue(label: "com.three-coves.familyroadshow.auditlog")
    private let fileURL: URL
    private var appendsSinceTrim = 0
    private let maxRows = 6_000

    private init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = base.appendingPathComponent("Audit", isDirectory: true).appendingPathComponent("audit-log.csv")
    }

    private static func field(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Adds one row. Safe to call from any thread; the write happens on a background queue.
    func record(category: String, event: String, plan: String = "", product: String = "", transaction: String = "",
                storyType: String = "", story: String = "", detail: String = "", expires: Date? = nil,
                counters: Counters? = nil) {
        let when = Date()
        let device = DeviceIdentity.identifier
        let version = AppEnvironmentInfo.appVersion
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
        queue.async { [self] in
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            var values: [String] = [
                formatter.string(from: when), device, version, build, category, event, plan, product, transaction,
                storyType, story, detail, expires.map { formatter.string(from: $0) } ?? ""
            ]
            if let counters {
                values += [counters.shortLeft, counters.shortTotal, counters.longLeft, counters.longTotal,
                           counters.coversLeft, counters.coversTotal].map { String($0) }
            } else {
                values += Array(repeating: "", count: 6)
            }
            append(values.map(Self.field).joined(separator: ","))
        }
    }

    // Runs on `queue`.
    private func append(_ line: String) {
        let fileManager = FileManager.default
        try? fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fileManager.fileExists(atPath: fileURL.path) {
            try? (Self.columns.joined(separator: ",") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
        }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data((line + "\n").utf8))
            try? handle.close()
        }
        appendsSinceTrim += 1
        if appendsSinceTrim >= 200 {
            appendsSinceTrim = 0
            trimIfNeeded()
        }
    }

    // Runs on `queue`. Keeps the header and the newest `maxRows` rows.
    private func trimIfNeeded() {
        guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        guard lines.count > maxRows + 1 else { return }
        let kept = [lines[0]] + lines.suffix(maxRows)
        try? (kept.joined(separator: "\n") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
    }

    /// A copy of the log with a dated file name, ready to attach or share. Nil if nothing could be written.
    func exportCopy() -> URL? {
        queue.sync {
            let fileManager = FileManager.default
            if !fileManager.fileExists(atPath: fileURL.path) {
                try? fileManager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? (Self.columns.joined(separator: ",") + "\n").write(to: fileURL, atomically: true, encoding: .utf8)
            }
            let stamp = ISO8601DateFormatter().string(from: Date())
                .replacingOccurrences(of: ":", with: "-")
            let target = fileManager.temporaryDirectory.appendingPathComponent("wander-story-audit-log-\(stamp).csv")
            try? fileManager.removeItem(at: target)
            do {
                try fileManager.copyItem(at: fileURL, to: target)
                return target
            } catch {
                return nil
            }
        }
    }
}

// MARK: - Keychain usage memory

/// Keeps each subscription's used-story and used-cover counts in the Keychain. UserDefaults is erased when the app is
/// deleted, so on its own a reader could delete the app, reinstall, and get the full allowance of the same paid period
/// again (StoreKit reports the same transaction, and `SubscriptionManager.apply` would start it at zero). Keychain items
/// normally survive deleting the app, so the counts come back with the transaction.
///
/// Entries are keyed by the grant id (`sk-<transaction id>`). A renewal is a new transaction and so a new, empty entry,
/// which is the intended fresh allowance. Counts only ever go up (`remember` keeps the larger value). Entries are
/// dropped 60 days after their subscription period ended. The vault also counts installs, for the audit log.
///
/// Not a guarantee: erasing the whole phone, or a restore to a new phone without an encrypted backup, starts clean.
/// Items use `AfterFirstUnlock` and are not iCloud-synced. A Keychain read that fails (for example while the phone is
/// locked) is treated as "unknown", never as "empty", so a failed read can never wipe the saved counts.
enum UsageKeychain {
    struct Entry: Codable, Equatable {
        var storiesUsed: Int
        var coversUsed: Int
        var expires: Date
        /// Which plan the grant belongs to (a `PlanID` raw value). Informational: it is sent to iCloud so the usage
        /// records can be read there; the counts above are what the app acts on. Nil for entries saved before this
        /// existed, until the grant is next remembered.
        var planID: String? = nil
    }

    private struct Vault: Codable {
        var entries: [String: Entry] = [:]
        var installs = 0
        var firstInstall: Date?
    }

    private static let service = "com.threecoves.familyroadshow.usage"
    private static let account = "usage-vault.v1"

    private static var match: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    /// The saved vault, an empty one when nothing is saved yet, or nil when the Keychain could not be read.
    private static func load() -> Vault? {
        var query = match
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return Vault() }
        guard status == errSecSuccess else { return nil }
        guard let data = result as? Data, let vault = try? JSONDecoder().decode(Vault.self, from: data) else { return Vault() }
        return vault
    }

    private static func save(_ vault: Vault) {
        guard let data = try? JSONEncoder().encode(vault) else { return }
        let status = SecItemUpdate(match as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var add = match
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    /// What the Keychain remembers for one grant id, if anything.
    static func usage(for id: String) -> Entry? {
        load()?.entries[id]
    }

    /// Saves the grants' usage, keeping the larger count if the Keychain already has a higher one.
    static func remember(_ grants: [EntitlementGrant]) {
        guard !grants.isEmpty, var vault = load() else { return }
        var changed = false
        for grant in grants {
            let old = vault.entries[grant.id]
            let updated = Entry(
                storiesUsed: max(old?.storiesUsed ?? 0, grant.storiesUsed),
                coversUsed: max(old?.coversUsed ?? 0, grant.coverArtUsed),
                expires: max(old?.expires ?? .distantPast, grant.expiryDate),
                planID: grant.planID.rawValue)
            if old != updated {
                vault.entries[grant.id] = updated
                changed = true
            }
        }
        let cutoff = Date().addingTimeInterval(-60 * 86_400)
        let kept = vault.entries.filter { $0.value.expires > cutoff }
        if kept.count != vault.entries.count {
            vault.entries = kept
            changed = true
        }
        if changed {
            save(vault)
            // iCloud Sync listens for this, to send the new numbers to the reader's other devices.
            NotificationCenter.default.post(name: .usageVaultWritten, object: nil)
        }
    }

    /// Every remembered entry, by grant id (empty when the Keychain cannot be read). Used by iCloud Sync.
    static func allEntries() -> [String: Entry] {
        load()?.entries ?? [:]
    }

    /// Takes in usage another device recorded: each count only ever goes up, and the expiry takes the later date.
    /// Returns whether anything here changed. Does not post `usageVaultWritten`, so it is not sent straight back.
    @discardableResult
    static func mergeRemote(id: String, entry: Entry) -> Bool {
        guard var vault = load() else { return false }
        let old = vault.entries[id]
        let merged = Entry(
            storiesUsed: max(old?.storiesUsed ?? 0, entry.storiesUsed),
            coversUsed: max(old?.coversUsed ?? 0, entry.coversUsed),
            expires: max(old?.expires ?? .distantPast, entry.expires),
            planID: old?.planID ?? entry.planID)
        guard merged != old else { return false }
        vault.entries[id] = merged
        save(vault)
        return true
    }

    /// Counts this install in the Keychain and returns the running total (1 on a first install) and the date of the
    /// first one. Returns 1 if the Keychain cannot be read, so an unreadable Keychain never looks like a reinstall.
    static func registerInstall() -> (installs: Int, firstInstall: Date) {
        guard var vault = load() else { return (1, Date()) }
        vault.installs += 1
        let first = vault.firstInstall ?? Date()
        vault.firstInstall = first
        save(vault)
        return (vault.installs, first)
    }

    /// Testing only: forgets every remembered count (keeps the install counter), so "Reset usage" really resets.
    static func debugClear() {
        guard var vault = load() else { return }
        vault.entries = [:]
        save(vault)
    }
}
