import SwiftUI
import UIKit

/// The Custom Cover Art and Keepsakes pitch, shown when a family reaches for a custom cover without a plan or covers
/// left: "Add Custom Cover Art" at a game's end, and "Get Custom Cover Art" on the Share screen. Wander Story's
/// upgrade carousel, made for our plans: a paged carousel (the custom cover first, then one slide per keepsake in
/// `KeepsakeLayouts.all`), a card for each plan in `PlanCatalog.paidPlans`, and a buy button that stays visible under
/// the carousel whichever page shows.
///
/// A completed purchase calls `onPurchased` and closes the sheet. The caller draws the cover and opens Share from the
/// sheet's `onDismiss` (see `CustomCoverFlow`), so the two presentations don't collide.
///
/// Slide 2 says what keepsakes are for: sharing on social media and with friends and family (Matt, Dec 22).
///
/// Pictures: slide 1 shows the asset `CarouselExample-CustomCover` and each keepsake slide `KeepsakePreview-<layout id>`
/// once Matt adds them to Assets.xcassets. Until then, slide 1 shows the default Silly Story cover and each keepsake
/// slide draws the real layout from a sample game, so nothing is blank.
struct CoverArtPlansCarousel: View {
    var onPurchased: () -> Void

    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) private var dismiss

    private var plans: [SubscriptionPlan] { PlanCatalog.paidPlans }
    @State private var selectedPlanID: PlanID = PlanCatalog.paidPlans.first?.id ?? .free
    @State private var page = 0
    @State private var isPurchasing = false
    @State private var errorMessage: String?

    private var selectedPlan: SubscriptionPlan? { plans.first { $0.id == selectedPlanID } ?? plans.first }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").foregroundStyle(WPColor.amberDeep)
                    Text("Custom Cover Art and Keepsakes")
                        .font(.wpSerif(21, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                }
                Text("Every game can get its own cover starring your friends and family, plus every keepsake as often as you like.")
                    .font(.wpSans(13))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 6)

            TabView(selection: $page) {
                ForEach(Array(CoverArtCarouselSlide.all.enumerated()), id: \.element.id) { index, slide in
                    CoverArtCarouselSlideView(slide: slide).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .frame(height: 320)
            .onAppear {
                UIPageControl.appearance().currentPageIndicatorTintColor = UIColor(WPColor.amberDeep)
                UIPageControl.appearance().pageIndicatorTintColor = UIColor(WPColor.line)
            }

            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 10) {
                        ForEach(plans) { planCard($0) }
                    }

                    Text("Plans stack: own both and you get every cover from each.")
                        .font(.wpSans(11.5))
                        .foregroundStyle(WPColor.inkFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let selectedPlan {
                        PrimaryPillButton(
                            title: isPurchasing ? "Purchasing…" : "Subscribe — \(subscriptionManager.priceLabel(for: selectedPlan))",
                            systemImage: isPurchasing ? nil : "sparkles"
                        ) { purchase(selectedPlan) }
                        .disabled(isPurchasing)
                    }

                    TextLinkButton(title: "Not Right Now", color: WPColor.inkFaint) { dismiss() }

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

    /// One plan to pick: its name, price and how many covers it brings.
    private func planCard(_ plan: SubscriptionPlan) -> some View {
        let isSelected = selectedPlanID == plan.id
        let owned = subscriptionManager.activePlanIDs.contains(plan.id)
        return Button { selectedPlanID = plan.id } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text("\(plan.coverArtGranted) Covers")
                        .font(.wpSans(15, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(WPColor.amberDeep)
                    }
                }
                Text(subscriptionManager.priceLabel(for: plan))
                    .font(.wpSans(14, weight: .bold))
                    .foregroundStyle(WPColor.amberDeep)
                Text(owned ? "You have this plan. Buying the other adds its covers." : plan.entitlementDescription)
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

    private func purchase(_ plan: SubscriptionPlan) {
        errorMessage = nil
        isPurchasing = true
        Task {
            do {
                let purchased = try await subscriptionManager.purchase(plan)
                isPurchasing = false
                // A cancelled purchase leaves the sheet open; a completed one draws the cover once the sheet has gone.
                if purchased {
                    onPurchased()
                    dismiss()
                }
            } catch {
                isPurchasing = false
                errorMessage = error.localizedDescription
            }
        }
    }

    #if DEBUG
    /// Simulator testing only (`SubscriptionManager.developerTestingEnabled`, off): unlock a plan with no StoreKit.
    private var developerTestingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Developer Testing")
                .font(.wpSans(11.5, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            ForEach(plans) { plan in
                Button("Unlock \(plan.displayName) instantly") {
                    subscriptionManager.debugTogglePlan(plan.id)
                    if subscriptionManager.activePlanIDs.contains(plan.id) {
                        onPurchased()
                        dismiss()
                    }
                }
                .font(.wpSans(12, weight: .semibold))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4])))
    }
    #endif
}

/// One page of the carousel: words on the left, a picture on the right.
struct CoverArtCarouselSlide: Identifiable {
    let id: String
    let title: String
    let detail: String
    /// The finished picture for this slide in Assets.xcassets (to be provided by Matt).
    let imageName: String
    /// A keepsake slide with no picture yet draws this layout from `sampleContent` instead.
    var keepsake: KeepsakeLayout? = nil

    static var all: [CoverArtCarouselSlide] {
        [CoverArtCarouselSlide(
            id: "custom-cover",
            title: "Your Friends and Family on the Cover",
            detail: "After each game, get a one-of-a-kind cover drawn from your story. Add your players' photos and they star in the picture.",
            imageName: "CarouselExample-CustomCover"),
         CoverArtCarouselSlide(
            id: "share-keepsakes",
            title: "Keepsakes Worth Sharing",
            detail: "Turn each game into a newspaper, a movie poster, a comic and more. Post them on social media or send them to friends and family: a fun way to share your trips and adventures.",
            imageName: "KeepsakePreview-gazette",
            keepsake: KeepsakeLayouts.all.first)]
        + KeepsakeLayouts.all.map { layout in
            CoverArtCarouselSlide(id: layout.id, title: layout.name,
                                  detail: layout.blurb + ". Share it on social media, in a message or by email.",
                                  imageName: "KeepsakePreview-\(layout.id)", keepsake: layout)
        }
    }

    /// A made-up finished game for the keepsake previews until real pictures arrive.
    @MainActor
    static let sampleContent = KeepsakeContent(
        title: "The Great Snack Heist",
        gameTypeName: "Silly Story",
        paragraphs: [
            "Ava the detective was sure of one thing: somebody had taken the last bag of cheese puffs from the car.",
            "Dad looked very calm for a man with orange fingers. Grandma said she saw a raccoon in a tiny hat near the gas station.",
            "By the time they reached the beach, the case was closed. The thief was Dad, and his punishment was carrying all the towels."
        ],
        picture: UIImage(named: "GameCover-silly-story"),
        isCustomPicture: true,
        starring: ["Ava", "Dad", "Grandma"],
        tripName: "Beach Weekend",
        destination: "Cape Cod",
        date: Date(),
        retold: "Ava cracked the case of the missing cheese puffs on the way to the beach. The thief was Dad, and his orange fingers gave him away."
    )
}

struct CoverArtCarouselSlideView: View {
    let slide: CoverArtCarouselSlide

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(slide.title)
                    .font(.wpSerif(19, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(slide.detail)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            picture
                .frame(width: 150, height: 230)
                .shadow(color: .black.opacity(0.22), radius: 8, y: 5)
                .rotationEffect(.degrees(3))
        }
        .padding(.leading, 26)
        .padding(.trailing, 20)
        .padding(.bottom, 28)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var picture: some View {
        if let image = UIImage(named: slide.imageName) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else if let layout = slide.keepsake {
            // No preview picture yet: the real layout, drawn small from the sample game.
            let scale = min(150 / layout.size.width, 230 / layout.size.height)
            layout.draw(CoverArtCarouselSlide.sampleContent)
                .frame(width: layout.size.width, height: layout.size.height)
                .environment(\.colorScheme, .light)
                .scaleEffect(scale)
                .frame(width: layout.size.width * scale, height: layout.size.height * scale)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .allowsHitTesting(false)
        } else if let cover = UIImage(named: "GameCover-silly-story") {
            Image(uiImage: cover)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}
