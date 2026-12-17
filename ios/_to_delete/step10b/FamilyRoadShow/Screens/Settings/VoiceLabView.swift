import SwiftUI
import AVFoundation

/// TEST ONLY (`AppConfig.voiceLabEnabled`): listen to Kokoro voices and to blends of two voices with the app's own
/// engine. A blend takes every number of the style of voice A times (1 - mix) plus the style of voice B times mix.
/// Nothing here is used by the stories or the narration. See the "Voices by genre" section of the
/// "Family Road Show Podcast Feature Design" doc.
struct VoiceLabView: View {
    @StateObject private var lab = VoiceLabModel()

    @State private var text = "Thank you so much for having me on the show. It is a long story, really. It started on a rainy Tuesday, when I found an old map in my grandmother's attic, and nothing was the same after that."
    @State private var voiceA = "af_heart"
    @State private var voiceB = VoiceLabView.noVoice
    @State private var mix = 0.3

    private static let noVoice = "none"

    var body: some View {
        SettingsDetailScaffold(title: "Voice Lab") {
            Text("Listen to the same sentence in different voices. Blend two voices to make a new one: for example an American voice with 30% of a British, Spanish or Mandarin one. Test only.")
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            DetailCard {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Sample text")
                        .font(.wpSans(12, weight: .semibold))
                        .foregroundStyle(WPColor.inkSoft)
                    TextField("Text to speak", text: $text, axis: .vertical)
                        .font(.wpSerif(15))
                        .foregroundStyle(WPColor.ink)
                        .lineLimit(2...6)

                    Divider().overlay(WPColor.line)

                    HStack {
                        Text("Voice A")
                            .font(.wpSans(14, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Spacer()
                        Picker("Voice A", selection: $voiceA) {
                            ForEach(lab.voices, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    HStack {
                        Text("Blend with")
                            .font(.wpSans(14, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Spacer()
                        Picker("Blend with", selection: $voiceB) {
                            Text("Nothing (plain voice A)").tag(Self.noVoice)
                            ForEach(lab.voices, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    if voiceB != Self.noVoice {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Amount of the second voice: \(Int((mix * 100).rounded()))%")
                                .font(.wpSans(13))
                                .foregroundStyle(WPColor.inkSoft)
                            Slider(value: $mix, in: 0...1, step: 0.05)
                        }
                    }

                    HStack(spacing: 12) {
                        PrimaryPillButton(title: lab.busy ? "Working…" : "Play", systemImage: "play.fill") {
                            playCurrent()
                        }
                        .disabled(lab.busy)
                        Button { lab.stop() } label: {
                            Label("Stop", systemImage: "stop.fill")
                                .font(.wpSans(14, weight: .semibold))
                                .foregroundStyle(WPColor.ink)
                        }
                        .disabled(!lab.busy)
                    }
                }
                .padding(16)
            }

            Text(lab.status)
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Presets")
                        .font(.wpSans(15, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Spacer()
                    Button { playAll() } label: {
                        Label("Play all", systemImage: "play.circle")
                            .font(.wpSans(13, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                    }
                    .disabled(lab.busy)
                }
                DetailCard {
                    VStack(spacing: 0) {
                        ForEach(Array(presets.enumerated()), id: \.element.id) { index, preset in
                            if index > 0 { Divider().overlay(WPColor.line) }
                            Button { play(preset) } label: {
                                HStack {
                                    Text(preset.title)
                                        .font(.wpSans(13.5))
                                        .foregroundStyle(WPColor.ink)
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(WPColor.inkFaint)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(lab.busy)
                        }
                    }
                }
                Text(extraVoicesNote)
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { await lab.loadVoices() }
        .onDisappear { lab.stop() }
    }

    // MARK: Presets

    private struct LabPreset: Identifiable {
        let title: String
        let a: String
        let b: String?
        let mix: Double
        var id: String { title }
    }

    private var presets: [LabPreset] {
        let all: [LabPreset] = [
            LabPreset(title: "Heart (American woman), plain", a: "af_heart", b: nil, mix: 0),
            LabPreset(title: "Emma (British woman), plain", a: "bf_emma", b: nil, mix: 0),
            LabPreset(title: "Heart + Emma 30%", a: "af_heart", b: "bf_emma", mix: 0.3),
            LabPreset(title: "Heart + Emma 60%", a: "af_heart", b: "bf_emma", mix: 0.6),
            LabPreset(title: "Heart + Bella 50% (control: same accent, only a new voice)", a: "af_heart", b: "af_bella", mix: 0.5),
            LabPreset(title: "Michael (American man), plain", a: "am_michael", b: nil, mix: 0),
            LabPreset(title: "George (British man), plain", a: "bm_george", b: nil, mix: 0),
            LabPreset(title: "Michael + George 40%", a: "am_michael", b: "bm_george", mix: 0.4),
            LabPreset(title: "Xiaobei (Mandarin woman), plain", a: "zf_xiaobei", b: nil, mix: 0),
            LabPreset(title: "Heart + Xiaobei 25%", a: "af_heart", b: "zf_xiaobei", mix: 0.25),
            LabPreset(title: "Heart + Xiaobei 50%", a: "af_heart", b: "zf_xiaobei", mix: 0.5),
            LabPreset(title: "Yunxi (Mandarin man), plain", a: "zm_yunxi", b: nil, mix: 0),
            LabPreset(title: "Michael + Yunxi 25%", a: "am_michael", b: "zm_yunxi", mix: 0.25),
            LabPreset(title: "Dora (Spanish woman), plain", a: "ef_dora", b: nil, mix: 0),
            LabPreset(title: "Heart + Dora 25%", a: "af_heart", b: "ef_dora", mix: 0.25),
            LabPreset(title: "Heart + Dora 50%", a: "af_heart", b: "ef_dora", mix: 0.5),
            LabPreset(title: "Alex (Spanish man), plain", a: "em_alex", b: nil, mix: 0),
            LabPreset(title: "Michael + Alex 25%", a: "am_michael", b: "em_alex", mix: 0.25)
        ]
        return all.filter { preset in
            lab.voices.contains(preset.a) && (preset.b == nil || lab.voices.contains(preset.b ?? ""))
        }
    }

    private var extraVoicesNote: String {
        lab.voices.contains("zf_xiaobei") || lab.voices.contains("ef_dora")
            ? "Extra voices found (voices_extra.safetensors)."
            : "No Spanish or Mandarin voices in this build yet. To add them, run other/voice_lab_add_voices.py and rebuild."
    }

    // MARK: Actions

    private func playCurrent() {
        let b: String? = voiceB == Self.noVoice ? nil : voiceB
        let amount = Float(mix)
        let sample = text
        let a = voiceA
        Task { await lab.play(text: sample, a: a, b: b, mix: amount) }
    }

    private func play(_ preset: LabPreset) {
        voiceA = preset.a
        voiceB = preset.b ?? Self.noVoice
        if preset.b != nil { mix = preset.mix }
        let sample = text
        Task { await lab.play(text: sample, a: preset.a, b: preset.b, mix: Float(preset.mix)) }
    }

    private func playAll() {
        let list = presets
        let sample = text
        Task {
            lab.resetStop()
            for preset in list {
                if lab.stopRequested { break }
                await lab.play(text: sample, a: preset.a, b: preset.b, mix: Float(preset.mix))
            }
        }
    }
}

// MARK: - Model

@MainActor
final class VoiceLabModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var voices: [String] = []
    @Published var status = "Loading voices…"
    @Published var busy = false
    private(set) var stopRequested = false

    private var engine: KokoroCoreMLNarrationEngine?
    private var player: AVAudioPlayer?
    private var finish: CheckedContinuation<Void, Never>?

    private func labEngine() -> KokoroCoreMLNarrationEngine {
        if let engine { return engine }
        let made = KokoroCoreMLNarrationEngine()
        engine = made
        return made
    }

    func loadVoices() async {
        do {
            voices = try await labEngine().labVoiceNames()
            status = "\(voices.count) voices ready. Pick a preset or choose your own."
        } catch {
            status = "Could not load the voices: \(error.localizedDescription)"
        }
    }

    func resetStop() { stopRequested = false }

    /// Renders, plays and waits until the sample has finished (or Stop was pressed).
    func play(text: String, a: String, b: String?, mix: Float) async {
        guard !busy else { return }
        busy = true
        stopRequested = false
        defer { busy = false }
        let label = b == nil ? a : "\(a) + \(b ?? "") at \(Int((mix * 100).rounded()))%"
        status = "Rendering \(label)…"
        do {
            let result = try await labEngine().renderLabSample(text: text, voiceA: a, voiceB: b, mixB: mix, speed: 1.0)
            defer { try? FileManager.default.removeItem(at: result.url) }
            if stopRequested { status = "Stopped."; return }
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default)
            try? session.setActive(true)
            let audioPlayer = try AVAudioPlayer(contentsOf: result.url)
            audioPlayer.delegate = self
            player = audioPlayer
            status = "Playing \(label) (rendered in \(String(format: "%.1f", result.seconds)) s)"
            audioPlayer.play()
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                finish = continuation
            }
            player = nil
            status = "Done: \(label)"
        } catch {
            status = "Failed (\(label)): \(error.localizedDescription)"
        }
    }

    func stop() {
        stopRequested = true
        player?.stop()
        finishPlayback()
    }

    private func finishPlayback() {
        let continuation = finish
        finish = nil
        continuation?.resume()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.finishPlayback() }
    }
}
