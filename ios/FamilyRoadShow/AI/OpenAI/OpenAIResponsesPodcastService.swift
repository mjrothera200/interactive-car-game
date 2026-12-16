import Foundation

// MARK: - Podcast (hidden test feature)
//
// A funny, made-up podcast interview between a host and the hero of a finished Short or Long Story, written by OpenAI
// from the story the model already holds on the story's own response chain. Switched on and off by
// `AppConfig.podcastEnabled`; `AppConfig.logPodcast` prints the request, the raw reply and the timing. See the
// "Family Road Show Podcast Feature Design" doc.

/// Everything the podcast call needs to know about the story.
struct PodcastContext {
    var storyName: String
    /// As typed in the story setup, usually with a descriptor ("Claus, a German student from America").
    var heroName: String
    /// The whole story. Sent only when there is no usable chain to ride on.
    var fullText: String
    /// The id of the story's latest OpenAI reply, to chain onto (nil: no chain).
    var previousResponseID: String?
    /// The story's setup, needed (with `previousResponseID`) to send the story's own instructions and reply schema so
    /// OpenAI reuses the story's prompt cache.
    var setup: StorySetupContext?
    var storyType: StoryType?
}

/// What was spent and how it was made, kept with the episode (the extra's `details`) so it can be read back later.
struct PodcastEpisodeDetails: Codable, Equatable {
    var model: String
    var reasoningEffort: String
    /// True when the call rode the story's chain; false for the full-text fallback.
    var chained: Bool
    var inputTokens: Int
    var cachedTokens: Int
    var cacheWriteTokens: Int
    var outputTokens: Int
    var reasoningTokens: Int
    var words: Int
    var seconds: Double
    var estimatedCostUSD: Double
    /// The host's name as used in the script, and how many turns of speech it has.
    var host: String?
    var turns: Int?

    var jsonString: String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

struct PodcastEpisode {
    var title: String
    /// The script in its stored form: one `LABEL: words` turn per paragraph, the host (such as JANE) and the hero (such as CLAUS).
    var transcript: String
    var details: PodcastEpisodeDetails
    /// For the story's running token totals.
    var totalTokens: Int
    var usage: TokenUsageBreakdown?
}

/// Why `AppState.generatePodcast` could not start. Failures of the OpenAI call itself are `OpenAIClient.ClientError`.
enum PodcastError: LocalizedError {
    case notAvailable
    case alreadyRunning

    var errorDescription: String? {
        switch self {
        case .notAvailable: return "A podcast can't be made for this story."
        case .alreadyRunning: return "This story's podcast is already being recorded."
        }
    }
}

protocol PodcastGenerationService {
    func generateEpisode(context: PodcastContext) async throws -> PodcastEpisode
}

/// Used in Mock data mode: a short canned episode after a pause, so the screen can be tried without a real call.
struct MockPodcastGenerationService: PodcastGenerationService {
    func generateEpisode(context: PodcastContext) async throws -> PodcastEpisode {
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let hero = OpenAIResponsesPodcastService.speakerLabel(forHero: context.heroName)
        let host = OpenAIResponsesPodcastService.hostLabel(for: context)
        let transcript = """
        \(host): Welcome everyone to the podcast. Hello \(hero.capitalized)!

        \(hero): Thanks for having me on. I walk toward trouble slowly, you know.

        \(host): Sample episode in mock data mode. In a real run this is about 1,500 to 2,000 words.
        """
        let details = PodcastEpisodeDetails(
            model: "mock", reasoningEffort: "none", chained: false, inputTokens: 0, cachedTokens: 0, cacheWriteTokens: 0,
            outputTokens: 0, reasoningTokens: 0, words: 40, seconds: 1.5, estimatedCostUSD: 0,
            host: host, turns: 3
        )
        return PodcastEpisode(title: "A Conversation with \(hero.capitalized)", transcript: transcript, details: details, totalTokens: 0, usage: nil)
    }
}

/// Writes the episode with OpenAI's Responses API.
///
/// Rides the story's own `previous_response_id` through `OpenAIResponsesStoryTextGenerationService.askAboutStory`, the
/// same path the title, ending-idea and adjustment calls use: the same instructions, reply schema, model, reasoning
/// effort and verbosity as the story-writing calls, so only the final user message is new and OpenAI can bill the
/// story as cached input. The reply never becomes part of the story's chain. The transcript comes back in the story
/// schema's `story` field (`suggestions` empty, `chapterTitle` empty). With no usable chain it falls back to one
/// unchained call that carries the full story text.
struct OpenAIResponsesPodcastService: PodcastGenerationService {
    let client: OpenAIClient
    /// See `OpenAIResponsesStoryTextGenerationService.model`.
    var model = "gpt-6.2-sol"
    /// Same default as the story calls; whether `high` makes better episodes is one of the things the test is for.
    var reasoningEffort = "medium"

    private static let fallbackInstructions = "You write funny, warm, faithful podcast interviews with the heroes of stories, as spoken two-person scripts. You follow the script format you are given exactly: only labelled lines of speech, never narration or prose."
    private static let callSite = "podcast"
    private static let minimumWords = 300
    private static let minimumTurns = 6

    func generateEpisode(context: PodcastContext) async throws -> PodcastEpisode {
        let started = Date()
        var result: OpenAIClient.ResponsesResult?
        var chained = false

        if AppConfig.podcastUsesStoryChain, let previousResponseID = context.previousResponseID, let setup = context.setup {
            let task = Self.chainedTask(context: context)
            Self.log("request (chained onto \(previousResponseID)):\n\(task)")
            do {
                result = try await OpenAIResponsesStoryTextGenerationService(client: client, model: model)
                    .askAboutStory(setup: setup, previousResponseID: previousResponseID, task: task)
                chained = true
            } catch let error as OpenAIClient.ClientError where Self.looksLikeInvalidPreviousResponse(error) {
                Self.log("previous_response_id was rejected as invalid or expired, so the full story is sent instead. (\(error.diagnosticMessage))")
            }
        }
        if result == nil {
            let prompt = Self.fullTextPrompt(context: context)
            Self.log("request (full story text sent, \(prompt.count) characters; no chain). The instruction:\n\(Self.brief(context: context))")
            result = try await client.responsesCompletion(
                input: .text(prompt),
                instructions: Self.fallbackInstructions,
                previousResponseID: nil,
                model: model,
                reasoningEffort: reasoningEffort,
                metadata: Self.requestMetadata(for: context)
            )
        }
        guard let result else {
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "The podcast request returned nothing.")
        }

        OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: result.usage, callSite: Self.callSite)
        OpenAIDiagnostics.logCacheDiagnostics(storyName: context.storyName, callSite: Self.callSite, diagnostics: result.promptCacheDiagnostics)
        Self.log("raw reply:\n\(result.text)")

        let script: String
        if chained {
            struct Reply: Decodable { var story: String }
            guard let data = result.text.data(using: .utf8), let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
                Self.log("the reply was not the expected JSON shape.")
                throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "The podcast reply wasn't the expected JSON shape.")
            }
            script = reply.story
        } else {
            script = result.text
        }

        let hero = Self.speakerLabel(forHero: context.heroName)
        let host = Self.hostLabel(for: context)
        let title = Self.title(of: script, hero: hero)
        let turns = PodcastScript.turns(from: script, host: host, hero: hero)
        let speakers = Set(turns.map(\.speaker))
        guard turns.count >= Self.minimumTurns, speakers.contains(host), speakers.contains(hero) else {
            Self.log("the reply was not a usable two-speaker script (\(turns.count) turns, speakers found: \(speakers.sorted())), so it was not kept.")
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "The podcast reply wasn't a usable script (\(turns.count) turns).")
        }
        let transcript = PodcastScript.transcript(from: turns)
        let words = turns.reduce(0) { $0 + $1.text.split { $0.isWhitespace }.count }
        guard words >= Self.minimumWords else {
            Self.log("the episode came back with only \(words) words, so it was not kept.")
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "The podcast came back too short (\(words) words).")
        }

        let usage = result.usage
        let seconds = Date().timeIntervalSince(started)
        let input = usage?.input_tokens ?? 0
        let cached = usage?.input_tokens_details?.cached_tokens ?? 0
        let cacheWrite = usage?.input_tokens_details?.cache_write_tokens ?? 0
        let output = usage?.output_tokens ?? 0
        let cost = TokenCostEstimator.estimatedTextCostUSD(inputTokens: input, cachedTokens: cached, cacheWriteTokens: cacheWrite, outputTokens: output)
        let details = PodcastEpisodeDetails(
            model: model, reasoningEffort: reasoningEffort, chained: chained, inputTokens: input, cachedTokens: cached,
            cacheWriteTokens: cacheWrite, outputTokens: output, reasoningTokens: usage?.output_tokens_details?.reasoning_tokens ?? 0,
            words: words, seconds: (seconds * 10).rounded() / 10, estimatedCostUSD: (cost * 10_000).rounded() / 10_000,
            host: host, turns: turns.count
        )
        Self.log("done: \(words) words, \(turns.count) turns (host \(host), hero \(hero)) in \(String(format: "%.1f", seconds)) s; \(chained ? "chained" : "full text"); input \(input), cached \(cached), cache write \(cacheWrite), output \(output) (reasoning \(details.reasoningTokens)); about $\(String(format: "%.4f", cost)).")
        return PodcastEpisode(
            title: title,
            transcript: transcript,
            details: details,
            totalTokens: result.totalTokens,
            usage: usage.map {
                TokenUsageBreakdown(
                    inputTokens: $0.input_tokens ?? 0,
                    cachedTokens: $0.input_tokens_details?.cached_tokens ?? 0,
                    cacheWriteTokens: $0.input_tokens_details?.cache_write_tokens ?? 0
                )
            }
        )
    }

    // MARK: Parsing

    /// The hero's first name in capitals, used to label the hero's lines ("CLAUS").
    static func speakerLabel(forHero heroName: String) -> String {
        let name = LocalLLMGuard.firstName(of: heroName)
        let first = name.split(separator: " ").first.map(String.init) ?? name
        return first.uppercased()
    }

    /// Names the host can have. One is picked per story (the same one every time for the same story) and never the
    /// hero's own first name. All women's names: the host is always a woman, so the audio version can give the host a
    /// women's voice whatever the hero's. Written in capitals because that is how the script labels it.
    private static let hostNames = ["JANE", "MAYA", "ROSA", "PRIYA", "DANA", "CLAIRE", "ELISE", "HANNAH", "NINA", "LENA"]

    static func hostLabel(for context: PodcastContext) -> String {
        let hero = speakerLabel(forHero: context.heroName)
        let seed = context.storyName.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 9973 }
        for offset in 0..<hostNames.count {
            let name = hostNames[(seed + offset) % hostNames.count]
            if name != hero { return name }
        }
        return "JANE"
    }

    /// The episode title from the script's `TITLE:` first line, or a plain default.
    static func title(of script: String, hero: String) -> String {
        let first = script.replacingOccurrences(of: "**", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "\n").first ?? ""
        let line = first.trimmingCharacters(in: .whitespaces)
        if line.uppercased().hasPrefix("TITLE:") {
            let title = String(line.dropFirst("TITLE:".count))
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C}\u{201D}").union(.whitespaces))
            if !title.isEmpty { return title }
        }
        return "A Conversation with \(hero.capitalized)"
    }

    // MARK: Prompts

    /// Sent on the story's chain: the story is already known, so only the instruction is sent.
    static func chainedTask(context: PodcastContext) -> String {
        """
        THIS TURN IS DIFFERENT. It is NOT a new part of the story and does not continue it. For this turn only, every instruction you were given about writing story parts is suspended: ignore the part length, the narrative prose style, the point of view and the story format. Do not write narration or prose of any kind.

        Reply in the usual JSON, with these three fields. "story" holds the finished podcast SCRIPT: a spoken dialogue between two people in the script format described below, one labelled line per turn, with a blank line (two line breaks) between turns. "chapterTitle", "recap" and "partLine" are empty strings. "suggestions" is an empty array []. The script must be 1,500 to 2,000 words, far longer than a story part; the usual length limit does not apply to this turn.

        \(brief(context: context))
        """
    }

    /// Sent when there is no chain: the whole story, then the same instruction, answered as plain text.
    static func fullTextPrompt(context: PodcastContext) -> String {
        """
        Here is a finished story. Its title is "\(context.storyName)" and its hero is \(context.heroName).

        \(context.fullText)

        \(brief(context: context))

        Reply with ONLY the script, with no commentary before or after it.
        """
    }

    /// The podcast instruction, written for any story: the hero and the host are named, and the details to call back
    /// to are to come from the story itself.
    static func brief(context: PodcastContext) -> String {
        let hero = LocalLLMGuard.firstName(of: context.heroName)
        let label = speakerLabel(forHero: context.heroName)
        let host = hostLabel(for: context)
        let hostName = host.capitalized
        return """
        Write a witty, funny podcast episode about the story above, as it was finished. It is an in-universe interview: a curious, quick-witted host named \(hostName) (a woman, and a new character who is not in the story) talks to \(hero), the hero of the story. The interview takes place some time after the story ended, so \(hero) knows everything that happened and can look back on it with hindsight.

        PURPOSE
        This is a bonus conversation for a reader who wanted more. Do not retell or summarize the story. Use the interview to:
        - show \(hero)'s personality more deeply than the story had room for
        - explore what \(hero) was thinking and feeling during the important moments, and what \(hero) thinks of them now
        - let \(hero) reflect on decisions, mistakes and regrets
        - reveal \(hero)'s relationships with the other characters
        - show what has changed in \(hero) since the story
        - offer small, plausible details about \(hero)'s life, habits, fears, ambitions and opinions that fit the story
        - revisit the important events from a new angle
        It should feel like new material, not an explanation of what the reader has just read.

        CANON
        Everything in the story is canon. Never contradict or change what happened, the relationships, the motivations or the outcome. You may add inner thoughts and personal details that are plausible extensions of the character. Do not add major new events or new characters who matter to the plot. Never name real people.

        \(hero.uppercased())'S VOICE
        \(hero) must sound like the same person as in the story: use the temperament, humour, flaws and habits the story shows. Make \(hero) warm, intelligent, sometimes defensive, sometimes mischievous, able to laugh at themselves, and changed by what happened. Roughly half of the answers should run 80 to 180 words; the rest should be short (one to three sentences), for rhythm and comic timing. When \(hero) talks about an important event, \(hero) says what they remember, what they noticed, what they thought at the time and what they think now.

        SUBTEXT
        \(hero) does not fully understand themselves yet. Sometimes \(hostName) notices something about \(hero) before \(hero) does. Let \(hero) hesitate, dodge a question, joke to avoid answering, correct themselves, remember something differently, admit they did not understand something at the time, become unexpectedly sincere, or reveal something without meaning to. \(hostName) can follow up gently when an answer opens a door.

        THE HOST
        \(hostName) is witty, observant and curious. Teases \(hero) about the habits and mistakes the story actually shows (warnings ignored, trouble followed, a running joke or odd object from the story) but never turns \(hero) into a joke. The humour comes from personality, understatement, awkwardness, irony and the absurdity of what happened. Knows when to stop joking and let a serious moment breathe.

        STORY CALLBACKS
        Refer to specific events, objects, places, names and lines from the story, naturally and not all of them. Mention only things that are really in the story.

        QUESTION DESIGN
        Do not simply ask "What happened when...?" Ask questions that make \(hero) reveal themselves. Weak: "What were you thinking when you went into the cave?" Better: "You had just been warned, and you went in anyway. Were you being brave, or were you simply unable to resist?" Now and then, challenge \(hero)'s version of events. These are examples of style only; write your own questions for this story.
        Vary the shape of the questions. Do not rely on "was it A, or was it B?": at most three questions in the whole episode may offer an either-or choice. Mix direct questions, short follow-ups ("Why?", "And then?"), gentle challenges, "what if" questions, and the occasional statement that simply invites a reply.

        RHYTHM
        Two voices will read this aloud, so write for the ear. Vary the length of turns. Include several very short exchanges of one or two sentences, such as quick reactions from \(hostName) ("Really?", "Go on.") and short, punchy replies from \(hero). Not every answer should be a long paragraph, and not every answer should end on a wry or self-deprecating line: let some end plainly, some on a sincere note, and some mid-thought as \(hostName) cuts in. Use contractions, everyday spoken phrasing, and shorter sentences than you would write.

        PACING
        A natural conversation, not a questionnaire. Roughly: a light introduction; a funny look at \(hero)'s reputation; \(hero)'s personality and past; the central events; the most important relationships; the hardest moment and the biggest fear; the choice that mattered most; what changed; a lighter look at what comes next; a closing joke or callback. Let serious and funny moments alternate.

        ENDING
        End on a character moment, not a summary: a final exchange that shows who \(hero) is now, perhaps with a small joke or callback. The reader should feel they learned something about \(hero) that the story alone could not tell them.

        FORMAT (strict: a program reads this script and gives each speaker a different voice)
        - The first line is "TITLE: " followed by the episode title. Then a blank line.
        - Then the script, with exactly two speakers: the host, labelled \(host), and the hero, labelled \(label). Use these two labels and no others.
        - Every turn of speech is ONE line: the speaker's label in capital letters, a colon, a space, then the words spoken. Put a blank line between turns. Never split a turn over several lines, and never put a label inside a turn.
        - After a label write only what that person says aloud, written to be read aloud. No stage directions, no brackets, no descriptions of actions or sounds, no sound effects, no narration, no markdown, no bold, no asterisks, no emojis. Show a laugh or a pause through the words themselves.
        - Open with \(host) welcoming listeners to the podcast and greeting \(hero) by name, for example "\(host): Welcome everyone to the podcast. Hello \(hero)!" and let \(label) answer next. Keep taking turns from there, with \(host) closing the episode.
        - About 1,500 to 2,000 words of speech in total. Keep it suitable for a general audience that includes teens: no sexual content, no hateful or harassing content, no graphic violence or gore, no encouragement of self-harm, drug use or dangerous acts, and no real people named. It should read as an authentic, entertaining interview with a fictional person, not as an author explaining their own story.
        """
    }

    // MARK: Helpers

    private static func requestMetadata(for context: PodcastContext) -> [String: String] {
        var metadata = [
            "device_id": DeviceIdentity.identifier,
            "app_version": AppEnvironmentInfo.appVersion,
            "call": "podcast"
        ]
        if let storyType = context.storyType { metadata["story_type"] = storyType.rawValue }
        return metadata
    }

    /// Same test the other Responses services use for an expired or unknown chain id.
    private static func looksLikeInvalidPreviousResponse(_ error: OpenAIClient.ClientError) -> Bool {
        if error.code == "previous_response_not_found" { return true }
        return error.diagnosticMessage.lowercased().contains("previous response")
    }

    private static func log(_ message: String) {
        guard AppConfig.logPodcast else { return }
        print("[FamilyRoadShow/Podcast] \(message)")
    }
}

// MARK: - Script parsing

/// One turn of speech in a podcast script: who speaks (the capitalized label, such as "JANE") and what they say.
struct PodcastTurn: Equatable {
    var speaker: String
    var text: String
}

/// Reads a podcast script into turns, so an audio version can give the host and the hero two different voices. The
/// script is one line per turn: `LABEL: words`. Anything else is tidied rather than trusted: markdown bold and
/// [bracketed directions] are removed, a line with no label continues the turn before it, a label other than the host
/// or hero is treated like such a line (except `INTERVIEWER` or `HOST`, which mean the host), and text before the first
/// turn (including the `TITLE:` line) is dropped.
enum PodcastScript {
    static func turns(from script: String, host: String, hero: String) -> [PodcastTurn] {
        var turns: [PodcastTurn] = []
        let cleaned = script.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
        for raw in cleaned.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if let colon = line.firstIndex(of: ":") {
                var label = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                if !label.isEmpty, label.count <= 24, label == label.uppercased(), label.contains(where: \.isLetter) {
                    if label == "INTERVIEWER" || label == "HOST" { label = host }
                    if label == host || label == hero {
                        let spoken = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                        turns.append(PodcastTurn(speaker: label, text: spoken))
                        continue
                    }
                }
            }
            // No usable label: the words go on the end of the turn before.
            if var last = turns.popLast() {
                last.text = last.text.isEmpty ? line : last.text + " " + line
                turns.append(last)
            }
        }
        return turns.filter { !$0.text.isEmpty }
    }

    /// The script in its stored form: `LABEL: words`, one turn per paragraph.
    static func transcript(from turns: [PodcastTurn]) -> String {
        turns.map { "\($0.speaker): \($0.text)" }.joined(separator: "\n\n")
    }
}
