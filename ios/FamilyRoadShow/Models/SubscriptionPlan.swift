import Foundation

/// Which billing period a plan's allowance resets on. Every plan is
/// annual today, but the pricing model has already looked at monthly
/// variants of these same tiers — see `PlanCatalog`'s doc comment — so a
/// plan's period needs to stay a one-line change, not a rewrite.
enum BillingPeriod: String, Codable {
    case monthly, annually

    /// Whole days a grant lasts when StoreKit gives no expiry date (a fallback; real purchases use the
    /// transaction's own expiration date) — see `SubscriptionManager.apply(_:)`. Deliberately a ROLLING
    /// window from the purchase date rather than a calendar-month/year boundary.
    var days: Int {
        switch self {
        case .monthly: return 30
        case .annually: return 365
        }
    }

    var noun: String {
        switch self {
        case .monthly: return "month"
        case .annually: return "year"
        }
    }
}

/// Stable identifier for a plan — used for persistence (`UserDefaults`),
/// StoreKit product mapping, and looking a plan up in `PlanCatalog`.
/// Treat renaming a case as a breaking change once this ships; add new
/// cases instead.
enum PlanID: String, Codable, CaseIterable, Identifiable {
    case free
    /// Custom Cover Art and Keepsakes, 10 custom covers a year (Matt, Dec 22).
    case coverArt10
    /// Custom Cover Art and Keepsakes, 20 custom covers a year.
    case coverArt20

    var id: String { rawValue }
}

/// One of the three story LENGTHS the app writes, and the unit every
/// per-story entitlement is tracked and spent in. Deliberately a
/// property of the STORY TYPE, not of any one plan — Starter and Short
/// Story Writer both grant `.shortStory` entitlement at the exact same
/// length (`fragmentCap` below), differing only in how many they grant
/// and what they cost; see `SubscriptionPlan.storyType`. A story
/// captures which type it was created as (`Story.storyType`) at
/// creation time, and that — not whichever plan happened to be active
/// then — is what determines its fragment cap for the rest of its life.
enum StoryType: String, Codable, CaseIterable, Identifiable {
    case microfiction
    case shortStory
    case novelette

    var id: String { rawValue }

    /// Matt's own labels, shown in Settings' entitlement counters and
    /// anywhere a reader picks which kind of story to start.
    var displayName: String {
        switch self {
        case .microfiction: return "Mini Story"
        case .shortStory: return "Short Story"
        case .novelette: return "Long Story"
        }
    }

    var pluralDisplayName: String {
        switch self {
        case .microfiction: return "Mini Stories"
        case .shortStory: return "Short Stories"
        case .novelette: return "Long Stories"
        }
    }

    /// Max written fragments a story of this type may reach before the
    /// reader is forced to end it — see `StoryReadingView.mustEndStoryOnly`.
    /// One shared length per type, matching the spreadsheet's "Cost
    /// Model" tab exactly (Short Story = 12, Novelette = 24 — both
    /// brought down from 15/32 per Matt's own spreadsheet tuning) —
    /// every plan that grants a given type grants it at this same
    /// length. Microfiction's cap is `AppConfig.freeTierFragmentCap`, not
    /// a literal here, so on-device (local LLM) stories and the Free
    /// plan share one source of truth.
    var fragmentCap: Int {
        switch self {
        case .microfiction: return AppConfig.freeTierFragmentCap
        case .shortStory: return 12
        case .novelette: return 24
        }
    }
}

/// One subscription plan's full scope, gathered in one place so tuning
/// the free or paid limits — still explicitly "under determination" —
/// never means hunting through multiple files. Every gating check in the
/// app (`AppState.createStory`, `AddInputSheet`, `StoryReadingView`,
/// `AppState.changeFragment`, `AppState.generateCoverArtPreview`) reads
/// its numbers from `PlanCatalog`/`SubscriptionManager`, never a
/// hardcoded literal.
///
/// Plans STACK — see `SubscriptionManager`. A reader can own several of
/// these at once, and each one's `storiesPerPeriod`/`coverArtGranted`
/// adds to a shared entitlement pool rather than replacing whichever
/// plan was active before. There is no longer a single "current plan."
struct SubscriptionPlan: Identifiable, Equatable {
    let id: PlanID

    /// Shown everywhere in the UI — Settings, the paywall, receipts. See
    /// `PlanCatalog`'s doc comment for alternative catchier names; swap
    /// this one field and nothing else needs to change.
    let displayName: String

    /// One line of marketing copy for the paywall's plan card.
    let tagline: String

    /// Which story-type entitlement this plan grants, and how many per
    /// `billingPeriod` — `nil` `storiesPerPeriod` means unlimited
    /// (today, only Free/Microfiction). `nil` `storyType` means this
    /// plan grants NO story allowance at all — today, only Cover Art
    /// Only, which grants cover art alone.
    let storyType: StoryType?
    let storiesPerPeriod: Int?

    let billingPeriod: BillingPeriod

    /// Cover-art generations this plan grants per `billingPeriod`, on
    /// top of whatever `storiesPerPeriod` grants for `storyType` —
    /// stacks additively across every plan the reader owns, into one
    /// shared cover-art pool. See `SubscriptionManager.coverArtGrantedTotal`.
    let coverArtGranted: Int

    /// Price for the paywall card, in USD. `nil` for the free plan. This
    /// is a placeholder for testing the pricing-spreadsheet estimates
    /// against real usage — not yet a finalized storefront price.
    let priceUSD: Double?

    /// Matches a product configured in `Resources/FamilyRoadShow.storekit`
    /// (and, eventually, App Store Connect). `nil` for the free plan,
    /// which has nothing to purchase.
    let storeKitProductID: String?

    var isFree: Bool { id == .free }
    var hasCoverArt: Bool { coverArtGranted > 0 }
    var grantsStoryAllowance: Bool { storyType != nil }

    var priceDescription: String {
        guard let priceUSD else { return "Free" }
        return "$\(String(format: "%.2f", priceUSD)) / \(billingPeriod.noun)"
    }

    /// One line describing what this plan actually grants — used on the
    /// paywall's plan cards. Handles all three shapes: a story-type
    /// allowance (none sold today), unlimited (Free), and cover-art-only
    /// (both Cover Art and Keepsakes plans).
    var entitlementDescription: String {
        guard let storyType else {
            return "\(coverArtGranted) custom covers per \(billingPeriod.noun), each with every keepsake"
        }
        guard let n = storiesPerPeriod else {
            return "Unlimited \(storyType.pluralDisplayName.lowercased())"
        }
        return "\(n) \(storyType.pluralDisplayName.lowercased()) per \(billingPeriod.noun)"
    }
}

/// Single source of truth for every plan's scope and pricing (Matt, Dec 22): Free, plus two annual subscriptions of
/// Custom Cover Art and Keepsakes. Each grants a number of custom covers for its year; a game with a custom cover can be
/// made into every keepsake format as often as the family likes, so only covers are counted. Plans stack (each is its
/// own subscription group), and each subscription year is its own grant with its own expiry (`SubscriptionManager`).
/// Other games may get their own plans later. Mirrored on the pricing workbook (other/family-road-show-pricing-v1.xlsx,
/// Summary): edit here first, then the workbook.
enum PlanCatalog {
    static let free = SubscriptionPlan(
        id: .free,
        displayName: "Free",
        tagline: "Every game, free to play and to share as a PDF.",
        storyType: .microfiction,
        storiesPerPeriod: nil,
        billingPeriod: .annually,
        coverArtGranted: 0,
        priceUSD: nil,
        storeKitProductID: nil
    )

    static let coverArt10 = SubscriptionPlan(
        id: .coverArt10,
        displayName: "Cover Art and Keepsakes 10",
        tagline: "Ten games a year get their own cover starring your friends and family, plus every keepsake for each one.",
        storyType: nil,
        storiesPerPeriod: nil,
        billingPeriod: .annually,
        coverArtGranted: 10,
        priceUSD: 4.99,
        storeKitProductID: "com.threecoves.familyroadshow.plan.coverart10.annual"
    )

    static let coverArt20 = SubscriptionPlan(
        id: .coverArt20,
        displayName: "Cover Art and Keepsakes 20",
        tagline: "Twenty custom covers a year for a whole season of road trips, plus every keepsake for each one.",
        storyType: nil,
        storiesPerPeriod: nil,
        billingPeriod: .annually,
        coverArtGranted: 20,
        priceUSD: 9.99,
        storeKitProductID: "com.threecoves.familyroadshow.plan.coverart20.annual"
    )

    /// Every plan, Free first, then the paid plans in the order every list shows them.
    static let all: [SubscriptionPlan] = [free, coverArt10, coverArt20]

    static func plan(for id: PlanID) -> SubscriptionPlan {
        all.first(where: { $0.id == id }) ?? free
    }

    /// The paid plans only, in the order the plans screen lists them.
    static var paidPlans: [SubscriptionPlan] { all.filter { !$0.isFree } }
}
