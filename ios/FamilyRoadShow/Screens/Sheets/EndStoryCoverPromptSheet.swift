import SwiftUI

struct EndStoryCoverPromptSheet: View {
    var storyID: RoadGame.ID
    var onFinished: () -> Void

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var showCoverEditor = false
    @State private var showCoverArtUpgrade = false
    @State private var showUpgradePlans = false
    @State private var showShareCover = false

    private var story: RoadGame? { appState.story(with: storyID) }

    /// Total cover-art credit the reader owns across every plan that
    /// grants any (Cover Art Only, plus every story plan — see
    /// `SubscriptionManager.coverArtGrantedTotal`'s own doc comment), and
    /// how much of it is left this period. `hasCoverArtEntitlement` is
    /// false only when NOTHING owned grants cover art at all;
    /// `coverArtExhausted` is the separate "owns some, but it's all
    /// spent for now" state — greyed out rather than routed to the
    /// upgrade sheet, since tapping again wouldn't be the fix (a NEW
    /// plan purchase would, which the upgrade sheet still offers from
    /// the locked-only state below).
    private var coverArtGrantedTotal: Int { subscriptionManager.coverArtGrantedTotal }
    private var coverArtRemaining: Int { subscriptionManager.coverArtRemaining }
    private var hasCoverArtEntitlement: Bool { coverArtGrantedTotal > 0 }
    private var coverArtExhausted: Bool { hasCoverArtEntitlement && coverArtRemaining <= 0 }

    var body: some View {
        VStack(spacing: 18) {
            SheetGrabber()

            if let story {
                VStack(spacing: 4) {
                    Text("Your Story is Complete!")
                        .font(.wpSerifItalic(22, weight: .semibold))
                    Text("\(story.title) · \(story.chapterCount) chapters")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                }

                CoverArtView(palette: story.coverPalette, coverImageName: story.coverImageName, coverImageData: story.coverImageData, title: story.title, cornerRadius: 14)
                    .frame(width: 148, height: 190)
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 8)

                Text("Do you want to update your cover art and title before you finish?")
                    .font(.wpSans(13))
                    .foregroundStyle(WPColor.inkSoft)

                VStack(spacing: 10) {
                    // Three states: no cover-art entitlement at all
                    // (locked, opens the upgrade pitch), entitled but
                    // used up this period (greyed out, disabled — see
                    // `coverArtExhausted`), or entitled with credit left
                    // (opens the editor as before). Reactively updates
                    // the instant a purchase succeeds, since every check
                    // here reads `@Published` state on
                    // `SubscriptionManager`.
                    SecondaryPillButton(
                        title: "Update Cover Art and Title",
                        systemImage: !hasCoverArtEntitlement ? "lock.fill" : (coverArtExhausted ? "hourglass" : "photo.on.rectangle")
                    ) {
                        if !hasCoverArtEntitlement {
                            showCoverArtUpgrade = true
                        } else if !coverArtExhausted {
                            showCoverEditor = true
                        }
                    }
                    .disabled(coverArtExhausted)
                    .opacity(coverArtExhausted ? 0.55 : 1.0)

                    if coverArtExhausted {
                        // Out of credit: say so, and offer the upgrade screen (the same one Settings opens).
                        CoverArtOutOfCreditsNotice { showUpgradePlans = true }
                    } else if hasCoverArtEntitlement {
                        Text("\(coverArtRemaining) out of \(coverArtGrantedTotal) remaining this year.")
                            .font(.wpSans(11.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    PrimaryPillButton(title: "Finish Story", systemImage: "checkmark") {
                        appState.endStory(storyID)
                        appState.reviewAskPending = true
                        onFinished()
                    }

                    // Ends the story the same way, then opens the Share Cover sheet. Only with a generated cover (stock theme art
                    // is greyed out). When that sheet closes, the story screen closes as for "Finish Story".
                    SecondaryPillButton(title: "Finish and Share", systemImage: "square.and.arrow.up") {
                        appState.endStory(storyID)
                        showShareCover = true
                    }
                    .disabled(story.coverImageData == nil)
                    .opacity(story.coverImageData == nil ? 0.55 : 1.0)
                }
                .padding(.horizontal, 24)

                Spacer(minLength: 8)
            }
        }
        .padding(.top, 0)
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showShareCover, onDismiss: {
            appState.reviewAskPending = true
            onFinished()
        }) {
            ShareCoverSheet(storyID: storyID)
                .environmentObject(appState)
                .environmentObject(subscriptionManager)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showCoverEditor) {
            CoverArtEditorSheet(storyID: storyID)
                .environmentObject(appState)
                .environmentObject(subscriptionManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showCoverArtUpgrade) {
            UpgradeCarouselSheet.coverArtUpgrade()
                .environmentObject(appState)
                .environmentObject(subscriptionManager)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showUpgradePlans) {
            UpgradePlansSheet()
                .environmentObject(appState)
                .environmentObject(subscriptionManager)
                .presentationDetents([.large])
        }
    }
}
