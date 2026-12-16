import SwiftUI
import UIKit

/// One slide in an `UpgradeCarouselSheet`'s feature carousel — an icon, a
/// short title, and one line of detail. Purely presentational; no
/// entitlement logic lives here.
///
/// `sampleImageNames`, when it holds exactly two asset names, switches
/// `slideCard(_:)` to a different layout entirely: the title/detail on
/// the left with those two images shown tilted on the right, instead of
/// the usual centered icon — used by the Cover Art carousel's first
/// slide (see `UpgradeCarouselSheet.coverArtUpgrade()`) to show real
/// sample covers rather than a generic symbol.
///
/// `screenshotImageName`, when set, switches to a THIRD layout: one real
/// app screenshot shown above the title/detail in place of the icon —
/// used by that same carousel's other three slides to show the actual
/// title-suggestion, library, and Audio Mode screens rather than
/// describing them.
///
/// `coverImageName` (with `coverTilt`) is a FOURTH layout: the same
/// side-by-side shape with the slide's icon above the text and ONE genre
/// cover on the right, tilted a few degrees — see `coverShowcaseSlide(_:_:)`.
///
/// All are left at their defaults (empty/`nil`) for every other slide,
/// which keeps the ordinary centered-icon layout.
struct UpgradeCarouselSlide: Identifiable {
    let id = UUID()
    let systemImage: String
    let title: String
    let detail: String
    var sampleImageNames: [String] = []
    var screenshotImageName: String? = nil
    /// A single genre cover shown on the right, slightly rotated by
    /// `coverTilt` degrees (negative = left, positive = right). Used by
    /// the Short Story and Long Story "Richer Storytelling" carousels.
    var coverImageName: String? = nil
    var coverTilt: Double = 0

    /// The "Put Yourself in the Story!" pane, shared by every marketing carousel (Cover Art, Short Story, Long Story and
    /// the Mini Story waiting screens) so the wording cannot drift. A plain icon slide. Placeholder detail text: more
    /// marketing wording to come (Matt, Nov 16). Nil when the feature is switched off (`AppConfig.heroSelfEnabled`),
    /// so a build without Myself never advertises it.
    static var putYourselfInTheStory: UpgradeCarouselSlide? {
        guard AppConfig.heroSelfEnabled else { return nil }
        return UpgradeCarouselSlide(
            systemImage: "person.crop.circle.badge.plus",
            title: "Put Yourself in the Story!",
            detail: "Add your first name and a selfie, then choose Myself as the hero. You star in the story, and your cover can look like you."
        )
    }
}

/// The upgrade paywall shown at the moment a locked feature is actually
/// reached — a reader tapping a locked story length on
/// `NewStoryTypePickerView`, or the locked "Update Cover Art and Title"
/// button on `EndStoryCoverPromptSheet` — as opposed to `UpgradePlansView`,
/// the full browse-everything paywall reachable from Settings. Both read
/// from the same `PlanCatalog`/`SubscriptionManager`, so a purchase made
/// here is identical to one made there; this is just a narrower, more
/// timely presentation of it, shown right where the reader hit the wall
/// rather than requiring a trip to Settings first.
///
/// Always shows a scrollable/paged carousel of what the upgrade actually
/// gets the reader, with a purchase button that stays visible below it
/// regardless of which carousel page is showing — Matt's own requirement:
/// "an upgrade button underneath the carousel always available." When
/// `plans` has more than one entry (Short Story can be unlocked by EITHER
/// Starter or Short Story Writer — both grant the same `.shortStory`
/// entitlement, just at different quantities/prices — see
/// `PlanCatalog.starter`/`.shortStoryWriter`), a compact picker lets the
/// reader choose which one the button purchases. A single-plan sheet
/// (Novelette → Novel Writer, Cover Art → Cover Art Only) skips the
/// picker entirely and the button just says what it does.
///
/// Purchasing here doesn't navigate anywhere new — it dismisses back to
/// whichever screen presented this sheet, which reactively unlocks (since
/// every "is this locked?" check reads `@Published` state on
/// `SubscriptionManager`) without this sheet needing to know what happens
/// next. Matt's own framing: the reader taps through to actually start
/// the now-unlocked story, or open the now-unlocked cover editor,
/// themselves — one more tap, not something this sheet does for them.
struct UpgradeCarouselSheet: View {
    /// One or more plans this sheet can sell — shown as a choice if
    /// there's more than one, otherwise just the one. Never empty; every
    /// plan passed here is expected to have a real `storeKitProductID`
    /// (every paid `PlanCatalog` entry does).
    var plans: [SubscriptionPlan]
    var headline: String
    var subheadline: String
    var slides: [UpgradeCarouselSlide]

    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPlanID: PlanID
    @State private var carouselPage = 0
    @State private var isPurchasing = false
    @State private var errorMessage: String?

    init(plans: [SubscriptionPlan], headline: String, subheadline: String, slides: [UpgradeCarouselSlide]) {
        self.plans = plans
        self.headline = headline
        self.subheadline = subheadline
        self.slides = slides
        _selectedPlanID = State(initialValue: plans.first?.id ?? .free)
    }

    private var selectedPlan: SubscriptionPlan {
        plans.first(where: { $0.id == selectedPlanID }) ?? plans[0]
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "crown.fill").foregroundStyle(WPColor.amberDeep)
                    Text(headline)
                        .font(.wpSerif(22, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                }
                Text(subheadline)
                    .font(.wpSans(13))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 6)

            // The carousel — scrollable/paged, one feature per page. This
            // is the ONLY paged TabView anywhere in the app (see
            // `styleCarouselDots()`'s own comment), so tinting its page
            // dots globally via `UIPageControl.appearance()` can't clash
            // with any other page control.
            TabView(selection: $carouselPage) {
                ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                    UpgradeSlideCard(slide: slide).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .frame(height: 300)
            .onAppear(perform: styleCarouselDots)

            ScrollView {
                VStack(spacing: 16) {
                    if plans.count > 1 {
                        planChoiceRow
                    } else {
                        planSummary(plans[0])
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Always visible below the carousel, regardless of
                    // which page is showing or which plan is selected —
                    // Matt's explicit requirement.
                    PrimaryPillButton(
                        title: isPurchasing ? "Purchasing…" : "Upgrade — \(subscriptionManager.priceLabel(for: selectedPlan))",
                        systemImage: isPurchasing ? nil : "crown.fill"
                    ) {
                        purchase()
                    }
                    .disabled(isPurchasing)

                    TextLinkButton(title: "Not Right Now", color: WPColor.inkFaint) {
                        dismiss()
                    }

                    SubscriptionFooter()

                    #if DEBUG
                    if SubscriptionManager.iapDebugPanelEnabled { DebugIAPPanel() }
                    if SubscriptionManager.developerTestingEnabled { developerTestingSection }
                    #endif
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 28)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
    }

    /// The Short Story case: Starter and Short Story Writer both grant the
    /// same entitlement, so this is a choice of quantity/price, not of
    /// feature — shown as two selectable cards rather than a native
    /// segmented `Picker`, so each can carry its own price and story
    /// count instead of just a plain label.
    private var planChoiceRow: some View {
        HStack(spacing: 10) {
            ForEach(plans) { plan in
                planChoiceCard(plan)
            }
        }
    }

    private func planChoiceCard(_ plan: SubscriptionPlan) -> some View {
        let isSelected = selectedPlanID == plan.id
        return Button {
            selectedPlanID = plan.id
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(plan.displayName)
                        .font(.wpSans(13.5, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(WPColor.amberDeep)
                    }
                }
                Text(subscriptionManager.priceLabel(for: plan))
                    .font(.wpSans(15, weight: .bold))
                    .foregroundStyle(WPColor.amberDeep)
                Text(plan.entitlementDescription)
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? WPColor.amberDeep : WPColor.line, lineWidth: isSelected ? 2 : 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    /// The Novelette/Cover Art case: exactly one plan, so there's nothing
    /// to choose — just a plain summary of what it grants, above a button
    /// that already says which plan it purchases.
    private func planSummary(_ plan: SubscriptionPlan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(plan.displayName)
                    .font(.wpSerif(17, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                Text(subscriptionManager.priceLabel(for: plan))
                    .font(.wpSans(14, weight: .bold))
                    .foregroundStyle(WPColor.amberDeep)
            }
            Text(plan.entitlementDescription)
                .font(.wpSans(12))
                .foregroundStyle(WPColor.inkSoft)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }

    private func purchase() {
        errorMessage = nil
        isPurchasing = true
        Task {
            do {
                let purchased = try await subscriptionManager.purchase(selectedPlan)
                isPurchasing = false
                // A cancelled purchase leaves the sheet open; only a completed one closes it.
                if purchased { dismiss() }
            } catch {
                isPurchasing = false
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Tints the page-dot indicator to match the app's own palette —
    /// SwiftUI's `.page` tab view style has no direct color modifier of
    /// its own, only the shared `UIPageControl.appearance()` proxy. Safe
    /// to set globally: this is the only paged `TabView` anywhere in the
    /// app (nothing else uses `.tabViewStyle(.page)`), so there's no other
    /// page control this could clash with.
    private func styleCarouselDots() {
        UpgradeSlideCard.styleCarouselDots()
    }

    #if DEBUG
    /// Simulator/testing only, never compiled into Release — the same
    /// "instant unlock, no StoreKit" escape hatch `UpgradePlansView`
    /// already offers, scoped to just the plan(s) this sheet sells. See
    /// `SubscriptionManager.debugTogglePlan(_:)`.
    private var developerTestingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Developer Testing")
                .font(.wpSans(11.5, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            ForEach(plans) { plan in
                let isOwned = subscriptionManager.activePlanIDs.contains(plan.id)
                Button {
                    let wasOwned = isOwned
                    subscriptionManager.debugTogglePlan(plan.id)
                    if !wasOwned { dismiss() }
                } label: {
                    HStack {
                        Text("Unlock \(plan.displayName) instantly")
                        Spacer()
                        if isOwned { Image(systemName: "checkmark") }
                    }
                    .font(.wpSans(12, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                }
                .buttonStyle(.plain)
                .background(isOwned ? WPColor.amberTint : WPColor.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(14)
        .background(WPColor.paper.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
    }
    #endif
}

/// The Cover Art Only pitch — reused everywhere a reader without ANY
/// cover-art entitlement (not Cover Art Only, not Starter, not Short
/// Story Writer, not Novel Writer — see
/// `SubscriptionManager.coverArtGrantedTotal`) reaches for cover art:
/// the end-of-story prompt (`EndStoryCoverPromptSheet`) and the Reading
/// Pane's own cover art button (`StoryReadingView`'s header). One shared
/// factory so the pitch can't drift between call sites.
extension UpgradeCarouselSheet {
    static func coverArtUpgrade() -> UpgradeCarouselSheet {
        UpgradeCarouselSheet(
            plans: [PlanCatalog.coverArtOnly],
            headline: "Unlock Cover Art",
            subheadline: "Keep writing free Mini Stories — just add real, generated cover art for every story.",
            slides: [
                UpgradeCarouselSlide(
                    systemImage: "photo.artframe",
                    title: "Real Generated Cover Art",
                    detail: "A unique cover, generated to match your story's own characters and setting — like these two.",
                    sampleImageNames: ["CoverArtSample1", "CoverArtSample2"]
                ),
                UpgradeCarouselSlide(
                    systemImage: "pencil.and.outline",
                    title: "Titles, Generated Too",
                    detail: "Along with your cover, get a title suggested from your story's own content — edit both together, right from this same screen.",
                    screenshotImageName: "SampleTitleView"
                ),
                UpgradeCarouselSlide(
                    systemImage: "book.closed",
                    title: "Works With Every Story",
                    detail: "Cover art credits apply to any story you finish, including free Mini Stories.",
                    screenshotImageName: "SampleGalleryView"
                ),
                UpgradeCarouselSlide(
                    systemImage: "wand.and.stars",
                    title: "Shows Up Everywhere",
                    detail: "Your cover art appears on exported PDFs, right on the main screen, and in Audio Mode — giving every story a polished, professional feel.",
                    screenshotImageName: "SampleAudioView"
                ),
            ] + [UpgradeCarouselSlide.putYourselfInTheStory].compactMap { $0 }
        )
    }
}
