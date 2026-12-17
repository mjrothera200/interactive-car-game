import SwiftUI

struct AudioModeYourTurnView: View {
    var storyID: RoadGame.ID
    var chapterIndex: Int
    @ObservedObject var voice: VoiceController
    /// The (up to) three options to choose between on this turn -- the same for a Mini, Short or Long story.
    var options: [String]
    /// True when the options are ways to end the story.
    var optionsAreEndings: Bool
    /// True while ending options are being fetched.
    var isLoadingOptions: Bool
    /// True while the next part is being written after an option was chosen.
    var isGenerating: Bool
    var onBack: () -> Void
    var onPause: () -> Void
    /// Starts a fresh listening session — the mic button's fallback for
    /// whenever nothing is actively listening (arriving here mid-narration
    /// via "Stop & Ask"/fast-forward, recovering after a silent timeout,
    /// or just wanting to try again), rather than only working while a
    /// listen session that started elsewhere happens to already be live.
    var onManualStart: () -> Void
    /// The reader tapped option 1, 2 or 3 (the on-screen backup to saying it).
    var onChooseOption: (Int) -> Void
    /// The reader tapped "Listen to the options again".
    var onRepeatOptions: () -> Void

    @EnvironmentObject private var appState: AppState

    private var story: RoadGame? { appState.story(with: storyID) }

    private var headingText: String {
        isGenerating ? "Stand by" : (optionsAreEndings ? "How should it end?" : "What happens next?")
    }

    var body: some View {
        ZStack {
            RadialGradient(colors: [WPColor.carSurface, WPColor.carBg], center: .top, startRadius: 10, endRadius: 500)
                .ignoresSafeArea()

            if story != nil {
                VStack(spacing: 0) {
                    // One compact top bar (back button, heading, chapter) so the options and the commands below
                    // get the room. There is no cover art on this screen.
                    ZStack {
                        VStack(spacing: 2) {
                            Text(headingText)
                                .font(.wpSerifItalic(26, weight: .semibold))
                                .foregroundStyle(WPColor.carCream)
                                .multilineTextAlignment(.center)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("Audio Only Mode · Chapter \(chapterIndex + 1)")
                                .font(.wpSans(10.5, weight: .bold))
                                .tracking(1)
                                .textCase(.uppercase)
                                .foregroundStyle(WPColor.carAmber)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .padding(.horizontal, 44)

                        HStack {
                            Button(action: onBack) {
                                Image(systemName: "chevron.left")
                                    .foregroundStyle(WPColor.carCream)
                                    .frame(width: 44, height: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            Spacer()
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 2)
                    .padding(.bottom, 6)

                    if isGenerating {
                        generatingPanel
                    } else {
                        // The options, mic and status scroll if they have to; the commands and the pause link
                        // below are pinned to the bottom so they are always on screen.
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 12) {
                                optionList

                                micButton

                                VStack(spacing: 6) {
                                    Text(statusText)
                                        .font(.wpSans(13.5))
                                        .foregroundStyle(WPColor.carInkSoft)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 12)
                                    if voice.isListening && !voice.liveTranscript.isEmpty {
                                        Text("“\(voice.liveTranscript)”")
                                            .font(.wpSerifItalic(14))
                                            .foregroundStyle(WPColor.carCream)
                                            .multilineTextAlignment(.center)
                                            .padding(.horizontal, 20)
                                    }
                                }

                                if voice.permissionDenied {
                                    Text("Voice input is off (microphone or speech recognition permission was denied). Use the Outline and the app's on-screen controls instead.")
                                        .font(.wpSans(11.5))
                                        .foregroundStyle(WPColor.carAmber.opacity(0.9))
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 24)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.top, 6)
                            .padding(.bottom, 12)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        VStack(spacing: 8) {
                            commandList

                            Button(action: onPause) {
                                Text("Pause it Here and Come Back Later")
                                    .font(.wpSans(12.5, weight: .semibold))
                                    .foregroundStyle(WPColor.carInkFaint)
                                    .underline()
                                    .frame(minHeight: 32)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 6)
                        .padding(.bottom, 8)
                    }
                }
            }
        }
    }

    /// Shown from the moment an option is chosen until the next part is ready: the reader hears
    /// "Stand by. Generating the next part of your story." and sees the same here.
    private var generatingPanel: some View {
        VStack(spacing: 16) {
            Spacer()
            ProgressView()
                .controlSize(.large)
                .tint(WPColor.carAmber)
            Text("Generating the next part of your story…")
                .font(.wpSans(15, weight: .semibold))
                .foregroundStyle(WPColor.carCream)
                .multilineTextAlignment(.center)
            Text("This can take a little while. You'll hear it as soon as it's ready.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.carInkSoft)
                .multilineTextAlignment(.center)
            Spacer()
            Button(action: onPause) {
                Text("Pause it Here and Come Back Later")
                    .font(.wpSans(12.5, weight: .semibold))
                    .foregroundStyle(WPColor.carInkFaint)
                    .underline()
            }
            .buttonStyle(.plain)
            .padding(.bottom, 28)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var micButton: some View {
        Button {
            if voice.isListening {
                voice.finishListeningNow()
            } else if !voice.isSpeaking {
                onManualStart()
            }
        } label: {
            ZStack {
                Circle().fill(WPColor.carAmberDeep.opacity(0.12)).frame(width: 88, height: 88)
                Circle().fill(WPColor.carAmberDeep.opacity(0.18)).frame(width: 72, height: 72)
                Circle().fill(WPColor.carAmberDeep).frame(width: 56, height: 56)
                    .overlay(Image(systemName: "mic.fill").font(.system(size: 20)).foregroundStyle(WPColor.carBgDeep))
                    .shadow(color: WPColor.carAmberDeep.opacity(0.6), radius: 12, y: 6)
                if voice.isListening {
                    ProgressView().tint(WPColor.carCream)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(voice.isSpeaking)
    }

    private var statusText: String {
        if voice.isPreparing { return "Standing by — warming up narration…" }
        if voice.isSpeaking { return "…" }
        if voice.isListening { return "Listening — say “Option 1”, “Option 2” or “Option 3”, or tap the mic when you're done" }
        return "Tap the mic and say which option you want, or say “Help”"
    }

    /// The options on screen: tap one instead of saying its number.
    private var optionList: some View {
        VStack(spacing: 8) {
            if isLoadingOptions {
                HStack(spacing: 8) {
                    ProgressView().tint(WPColor.carCream)
                    Text("Thinking of some endings…")
                        .font(.wpSans(12.5, weight: .semibold))
                        .foregroundStyle(WPColor.carInkSoft)
                }
            }
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                Button {
                    onChooseOption(index + 1)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Option \(index + 1)")
                            .font(.wpSans(11, weight: .bold))
                            .tracking(1)
                            .textCase(.uppercase)
                            .foregroundStyle(WPColor.carAmber)
                        Text(option)
                            .font(.wpSerif(15))
                            .foregroundStyle(WPColor.carCream)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(WPColor.carSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if !options.isEmpty {
                Button(action: onRepeatOptions) {
                    Label("Listen to the options again", systemImage: "arrow.counterclockwise")
                        .font(.wpSans(12.5, weight: .semibold))
                        .foregroundStyle(WPColor.carInkSoft)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// The commands listed on screen. "Recap" is listed only when the story has a recap to read.
    private var commandLines: [String] {
        var lines = [
            "“Listen to the Options Again” — hear the choices once more",
            "“Option 1”, “Option 2” or “Option 3” — pick one",
            "“Play It Again” — hear that once more",
            "“Play the Chapter Again from the Beginning”",
            "“Play the Whole Story from the Beginning”"
        ]
        if AppConfig.recapEnabled, appState.story(with: storyID)?.hasRecap == true {
            lines.append("“Recap” — hear the story so far")
        }
        lines.append("“End the Story” — when you're finished")
        return lines
    }

    private var commandList: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("YOU CAN ALSO SAY")
                .font(.wpSans(10, weight: .bold))
                .tracking(1)
                .foregroundStyle(WPColor.carInkFaint)
            ForEach(commandLines, id: \.self) { line in
                Text(line)
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.carInkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(WPColor.carSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
