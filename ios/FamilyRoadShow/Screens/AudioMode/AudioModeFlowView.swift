import SwiftUI

/// Shows Audio Only Mode (briefing -> now playing -> your-turn / outline) inside one full-screen cover presented from the
/// app root. It holds no state of its own and runs nothing: the whole hands-free voice loop (narrate, ask "What happens
/// next?", listen, act, narrate again) lives in `AudioModeController`, one per process, which the phone's buttons and the
/// car's lists both start. This view reflects the controller's state and forwards taps to it, so it can appear, disappear
/// or be rebuilt (for instance when the car switches stories) without touching what is playing. The sub-screens are thin
/// in the same way: they show `VoiceController`'s published state and the controller's.
struct AudioModeFlowView: View {
    @ObservedObject var controller: AudioModeController

    var body: some View {
        Group {
            switch controller.screen {
            case .creating:
                AudioModeCreatingView(showsPitch: controller.showsPitch, onBack: { controller.cancelCreation() })
            case .explainer:
                AudioModeExplainerView(storyID: controller.storyID) {
                    // Seen it now: every future entry into Audio Only Mode (this story or any other) skips straight past
                    // this screen, for the lifetime of the app installation.
                    controller.explainerAccepted()
                }
            case .nowPlaying:
                AudioModeNowPlayingView(
                    storyID: controller.storyID,
                    chapterIndex: controller.effectiveChapterIndex,
                    showsFirstFragmentOfChapter: controller.showsFirstFragmentOfChapter,
                    voice: controller.voice,
                    onBack: { controller.exitAudioMode() },
                    onOpenOutline: { controller.openOutline() },
                    onSkipToBeginning: { controller.goToChapter(0) },
                    onPreviousChapter: { controller.goToChapter(controller.effectiveChapterIndex - 1) },
                    onNextChapter: { controller.goToChapter(controller.effectiveChapterIndex + 1) },
                    onSkipToEnd: { controller.skipToEnd() },
                    onReplay: { controller.replayWholeStory() },
                    recapOffer: controller.recapOfferPending
                        ? RecapOfferActions(onHear: { controller.answerRecapOffer(.yes) }, onSkip: { controller.answerRecapOffer(.no) })
                        : nil
                )
            case .yourTurn:
                AudioModeYourTurnView(
                    storyID: controller.storyID,
                    chapterIndex: controller.effectiveChapterIndex,
                    voice: controller.voice,
                    options: controller.options,
                    optionsAreEndings: controller.optionsAreEndings,
                    isLoadingOptions: controller.isLoadingOptions,
                    isGenerating: controller.isGenerating,
                    onBack: { controller.exitAudioMode() },
                    onPause: { controller.exitAudioMode() },
                    onManualStart: { controller.listenForTurn() },
                    onChooseOption: { number in controller.chooseOptionByTap(number) },
                    onRepeatOptions: { controller.announceOptions() }
                )
            case .outline:
                AudioModeOutlineView(
                    storyID: controller.storyID,
                    currentChapterIndex: controller.effectiveChapterIndex,
                    onBack: { controller.closeOutline() },
                    onJumpTo: { index in controller.goToChapter(index) }
                )
            }
        }
        .transition(.opacity)
        // The Now Playing, Your Turn and Outline screens are always dark (the car palette), so they ask for dark system
        // chrome (white status bar, dark keyboard and alerts) even when the phone is in light mode. The explainer
        // follows the phone's setting like the rest of the app.
        .preferredColorScheme(controller.screen == .explainer ? nil : .dark)
    }
}


/// Shown while a new story begun in Audio Only Mode is being made: the same "Stand by" the reader sees when the next part is
/// being generated, with a line that changes every 10 seconds so the long wait for the opening still shows progress.
private struct AudioModeCreatingView: View {
    /// True for a reader without a Short Story plan: the Short Story pitch is shown above the progress (and spoken; see
    /// `ShortStoryPitch.spokenLines`).
    var showsPitch: Bool
    var onBack: () -> Void

    private static let messages = [
        "Generating the start of your story…",
        "Still working on it. Stand by…",
        "Almost there…",
        "Just a little longer…",
        "Thank you for waiting…"
    ]

    var body: some View {
        ZStack {
            RadialGradient(colors: [WPColor.carSurface, WPColor.carBg], center: .top, startRadius: 10, endRadius: 500)
                .ignoresSafeArea()
            VStack(spacing: 16) {
                Spacer()
                if showsPitch {
                    Text(ShortStoryPitch.waitingTitle)
                        .font(.wpSerif(21, weight: .semibold))
                        .foregroundStyle(WPColor.carCream)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    // The slides are drawn for a light background, so they sit on a cream card on this dark screen.
                    ShortStoryPitchCarousel(height: 270)
                        .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.bottom, 4)
                }
                Text("Stand by")
                    .font(.wpSerifItalic(26, weight: .semibold))
                    .foregroundStyle(WPColor.carCream)
                ProgressView()
                    .controlSize(.large)
                    .tint(WPColor.carAmber)
                CyclingProgressText(messages: Self.messages, font: .wpSans(15, weight: .semibold), color: WPColor.carCream)
                Text("This can take a little while. You'll hear it as soon as it's ready.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.carInkSoft)
                    .multilineTextAlignment(.center)
                Spacer()
                Button(action: onBack) {
                    Text("Back")
                        .font(.wpSans(12.5, weight: .semibold))
                        .foregroundStyle(WPColor.carInkFaint)
                        .underline()
                }
                .buttonStyle(.plain)
                .padding(.bottom, 24)
            }
            .padding(.horizontal, 28)
        }
    }
}
