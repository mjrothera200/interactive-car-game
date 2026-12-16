import XCTest
import AVFoundation
import UIKit
@testable import FamilyRoadShow

// MARK: - A/B check of the narration generator: does the CPU audio match the GPU audio on real speech?
//
// A DIAGNOSTIC, run by hand on a real iPhone (the `FamilyRoadShowLocalTests` scheme, destination = the phone; keep the phone
// unlocked with the screen on, because the app only renders while it is active). Skipped in the Simulator. Context:
// other/narration-speed-investigation-v1.md. `GPUDiagnosticsTests.test9` compared the two with random input and found the
// CPU audio 8% of the signal's RMS away from the GPU audio, which cannot say whether speech sounds right. This test runs
// ONE real passage through the app's real narration path (`KokoroCoreMLNarrationEngine.renderLabSample`: the app's own
// phonemizer, chunking, duration model, F0, decoder and voice, no shaping or caching) three ways:
//
//   A  flexible generator on the GPU   (what 1.2 does today)
//   B  fixed-length generators on the CPU only   (the candidate)
//   C  fixed-length generators on the GPU   (to tell a CPU-versus-GPU difference from a package difference)
//
// It renders A and B twice (the first render includes loading the pipeline, so the second is the timing to read), C once,
// then prints for each pair: the signal-to-difference ratio in dB, the correlation, the largest sample difference, and
// the worst half-second window. The A-against-A and B-against-B pairs are the noise floor: how much the same setup differs
// from itself. The audio of A, B and C is attached to the test result (Report navigator > this test > Attachments) so it
// can be played and compared by ear.
//
// Rule of thumb for the ratio (mine, not a standard): above 35 dB the two are effectively the same; 25 to 35 dB very close;
// 15 to 25 dB small differences that a careful listener might hear; below 15 dB audibly different. The ear decides.
//
// The test changes `AppConfig.preferFixedLengthGenerators`, `fixedGeneratorsOnCPU` and `fixedGeneratorsMinimumOSMajor` (to 0, so the fixed-length
// generators run on any iOS) while it runs and puts them back. Run it on a phone with an earlier iOS to time the GPU against the CPU there.

@MainActor
final class GeneratorABTests: XCTestCase {

    private var lines: [String] = []

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    private static let sampleRate = 24_000.0

    private let passage = """
    The old lighthouse keeper climbed the spiral stairs one last time. "Storm's coming," she whispered, watching the grey \
    clouds roll across the harbor. Below, the waves crashed against the rocks, and somewhere far out at sea, a bell began \
    to ring. Was it a ship in trouble, or only the wind playing tricks? She lit the great lamp and waited.
    """

    override func setUpWithError() throws {
        #if targetEnvironment(simulator)
        throw XCTSkip("The generator A/B test needs a real iPhone.")
        #else
        lines = []
        #endif
    }

    override func tearDownWithError() throws {
        guard !lines.isEmpty else { return }
        let attachment = XCTAttachment(string: lines.joined(separator: "\n"))
        attachment.name = "Generator A/B log"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func log(_ text: String) {
        let line = "[FamilyRoadShow/GeneratorAB] \(Self.clock.string(from: Date())) \(text)"
        print(line)
        lines.append(line)
    }

    private func f(_ value: Double, _ digits: Int = 2) -> String {
        String(format: "%.\(digits)f", value)
    }

    private struct Render {
        let samples: [Float]
        let url: URL
        let wallSeconds: Double
        var audioSeconds: Double { Double(samples.count) / GeneratorABTests.sampleRate }
    }

    private func readSamples(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)) else {
            return []
        }
        try file.read(into: buffer)
        guard let channel = buffer.floatChannelData?[0] else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }

    private func render(_ engine: KokoroCoreMLNarrationEngine, label: String) async throws -> Render {
        let result = try await engine.renderLabSample(text: passage, voiceA: "af_heart", voiceB: nil, mixB: 0, speed: 1.0)
        let samples = try readSamples(result.url)
        let item = Render(samples: samples, url: result.url, wallSeconds: result.seconds)
        log("\(label): \(f(item.audioSeconds, 1)) s of audio rendered in \(f(item.wallSeconds, 1)) s (\(f(item.audioSeconds > 0 ? item.wallSeconds / item.audioSeconds : 0)) s per audio s); thermal \(AudioTimingDiagnostics.thermalName(ProcessInfo.processInfo.thermalState))")
        return item
    }

    private func compare(_ label: String, _ x: Render, _ y: Render) {
        let count = min(x.samples.count, y.samples.count)
        guard count > 0 else {
            log("COMPARE \(label): no audio to compare")
            return
        }
        var energyX = 0.0, energyY = 0.0, cross = 0.0, energyDiff = 0.0, maxDiff = 0.0
        for index in 0..<count {
            let a = Double(x.samples[index]), b = Double(y.samples[index])
            energyX += a * a
            energyY += b * b
            cross += a * b
            let d = a - b
            energyDiff += d * d
            maxDiff = max(maxDiff, abs(d))
        }
        let ratio = 10 * log10(energyX / max(energyDiff, 1e-20))
        let correlation = cross / max((energyX * energyY).squareRoot(), 1e-20)
        let window = 12_000 // half a second
        var worstStart = 0.0
        var worstRatio = Double.infinity
        var start = 0
        while start + window <= count {
            var windowEnergy = 0.0, windowDiff = 0.0
            for index in start..<(start + window) {
                let a = Double(x.samples[index])
                windowEnergy += a * a
                let d = a - Double(y.samples[index])
                windowDiff += d * d
            }
            if (windowEnergy / Double(window)).squareRoot() > 0.001 { // skip silence
                let windowRatio = 10 * log10(windowEnergy / max(windowDiff, 1e-20))
                if windowRatio < worstRatio {
                    worstRatio = windowRatio
                    worstStart = Double(start) / Self.sampleRate
                }
            }
            start += window
        }
        let lengthNote = x.samples.count == y.samples.count ? "" : "; LENGTHS DIFFER (\(x.samples.count) against \(y.samples.count) samples, compared the first \(count))"
        log("COMPARE \(label): signal-to-difference \(f(ratio, 1)) dB, correlation \(f(correlation, 5)), largest sample difference \(f(maxDiff, 4)), worst half second \(worstRatio.isFinite ? "\(f(worstRatio, 1)) dB at \(f(worstStart, 1)) s" : "none")\(lengthNote)")
    }

    private func attach(_ item: Render, name: String) {
        let attachment = XCTAttachment(contentsOfFile: item.url)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: Playback through the phone's speaker, so the two can be compared by ear without opening attachments.

    private static let playAudio = true

    private func play(_ item: Render, label: String, from start: TimeInterval = 0, length: TimeInterval? = nil) async throws {
        let player = try AVAudioPlayer(contentsOf: item.url)
        player.currentTime = start
        player.prepareToPlay()
        let duration = min(length ?? player.duration, max(player.duration - start, 0))
        log("PLAYING \(label)\(length == nil ? "" : " (from \(f(start, 1)) s for \(f(duration, 1)) s)")")
        player.play()
        try await Task.sleep(nanoseconds: UInt64((duration + 0.2) * 1_000_000_000))
        player.stop()
        try await Task.sleep(nanoseconds: 1_500_000_000)
    }

    private func playForListening(a: Render, b: Render, c: Render) async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        log("LISTENING PART 1 of 3: the whole passage, A then B. Turn the volume up.")
        try await play(a, label: "A (flexible generator, GPU: what 1.2 does today)")
        try await play(b, label: "B (fixed generators, CPU: the candidate)")

        log("LISTENING PART 2 of 3: the stretch around 3.5 s, where the numbers differed most. A, B, A, B.")
        for _ in 0..<2 {
            try await play(a, label: "A excerpt", from: 2.0, length: 3.0)
            try await play(b, label: "B excerpt", from: 2.0, length: 3.0)
        }

        log("LISTENING PART 3 of 3: the whole passage on the fixed generators on the GPU (C), for reference.")
        try await play(c, label: "C (fixed generators, GPU)")
        log("playback finished.")
    }

    func test_RealPassage_FlexibleGPUVersusFixedCPU() async throws {
        log("run conditions: \(AudioTimingDiagnostics.environmentLine())")
        let savedPrefer = AppConfig.preferFixedLengthGenerators
        let savedCPU = AppConfig.fixedGeneratorsOnCPU
        let savedMinimumOS = AppConfig.fixedGeneratorsMinimumOSMajor
        defer {
            AppConfig.preferFixedLengthGenerators = savedPrefer
            AppConfig.fixedGeneratorsOnCPU = savedCPU
            AppConfig.fixedGeneratorsMinimumOSMajor = savedMinimumOS
        }
        // The app uses the fixed-length generators only from iOS `fixedGeneratorsMinimumOSMajor`; this test must be able to
        // run them on any iOS (to time an earlier iOS), so it lifts that limit while it runs.
        AppConfig.fixedGeneratorsMinimumOSMajor = 0

        // A: the flexible generator on the GPU, as in 1.2.
        AppConfig.preferFixedLengthGenerators = false
        let engineA = KokoroCoreMLNarrationEngine()
        log("A: flexible generator, GPU. First render includes loading the pipeline.")
        let a1 = try await render(engineA, label: "A first render")
        let a2 = try await render(engineA, label: "A second render")

        // B: the fixed-length generators on the CPU only.
        AppConfig.preferFixedLengthGenerators = true
        AppConfig.fixedGeneratorsOnCPU = true
        let engineB = KokoroCoreMLNarrationEngine()
        log("B: fixed-length generators, CPU only.")
        let b1 = try await render(engineB, label: "B first render")
        let b2 = try await render(engineB, label: "B second render")

        // C: the fixed-length generators on the GPU.
        AppConfig.preferFixedLengthGenerators = true
        AppConfig.fixedGeneratorsOnCPU = false
        let engineC = KokoroCoreMLNarrationEngine()
        log("C: fixed-length generators, GPU.")
        let c1 = try await render(engineC, label: "C first render")

        log("noise floor (the same setup against itself):")
        compare("A against A (flexible GPU, repeat)", a1, a2)
        compare("B against B (fixed CPU, repeat)", b1, b2)
        log("the question (A is what 1.2 does today, B is the candidate):")
        compare("A against B (flexible GPU against fixed CPU)", a2, b2)
        log("to see where a difference comes from:")
        compare("C against B (fixed GPU against fixed CPU: compute unit only)", c1, b2)
        compare("A against C (flexible GPU against fixed GPU: package only)", a2, c1)

        attach(a2, name: "A flexible generator GPU")
        attach(b2, name: "B fixed generators CPU")
        attach(c1, name: "C fixed generators GPU")
        log("audio of A, B and C attached to this test result.")

        if Self.playAudio {
            try await playForListening(a: a2, b: b2, c: c1)
        }

        XCTAssertFalse(a2.samples.isEmpty)
        XCTAssertFalse(b2.samples.isEmpty)
        XCTAssertFalse(c1.samples.isEmpty)
    }
}
