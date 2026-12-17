import SwiftUI

struct ContinueStorySheet: View {
    var storyID: RoadGame.ID
    var onContinueReading: () -> Void
    var onContinueAudioMode: () -> Void
    /// Called after the story has actually been deleted, so the presenter
    /// can dismiss this sheet — deletion removes the story out from under
    /// it, so it can't just sit there showing a story that no longer exists.
    var onDeleted: () -> Void

    @EnvironmentObject private var appState: AppState
    /// Not read directly: observing it re-draws this sheet when a plan is bought, restored or runs out, so the notice
    /// below stays right (`AppState.lockedStoryType(for:)` reads the ledger through it).
    @EnvironmentObject private var subscriptionManager: SubscriptionManager

    @State private var showDeleteConfirmation = false
    @State private var showPlans = false
    @State private var showShare = false
    @State private var showCoverEditor = false
    @State private var showCoverArtUpgrade = false
    @State private var showUpgradePlans = false
    @State private var showPodcast = false

    private var story: RoadGame? { appState.story(with: storyID) }

    // Cover art credit — the same three states as the end-of-story screen (`EndStoryCoverPromptSheet`): no cover-art plan
    // at all (locked, opens the upgrade pitch), a plan that is used up for now (greyed out, with the out-of-credit notice),
    // or credit left (opens the editor). Reads `@Published` state on `SubscriptionManager`, so it updates the moment a
    // purchase succeeds.
    private var coverArtGrantedTotal: Int { subscriptionManager.coverArtGrantedTotal }
    private var coverArtRemaining: Int { subscriptionManager.coverArtRemaining }
    private var hasCoverArtEntitlement: Bool { coverArtGrantedTotal > 0 }
    private var coverArtExhausted: Bool { hasCoverArtEntitlement && coverArtRemaining <= 0 }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            if let story {
                // Centered like before when it all fits. When it does not (the sheet opens at half height, which is
                // shorter in a Mac window, and the plan-ended card adds more), the cover, title and notice scroll
                // from the top while the buttons stay in view at the bottom, instead of spilling out above and below.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 0) {
                        info(for: story)
                        actions(for: story)
                    }
                    VStack(spacing: 0) {
                        ScrollView { info(for: story).frame(maxWidth: .infinity) }
                        actions(for: story)
                    }
                }
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showPlans) {
            UpgradePlansSheet()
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
        .sheet(isPresented: $showPodcast) {
            PodcastSheet(storyID: storyID)
                .environmentObject(appState)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showShare) {
            ShareExportSheet(storyID: storyID)
                .environmentObject(appState)
                .environmentObject(subscriptionManager)
                .presentationDetents([.large])
        }
        .alert("Delete This Story?", isPresented: $showDeleteConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                appState.deleteStory(storyID)
                onDeleted()
            }
        } message: {
            Text("\(story?.title ?? "This story") moves to Recently Deleted (Settings > Recently Deleted). You can restore it there for \(AppState.recentlyDeletedRetentionDays) days; after that it is erased for good.")
        }
    }

    /// The cover, title and (when the plan has ended) the notice card.
    private func info(for story: RoadGame) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                CoverArtView(palette: story.coverPalette, coverImageName: story.coverImageName, coverImageData: story.coverImageData, title: story.title, cornerRadius: 10)
                    .frame(width: 84, height: 108)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Chapter \(story.chapterCount) · \(story.genreDisplayName)")
                        .font(.wpSans(11, weight: .bold))
                        .foregroundStyle(WPColor.inkFaint)
                        .textCase(.uppercase)
                    Text(story.title)
                        .font(.wpSerif(19, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    // A finished story opens at the beginning (it reads
                    // start to finish); one still in progress opens at
                    // the end (it's picked up where it left off) — this
                    // subtitle should say which one is about to happen.
                    Text(story.isComplete
                         ? "\(story.chapterCount) chapters · opens at the beginning"
                         : "Picking up at part \(story.chapters.last?.fragments.count ?? 0) of \(story.chapters.last?.fragments.count ?? 0)")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)

            if let lockedType = appState.lockedStoryType(for: storyID) {
                PlanEndedNoticeCard(type: lockedType, isComplete: story.isComplete) { showPlans = true }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 14)
            }
        }
    }

    /// Read / Audio Only Mode, Share Story, Update Cover Art and Title (only without a generated cover), and Delete.
    private func actions(for story: RoadGame) -> some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                PrimaryPillButton(
                    title: story.isComplete ? "Read your Story" : "Continue Reading",
                    systemImage: "book",
                    action: onContinueReading
                )
                // Audio Only Mode always narrates from the current
                // chapter regardless of completion status (unchanged);
                // only the wording differs for a finished story.
                SecondaryPillButton(title: story.isComplete ? "Listen in Audio Only Mode" : "Continue in Audio Only Mode", systemImage: "headphones", action: onContinueAudioMode)
                // Opens the same Share / Export sheet as the reading screen (PDF, story file, cover image).
                SecondaryPillButton(title: "Share Story", systemImage: "square.and.arrow.up") {
                    showShare = true
                }

                // Hidden test feature (`AppConfig.podcastEnabled`): a made-up podcast interview with the hero, for a
                // finished Short or Long Story only.
                if appState.podcastAvailable(for: storyID) {
                    SecondaryPillButton(title: "Podcast", systemImage: "mic") {
                        showPodcast = true
                    }
                }

                // Only while the story has no generated cover. Same logic as the end-of-story screen.
                if story.coverImageData == nil {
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
                        CoverArtOutOfCreditsNotice { showUpgradePlans = true }
                    } else if hasCoverArtEntitlement {
                        Text("\(coverArtRemaining) out of \(coverArtGrantedTotal) remaining this year.")
                            .font(.wpSans(11.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)

            TextLinkButton(title: "Delete Story", color: WPColor.error) {
                showDeleteConfirmation = true
            }
            .padding(.bottom, 30)
        }
    }
}
