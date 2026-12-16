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
    
    
    // MARK: World Building through the app's own method (all genres)

    /// Runs `TemplateWorldBuilder.build` (the method the `[WORLD]` template tag calls) once per genre with a sample hero,
    /// setting and opening paragraph, and prints the prompt, the raw reply, what the clean-up did and the final text.
    /// Use it to tune each genre's "attributes" (`TemplateWorldBuilder.profile(forGenre:)`) and the `AppConfig.localWorld...` values.
    func testWorldBuilderAllGenres() async throws {
        struct Sample { let genre: String; let hero: String; let occupation: String; let setting: String; let opening: String }
        let samples = [
            Sample(genre: "mystery", hero: "Johnny", occupation: "a detective", setting: "Chicago, 1930's",
                   opening: "It was a gray morning in Chicago, in 1930's, and Johnny adjusted his fedora against the damp chill. In the distance, the hum of a radio drifted down the street."),
            Sample(genre: "romance", hero: "Clara", occupation: "a baker", setting: "Paris, 1920's",
                   opening: "It was a soft evening in Paris, in 1920's, and Clara wiped the flour from her hands. Nearby, the sound of an accordion rose and fell."),
            Sample(genre: "fantasy", hero: "Elior", occupation: "a wandering magician", setting: "the Misty Hills, Medieval Times",
                   opening: "It was a golden afternoon in the Misty Hills, in Medieval Times, and Elior watched the shepherds bring their flocks down the slope."),
            Sample(genre: "scifi", hero: "Mara", occupation: "a ship's engineer", setting: "a space station near Jupiter, 2250",
                   opening: "It was a quiet morning on the space station, and Mara checked the humming panels along the passage."),
            Sample(genre: "adventure", hero: "Dr. Hale", occupation: "an archaeologist", setting: "Egypt, 1930's",
                   opening: "It was a hot morning in Egypt, in 1930's, and Dr. Hale brushed the dust from a crate of old maps."),
            Sample(genre: "horror", hero: "Casey", occupation: "", setting: "a cabin in the woods, 1980's",
                   opening: "It was a cool, windy evening at a cabin in the woods, in 1980's, and Casey stretched after the long drive.")
        ]
        let loadSeconds = try await warmUp()
        print("warm-up (model load): " + String(format: "%.1f s", loadSeconds))
        for sample in samples {
            let outcome = await TemplateWorldBuilder.build(
                genre: sample.genre, heroName: sample.hero, occupation: sample.occupation,
                setting: SettingInput(sample.setting), storySoFar: sample.opening
            )
            print(TemplateWorldBuilder.logBlock(genre: sample.genre, outcome: outcome, screened: nil))
            print("FINAL TEXT:\n" + outcome.text + "\n")
            XCTAssertFalse(outcome.text.isEmpty, "\(sample.genre): nothing was added")
        }
    }

// MARK: Character development through the app's own method (all genres)

    /// Runs `TemplateCharacterBuilder.build` (the method the `[HERO]` template tag calls) once per genre with a sample hero,
    /// setting and part-2 opening paragraph, and prints the prompt, the raw reply, what the clean-up did and the final text.
    /// Use it to tune each genre's "attributes" (`TemplateCharacterBuilder.profile(forGenre:)`) and the `AppConfig.localCharacter...` values.
    func testCharacterBuilderAllGenres() async throws {
        struct Sample { let genre: String; let hero: String; let gender: String?; let occupation: String; let detail: String; let setting: String; let known: String }
        let samples = [
            Sample(genre: "mystery", hero: "Johnny", gender: "man", occupation: "a detective", detail: "", setting: "Chicago, 1930's",
                   known: "Johnny was famous for asking one question more than anyone else."),
            Sample(genre: "romance", hero: "Clara", gender: "woman", occupation: "a baker", detail: "", setting: "Paris, 1920's",
                   known: "Clara always hummed while she kneaded the dough."),
            Sample(genre: "fantasy", hero: "Elior", gender: "man", occupation: "a wandering magician", detail: "who fears the dark", setting: "the Misty Hills, Medieval Times",
                   known: "Elior never turned down a dare."),
            Sample(genre: "scifi", hero: "Mara", gender: "woman", occupation: "a ship's engineer", detail: "", setting: "a space station near Jupiter, 2250",
                   known: "Mara trusted her hands more than any readout."),
            Sample(genre: "adventure", hero: "Dr. Hale", gender: nil, occupation: "an archaeologist", detail: "", setting: "Egypt, 1930's",
                   known: "Dr. Hale kept a small brass compass in one pocket."),
            Sample(genre: "horror", hero: "Casey", gender: "woman", occupation: "", detail: "", setting: "a cabin in the woods, 1980's",
                   known: "Casey always laughed first when something startled her.")
        ]
        let loadSeconds = try await warmUp()
        print("warm-up (model load): " + String(format: "%.1f s", loadSeconds))
        for sample in samples {
            let outcome = await TemplateCharacterBuilder.build(
                genre: sample.genre, heroName: sample.hero, gender: sample.gender, occupation: sample.occupation, heroDetail: sample.detail,
                setting: SettingInput(sample.setting), knownFacts: sample.known
            )
            print(TemplateCharacterBuilder.logBlock(genre: sample.genre, outcome: outcome, screened: nil))
            print("FINAL TEXT:\n" + outcome.text + "\n")
            XCTAssertFalse(outcome.text.isEmpty, "\(sample.genre): nothing was added")
        }
    }

// MARK: Landmarks through the app's own method (all genres)

    /// Runs `TemplateLandmarks.suggest` (the call made before every story) for several settings, and prints the names that
    /// passed, where they came from (real list, invented fallback, or none), the sights built from them and the line the
    /// world-building prompt gets. Includes settings that are NOT real places (they should give "none" or invented names)
    /// and Fantasy / Science Fiction settings (those two genres only ask when the place looks like a name).
    /// Turn `AppConfig.logTemplateRun` and `AppConfig.logTemplatePrompts` on to see each prompt, raw reply and rejected line.
    func testLandmarksAllGenres() async throws {
        struct Sample { let genre: String; let genreName: String; let setting: String }
        let samples = [
            Sample(genre: "mystery", genreName: "mystery", setting: "Chicago, 1930's"),
            Sample(genre: "mystery", genreName: "mystery", setting: "a lighthouse on a rocky island"),
            Sample(genre: "romance", genreName: "romance", setting: "Paris, 1920's"),
            Sample(genre: "fantasy", genreName: "fantasy", setting: "the Misty Hills, Medieval Times"),
            Sample(genre: "fantasy", genreName: "fantasy", setting: "London, Victorian Times"),
            Sample(genre: "scifi", genreName: "science fiction", setting: "Mars, 2250"),
            Sample(genre: "scifi", genreName: "science fiction", setting: "a space station near Jupiter, 2250"),
            Sample(genre: "adventure", genreName: "adventure", setting: "Egypt, 1930's"),
            Sample(genre: "horror", genreName: "horror", setting: "Salem, Massachusetts, 1692")
        ]
        let loadSeconds = try await warmUp()
        print("warm-up (model load): " + String(format: "%.1f s", loadSeconds))
        for sample in samples {
            let setting = SettingInput(sample.setting)
            let started = Date()
            let result = await TemplateLandmarks.suggest(genre: sample.genre, genreName: sample.genreName, setting: setting, mood: "gentle", hero: "Jack")
            let seconds = String(format: "%.1f s", Date().timeIntervalSince(started))
            print("LANDMARKS [\(sample.genre)] \"\(sample.setting)\" -> \(result.source) in \(seconds): " + (result.names.isEmpty ? "none (\(result.note))" : result.names.joined(separator: "; ")))
            if result.usable {
                print("  sights: " + TemplateLandmarks.sights(from: result.names, era: setting.era).joined(separator: " | "))
                print("  prompt line: You may mention places there, such as \(TemplateLandmarks.promptList(result.names)).")
            }
        }
        // The sight builder and the name checks need no model; these must hold.
        XCTAssertEqual(TemplateLandmarks.form(of: "Grant Park"), .park)
        XCTAssertEqual(TemplateLandmarks.form(of: "Wacker Drive"), .street)
        XCTAssertEqual(TemplateLandmarks.form(of: "Lake Michigan"), .water)
        XCTAssertTrue(TemplateLandmarks.isProperName(["Grant", "Park"]))
        XCTAssertFalse(TemplateLandmarks.isProperName(["old", "library"]))
        let sights = TemplateLandmarks.sights(from: ["Grant Park", "Wacker Drive", "Navy Pier"], era: nil)
        XCTAssertFalse(sights.isEmpty)
        for phrase in sights { XCTAssertTrue(phrase.hasPrefix("the "), phrase) }
        let checked = TemplateLandmarks.validate(
            reply: "1. Grant Park\n2. the old bakery on the corner\n3. Joe's Pizza\n4. Wacker Drive\n5. Route 66",
            setting: SettingInput("Chicago, 1930's"), hero: "Jack", cast: [], era: SettingInput("Chicago, 1930's").era
        )
        XCTAssertEqual(checked.accepted, ["Grant Park", "Wacker Drive"])
    }

    // MARK: - Simple flavor test: greetings

    /// One greetings call as a plain CHAT call (no prefill): ask the question, get the list back. Set up like `testChatCall`.
    /// The app itself uses a prefill call for this (see `testFlavorGreetingsPrefill`); this one is for trying the simpler way.
    func testFlavorGreetings() async throws {

        // ---- Story details ----------------------------------------------------------------------------
        
        let setting = "the misty mountains, in medieval times"

        // ---- Sampling parameters (GenerateParameters) -------------------------------------------------
        let maxTokens = 75                     // hard cap on new tokens
        let temperature: Float = 1.0           // randomness; 0 = always the most likely token
        let topP: Float = AppConfig.localStoryTopP
        let topK = AppConfig.localStoryTopK
        let minP: Float = 0
        let repetitionPenalty: Float? = AppConfig.localStoryRepetitionPenalty
        let repetitionContextSize = AppConfig.localStoryRepetitionContextSize
        let prefillStepSize = 512
        let seed: UInt64? = nil                // set a number for repeatable output; nil = different every run

        // ---- Prompt parts -----------------------------------------------------------------------------
        //let instructions = "You help write a \(mood) \(genre) story for all ages. Keep everything clean, gentle and suitable for readers of all ages. You answer only with a short numbered list."
        
        // Remove any reference to writing a story
        let instructions = "Keep everything clean, gentle and suitable for readers of all ages. You answer only with a short numbered list."

                                               // the system prompt
        let history: [Chat.Message] = []       // earlier turns; use [] for none
        //let instruction = "The story takes place in \(setting). List five different short things that people there say out loud when they greet each other, such as \"good day\" or \"well met\". Each one is one to four words, with no names. Write exactly five lines, numbered 1 to 5."
        // Remove any reference to writing a story
        let instruction = "List five different short things that people in \(setting) say out loud when they greet each other. Each one is one to four words, with no names. Write exactly five lines, numbered 1 to 5."
                                               // the user message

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
            title: "GREETINGS CHAT CALL",
            settings: [
                "maxTokens": "\(maxTokens)", "temperature": "\(temperature)", "topP": "\(topP)", "topK": "\(topK)", "minP": "\(minP)",
                "repetitionPenalty": "\(repetitionPenalty.map { "\($0)" } ?? "nil")", "repetitionContextSize": "\(repetitionContextSize)",
                "prefillStepSize": "\(prefillStepSize)", "seed": "\(seed.map { "\($0)" } ?? "nil")", "warmUpFirst": "\(warmUpFirst)"
            ],
            systemPrompt: instructions, userMessage: instruction, prefill: nil,
            history: history.map { "\($0)" },
            reply: reply, seconds: seconds, loadSeconds: loadSeconds
        )

        // What the app's own checks make of the list (there is no prefill, so all five lines are the model's).
        let checked = TemplateFlavorLists.validate(reply: reply, kind: .greetings, hero: "Strider", cast: [], era: StoryEra(timeframe: "medieval times"))
        print("""
            GREETINGS CHECK: the app accepts \(checked.accepted.count) phrase(s) (it needs \(TemplateFlavorLists.Kind.greetings.needed)): \(checked.accepted.isEmpty ? "none" : checked.accepted.joined(separator: "; "))
            GREETINGS CHECK: rejected: \(checked.rejected.isEmpty ? "none" : checked.rejected.map { "\"\($0.line)\" (\($0.reason))" }.joined(separator: "; "))
            """)
        XCTAssertFalse(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "the model wrote nothing")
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
