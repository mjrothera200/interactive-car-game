import SwiftUI

struct AudioModeNowPlayingView: View {
    var storyID: RoadGame.ID
    /// Which chapter to display — normally the latest one, but can be an
    /// earlier chapter the reader jumped to from the Outline.
    var chapterIndex: Int
    /// No longer read by anything in this view — `currentFragmentRange`
    /// below shows this chapter's whole fragment span rather than picking
    /// one end of it, so there's nothing left here for "first" vs. "last"
    /// to select between. Still declared, and `AudioModeFlowView` still
    /// sets and passes it (see `AudioModeFlowView.showsFirstFragmentOfChapter`),
    /// since removing that plumbing is a separate, purely mechanical
    /// cleanup unrelated to fixing the fragment-count display.
    var showsFirstFragmentOfChapter: Bool
    @ObservedObject var voice: VoiceController
    var onBack: () -> Void
    var onOpenOutline: () -> Void
    /// Jumps all the way to Chapter 1 and narrates it from the start.
    var onSkipToBeginning: () -> Void
    /// Steps to the previous chapter (or restarts the current one if
    /// already on the first), narrated from its own beginning.
    var onPreviousChapter: () -> Void
    /// Steps to the next chapter (or restarts the current one if already on
    /// the last generated so far), narrated from its own beginning.
    var onNextChapter: () -> Void
    /// Jumps to the story's actual tip — the newest fragment, regardless of
    /// which chapter is on screen right now — and opens "What happens
    /// next?" there. This is what "Stop & Ask" used to do as a separate
    /// button; skipping to the end is exactly when you'd want to speak the
    /// next turn, so the two are now the same tap.
    var onSkipToEnd: () -> Void
    /// Plays the whole story again from the beginning. Only reachable
    /// from the play button once the story has finished (ended, or at its
    /// fragment cap) and narration has stopped -- see `canReplay`.
    var onReplay: () -> Void = {}
    /// The "Welcome back! Would you like a quick recap?" offer, while it is open: shown as "Hear recap" and "Skip"
    /// buttons, the backup for answering by voice. Nil (nothing shown) whenever there is no offer.
    var recapOffer: RecapOfferActions? = nil

    @EnvironmentObject private var appState: AppState

    /// The story can't take another turn (ended or at its fragment cap),
    /// so once narration stops, nothing follows it.
    private var storyIsFinished: Bool { appState.isStoryFinished(storyID) }

    /// The play button restarts the story when narration has stopped at
    /// the end of a finished story.
    private var canReplay: Bool { !voice.isSpeaking && !voice.isPreparing && storyIsFinished }

    private var story: RoadGame? { appState.story(with: storyID) }

    private var chapter: Chapter? {
        guard let story else { return nil }
        return story.chapters.indices.contains(chapterIndex) ? story.chapters[chapterIndex] : story.chapters.last
    }

    var body: some View {
        ZStack {
            RadialGradient(colors: [WPColor.carSurface, WPColor.carBg], center: .top, startRadius: 10, endRadius: 500)
                .ignoresSafeArea()

            if let story {
                VStack(spacing: 0) {
                    HStack {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left")
                                .foregroundStyle(WPColor.carCream)
                        }
                        Spacer()
                        Text("Audio Only Mode")
                            .font(.wpSans(11, weight: .bold))
                            .textCase(.uppercase)
                            .foregroundStyle(WPColor.carInkFaint)
                        Spacer()
                        Color.clear.frame(width: 20)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 8)

                    if voice.permissionDenied {
                        permissionWarning
                            .padding(.top, 10)
                    }

                    Spacer(minLength: 20)

                    CoverArtView(palette: story.coverPalette, coverImageName: story.coverImageName, coverImageData: story.coverImageData, title: story.title, cornerRadius: 16)
                        .frame(width: 220, height: 284)
                        .shadow(color: .black.opacity(0.5), radius: 30, y: 18)

                    // The story's own title, separate from the cover art
                    // now that nothing is lettered onto the image itself —
                    // no line limit, so a long title wraps instead of
                    // being cut off.
                    Text(story.title)
                        .font(.wpSerifItalic(19, weight: .semibold))
                        .foregroundStyle(WPColor.carCream)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                        .padding(.top, 14)

                    VStack(spacing: 10) {
                        Text("Chapter \(chapterIndex + 1)")
                            .font(.wpSans(11.5, weight: .bold))
                            .textCase(.uppercase)
                            .foregroundStyle(WPColor.carInkFaint)
                        Text(chapter?.title ?? "")
                            .font(.wpSerifItalic(26, weight: .semibold))
                            .foregroundStyle(WPColor.carCream)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        HStack(spacing: 8) {
                            Image(systemName: voice.isPlayingIntro ? "music.note" : (voice.isPreparing ? "hourglass" : (voice.isSpeaking ? "waveform" : "checkmark.circle")))
                                .foregroundStyle(WPColor.carAmber)
                            Text(narrationStatusText)
                                .font(.wpSans(13))
                                .foregroundStyle(WPColor.carInkSoft)
                        }
                    }
                    .padding(.top, 22)

                    HStack(spacing: 18) {
                        transportButton("backward.fill", size: 44, action: onSkipToBeginning)
                        // "Previous chapter" — styled with the same
                        // track-skip glyph Control Center's own
                        // previous/next buttons use, positioned right next
                        // to play/pause the way a fine-grained step control
                        // would be. That reads as "step by one" at a
                        // glance, which used to be easy to mistake for
                        // stepping by FRAGMENT — there's no such thing as a
                        // fragment-level step in Audio Mode (a chapter's
                        // fragments render and play individually now, but
                        // this control still only ever steps by chapter —
                        // see `AudioModeFlowView.chapterNarrationSegments`),
                        // so this only ever steps by chapter. The small
                        // "Chapter" caption row right below spells that out
                        // instead of changing the icon or the behavior.
                        transportButton("backward.end.fill", size: 52, action: onPreviousChapter)

                        Button {
                            if voice.isPlayingIntro || voice.isSpeaking { voice.togglePauseSpeaking() } else if canReplay { onReplay() }
                        } label: {
                            Circle().fill(WPColor.carAmberDeep).frame(width: 74, height: 74)
                                .overlay(Image(systemName: playPauseIcon).font(.system(size: 22)).foregroundStyle(WPColor.carBgDeep))
                                .shadow(color: WPColor.carAmberDeep.opacity(0.5), radius: 16, y: 8)
                        }
                        .buttonStyle(.plain)
                        .disabled(!voice.isPlayingIntro && !voice.isSpeaking && !canReplay)
                        .opacity(voice.isPlayingIntro || voice.isSpeaking || canReplay ? 1 : 0.4)

                        transportButton("forward.end.fill", size: 52, action: onNextChapter)
                        // Skips straight to the story's actual tip and
                        // opens "What happens next?" there — the same
                        // destination "Stop & Ask" used to be a separate
                        // button for. There's no meaningful seek target for
                        // narrated text otherwise, so "skip forward" means
                        // "jump to where the story leaves off," not "scrub
                        // ahead."
                        transportButton("forward.fill", size: 44, action: onSkipToEnd)
                    }
                    .padding(.top, 28)

                    // Labels only the inner "previous/next chapter" pair —
                    // exactly the two buttons Matt found himself expecting
                    // to step one fragment at a time when testing Audio
                    // Mode. The outer skip-to-beginning/skip-to-end pair
                    // needs no caption; their own destinations (Chapter 1,
                    // the story's actual tip) are unambiguous without one.
                    // `Color.clear` spacers under the other three buttons
                    // keep every column's width matching the row above, so
                    // this stays perfectly aligned without needing to wrap
                    // each button in its own icon+caption stack.
                    HStack(spacing: 18) {
                        Color.clear.frame(width: 44, height: 12)
                        Text("Chapter")
                            .font(.wpSans(9, weight: .bold))
                            .textCase(.uppercase)
                            .tracking(0.4)
                            .foregroundStyle(WPColor.carInkFaint)
                            .frame(width: 52)
                        Color.clear.frame(width: 74, height: 12)
                        Text("Chapter")
                            .font(.wpSans(9, weight: .bold))
                            .textCase(.uppercase)
                            .tracking(0.4)
                            .foregroundStyle(WPColor.carInkFaint)
                            .frame(width: 52)
                        Color.clear.frame(width: 44, height: 12)
                    }
                    .padding(.top, 4)

                    HStack(spacing: 12) {
                        Button(action: onOpenOutline) {
                            Label("Outline", systemImage: "list.bullet")
                                .font(.wpSans(13, weight: .semibold))
                                .foregroundStyle(WPColor.carInkSoft)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(WPColor.carSurface, in: Capsule())
                        }
                    }
                    .padding(.top, 24)

                    if let recapOffer {
                        recapOfferRow(recapOffer)
                            .padding(.top, 16)
                    }

                    Spacer(minLength: 20)
                }
            }

            // Temporary "time left" overlay while the chapter's narration
            // is being generated; disappears on its own the moment
            // generation finishes (`preparingEstimatedFinish` goes nil).
            if voice.isPreparing, let finish = voice.preparingEstimatedFinish {
                VStack {
                    Spacer()
                    generationCountdown(finish: finish)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 36)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: voice.preparingEstimatedFinish != nil)
    }

    /// "Would you like a quick recap?" with its two buttons, shown only while the Welcome Back offer is open.
    private func recapOfferRow(_ offer: RecapOfferActions) -> some View {
        VStack(spacing: 10) {
            Text("Would you like a quick recap?")
                .font(.wpSans(13, weight: .semibold))
                .foregroundStyle(WPColor.carCream)
            HStack(spacing: 12) {
                Button(action: offer.onHear) {
                    Label("Hear recap", systemImage: "text.quote")
                        .font(.wpSans(13, weight: .bold))
                        .foregroundStyle(WPColor.carBgDeep)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(WPColor.carAmberDeep, in: Capsule())
                }
                Button(action: offer.onSkip) {
                    Text("Skip")
                        .font(.wpSans(13, weight: .semibold))
                        .foregroundStyle(WPColor.carInkSoft)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(WPColor.carSurface, in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    /// "Preparing narration — 0:23 left." Re-evaluated twice a second
    /// against the engine's projected finish time (which the engine
    /// re-estimates after each fragment from real timings), so it counts
    /// down smoothly and nudges to a corrected value at fragment
    /// boundaries. Once the estimate runs out while the engine is still
    /// working, it reads "Almost done…" instead of sitting on 0:00.
    private func generationCountdown(finish: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let remaining = max(finish.timeIntervalSince(context.date), 0)
            VStack(spacing: 4) {
                Text("Preparing narration")
                    .font(.wpSans(11, weight: .bold))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(WPColor.carInkFaint)
                if remaining >= 1 {
                    Text(Self.formatCountdown(remaining))
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(WPColor.carCream)
                    Text(countdownCaption)
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.carInkSoft)
                } else {
                    Text("Almost done…")
                        .font(.wpSans(18, weight: .semibold))
                        .foregroundStyle(WPColor.carCream)
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(WPColor.carSurface.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(remaining >= 1 ? "Preparing narration, about \(Int(remaining.rounded())) seconds left" : "Preparing narration, almost done")
        }
    }

    /// "time left" plus, for a multi-fragment chapter, where in it we are.
    private var countdownCaption: String {
        if let index = voice.preparingFragmentIndex, let total = voice.preparingFragmentTotal, total > 1 {
            return "left · part \(index) of \(total)"
        }
        return "left"
    }

    private static func formatCountdown(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// The story-wide fragment numbers spanning this whole chapter — first
    /// through last. Chapter- and whole-story replays render each of a
    /// chapter's fragments individually now (see
    /// `AudioModeFlowView.chapterNarrationSegments` and
    /// `SopranoNarrationEngine`), but still PLAY them back to back with no
    /// exposed per-file position once playback starts, so there's still no
    /// live position to point at mid-chapter during playback — only during
    /// the warm-up/render phase beforehand, which `narrationStatusText`
    /// below surfaces separately via `voice.preparingFragmentIndex`/
    /// `preparingFragmentTotal`. Matt found the old single-number version
    /// of this label (whichever end of the range
    /// `showsFirstFragmentOfChapter` picked) looked stuck/broken, since it
    /// never moved for the whole time a multi-fragment chapter was
    /// narrating — showing the honest span being read right now, instead
    /// of pretending to point at one instant within it, fixes that without
    /// needing real mid-PLAYBACK progress tracking (which would require
    /// either switching Apple's voice engine to one utterance per
    /// fragment, or, for the on-device Soprano voice, a per-file playback
    /// position signal `SopranoNarrationEngine` doesn't expose today).
    ///
    /// `showsFirstFragmentOfChapter` no longer feeds this — both ends of
    /// the range are shown together now — but it's left in place since
    /// `AudioModeFlowView` still threads it through; removing it entirely
    /// is a separate, purely mechanical cleanup, not needed for this fix.
    private var currentFragmentRange: (first: Int, last: Int) {
        guard let story, story.chapters.indices.contains(chapterIndex) else { return (0, 0) }
        let fragmentsBefore = story.chapters[0..<chapterIndex].reduce(0) { $0 + $1.fragments.count }
        let count = max(story.chapters[chapterIndex].fragments.count, 1)
        return (fragmentsBefore + 1, fragmentsBefore + count)
    }

    private var totalFragmentsInStory: Int {
        story?.fragmentCount ?? 0
    }

    private var narrationStatusText: String {
        if voice.permissionDenied { return "Voice narration unavailable — use the controls below" }
        if voice.isPlayingIntro { return voice.introIsPaused ? "Paused — setting the mood" : "Setting the mood…" }
        let range = currentFragmentRange
        // A single-fragment chapter collapses to one number ("Fragment 3
        // of 12") instead of the odd-looking "Fragment 3–3 of 12".
        let position = range.first == range.last
            ? "Part \(range.first) of \(totalFragmentsInStory)"
            : "Parts \(range.first)–\(range.last) of \(totalFragmentsInStory)"
        // Only Soprano ever actually sets this — see `NarrationEngine.isPreparing`.
        if voice.isPreparing {
            // `preparingFragmentTotal > 1` excludes the (rare, but
            // possible) single-segment case, where "fragment 1 of 1"
            // would just be noise on top of the plain message.
            if let index = voice.preparingFragmentIndex, let total = voice.preparingFragmentTotal, total > 1 {
                return "Warming up narration for part \(index) of \(total)…"
            }
            return "Warming up narration…"
        }
        if voice.isSpeaking {
            // `playingFragmentTotal > 1` excludes the single-segment case
            // (a short UI prompt, or a lone latest-fragment replay) —
            // same reasoning as the `isPreparing` branch above, and same
            // fallback to the chapter-wide span when there's nothing
            // more precise to show.
            if let index = voice.playingFragmentIndex, let total = voice.playingFragmentTotal, total > 1 {
                let live = "Part \(index) of \(total)"
                return voice.isPaused ? "Paused — \(live)" : "Narrating \(live)"
            }
            return voice.isPaused ? "Paused — \(position)" : "Narrating \(position)"
        }
        if storyIsFinished {
            return "The end — press play to listen again"
        }
        return position
    }

    private var playPauseIcon: String {
        if voice.isPlayingIntro { return voice.introIsPaused ? "play.fill" : "pause.fill" }
        if !voice.isSpeaking { return "play.fill" }
        return voice.isPaused ? "play.fill" : "pause.fill"
    }

    /// One of the four skip/step circles flanking the play/pause button —
    /// smaller for the outer "skip to beginning/end" pair, bigger for the
    /// inner "previous/next chapter" pair, so the two tiers of jump stay
    /// visually distinguishable at a glance, not just by icon shape.
    private func transportButton(_ systemImage: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle().fill(WPColor.carSurface).frame(width: size, height: size)
                .overlay(Image(systemName: systemImage).font(.system(size: size * 0.36)).foregroundStyle(WPColor.carCream))
        }
        .buttonStyle(.plain)
    }

    private var permissionWarning: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(WPColor.carAmber)
            Text("Microphone or speech access is off — voice commands won't work. Use Outline and the playback controls below instead.")
                .font(.wpSans(11))
                .foregroundStyle(WPColor.carInkSoft)
        }
        .padding(.horizontal, 22)
        .multilineTextAlignment(.leading)
    }
}

/// What the two buttons of the Welcome Back recap offer do (see `AudioModeNowPlayingView.recapOffer`).
struct RecapOfferActions {
    var onHear: () -> Void
    var onSkip: () -> Void
}
