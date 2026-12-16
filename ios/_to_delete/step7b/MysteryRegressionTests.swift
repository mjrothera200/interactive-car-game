import XCTest
import UIKit
@testable import FamilyRoadShow

// MARK: - Mode 2 regression test: ten Mystery stories written by the on-device model
//
// Phase 2 of the Mode 2 validation. Run it ON A DEVICE (the model needs the phone's GPU; it does not
// run on the simulator): pick the `FamilyRoadShowLocalTests` scheme, choose your iPhone as the
// destination, open the Test Navigator and click the diamond next to `testTenMysteries` (or press
// Cmd+U with that scheme). Keep the phone unlocked and plugged in; ten stories take about 20 to 30
// minutes. `testOneMystery` is the same for a single story (a quick smoke test), and
// `testOneMysteryCodeOnly` writes one story with no model at all (the floor).
//
// What it does: for each of ten scenarios (different settings, tones, hero names, and a different
// path through the reader's three choices) it creates a Mystery session exactly as the app does,
// writes the opening and the four following parts through `TemplateStoryTextGenerationService`
// (the real pipeline: places, roles, setting palette, hero gender, the slots, the common-sense
// checks), choosing a chip at each choice, and records a COMPACT report. It does not touch the
// app's story library.
//
// Output (all three, so one is always at hand):
//  1. The Xcode console: each finished story's report is printed between
//     `=== REGRESSION STORY n OF 10 BEGIN ===` and `=== ... END ===`, and the whole report again
//     between `=== REGRESSION REPORT BEGIN ===` and `=== REGRESSION REPORT END ===` at the end.
//     Select the console text, copy, and paste it into the chat.
//  2. A file in the app's Documents folder: `mystery-regression-<timestamp>.txt` (Files app >
//     On My iPhone > Family Road Show, or Xcode > Window > Devices and Simulators > the app > Download
//     Container).
//  3. An attachment on the test result (Report Navigator > the test > Attachments).
//
// The report is plain text. For each story: the scenario, the case (cast, genders, clues, places,
// the model's setting details), then per part the slot summary (M1 = the model wrote it on try 1,
// S = stock text), why any slot fell to stock, the text with the model's words in « » and stock
// text in ‹ ›, the audit flags and the common-sense check. After the last story a table compares
// the ten.

@MainActor
final class MysteryRegressionTests: XCTestCase {

    struct Scenario {
        let hero: String
        let setting: String
        let tone: StoryTone
        /// The branch (0...2) taken at parts 2, 3, 4 and 5.
        let branches: [Int]
    }

    /// Ten stories: five settings that suit a mystery and five that stretch it; all four of the
    /// tones the app offers first; heroes on the name list (the list decides the gender) and not on
    /// it (the model is asked); all three branches at every choice.
    static let scenarios: [Scenario] = [
        Scenario(hero: "Kevin, a retired newspaper reporter",      setting: "Chicago, in the 1950's",                                         tone: .epic,         branches: [0, 0, 0, 0]),
        Scenario(hero: "Amelia, a young lighthouse keeper",        setting: "A Lighthouse on a Rocky Coast, in 1890",                         tone: .suspenseful,  branches: [1, 1, 1, 1]),
        Scenario(hero: "Marcus, a visiting botanist",              setting: "An Old English Country Manor, in the 1920's",                    tone: .dark,         branches: [2, 2, 2, 2]),
        Scenario(hero: "Elena, a spice trader",                    setting: "A Bustling Moroccan Market, in the 1300's",                      tone: .humorous,     branches: [0, 1, 2, 0]),
        Scenario(hero: "Johnny, a farmer's son",                   setting: "A Small Farming Village, in Medieval Times, with a stone bridge", tone: .cozy,        branches: [1, 2, 0, 1]),
        Scenario(hero: "Maya, a riverboat pilot",                  setting: "A Riverboat on the Mississippi, in 1870",                        tone: .epic,         branches: [2, 0, 1, 2]),
        Scenario(hero: "Zephyr, a retired ski champion",           setting: "A Mountain Ski Lodge, in the Present Day",                       tone: .suspenseful,  branches: [0, 2, 1, 0]),
        Scenario(hero: "Priya, a girl who sells postcards",        setting: "A Seaside Town, in Victorian Times",                             tone: .heartwarming, branches: [1, 0, 2, 1]),
        Scenario(hero: "Theo, a schoolteacher",                    setting: "An Old Railway Station, in 1938",                                tone: .dark,         branches: [2, 1, 0, 2]),
        Scenario(hero: "Ingrid, a university librarian",           setting: "A University Library on a Space Station, in the Year 2150",      tone: .wistful,      branches: [0, 0, 2, 1])
    ]

    override func setUp() async throws {
        continueAfterFailure = true
        executionTimeAllowance = 7200   // two hours: the default would stop a long run
        UIApplication.shared.isIdleTimerDisabled = true   // do not let the phone lock mid-run
    }

    override func tearDown() async throws {
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func testTenMysteries() async throws {
        try await runScenarios(Self.scenarios, elaboration: .full, label: "ten")
    }

    func testOneMystery() async throws {
        try await runScenarios([Self.scenarios[0]], elaboration: .full, label: "one")
    }

    func testOneMysteryCodeOnly() async throws {
        try await runScenarios([Self.scenarios[0]], elaboration: .off, label: "code-only")
    }

    // MARK: Running

    private func runScenarios(_ scenarios: [Scenario], elaboration: AppConfig.LocalTemplateElaboration, label: String) async throws {
        let savedElaboration = AppConfig.localTemplateElaboration
        let savedRun = AppConfig.logTemplateRun
        let savedPrompts = AppConfig.logTemplatePrompts
        defer {
            AppConfig.localTemplateElaboration = savedElaboration
            AppConfig.logTemplateRun = savedRun
            AppConfig.logTemplatePrompts = savedPrompts
            TemplateRegressionRecorder.shared.stop()
        }
        AppConfig.localTemplateElaboration = elaboration
        // The recorder collects the compact report; the long console log would bury it.
        AppConfig.logTemplateRun = false
        AppConfig.logTemplatePrompts = false

        XCTAssertTrue(TemplateLibrary.shared.isUsable, "The template files did not load.")
        let service = TemplateStoryTextGenerationService(fallback: MLXStoryTextGenerationService())
        let recorder = TemplateRegressionRecorder.shared
        recorder.start()

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let stamp = formatter.string(from: Date())
        let runStarted = Date()
        // One folder per run, named like the earlier regression runs: <date and time>_<kind>.
        let folder = ResultsFolder.make(name: "\(stamp)_mystery-\(label)")
        print("REGRESSION RESULTS FOLDER: \(folder?.url.path ?? "(none could be created)") (\(folder?.inRepo == true ? "in the repo's other/regression-results" : "on the device; see other/pull-regression-results.sh"))")

        var report: [String] = []
        report.append("MYSTERY REGRESSION (\(label)) | started \(stamp) | elaboration \(elaboration.rawValue) | setting palette \(AppConfig.localTemplateSettingPalette) | hero gender from model \(AppConfig.localTemplateHeroGenderFromModel) | template set \(AppConfig.localTemplateSet) | model \(service.modelName)")
        var table: [String] = ["#  hero      setting                              tone          choices  seconds  words  model%  stock-slots  sanity-errors  sanity-warnings  repairs  failed"]

        for (index, scenario) in scenarios.enumerated() {
            let number = index + 1
            let storyStarted = Date()
            var block: [String] = []
            block.append("=== REGRESSION STORY \(number) OF \(scenarios.count) BEGIN ===")
            block.append("SCENARIO hero \(scenario.hero) | setting \"\(scenario.setting)\" | tone \(scenario.tone.rawValue) | choices at parts 2-5: \(scenario.branches.map { String($0 + 1) }.joined(separator: ", "))")

            var failure: String?
            let setup = StorySetupContext(theme: .mystery, tone: scenario.tone, heroName: scenario.hero, setting: scenario.setting)
            let session = StoryGenerationSession(setup: setup, storyName: "Regression \(number)")
            do {
                var fragment = try await service.generateOpening(session: session)
                session.fragmentsWrittenSoFar = 1
                for part in 2...4 {
                    let idea = Self.chip(fragment.suggestions, branch: scenario.branches[part - 2])
                    fragment = try await service.generateContinuation(session: session, idea: idea)
                    session.fragmentsWrittenSoFar = part
                }
                let ending = Self.chip(fragment.suggestions, branch: scenario.branches[3])
                _ = try await service.generateEnding(session: session, idea: ending)
            } catch {
                failure = "\(error.localizedDescription)"
                XCTFail("Story \(number) (\(HeroInput(scenario.hero).name)) failed: \(error)")
            }

            let recorded = recorder.takeStory()
            for note in recorded.notes { block.append("NOTE \(note)") }
            for part in recorded.parts { block.append(part) }
            if let failure { block.append("FAILED: \(failure)") }
            let seconds = Date().timeIntervalSince(storyStarted)
            block.append("STORY TIME \(String(format: "%.0f", seconds)) s")
            block.append("=== REGRESSION STORY \(number) OF \(scenarios.count) END ===")

            let text = block.joined(separator: "\n")
            print(text)   // printed as each story finishes, so a stopped run still leaves what was done
            report.append(text)
            table.append(Self.tableRow(number: number, scenario: scenario, parts: recorded.parts, seconds: seconds, failed: failure != nil))
            let storyName = "story-" + String(format: "%02d", number) + "-" + HeroInput(scenario.hero).name
            folder?.write(text, to: storyName + ".txt")
            folder?.write(report.joined(separator: "\n\n"), to: "report.txt")   // rewritten after every story
            attach(text, name: storyName)
        }

        report.append("COMPARISON\n" + table.joined(separator: "\n"))
        report.append("RUN TIME \(String(format: "%.0f", Date().timeIntervalSince(runStarted))) s")
        let full = report.joined(separator: "\n\n")
        folder?.write(full, to: "report.txt")
        folder?.write(table.joined(separator: "\n") + "\nRUN TIME \(String(format: "%.0f", Date().timeIntervalSince(runStarted))) s", to: "comparison.txt")
        attach(full, name: "regression-report-\(label)")
        print("=== REGRESSION REPORT BEGIN ===\n\(full)\n=== REGRESSION REPORT END ===")
        if let folder {
            print("REGRESSION RESULTS SAVED: \(folder.url.path)" + (folder.inRepo ? "" : "\nOn the device only: run other/pull-regression-results.sh to copy the folder into other/regression-results."))
        }
    }

    // MARK: Helpers

    /// The chip at `branch` (the nearest one if the list is shorter), or an empty string (a random branch).
    private static func chip(_ suggestions: [String], branch: Int) -> String {
        guard !suggestions.isEmpty else { return "" }
        return suggestions[min(branch, suggestions.count - 1)]
    }

    /// One line of the comparison table, worked out from the part reports.
    private static func tableRow(number: Int, scenario: Scenario, parts: [String], seconds: Double, failed: Bool) -> String {
        let joined = parts.joined(separator: "\n")
        func total(_ pattern: String) -> Int {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
            let ns = joined as NSString
            return regex.matches(in: joined, range: NSRange(location: 0, length: ns.length)).reduce(0) { sum, match in
                sum + (Int(ns.substring(with: match.range(at: 1))) ?? 0)
            }
        }
        let words = total(#"words (\d+) in \d+ paragraph"#)
        let modelWords = total(#"model words (\d+) \("#)
        let stockSlots = joined.components(separatedBy: "\n").filter { $0.hasPrefix("  [") && $0.contains("] STOCK:") }.count
        let errors = joined.components(separatedBy: "\n").filter { $0.hasPrefix("  ERROR") }.count
        let warnings = joined.components(separatedBy: "\n").filter { $0.hasPrefix("  warning:") }.count
        let repairs = joined.components(separatedBy: "\n").filter { $0.hasPrefix("  repaired:") }.count
        let share = words > 0 ? Int((Double(modelWords) / Double(words) * 100).rounded()) : 0
        func pad(_ text: String, _ width: Int) -> String { text.padding(toLength: width, withPad: " ", startingAt: 0) }
        return [
            pad(String(number), 3), pad(HeroInput(scenario.hero).name, 9), pad(scenario.setting, 36), pad(scenario.tone.rawValue, 13),
            pad(scenario.branches.map { String($0 + 1) }.joined(), 8), pad(String(Int(seconds)), 8), pad(String(words), 6),
            pad("\(share)%", 7), pad(String(stockSlots), 12), pad(String(errors), 14), pad(String(warnings), 16), pad(String(repairs), 8), failed ? "FAILED" : "no"
        ].joined(separator: " ")
    }

    /// A folder for one run's files. Inside the repo's `other/regression-results/` when the test can
    /// write there (a simulator or a Mac, where the path from `#filePath` exists); otherwise in the
    /// app's own Documents folder on the device (`regression-results/<name>/`), from where
    /// `other/pull-regression-results.sh` copies it to the Mac.
    private struct ResultsFolder {
        let url: URL
        let inRepo: Bool

        static func make(name: String, callerFilePath: String = #filePath) -> ResultsFolder? {
            var repoRoot = URL(fileURLWithPath: callerFilePath)
            for _ in 0..<3 { repoRoot.deleteLastPathComponent() }   // the file, FamilyRoadShowLocalTests/, ios/
            let inRepo = repoRoot
                .appendingPathComponent("other")
                .appendingPathComponent("regression-results")
                .appendingPathComponent(name)
            if (try? FileManager.default.createDirectory(at: inRepo, withIntermediateDirectories: true)) != nil,
               FileManager.default.isWritableFile(atPath: inRepo.path) {
                return ResultsFolder(url: inRepo, inRepo: true)
            }
            guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
            let onDevice = documents.appendingPathComponent("regression-results").appendingPathComponent(name)
            guard (try? FileManager.default.createDirectory(at: onDevice, withIntermediateDirectories: true)) != nil else { return nil }
            return ResultsFolder(url: onDevice, inRepo: false)
        }

        func write(_ text: String, to fileName: String) {
            try? text.write(to: url.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
        }
    }

    private func attach(_ text: String, name: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
