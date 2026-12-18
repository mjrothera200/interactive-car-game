import SwiftUI

/// Audio Mode's game-show screen while the host collects a Silly Story's words by voice: whose turn it is, what the
/// host asked, what the microphone is hearing, the word countdown and the last word. Everything happens by voice; the
/// buttons are the backup ("Pick for me" uses the word's example; Quit leaves without saving).
struct AudioModeHostView: View {
    @ObservedObject var controller: AudioModeController
    @ObservedObject var voice: VoiceController
    @State private var confirmQuit = false

    var body: some View {
        ZStack {
            RadialGradient(colors: [WPColor.carSurface, WPColor.carBg], center: .top, startRadius: 10, endRadius: 520)
                .ignoresSafeArea()
            // The game's cover, faint behind everything (an overlay on a clear view, so a filled image never widens the layout).
            if let cover = controller.hostCoverName {
                Color.clear
                    .overlay {
                        Image(cover)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .opacity(0.3)
                    .ignoresSafeArea()
                LinearGradient(colors: [WPColor.carBg.opacity(0.35), WPColor.carBg.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            }
            VStack(spacing: 18) {
                HStack {
                    Button { confirmQuit = true } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(WPColor.carCream)
                    }
                    Spacer()
                    if controller.hostWordCount > 0, controller.hostWordNumber > 0 {
                        Text("Word \(controller.hostWordNumber) of \(controller.hostWordCount)")
                            .font(.wpSans(12.5, weight: .bold))
                            .foregroundStyle(WPColor.carInkSoft)
                    }
                }
                .padding(.top, 8)

                Spacer(minLength: 0)

                // The player on the left, the countdown on the right (as in text play).
                HStack(alignment: .center) {
                    if let player = controller.hostPlayer {
                        VStack(spacing: 6) {
                            PlayerAvatar(player: player, size: 84)
                            Text("\(player.displayName), you're up!")
                                .font(.wpSans(15, weight: .bold))
                                .foregroundStyle(WPColor.carAmber)
                        }
                    } else {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(WPColor.carAmber)
                    }
                    if let left = controller.hostSecondsLeft {
                        Spacer()
                        CountdownRing(secondsLeft: left, total: SillyStoryPlayView.wordTimerSeconds,
                                      textColor: WPColor.carCream, trackColor: WPColor.carInkFaint.opacity(0.4))
                    }
                }
                .padding(.horizontal, 12)

                Text(controller.hostAsk.isEmpty ? "Get ready for a Silly Story!" : controller.hostAsk)
                    .font(.wpSerif(26, weight: .bold))
                    .foregroundStyle(WPColor.carCream)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Group {
                    if voice.isListening {
                        Label(voice.liveTranscript.isEmpty ? "Listening…" : voice.liveTranscript, systemImage: "waveform")
                    } else if let last = controller.hostLastWord {
                        Label("Last word: \(last)", systemImage: "checkmark.circle.fill")
                    } else {
                        Text(" ")
                    }
                }
                .font(.wpSans(15, weight: .semibold))
                .foregroundStyle(WPColor.carInkSoft)
                .lineLimit(2)

                Spacer(minLength: 0)

                Button {
                    controller.pickWordForPlayer()
                } label: {
                    Label("Pick for me", systemImage: "wand.and.stars")
                        .font(.wpSans(15, weight: .bold))
                        .foregroundStyle(WPColor.carBgDeep)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(WPColor.carAmber, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(controller.hostWordNumber == 0)
                .opacity(controller.hostWordNumber == 0 ? 0.4 : 1)
                Text("Say your word out loud. You can also say \"skip\" or \"say that again\".")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.carInkFaint)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 16)
            }
            .padding(.horizontal, 24)
        }
        .confirmationDialog("Quit this game?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit Game", role: .destructive) { controller.exitAudioMode() }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("The words so far won't be saved.")
        }
    }
}
