import SwiftUI

/// Shows Audio Only Mode (briefing -> now playing / outline) inside one full-screen cover presented from the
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
                    onSkipToEnd: { controller.goToChapter(controller.lastChapterIndex) },
                    onReplay: { controller.replayWholeStory() },
                    recapOffer: controller.recapOfferPending
                        ? RecapOfferActions(onHear: { controller.answerRecapOffer(.yes) }, onSkip: { controller.answerRecapOffer(.no) })
                        : nil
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
        // The Now Playing and Outline screens are always dark (the car palette), so they ask for dark system
        // chrome (white status bar, dark keyboard and alerts) even when the phone is in light mode. The explainer
        // follows the phone's setting like the rest of the app.
        .preferredColorScheme(controller.screen == .explainer ? nil : .dark)
    }
}

