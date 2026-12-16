import XCTest
import MLX
import MLXLMCommon
@testable import FamilyRoadShow

// MARK: - Simplest possible calls to the on-device Gemma 3 model (MLX)
//
// Two tests, one for each way the app talks to the model through `MLXModelProvider`:
//
//   testPrefillCall  -- `respond(continuing:to:instructions:...)`: the story so far is written INTO the
//                       start of the model's own reply, and the model carries on from there. This is what
//                       the app uses for every story piece after the opening.
//   testChatCall     -- `respond(to:instructions:history:generateParameters:)`: the ordinary chat call
//                       (system prompt + earlier turns + one new user message). This is what the app
//                       uses for the opening, the titles and the suggestions.
//
// How to use: every parameter is a plain `let` at the top of each test, with a short note on what it
// does. Change a value, run the one test, read the printed block. Nothing else in the app is touched.
//
// RUN IT ON A DEVICE (MLX does not run in the simulator): scheme `FamilyRoadShowLocalTests`, destination
// your iPhone, then click the diamond next to `testPrefillCall` or `testChatCall`. The first call of a
// run also loads the model from the app bundle, so it is timed separately (`warmUpFirst`).
//
// Output: the Xcode console, between `=== MLX CALL ... BEGIN ===` and `=== ... END ===`.
//
// If the build says "No such module 'MLX'" or "'MLXLMCommon'", add these two lines to the
// `FamilyRoadShowLocalTests` target's `dependencies:` in project.yml and run `xcodegen generate`:
//       - package: MLXSwift
//         product: MLX
//       - package: MLXSwiftLM
//         product: MLXLMCommon

@MainActor
final class MLXModelCallTests: XCTestCase {

    override func setUp() async throws {
        continueAfterFailure = true
        executionTimeAllowance = 900
        UIApplication.shared.isIdleTimerDisabled = true   // do not let the phone lock mid-run
        #if targetEnvironment(simulator)
        throw XCTSkip("MLX needs the phone's GPU; run this test on a device.")
        #endif
    }

    override func tearDown() async throws {
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: - Test 1: the prefill call

    func testPrefillCall() async throws {

        // ---- Sampling parameters (GenerateParameters) -------------------------------------------------
        // Starting values come from AppConfig (what the app uses); type a number instead to try another.
        let maxTokens = 200                    // hard cap on new tokens (the app uses 450 for a story piece)
        let temperature: Float = AppConfig.localStoryTemperature   // randomness; 0 = always the most likely token
        let topP: Float = AppConfig.localStoryTopP   // nucleus sampling: keep tokens making up this much probability
        let topK = AppConfig.localStoryTopK    // keep only the K most likely tokens; 0 = off
        let minP: Float = 0                    // drop tokens below this fraction of the best one; 0 = off
        let repetitionPenalty: Float? = AppConfig.localStoryRepetitionPenalty   // >1 discourages repeating recent tokens; nil = off
        let repetitionContextSize = AppConfig.localStoryRepetitionContextSize   // how many recent tokens the penalty looks at
        let prefillStepSize = 512              // how many prompt tokens are processed per step
        let seed: UInt64? = nil                // set a number for repeatable output; nil = different every run

        // ---- Prompt parts -----------------------------------------------------------------------------
        let instructions = """
            You are a storyteller writing a gentle story for all ages. Each message asks for the next piece of the story. \
            Your reply picks up exactly where the story so far ends: the story so far is already the beginning of your reply, \
            so you start with the next new sentence. Write ONLY the next piece: 2 or 3 short paragraphs, plain text only, \
            no headers, lists or markdown. Do not repeat anything from the story so far.
            """                                // the system prompt
        let instruction = "The reader's idea for the piece that follows: Mira follows the lantern light down the cellar stairs."
                                               // the user message
        let prefill = """
            It was a cool evening in an old house on a hill, and Mira had just arrived with her two friends. \
            An old caretaker had warned them not to stay after dark, but they had only laughed.
            """                                // the story so far, written as the start of the model's own reply

        // ---- Prefill-only controls --------------------------------------------------------------------
        let minNewTokens = 40                  // the model may not end its turn before this many new tokens (0 = off)
        let stopAfterSentences: Int? = 4       // stop once this many sentences are written; nil = off
        let stopAtBlankLine = false            // true = stop at the first blank line after some text

        // ---- This test run ----------------------------------------------------------------------------
        let warmUpFirst = true                 // true = make a 1-token call first, so model loading is timed on its own

        // =================================================================================================
        var parameters = GenerateParameters(maxTokens: maxTokens, temperature: temperature)
        parameters.topP = topP
        parameters.topK = topK
        parameters.minP = minP
        parameters.repetitionPenalty = repetitionPenalty
        parameters.repetitionContextSize = repetitionContextSize
        parameters.prefillStepSize = prefillStepSize
        parameters.seed = seed

        var loadSeconds: Double? = nil
        if warmUpFirst { loadSeconds = try await warmUp() }

        let started = Date()
        let reply = try await MLXModelProvider.shared.respond(
            continuing: prefill,
            to: instruction,
            instructions: instructions,
            generateParameters: parameters,
            minNewTokens: minNewTokens,
            stopAfterSentences: stopAfterSentences,
            stopAtBlankLine: stopAtBlankLine
        )
        let seconds = Date().timeIntervalSince(started)

        report(
            title: "PREFILL CALL",
            settings: [
                "maxTokens": "\(maxTokens)", "temperature": "\(temperature)", "topP": "\(topP)", "topK": "\(topK)", "minP": "\(minP)",
                "repetitionPenalty": "\(repetitionPenalty.map { "\($0)" } ?? "nil")", "repetitionContextSize": "\(repetitionContextSize)",
                "prefillStepSize": "\(prefillStepSize)", "seed": "\(seed.map { "\($0)" } ?? "nil")",
                "minNewTokens": "\(minNewTokens)", "stopAfterSentences": "\(stopAfterSentences.map { "\($0)" } ?? "nil")",
                "stopAtBlankLine": "\(stopAtBlankLine)", "warmUpFirst": "\(warmUpFirst)"
            ],
            systemPrompt: instructions, userMessage: instruction, prefill: prefill, history: [],
            reply: reply, seconds: seconds, loadSeconds: loadSeconds
        )
        XCTAssertFalse(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "the model wrote nothing after the prefill")
    }

    // MARK: - Test 2: the ordinary chat call

    func testChatCall() async throws {

        // ---- Sampling parameters (GenerateParameters) -------------------------------------------------
        // Starting values come from AppConfig (what the app uses); type a number instead to try another.
        let maxTokens = 200                    // hard cap on new tokens
        let temperature: Float = AppConfig.localStoryTemperature   // randomness; 0 = always the most likely token
        let topP: Float = AppConfig.localStoryTopP   // nucleus sampling: keep tokens making up this much probability
        let topK = AppConfig.localStoryTopK    // keep only the K most likely tokens; 0 = off
        let minP: Float = 0                    // drop tokens below this fraction of the best one; 0 = off
        let repetitionPenalty: Float? = AppConfig.localStoryRepetitionPenalty   // >1 discourages repeating recent tokens; nil = off
        let repetitionContextSize = AppConfig.localStoryRepetitionContextSize   // how many recent tokens the penalty looks at
        let prefillStepSize = 512              // how many prompt tokens are processed per step
        let seed: UInt64? = nil                // set a number for repeatable output; nil = different every run

        // ---- Prompt parts -----------------------------------------------------------------------------
        let instructions = """
            You are a storyteller writing a gentle story for all ages. Write only the next short piece of the story \
            (about 60 words), plain text only, no headers, lists or markdown. When you are completely done, write the line \
            "<<<END>>>" and stop.
            """                                // the system prompt (the model also stops at the "<<<END>>>" line)
        let history: [Chat.Message] = [         // earlier turns; use [] for none
            .user("Write the opening of a gentle ghost story set in an old lighthouse. The hero is Mira."),
            .assistant("Mira climbed the last of the spiral stairs with a lantern in her hand. At the top, the great lamp was dark, and the sea sighed far below.")
        ]
        let instruction = "The reader's idea for the piece that follows: Mira hears a bell ringing somewhere beneath her."
                                               // the new user message

        // ---- This test run ----------------------------------------------------------------------------
        let warmUpFirst = true                 // true = make a 1-token call first, so model loading is timed on its own

        // =================================================================================================
        var parameters = GenerateParameters(maxTokens: maxTokens, temperature: temperature)
        parameters.topP = topP
        parameters.topK = topK
        parameters.minP = minP
        parameters.repetitionPenalty = repetitionPenalty
        parameters.repetitionContextSize = repetitionContextSize
        parameters.prefillStepSize = prefillStepSize
        parameters.seed = seed

        var loadSeconds: Double? = nil
        if warmUpFirst { loadSeconds = try await warmUp() }

        let started = Date()
        let reply = try await MLXModelProvider.shared.respond(
            to: instruction,
            instructions: instructions,
            history: history,
            generateParameters: parameters
        )
        let seconds = Date().timeIntervalSince(started)

        report(
            title: "CHAT CALL",
            settings: [
                "maxTokens": "\(maxTokens)", "temperature": "\(temperature)", "topP": "\(topP)", "topK": "\(topK)", "minP": "\(minP)",
                "repetitionPenalty": "\(repetitionPenalty.map { "\($0)" } ?? "nil")", "repetitionContextSize": "\(repetitionContextSize)",
                "prefillStepSize": "\(prefillStepSize)", "seed": "\(seed.map { "\($0)" } ?? "nil")", "warmUpFirst": "\(warmUpFirst)"
            ],
            systemPrompt: instructions, userMessage: instruction, prefill: nil,
            history: history.map { "\($0)" },
            reply: reply, seconds: seconds, loadSeconds: loadSeconds
        )
        XCTAssertFalse(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "the model wrote nothing")
    }

    
    
    // MARK: World Building Example

    func testWorldBuildingLong() async throws {

        let genre = "Mystery"
        let hero = "Jack"
        let occupation = "a Detective"
        let location = "Chicago"
        let timeframe = "1930's"
        let attributes = "atmosphere, society, and how people viewed crime and punishment"
        
        // ---- Sampling parameters (GenerateParameters) -------------------------------------------------
        // Starting values come from AppConfig (what the app uses); type a number instead to try another.
        // NOTE:  Increase Max Tokens to account for longer response
        let maxTokens = AppConfig.localWorldMaxTokens   // hard cap on new tokens (the app uses 450 for a story piece)
        let temperature: Float = AppConfig.localWorldTemperature   // randomness; 0 = always the most likely token
        let topP: Float = AppConfig.localWorldTopP   // nucleus sampling: keep tokens making up this much probability
        let topK = AppConfig.localWorldTopK    // keep only the K most likely tokens; 0 = off
        let minP: Float = 0                    // drop tokens below this fraction of the best one; 0 = off
        let repetitionPenalty: Float? = AppConfig.localWorldRepetitionPenalty   // >1 discourages repeating recent tokens; nil = off
        let repetitionContextSize = AppConfig.localWorldRepetitionContextSize   // how many recent tokens the penalty looks at
        let prefillStepSize = 512              // how many prompt tokens are processed per step
        let seed: UInt64? = nil                // set a number for repeatable output; nil = different every run

        // ---- Prompt parts -----------------------------------------------------------------------------
        let instructions = """
            You are a storyteller writing a gentle story for all ages. Each message asks for the next piece of the story. \
            Your reply picks up exactly where the story so far ends: the story so far is already the beginning of your reply, \
            so you start with the next new sentence. Write ONLY the next piece: 2 or 3 short paragraphs, plain text only, \
            no headers, lists or markdown. Do not repeat anything from the story so far.
            """                                // the system prompt
        let instruction = "\(hero) is a \(occupation).  Describe the world where \(hero) lives, which is \(location) in the \(timeframe).  Include details such as \(attributes).  You writing in the style of \(genre)."
                                               // the user message
        let prefill = """
            It was a cool evening in an old house on a hill, and\(hero) had just arrived with her two friends. \
            An old caretaker had warned them not to stay after dark, but they had only laughed.
            """                                // the story so far, written as the start of the model's own reply

        // ---- Prefill-only controls --------------------------------------------------------------------
        let minNewTokens = AppConfig.localWorldMinTokens   // the model may not end its turn before this many new tokens (0 = off)
        // NOTE:  Increase sentences for longer response
        let stopAfterSentences: Int? = AppConfig.localWorldSentences   // stop once this many sentences are written; nil = off
        let stopAtBlankLine = false            // true = stop at the first blank line after some text

        // ---- This test run ----------------------------------------------------------------------------
        let warmUpFirst = true                 // true = make a 1-token call first, so model loading is timed on its own

        // =================================================================================================
        var parameters = GenerateParameters(maxTokens: maxTokens, temperature: temperature)
        parameters.topP = topP
        parameters.topK = topK
        parameters.minP = minP
        parameters.repetitionPenalty = repetitionPenalty
        parameters.repetitionContextSize = repetitionContextSize
        parameters.prefillStepSize = prefillStepSize
        parameters.seed = seed

        var loadSeconds: Double? = nil
        if warmUpFirst { loadSeconds = try await warmUp() }

        let started = Date()
        let reply = try await MLXModelProvider.shared.respond(
            continuing: prefill,
            to: instruction,
            instructions: instructions,
            generateParameters: parameters,
            minNewTokens: minNewTokens,
            stopAfterSentences: stopAfterSentences,
            stopAtBlankLine: stopAtBlankLine
        )
        let seconds = Date().timeIntervalSince(started)

        report(
            title: "PREFILL CALL",
            settings: [
                "maxTokens": "\(maxTokens)", "temperature": "\(temperature)", "topP": "\(topP)", "topK": "\(topK)", "minP": "\(minP)",
                "repetitionPenalty": "\(repetitionPenalty.map { "\($0)" } ?? "nil")", "repetitionContextSize": "\(repetitionContextSize)",
                "prefillStepSize": "\(prefillStepSize)", "seed": "\(seed.map { "\($0)" } ?? "nil")",
                "minNewTokens": "\(minNewTokens)", "stopAfterSentences": "\(stopAfterSentences.map { "\($0)" } ?? "nil")",
                "stopAtBlankLine": "\(stopAtBlankLine)", "warmUpFirst": "\(warmUpFirst)"
            ],
            systemPrompt: instructions, userMessage: instruction, prefill: prefill, history: [],
            reply: reply, seconds: seconds, loadSeconds: loadSeconds
        )
        XCTAssertFalse(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "the model wrote nothing after the prefill")
    }
   
    func testSpecificLocations() async throws {

        
        let hero = "Jack"
        
        let location = "Naples, Florida"
        let timeframe = "in modern times"

        
        // ---- Sampling parameters (GenerateParameters) -------------------------------------------------
        // Starting values come from AppConfig (what the app uses); type a number instead to try another.
        // NOTE:  Increase Max Tokens to account for longer response
        let maxTokens = AppConfig.localWorldMaxTokens   // hard cap on new tokens (the app uses 450 for a story piece)
        let temperature: Float = AppConfig.localWorldTemperature   // randomness; 0 = always the most likely token
        let topP: Float = AppConfig.localWorldTopP   // nucleus sampling: keep tokens making up this much probability
        let topK = AppConfig.localWorldTopK    // keep only the K most likely tokens; 0 = off
        let minP: Float = 0                    // drop tokens below this fraction of the best one; 0 = off
        let repetitionPenalty: Float? = AppConfig.localWorldRepetitionPenalty   // >1 discourages repeating recent tokens; nil = off
        let repetitionContextSize = AppConfig.localWorldRepetitionContextSize   // how many recent tokens the penalty looks at
        let prefillStepSize = 512              // how many prompt tokens are processed per step
        let seed: UInt64? = nil                // set a number for repeatable output; nil = different every run

        // ---- Prompt parts -----------------------------------------------------------------------------
        let instructions = """
            You are a storyteller writing a gentle story for all ages. Each message asks for the next piece of the story. \
            Your reply picks up exactly where the story so far ends: the story so far is already the beginning of your reply, \
            so you start with the next new sentence. Write ONLY the next piece: 2 or 3 short paragraphs, plain text only, \
            no headers, lists or markdown. Do not repeat anything from the story so far.
            """                                // the system prompt
        let instruction = "Please list three specific locations in \(location) in the \(timeframe) "
                                               // the user message
        let prefill = """
            \(hero) loved \(location). 
            """                                // the story so far, written as the start of the model's own reply

        // ---- Prefill-only controls --------------------------------------------------------------------
        let minNewTokens = AppConfig.localWorldMinTokens   // the model may not end its turn before this many new tokens (0 = off)
        // NOTE:  Increase sentences for longer response
        let stopAfterSentences: Int? = AppConfig.localWorldSentences   // stop once this many sentences are written; nil = off
        let stopAtBlankLine = false            // true = stop at the first blank line after some text

        // ---- This test run ----------------------------------------------------------------------------
        let warmUpFirst = true                 // true = make a 1-token call first, so model loading is timed on its own

        // =================================================================================================
        var parameters = GenerateParameters(maxTokens: maxTokens, temperature: temperature)
        parameters.topP = topP
        parameters.topK = topK
        parameters.minP = minP
        parameters.repetitionPenalty = repetitionPenalty
        parameters.repetitionContextSize = repetitionContextSize
        parameters.prefillStepSize = prefillStepSize
        parameters.seed = seed

        var loadSeconds: Double? = nil
        if warmUpFirst { loadSeconds = try await warmUp() }

        let started = Date()
        let reply = try await MLXModelProvider.shared.respond(
            continuing: prefill,
            to: instruction,
            instructions: instructions,
            generateParameters: parameters,
            minNewTokens: minNewTokens,
            stopAfterSentences: stopAfterSentences,
            stopAtBlankLine: stopAtBlankLine
        )
        let seconds = Date().timeIntervalSince(started)

        report(
            title: "PREFILL CALL",
            settings: [
                "maxTokens": "\(maxTokens)", "temperature": "\(temperature)", "topP": "\(topP)", "topK": "\(topK)", "minP": "\(minP)",
                "repetitionPenalty": "\(repetitionPenalty.map { "\($0)" } ?? "nil")", "repetitionContextSize": "\(repetitionContextSize)",
                "prefillStepSize": "\(prefillStepSize)", "seed": "\(seed.map { "\($0)" } ?? "nil")",
                "minNewTokens": "\(minNewTokens)", "stopAfterSentences": "\(stopAfterSentences.map { "\($0)" } ?? "nil")",
                "stopAtBlankLine": "\(stopAtBlankLine)", "warmUpFirst": "\(warmUpFirst)"
            ],
            systemPrompt: instructions, userMessage: instruction, prefill: prefill, history: [],
            reply: reply, seconds: seconds, loadSeconds: loadSeconds
        )
        XCTAssertFalse(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "the model wrote nothing after the prefill")
    }
    
    
    // MARK: - Helpers

    /// A one-token chat call. The first call of a run loads the model from the app bundle, so doing it here
    /// separates "loading" from "writing". Returns the seconds it took.
    private func warmUp() async throws -> Double {
        let started = Date()
        _ = try await MLXModelProvider.shared.respond(
            to: "Hello.",
            instructions: "Reply with one word.",
            history: [],
            generateParameters: GenerateParameters(maxTokens: 1, temperature: 0)
        )
        return Date().timeIntervalSince(started)
    }

    /// Prints the settings, the prompt, the reply and some simple numbers about it.
    private func report(title: String, settings: [String: String], systemPrompt: String, userMessage: String, prefill: String?,
                        history: [String], reply: String, seconds: Double, loadSeconds: Double?) {
        let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).count
        let sentences = trimmed.split(whereSeparator: { ".!?".contains($0) }).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let paragraphs = trimmed.components(separatedBy: "\n\n").filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
        let megabytes = { (bytes: Int) in String(format: "%.0f MB", Double(bytes) / 1_048_576) }
        var lines: [String] = ["=== MLX CALL: \(title) BEGIN ==="]
        lines.append("--- settings ---")
        for key in settings.keys.sorted() { lines.append("  \(key) = \(settings[key] ?? "")") }
        lines.append("--- prompt ---")
        lines.append("  system prompt (\(systemPrompt.count) characters): \(systemPrompt)")
        for (index, turn) in history.enumerated() { lines.append("  history \(index + 1): \(turn)") }
        lines.append("  user message: \(userMessage)")
        if let prefill { lines.append("  prefill (\(prefill.count) characters): \(prefill)") }
        lines.append("--- reply ---")
        lines.append(reply)
        lines.append("--- diagnostics ---")
        if let loadSeconds { lines.append("  warm-up call (includes loading the model): " + String(format: "%.1f s", loadSeconds)) }
        lines.append("  call time: " + String(format: "%.1f s", seconds))
        lines.append("  reply: \(reply.count) characters, \(words) words, \(sentences) sentences, \(paragraphs) paragraphs")
        lines.append("  speed: " + (seconds > 0 ? String(format: "%.1f words per second", Double(words) / seconds) : "n/a"))
        lines.append("  reply contains <<<END>>>: \(reply.contains("<<<END>>>")); starts with a space: \(reply.first?.isWhitespace ?? false)")
        lines.append("  MLX memory after the call: active \(megabytes(MLX.Memory.activeMemory)), cache \(megabytes(MLX.Memory.cacheMemory)), peak \(megabytes(MLX.Memory.peakMemory))")
        lines.append("=== MLX CALL: \(title) END ===")
        print(lines.joined(separator: "\n"))
    }
     
}
