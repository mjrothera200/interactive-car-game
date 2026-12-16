import SwiftUI

/// The Short Story upgrade slides as a swipeable carousel, for the screens shown while a Mini Story is being made (reading
/// mode: `MiniStoryWaitingView`; Audio Mode: `AudioModeCreatingView`). The slides come from the Short Story upgrade
/// carousel, so the copy and the pictures match the upgrade sheet and the website. Informational only: no purchase button.
struct ShortStoryPitchCarousel: View {
    /// Held in state so the slides keep their ids (and the carousel keeps its page) when the screen around it redraws.
    @State private var slides = NewStoryTypePickerView.shortStoryPitchSlides
    @State private var page = 0
    var height: CGFloat = 290

    var body: some View {
        TabView(selection: $page) {
            ForEach(Array(slides.enumerated()), id: \.element.id) { index, slide in
                UpgradeSlideCard(slide: slide).tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .frame(height: height)
        .onAppear(perform: UpgradeSlideCard.styleCarouselDots)
    }
}

/// Reading mode's wait for a new Mini Story: a heading, the Short Story carousel, and the usual progress messages (a new line
/// every 10 seconds). When the story is ready the progress is replaced by a "Start Reading" button, so a slide the reader is
/// looking at never jumps away. Closing the screen only hides it: the story keeps being made, and is opened when done.
struct MiniStoryWaitingView: View {
    var isReady: Bool
    var onStart: () -> Void
    var onClose: () -> Void

    var body: some View {
        ZStack {
            WPColor.cream.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(WPColor.inkSoft)
                            .frame(width: 36, height: 36)
                            .background(WPColor.paper, in: Circle())
                    }
                    .accessibilityLabel(isReady ? "Open your story" : "Hide this screen while your story is made")
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                ScrollView {
                    VStack(spacing: 14) {
                        Text(ShortStoryPitch.waitingTitle)
                            .font(.wpSerif(24, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 28)
                            .padding(.top, 8)

                        ShortStoryPitchCarousel()

                        // The progress line sits right under the cards, larger and darker, so it is easy to see
                        // (at the bottom it was small and easy to miss).
                        if !isReady {
                            HStack(spacing: 10) {
                                ProgressView()
                                CyclingProgressText(messages: StorySetupView.openingMessages, font: .wpSans(16, weight: .semibold), color: WPColor.ink)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .padding(.horizontal, 16)
                            .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .padding(.horizontal, 24)
                        }

                        Text(ShortStoryPitch.nextStepHint)
                            .font(.wpSans(13, weight: .semibold))
                            .foregroundStyle(WPColor.amberDeep)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 36)
                    }
                    .padding(.bottom, 12)
                }

                footer
                    .padding(.horizontal, 24)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
            }
        }
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private var footer: some View {
        if isReady {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(WPColor.amberDeep)
                    Text("Your Mini Story is ready")
                        .font(.wpSans(15, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                }
                PrimaryPillButton(title: "Start Reading", systemImage: "book", action: onStart)
            }
        } else {
            Text("Swipe through the cards while your opening is written.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
        }
    }
}
