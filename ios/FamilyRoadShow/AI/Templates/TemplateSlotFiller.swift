import Foundation
import MLXLMCommon

// MARK: - Filling one model slot (Mode 2)
//
// For one `[SLOT]` the filler writes everything before it as the start of the
// model's OWN reply (the prefill approach `MLXModelProvider` already provides),
// asks for the end of that sentence (and, for a slot that allows it, one or two
// more sentences), and checks what comes back. Up to three tries; if none
// passes, it returns nil and the renderer writes the slot's stock text. The
// checks (see `check`) are the point of the design: the model can only change
// the wording of the sentences it is given, never the plot.
//
// Every slot leaves a `SlotTrace` (each try, its raw reply, why it was rejected,
// how long it took) for the test-run log.

/// One try at a slot.
struct AttemptTrace {
    let number: Int
    let temperature: Float
    let seconds: Double
    /// The model's reply, or the error text.
    let raw: String
    /// "accepted", or "rejected: <why>", or "error".
    let verdict: String
}

/// Everything that happened at one slot.
struct SlotTrace {
    let partNumber: Int
    let slotID: String
    let tier: String
    let priority: String
    var attempts: [AttemptTrace] = []
    /// "model", or "stock" with the reason in `note`.
    var usedModel = false
    var note = ""
    var seconds: Double = 0
}

/// Counts across one run (all parts of a story), for the log's summary.
final class TemplateRunStats {
    static let shared = TemplateRunStats()
    private let lock = NSLock()
    private var slots = 0
    private var modelUsed = 0
    private var stockUsed = 0
    private var firstTry = 0
    private var tries = 0
    private var modelSeconds = 0.0
    private var rejections: [String: Int] = [:]

    func reset() {
        lock.lock(); defer { lock.unlock() }
        slots = 0; modelUsed = 0; stockUsed = 0; firstTry = 0; tries = 0; modelSeconds = 0; rejections = [:]
    }

    func record(_ trace: SlotTrace) {
        lock.lock(); defer { lock.unlock() }
        slots += 1
        if trace.usedModel { modelUsed += 1 } else { stockUsed += 1 }
        if trace.usedModel, trace.attempts.count == 1 { firstTry += 1 }
        tries += trace.attempts.count
        modelSeconds += trace.seconds
        for attempt in trace.attempts where attempt.verdict.hasPrefix("rejected: ") {
            let reason = String(attempt.verdict.dropFirst("rejected: ".count))
            let key = reason.split(separator: ":", maxSplits: 1).first.map(String.init) ?? reason
            rejections[key, default: 0] += 1
        }
    }

    func summaryLines() -> [String] {
        lock.lock(); defer { lock.unlock() }
        var lines = ["slots \(slots): model \(modelUsed), stock \(stockUsed); accepted on the first try \(firstTry); model tries \(tries); model time \(String(format: "%.1f", modelSeconds)) s"]
        if !rejections.isEmpty {
            let sorted = rejections.sorted { $0.value > $1.value }.map { "\($0.key) x\($0.value)" }
            lines.append("rejections: " + sorted.joined(separator: ", "))
        }
        return lines
    }
}

final class TemplateSlotFiller {
    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    private let state: TemplateStoryState
    private let setting: String
    private let mood: String
    private let partNumber: Int
    private let partTitle: String
    private let values: [String: String]
    /// The text of the story before this part (may be empty).
    private let earlierText: String
    /// Two model errors in a row (the model could not run at all) turn the model
    /// off for the rest of the piece, so a broken model does not slow every slot.
    private var consecutiveModelErrors = 0
    private var promptLogged = false
    /// The story's time period (from the Timeframe part of the Setting box) and the sentences that
    /// tell the model about it; nothing that did not exist then may appear.
    private let era: StoryEra
    private let settingNote: String
    /// The words that name this story's clues (see `clueWordPattern`), or nil.
    private let clueWords: String?
    /// True for a Romance: the prompts, the recap and the "person responsible" checks are Mystery's, so they change.
    private let isRomance: Bool
    /// True for a Fantasy or a Science Fiction: the cast is the hero, a mentor, a companion and a guardian/keeper, and nobody is hidden.
    /// (A Science Fiction shares every Fantasy check; `isScifi` only changes the wording of the prompts and the place lists.)
    private let isFantasy: Bool
    /// True for a Science Fiction (also counted as `isFantasy` above).
    private let isScifi: Bool
    /// True for a Science Fiction, an Adventure or a Horror: the genres that share the Science Fiction engine (also counted as `isFantasy` above).
    private let isJourney: Bool
    private let isAdventure: Bool
    private let isHorror: Bool
    /// The genre's name in a prompt and the prefix of its pools ("science fiction" and "x", "adventure" and "a", "horror" and "h").
    private let journeyName: String
    private let journeyPrefix: String
    /// The keys of the cast in `TemplateCharacterProfile.traits`, in the order the prompts list them.
    private var castKeys: [String] {
        isFantasy ? ["hero", "mentor", "companion", "guardian"] : (isRomance ? ["hero", "partner", "friend", "other"] : ["hero", "ally", "decoy", "culprit"])
    }

    /// What happened at each slot, in the order the slots were reached.
    private(set) var traces: [SlotTrace] = []

    init(state: TemplateStoryState, setting: String, mood: String, partNumber: Int, partTitle: String, values: [String: String], earlierText: String) {
        self.state = state
        self.setting = setting
        self.mood = mood
        self.partNumber = partNumber
        self.partTitle = partTitle
        self.values = values
        self.earlierText = earlierText
        let timeframe = values["#timeframe"] ?? ""
        let era = StoryEra(timeframe: timeframe)
        self.era = era
        var note = ""
        if let detail = values["#settingdetail"], !detail.isEmpty { note += " More about the setting: \(detail)." }
        if !timeframe.isEmpty { note += " " + era.promptRule(timeframe: timeframe) }
        self.settingNote = note
        self.isRomance = state.isRomance
        self.isFantasy = state.isFantasy || state.isJourney
        self.isScifi = state.isScifi
        self.isJourney = state.isJourney
        self.isAdventure = state.isAdventure
        self.isHorror = state.isHorror
        self.journeyName = state.journeyGenre.name
        self.journeyPrefix = state.journeyGenre.prefix
        self.clueWords = (state.isRomance || state.isFantasy || state.isJourney) ? nil : Self.clueWordPattern(for: state.mystery)
    }

    // MARK: The model call

    func complete(_ request: SlotRequest) async -> String? {
        let slot = request.slot
        var trace = SlotTrace(partNumber: partNumber, slotID: slot.id, tier: slot.tier, priority: Self.priorityName(slot.priority))
        let startedAt = Date()
        let result = await run(request, trace: &trace)
        trace.seconds = Date().timeIntervalSince(startedAt)
        traces.append(trace)
        TemplateRunStats.shared.record(trace)
        return result
    }

    private func run(_ request: SlotRequest, trace: inout SlotTrace) async -> String? {
        let slot = request.slot
        switch AppConfig.localTemplateElaboration {
        case .off:
            trace.note = "elaboration is off"
            return nil
        case .light:
            guard slot.priority == .must else { trace.note = "elaboration is light and this slot is not a must"; return nil }
        case .full:
            break
        }
        guard consecutiveModelErrors < 2 else { trace.note = "the model failed twice in a row earlier in this part"; return nil }

        let system = systemPrompt(for: request)
        let userMessage = userInstruction(for: request)
        let prefill = Self.prefill(for: request)
        if AppConfig.logTemplatePrompts {
            if !promptLogged {
                promptLogged = true
                print("\(Self.logTag) p\(partNumber) SYSTEM PROMPT: \(system)")
            }
            print("\(Self.logTag) p\(partNumber) [\(slot.id)] INSTRUCTION: \(userMessage)\n\(Self.logTag) p\(partNumber) [\(slot.id)] PREFILL ENDS: ...\(String(prefill.suffix(160)).replacingOccurrences(of: "\n", with: "\\n"))")
        }

        let temperatures: [Float] = AppConfig.localSlotTemperatures.isEmpty ? [0.7] : AppConfig.localSlotTemperatures
        for (index, temperature) in temperatures.enumerated() {
            let attempt = index + 1
            var parameters = GenerateParameters(maxTokens: min(40 + 55 * slot.sentences + (slot.isSpeech ? 10 : 0), 190), temperature: temperature)
            parameters.topP = AppConfig.localStoryTopP
            parameters.topK = AppConfig.localStoryTopK
            parameters.repetitionPenalty = AppConfig.localStoryRepetitionPenalty
            parameters.repetitionContextSize = AppConfig.localStoryRepetitionContextSize
            let tryStart = Date()
            let raw: String
            do {
                raw = try await MLXModelProvider.shared.respond(
                    continuing: prefill,
                    to: userMessage,
                    instructions: system,
                    generateParameters: parameters,
                    minNewTokens: 3,
                    stopAfterSentences: slot.sentences,
                    stopAtBlankLine: true
                )
                consecutiveModelErrors = 0
            } catch {
                consecutiveModelErrors += 1
                let seconds = Date().timeIntervalSince(tryStart)
                trace.attempts.append(AttemptTrace(number: attempt, temperature: temperature, seconds: seconds, raw: "\(error)", verdict: "error"))
                logAttempt(slot: slot, attempt: attempt, seconds: seconds, raw: "\(error)", verdict: "the model call failed")
                if consecutiveModelErrors >= 2 { trace.note = "the model call failed twice"; return nil }
                continue
            }
            let seconds = Date().timeIntervalSince(tryStart)
            switch check(raw: raw, request: request) {
            case .accepted(let words, let repaired, let note):
                var verdict = repaired ? "accepted (he/she wording replaced with names)" : "accepted"
                if let note { verdict += " (\(note))" }
                trace.attempts.append(AttemptTrace(number: attempt, temperature: temperature, seconds: seconds, raw: raw, verdict: verdict))
                trace.usedModel = true
                logAttempt(slot: slot, attempt: attempt, seconds: seconds, raw: raw, verdict: verdict, words: words)
                return words
            case .rejected(let reason):
                trace.attempts.append(AttemptTrace(number: attempt, temperature: temperature, seconds: seconds, raw: raw, verdict: "rejected: \(reason)"))
                logAttempt(slot: slot, attempt: attempt, seconds: seconds, raw: raw, verdict: "rejected: \(reason)")
            }
        }
        trace.note = "three tries failed the checks"
        return nil
    }

    private func logAttempt(slot: TemplateSlot, attempt: Int, seconds: Double, raw: String, verdict: String, words: String? = nil) {
        if verdict.hasPrefix("accepted") {
            TemplateMarkupLog.shared.addAccepted("Slot \(slot.id)", [words ?? ""], seconds: seconds)
        } else {
            TemplateMarkupLog.shared.addRejected("Slot \(slot.id)", value: nil, reason: verdict.hasPrefix("rejected: ") ? String(verdict.dropFirst("rejected: ".count)) : verdict, seconds: seconds)
        }
        guard AppConfig.logTemplateRun else { return }
        let reply = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\n", with: "\\n")
        print("\(Self.logTag) p\(partNumber) [\(slot.id)] try \(attempt) (\(String(format: "%.1f", seconds)) s) \(verdict) -- reply: \(reply)")
    }

    private static func priorityName(_ priority: TemplateSlot.Priority) -> String {
        switch priority {
        case .must: return "must"
        case .should: return "should"
        case .may: return "may"
        }
    }

    // MARK: Prompts

    private func systemPrompt(for request: SlotRequest) -> String {
        let m = state.mystery
        // The cast, with the gender of the people whose gender is known (the hero's is not).
        func person(_ name: String, _ role: String) -> String {
            switch m.gender(of: name) {
            case "woman": return "\(name) is \(role), a woman."
            case "man": return "\(name) is \(role), a man."
            default: return "\(name) is \(role)."
            }
        }
        // "One specific sensory detail in each passage" belongs to the slots that describe the surroundings.
        // Sent to the others it made them add a scent or a texture to a thought about the hero's breath.
        let sensory = request.slot.tier.uppercased() == "D" ? " with one specific sensory detail (a sound, a smell, a texture) in each passage" : ""
        var prompt = "You write a \(mood) \(isJourney ? journeyName : (isFantasy ? "fantasy" : (isRomance ? "romance" : "mystery"))) story for all ages, one passage at a time. The story so far is already written at the start of your reply; you only continue it with what you are asked for, in plain, concrete past-tense prose\(sensory). Use at most one simple comparison, and never compare anything to art, music, magic or spirits. Sentences may be 12 to 25 words long. \(LocalLLMGuard.templatePromptSafetyLine)"
        let heroGender = m.gender(of: m.hero)
        var heroText: String
        switch heroGender {
        case "woman": heroText = "\(m.hero) is the hero, a woman."
        case "man": heroText = "\(m.hero) is the hero, a man."
        default: heroText = "\(m.hero) is the hero."
        }
        // A Science Fiction hero with a job the reader typed: the prompt says so, and a machine hero is written as one.
        if isJourney, let job = m.scifi?.heroJobText, !job.isEmpty {
            heroText = String(heroText.dropLast()) + ", " + job + "."
            if m.scifi?.heroIsMachine == true {
                heroText += " \(m.hero) is a machine, not a person, so write of its casing, joints and sensors, never of skin, clothes or breath."
            }
        }
        if isAdventure {
            prompt += " The cast: \(heroText) \(person(m.ally, "the hero's mentor, \(m.allyRole)")) \(person(m.decoy, "the hero's cheerful sidekick, \(m.decoyRole)")) \(person(m.culprit, "the keeper of the temple, \(m.culpritRole), who is strict but fair"))"
        } else if isHorror {
            prompt += " The cast: \(heroText) \(person(m.ally, "the hero's friend, \(m.allyRole)")) \(person(m.decoy, "the hero's friend, \(m.decoyRole)")) \(person(m.culprit, "a sad, lonely figure who means no harm"))"
        } else if isScifi {
            prompt += " The cast: \(heroText) \(person(m.ally, "the hero's mentor, \(m.allyRole)")) \(person(m.decoy, "the hero's companion, \(m.decoyRole)")) \(person(m.culprit, "the keeper of the part the hero needs, \(m.culpritRole), who is strict but fair"))"
        } else if isFantasy {
            prompt += " The cast: \(heroText) \(person(m.ally, "the hero's mentor, \(m.allyRole)")) \(person(m.decoy, "the hero's companion on the road, \(m.decoyRole)")) \(person(m.culprit, "the keeper of what the hero seeks, \(m.culpritRole), who is stern but fair"))"
        } else if isRomance {
            prompt += " The cast: \(heroText) \(person(m.ally, "the hero's love interest, \(m.allyRole)")) \(person(m.decoy, "the hero's friend, \(m.decoyRole)")) \(person(m.culprit, "the love interest's cousin"))"
        } else {
            prompt += " The cast: \(heroText) \(person(m.ally, m.allyRole)) \(person(m.decoy, m.decoyRole)) \(person(m.culprit, m.culpritRole))"
        }
        prompt += " The story takes place in \(setting).\(settingNote)" + ((isRomance || isFantasy) ? "" : " The missing thing is \(m.item).")
        prompt += " Use only these people and never add another person, whether named or not (no strangers, no police, no crowds). Never name a new place or a new object that matters to the \((isRomance || isFantasy) ? "story" : "case")."
        if heroGender != nil {
            prompt += " Everyone may be called by name or by the right pronoun for their gender."
        } else {
            prompt += " Refer to \(m.hero) by name only, never with he, she, him or her. Other people may be called by name or by the right pronoun for their gender."
        }
        let about = TemplateCharacters.promptLine(m.character, order: castKeys)
        if !about.isEmpty { prompt += " " + about }
        if isAdventure {
            prompt += " Do not use numbers, lists, brackets or quotation marks. Never explain the journey, the tool or what anyone learns unless you are told to; write feelings, manner and small details only. Never add traps, treasure, creatures, magic, weapons or dangers of your own. Keep it light, brisk and suitable for everyone."
        } else if isHorror {
            prompt += " Do not use numbers, lists, brackets or quotation marks. Never explain what has happened or why unless you are told to; write feelings, manner and small details only. Never add monsters, blood, injuries, weapons, death or dangers of your own, and never describe anything gruesome. Keep it eerie but gentle, with no violence, and suitable for everyone."
        } else if isScifi {
            prompt += " Do not use numbers, lists, brackets or quotation marks. Never explain the mission, the gadget or what anyone learns unless you are told to; write feelings, manner and small details only. Never add machines, aliens, creatures, weapons or dangers of your own. Keep it calm, hopeful and suitable for everyone."
        } else if isFantasy {
            prompt += " Do not use numbers, lists, brackets or quotation marks. Never explain the quest, the gift or what anyone learns unless you are told to; write feelings, manner and small details only. Never add magic, creatures, powers or dangers of your own. Keep it warm, gentle and suitable for everyone."
        } else if isRomance {
            prompt += " Do not use numbers, lists, brackets or quotation marks. Never explain a secret, a plan or a misunderstanding unless you are told to; write feelings, manner and small details only. Keep it warm, gentle and suitable for everyone."
        } else {
            prompt += " Do not use numbers, lists, brackets or quotation marks. Do not say who took the missing thing unless you are told to. Keep it suitable for everyone."
        }
        prompt += " Never repeat a sentence, phrase or image that has already been used in the story."
        // Words the story has used enough, and the one kind of weather it has.
        let storySoFar = earlierText + "\n" + request.pieceSoFar
        let usedUp = Self.wordCaps.filter { $0.cap > 0 && Self.count($0.pattern, in: storySoFar) >= $0.cap }.map { $0.name }
        if !usedUp.isEmpty { prompt += " Do not use these words, they have been used enough: " + usedUp.joined(separator: ", ") + "." }
        // The weather is mentioned only to the slots that describe the surroundings (tier D). Telling the
        // other slots "the weather is rainy" made the model write a stray rain sentence in every one of
        // them; the checks still reject a change of weather.
        let describesSurroundings = request.slot.tier.uppercased() == "D"
        let weatherKinds = describesSurroundings ? Self.weatherFamilies.filter { Self.count($0.pattern, in: storySoFar) > 0 }.map { $0.name } : []
        if weatherKinds.count == 1, let kind = weatherKinds.first {
            let word = kind == "rain" ? "rainy" : (kind == "snow" ? "snowy" : (kind == "sun" ? "sunny" : "foggy"))
            prompt += " The weather in this story is \(word); do not describe any other weather."
        }
        let recap = storyRecap(includeWeather: describesSurroundings)
        if !recap.isEmpty { prompt += " " + recap }
        return prompt
    }

    /// A short, code-written summary of the story so far (not the story's own sentences, which a
    /// small model copies): who asked for help, the clues found, and which weather or light
    /// has already been described.
    private func storyRecap(includeWeather: Bool) -> String {
        guard partNumber > 1 else { return "" }
        let m = state.mystery
        var facts: [String] = []
        if isAdventure {
            facts.append("\(m.ally) brought \(m.hero) an old map to a hidden prize in \(m.places.last ?? "a faraway place"), and \(m.hero) set out")
            if partNumber >= 3 { facts.append("\(m.decoy), the cheerful sidekick, is travelling with \(m.hero)") }
            if partNumber >= 4 { facts.append("\(m.culprit), \(m.culpritRole), has long watched over the prize") }
        } else if isHorror {
            facts.append("\(m.hero) and two friends are spending a weekend away at a place with an old warning about it")
            if partNumber >= 3 { facts.append("\(m.decoy) has vanished") }
            if partNumber >= 4 { facts.append("\(m.ally) has vanished too, and \(m.hero) is alone") }
        } else if isScifi {
            facts.append("\(m.ally) sent \(m.hero) to fetch a vital part from \(m.places.last ?? "the stores"), to help end the crisis")
            if partNumber >= 3 { facts.append("\(m.decoy) is working alongside \(m.hero)") }
            if partNumber >= 4 { facts.append("\(m.culprit), \(m.culpritRole), keeps the part locked away and follows the safety rules") }
        } else if isFantasy {
            facts.append("\(m.ally) asked \(m.hero) to bring home something precious from \(m.places.last ?? "far away"), and \(m.hero) set out on the road")
            if partNumber >= 3 { facts.append("\(m.decoy) travels with \(m.hero)") }
            if partNumber >= 4 { facts.append("\(m.culprit), \(m.culpritRole), keeps watch over what \(m.hero) seeks") }
        } else if isRomance {
            facts.append("\(m.hero) met \(m.ally) at \(m.places.first ?? "the square") and very much wants to make a good impression; they agreed to meet again at \(m.places.last ?? "the square")")
            if partNumber >= 3, let belief = m.romance?.belief { facts.append("\(m.hero) wrongly believes \(belief)") }
        } else {
            facts.append("\(m.ally) asked \(m.hero) to find \(m.item), which vanished from \(m.places.first ?? "the house")")
            let proofs = m.proofs ?? []
            for (index, proof) in proofs.enumerated() where partNumber >= index + 3 { facts.append("\(m.hero) has found \(proof)") }
            if partNumber >= 4 { facts.append("\(m.decoy) has been cleared") }
        }
        var recap = "Briefly, so far: " + facts.joined(separator: "; ") + "."
        let weather = includeWeather ? Self.weatherAlreadyUsed(in: earlierText) : []
        if !weather.isEmpty {
            recap += " The weather and light already described: \(weather.joined(separator: ", ")). Describe something different this time."
        }
        return recap
    }

    /// Weather and light words that already appear in the story, so the next passage can vary.
    private static func weatherAlreadyUsed(in text: String) -> [String] {
        let words = ["rain", "storm", "thunder", "wind", "fog", "mist", "snow", "sun", "sunlight", "moon", "moonlight", "stars", "clouds", "neon", "lamplight", "shadows", "twilight", "dusk", "dawn", "drizzle"]
        let lowered = text.lowercased()
        return words.filter { lowered.range(of: "\\b" + $0 + "\\b", options: .regularExpression) != nil }
    }

    private func userInstruction(for request: SlotRequest) -> String {
        let slot = request.slot
        let guide = Self.withoutParentheses(TemplateEvaluator.evaluate(slot.guide, values: values))
        let count = slot.sentences
        let opening: String
        if request.lead.trimmingCharacters(in: .whitespaces).isEmpty {
            opening = count == 1 ? "Write the next sentence of the story." : "Write the next \(Self.number(count)) sentences of the story."
        } else {
            opening = count == 1
                ? "Finish the sentence that is already started at the end of your reply."
                : "Finish the sentence that is already started at the end of your reply, then add \(Self.number(count - 1)) more sentence\(count - 1 == 1 ? "" : "s")."
        }
        let speech = slot.isSpeech ? " Write only the spoken words, with no quotation marks." : ""
        let length = count == 1 ? "exactly one sentence" : "exactly \(Self.number(count)) sentences in all"
        return "Part \(partNumber) of 5 (\(partTitle)). \(opening) \(guide)\(speech) Write \(length), then stop."
    }

    /// A guide's "(such as a, b or c)" made the small model copy the parentheses into its reply, so a parenthesis
    /// becomes a comma-separated phrase in the prompt: "feeling words (such as sank or heavy)." reads
    /// "feeling words, such as sank or heavy." (a further comma follows when more words come after it).
    static func withoutParentheses(_ text: String) -> String {
        guard text.contains("(") else { return text }
        var result = text.replacingOccurrences(of: #"\s*\(([^()]*)\)(?=\s*[A-Za-z])"#, with: ", $1,", options: .regularExpression)
        result = result.replacingOccurrences(of: #"\s*\(([^()]*)\)"#, with: ", $1", options: .regularExpression)
        return result
    }

    private static func number(_ value: Int) -> String {
        ["zero", "one", "two", "three"].indices.contains(value) ? ["zero", "one", "two", "three"][value] : String(value)
    }

    /// The text the model's reply starts with: the piece so far, without trailing spaces.
    static func prefill(for request: SlotRequest) -> String {
        var text = request.pieceSoFar
        while let last = text.last, last == " " || last == "\t" { text.removeLast() }
        return text
    }

    // MARK: The checks

    private enum Verdict {
        /// The words, and whether he/she wording was replaced with names.
        case accepted(String, repaired: Bool, note: String?)
        case rejected(String)
    }

    // Words the model must not use, by kind. All matched as whole words, ignoring case.
    static let unnamedPeople = #"\b(stranger|strangers|police|policeman|policemen|detective|detectives|inspector|officer|sheriff|constable|ghost|ghosts|thief|burglar|robber|villager|villagers|visitor|visitors|customer|customers|passerby|bystander)\b|\b(a|the|dark|shadowy|tall|strange|mysterious|hooded)\s+figures?\b"#
    /// Extra for descriptions of places (tier D): no people at all.
    private static let anyPeople = #"\b(man|men|woman|women|boy|boys|girl|girls|child|children|people|folks|neighbor|neighbors|crowd|guest|guests)\b"#
    private static let metaWords = #"\b(story|chapter|narrator|reader|sentence|paragraph|prompt)\b"#
    /// Extra for the reader's choice in action (tier I): code owns every discovery and answer.
    private static let discoveryWords = #"\b(found|discovered|noticed|noticing|spotted|spotting|observed|observing|saw|learned|realized|realised|uncovered|revealed|understood|answered|replied|said|told|explained|confessed|admitted|whispered|shouted|arrived|appeared|entered|stole|stolen|guilty)\b"#
    /// For a thought slot (`nodiscovery: yes`): no new find may be reported.
    private static let thoughtDiscoveryWords = #"\b(found|discovered|noticed|spotted|saw|uncovered|revealed|noticing|finding)\b"#

    private static let pronounPattern = #"\b(he|she|him|her|hers|his|himself|herself)\b"#

    /// The narration talking about the story's own text ("the odd clue that was just described").
    /// "moved towards the old stone well": the hero's choice is about HOW, not about walking to a new place.
    private static let movesToNewPlace = #"\b(moved|walked|went|crept|stepped|headed|hurried|slipped|wandered|strolled|climbed|descended|made (?:his|her) way)\s+(?:\w+ly\s+)?(?:toward|towards|to|into|through|across|down|up)\s+(?:the|a|an)\s+\w+(?:\s+\w+)?"#

    /// A change in the weather that the story did not plan ("the rain intensified").
    private static let weatherChange = #"\b(intensif\w*|subsid\w*|worsen\w*|let up|cleared up|died down|grew heavier|grew stronger)\b"#

    private static let selfReference = #"\b(just described|described (above|earlier|before)|mentioned (above|earlier|before)|previously (described|mentioned)|as described|as mentioned|the previous (sentence|passage|part))\b"#

    /// Words that are too general to count as the name of a clue.
    private static let genericClueWords: Set<String> = [
        "line", "drop", "smell", "scent", "trace", "pile", "scrap", "piece", "small", "single", "long", "short", "thin", "torn",
        "fresh", "freshly", "faint", "dark", "white", "black", "blue", "red", "yellow", "pale", "warm", "round", "damp", "heavy",
        "silent", "tied", "moved", "left", "open", "opened", "wiped", "clean", "force", "without", "aside", "dragged", "dragging",
        "patch", "sticky", "twisted", "muddy", "thing", "marks", "mark", "grains", "corner", "coat", "handwriting", "lingered",
        "leading", "that", "which", "caught", "away", "ground", "wall", "floor", "air", "near", "beside", "from", "with", "were", "been"
    ]

    /// A pattern for the words that name the story's clues, from their recap lines ("the line of chalk
    /// dust near the old study" gives chalk, dust). Place and cast names are left out. Nil when none.
    /// Strong drink words: a story for everyone does not need them (also used for the model's roles, tasks and palette lines).
    static let allAgesPattern = #"\b(whisk(e)?ys?|rum|vodka|brandy|liquors?|cocktails?|beers?|booze|drunk(en)?|tipsy|moonshine|champagne)\b"#

    private static func clueWordPattern(for m: MysteryCase) -> String? {
        var skip = Set((m.places + m.castNames).flatMap { $0.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init) })
        skip.formUnion(["the", "and", "for"])
        var words = Set<String>()
        for proof in m.proofs ?? [] {
            var text = proof.lowercased()
            if let cut = text.range(of: #"\b(near|beside|by|around|toward|towards|outside|from|in|on|at|leading|caught|across|along)\b"#, options: .regularExpression) {
                text = String(text[..<cut.lowerBound])
            }
            for token in text.split(whereSeparator: { !$0.isLetter }).map(String.init) {
                var word = token
                if word.hasSuffix("s"), word.count > 4 { word = String(word.dropLast()) }
                if word.count >= 4, !genericClueWords.contains(word), !genericClueWords.contains(token), !skip.contains(token), !skip.contains(word) {
                    words.insert(word)
                }
            }
        }
        guard !words.isEmpty else { return nil }
        return "\\b(" + words.sorted().map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|") + ")(s|es)?\\b"
    }

    private static let pluralObject = #"\b(them|themselves|themself)\b"#
    private static let pluralSubject = #"\b(they|their|theirs)\b"#

    /// "offered them a handkerchief", "their eyes" about one person. "They/their" is allowed when two or
    /// more people are named in the sentence (and the person it is about has no known gender to use).
    private func pluralPronounProblem(in sentence: String, lead: String, focusPerson: String?) -> String? {
        if let word = Self.firstMatch(sentence, Self.pluralObject) { return "uses \"\(word)\" for one person" }
        guard let word = Self.firstMatch(sentence, Self.pluralSubject) else { return nil }
        let m = state.mystery
        let named = m.castNames.filter { Self.matches(lead + " " + sentence, "\\b" + NSRegularExpression.escapedPattern(for: $0) + "\\b") }
        if named.count >= 2 { return nil }
        let subject = focusPerson ?? m.hero
        if m.gender(of: subject) == nil && subject == m.hero { return nil }   // an unknown hero is written with "they"
        return "uses \"\(word)\" for one person"
    }

    /// Spoken words must use one of these (the speaker talking about himself or herself, or to someone).
    private static let firstPersonPattern = #"\b(i|i['’](?:m|ve|ll|d)|me|my|mine|we|we['’]re|us|our|ours|you|you['’]re|your|yours|let['’]s)\b"#

    /// Spoken words open like speech (a person talking), not like narration ("It was your reflection.").
    private static let speechOpener = #"^\s*(i|i['’]\w+|we|we['’]\w+|you|you['’]\w+|please|let|don['’]t|do|can|could|would|will|why|what|how|my|our|but|and|so|now|oh|well|yes|still|because|being|having|meeting|seeing|knowing|every|today|tonight)\b"#

    /// For a thought or feeling slot: a thought is not a description of the surroundings or an inspection.
    private static let sceneryWords = #"\b(rain\w*|drizzl\w*|storms?|thunder\w*|winds?|windows?|snow\w*|fog|mist|skys?|clouds?|shadows?|scents?|smell\w*|odor|aroma|light|lights|lamps?|lamplight|sun|sunlight|moon|moonlight|streets?|rooftops?|cobblestones?|pavement|puddles?|gutters?|walls?|floorboards?|ceiling|doorway)\b"#
    private static let examiningWords = #"\b(examin\w*|inspect\w*|studied|studying|scratch\w*|marks?|traced|tracing|cuff|fabric|wool|noticed|noticing|spotted)\b"#

    /// Words the small model leans on. A word may be used at most `cap` times in the whole story
    /// (code text included); a cap of 0 means never. The words that have reached their cap are also
    /// listed in the next prompts, so the model steers away before it is rejected.
    private static let wordCaps: [(pattern: String, name: String, cap: Int)] = [
        (#"\brain\w*"#, "rain", 2), (#"\bscents?\b"#, "scent", 2), (#"\bworn\b"#, "worn", 2),
        (#"\bhowl\w*"#, "howl", 1), (#"\bmournful\w*"#, "mournful", 1), (#"\bmeticulous\w*"#, "meticulously", 1),
        (#"\bwhisper\w*"#, "whisper", 2), (#"\bshadow\w*"#, "shadow", 3), (#"\becho\w*"#, "echo", 2),
        (#"\bdrumm\w*"#, "drumming", 1), (#"\brelentless\w*"#, "relentless", 1), (#"\b(rhythmic\w*|rhythm)\b"#, "rhythm", 1),
        (#"\bglint\w*|\bgleam\w*"#, "gleam", 2), (#"\bsilhouette\w*"#, "silhouette", 1),
        (#"\bslump\w*"#, "slumped", 1), (#"\bnarrow(ed|ing)\b"#, "narrowed", 2), (#"\bhung heavy\b|\bhang heavy\b"#, "hung heavy", 1),
        (#"\blamp-?light\w*"#, "lamplight", 1), (#"\bweathered\b"#, "weathered", 2), (#"\bcalloused\b"#, "calloused", 1),
        (#"\bflicker\w*"#, "flickering", 1), (#"\bmelanchol\w*"#, "melancholy", 1),
        (#"\bslightly\b"#, "slightly", 2), (#"\barrang(e|es|ed|ing)\b"#, "arranging", 2), (#"\binstinctive\w*"#, "instinctively", 1),
        (#"\blike (a|an|the)\s"#, "a comparison", 2), (#"\bhammer\w*"#, "hammered", 0), (#"\b(twilight|dusk|dawn|sunset|sunrise|midnight|nightfall|moonlight|moonlit|starlit)\b"#, "a time of day", 0),
        (#"\bimpressionistic\b|\btapestry\b|\bsymphony\b|\bpalpable\b|\bprofound\w*|\bakin\b|\btestament\b|\bwatercolou?r\b"#, "a stock phrase", 0)
    ]

    /// One kind of weather per story: once the story has rain, snow or full sun do not appear.
    private static let weatherFamilies: [(name: String, pattern: String)] = [
        ("rain", #"\b(rain\w*|drizzl\w*|downpour|storms?|stormy|thunder\w*|lightning|puddles?|showers?)\b"#),
        ("snow", #"\b(snow\w*|sleet|frost\w*|frozen|ice|icy|blizzard|flurries)\b"#),
        ("sun", #"\b(sun|sunlight|sunshine|sunny|sunbeams?|sunrise|sunset)\b"#),
        ("fog", #"\b(fog\w*|mist(?:y|s|ing)?|haze|hazy)\b"#)
    ]

    static func count(_ pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    private func overusedWord(in sentence: String, background: String, earlierInReply: [String]) -> String? {
        let used = background + " " + earlierInReply.joined(separator: " ")
        for entry in Self.wordCaps {
            let now = Self.count(entry.pattern, in: sentence)
            if now == 0 { continue }
            if Self.count(entry.pattern, in: used) + now > entry.cap { return "overused word (\(entry.name))" }
        }
        return nil
    }

    /// The families of words for a time of day, for `timeOfDayProblem`.
    private static let timeFamilies: [(name: String, pattern: String)] = [
        ("morning", #"\b(morning|sunrise|daybreak)\b"#),
        ("afternoon", #"\b(afternoon|midday|noon)\b"#),
        ("evening", #"\b(evening|dusk|sunset|twilight)\b"#),
        ("night", #"\b(night|nighttime|midnight|moonlit)\b"#)
    ]

    /// A surroundings sentence may not name a different time of day than the one the story opened with
    /// ("a still evening" and then "the afternoon sun"). The ending (part 5) may move to the end of the day.
    private func timeOfDayProblem(in sentence: String, background: String) -> String? {
        // (A Romance spans two days -- the day they meet and the day of the mix-up -- so only its first part is checked.)
        guard partNumber < 5, !((isRomance || isFantasy) && partNumber > 1),
              let regex = try? NSRegularExpression(pattern: #"\b(?:a|an|the)\s+(?:[a-z]+\s+)?(morning|afternoon|evening)\b"#, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: background, range: NSRange(location: 0, length: (background as NSString).length)) else { return nil }
        let opening = (background as NSString).substring(with: match.range(at: 1)).lowercased()
        for family in Self.timeFamilies where family.name != opening {
            if opening == "evening" && family.name == "night" { continue }
            if let word = Self.firstMatch(sentence, family.pattern) { return "contradicts the time of day (\(word), but it is the \(opening))" }
        }
        return nil
    }

    private func weatherProblem(in sentence: String, background: String) -> String? {
        let here = Self.weatherFamilies.filter { Self.count($0.pattern, in: sentence) > 0 }.map { $0.name }
        if here.isEmpty { return nil }
        if here.count > 1 && Set(here) != Set(["rain", "fog"]) { return "mixes weather (\(here.joined(separator: " and ")))" }
        let story = Set(Self.weatherFamilies.filter { Self.count($0.pattern, in: background) > 0 }.map { $0.name })
        for family in here where !story.isEmpty && !story.contains(family) {
            if family == "fog" && story.contains("rain") { continue }
            if family == "rain" && story.contains("fog") { continue }
            if family == "sun" && partNumber >= 5 { continue }
            return "changes the weather (\(family) after \(story.sorted().joined(separator: " and ")))"
        }
        return nil
    }

    /// Words after "her" that show it is an object ("told her to", "gave her a") and not a
    /// possessive ("her eyes").
    private static let afterObjectHer: Set<String> = [
        "and", "to", "for", "with", "from", "in", "on", "at", "that", "as", "but", "when", "while", "if", "about",
        "back", "up", "down", "out", "over", "away", "off", "by", "into", "of", "then", "so", "or", "because",
        "a", "an", "the", "some", "one"
    ]

    /// Past-tense verbs that change when "he" or "she" becomes "they".
    private static let theyVerbs: [String: String] = [
        "was": "were", "has": "have", "is": "are", "does": "do",
        "wasn't": "weren't", "hasn't": "haven't", "isn't": "aren't", "doesn't": "don't"
    ]

    /// Makes the model's he/she/him/her/his safe.
    /// - A pronoun that clearly belongs to ONE cast member whose gender is known (the sentence
    ///   names exactly one woman for "she"/"her", or one man for "he"/"him"/"his") is kept
    ///   ("Winifred adjusted her spectacles"); a subject pronoun at the start of a sentence
    ///   becomes that person's name.
    /// - Anything else stays neutral about the hero (whose gender is not known): he/she become the
    ///   sentence's subject name, or "they" when the hero's name is already in the sentence
    ///   ("knowing they had brought order"), his/her (possessive) become "their", him/her
    ///   (object) become the other person in the sentence or "them".
    /// Returns nil when it cannot do that safely (hers, himself, herself).
    /// - current: the sentence as it will read, including the template's lead when it continues one.
    /// - previous: the text before it, to find the subject when the sentence starts with a pronoun.
    /// - genders: the known gender ("woman" or "man") of cast members, by name.
    static func replacingPronouns(in sentence: String, current: String, previous: String, hero: String, cast: [String], genders: [String: String] = [:], focus: String? = nil) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pronounPattern, options: [.caseInsensitive]) else { return nil }
        let ns = sentence as NSString
        let matches = regex.matches(in: sentence, range: NSRange(location: 0, length: ns.length))
        if matches.isEmpty { return sentence }

        func firstWord(_ text: String) -> String? {
            text.split(whereSeparator: { !$0.isLetter && $0 != "'" }).first.map(String.init)
        }
        func castName(_ word: String?) -> String? {
            guard var word else { return nil }
            // "Zora's hands ..." (a template lead such as "Zora's") starts with Zora.
            for suffix in ["'s", "\u{2019}s"] where word.hasSuffix(suffix) { word = String(word.dropLast(suffix.count)) }
            return cast.first { $0.lowercased() == word.lowercased() }
        }
        func mentions(_ text: String, _ name: String) -> Bool {
            text.range(of: "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b", options: .regularExpression) != nil
        }
        // Everything in this sentence before the pronoun includes the template's lead-in.
        let leadPart = current.hasSuffix(sentence) ? String(current.dropLast(sentence.count)) : ""
        let whole = leadPart + sentence
        var subject = castName(firstWord(current))
        if subject == nil, let firstPronoun = matches.first {
            // "The baker, Dalton, returned, offering him ...": the first cast name before the
            // pronoun does the action.
            let limit = (leadPart as NSString).length + firstPronoun.range.location
            let wholeNS = whole as NSString
            var best: (name: String, at: Int)?
            for name in cast {
                let range = wholeNS.range(of: "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b", options: .regularExpression)
                if range.location != NSNotFound, range.location < limit, best == nil || range.location < best!.at {
                    best = (name, range.location)
                }
            }
            subject = best?.name
        }
        if subject == nil, let focus, cast.contains(focus) { subject = focus }   // the person the slot is about
        if subject == nil {
            subject = castName(sentences(in: previous, limit: 60).last.flatMap(firstWord))
        }
        let subjectName = subject ?? hero

        var result = ""
        var cursor = 0
        for match in matches {
            let word = ns.substring(with: match.range)
            let lower = word.lowercased()
            if ["hers", "himself", "herself"].contains(lower) { return nil }
            let after = ns.substring(from: match.range.location + match.range.length)
            let nextWord = String(after.drop(while: { $0 == " " }).prefix(while: { $0.isLetter || $0 == "'" })).lowercased()
            let beforeText = leadPart + result + ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))   // as already rewritten
            var resumeAt = match.range.location + match.range.length

            // Whom does the pronoun belong to, when the cast member's gender is known?
            let pronounGender = ["he", "him", "his"].contains(lower) ? "man" : "woman"
            // A subject he/she means someone the reader has already met in this sentence (names
            // that come later do not count); other forms look at the whole sentence.
            let isSubjectForm = lower == "he" || lower == "she"
            // A possessive "his"/"her" in a sentence whose subject is the hero (gender unknown) belongs to the hero, not to
            // someone of that gender named LATER in the sentence or elsewhere in the part: only names before it count, and
            // the "only one man has appeared" rule is skipped, so the pronoun becomes "their".
            let isPossessiveForm = lower == "his" || (lower == "her" && !(nextWord.isEmpty || afterObjectHer.contains(nextWord)))
            let heroSubjectUnknown = isPossessiveForm && subjectName == hero && genders[hero] == nil
            let scopeText = (isSubjectForm || heroSubjectUnknown) ? beforeText : whole
            let namedOfGender = cast.filter { genders[$0] == pronounGender && mentions(scopeText, $0) }
            let castOfGender = cast.filter { genders[$0] == pronounGender }
            // "him" / "her" as an object: the person doing the action in this sentence is not the
            // one the pronoun stands for ("Dalton offered him a donut" is not Dalton).
            let isObjectCase = lower == "him" || (lower == "her" && (nextWord.isEmpty || afterObjectHer.contains(nextWord)))
            // "a peace that warmed him": a clause word between the name and the pronoun means the
            // pronoun is the earlier-named person again, not the doer of this clause.
            func pronounIsInNewClause(_ name: String) -> Bool {
                let wholeNS = whole as NSString
                let limit = (leadPart as NSString).length + match.range.location
                var lastEnd = -1
                var searchFrom = 0
                while searchFrom < limit {
                    let range = wholeNS.range(of: "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b", options: .regularExpression,
                                              range: NSRange(location: searchFrom, length: limit - searchFrom))
                    if range.location == NSNotFound { break }
                    lastEnd = range.location + range.length
                    searchFrom = lastEnd
                }
                guard lastEnd >= 0, lastEnd <= limit else { return false }
                let between = wholeNS.substring(with: NSRange(location: lastEnd, length: limit - lastEnd))
                return Self.matches(between, "\\b(that|which|who|whom|whose|as|while|when|because|until|before|after|so)\\b")
            }
            var owner: String?
            if isObjectCase {
                if namedOfGender.isEmpty, let subject, genders[subject] == pronounGender { owner = subject }
                else if namedOfGender.count == 1, pronounIsInNewClause(namedOfGender[0]) { owner = namedOfGender[0] }
                else if namedOfGender.count == 1, namedOfGender[0] == subjectName, genders[subjectName] == pronounGender,
                        Self.endsWithSpatialWord(beforeText) { owner = subjectName }   // "a stillness settling within him"
            } else if namedOfGender.count == 1 {
                owner = namedOfGender[0]
            } else if namedOfGender.isEmpty {
                // Nobody of that gender is named yet: the sentence's subject (the slot's person, the
                // person of the earlier sentence, else the hero), or, when only one person in the
                // whole cast has that gender, that person.
                // An unknown-gender hero is never swapped for the one other person of that gender:
                // the model may well mean the hero, so that case stays neutral.
                let heroUnknown = subjectName == hero && genders[subjectName] == nil
                if genders[subjectName] == pronounGender { owner = subjectName }
                else if castOfGender.count == 1, !heroUnknown { owner = castOfGender[0] }
            } else if namedOfGender.count > 1, ["his", "her"].contains(lower), let subject, namedOfGender.contains(subject) {
                owner = subject   // "Dalton offered Jimmy his hand": the one doing the action
            }

            // The slot's own person, when that person has this pronoun's gender and no one else
            // of that gender is named: "he" / "his" / "she" / "her" (not an object "him"/"her").
            if owner == nil, !isObjectCase, let focus, genders[focus] == pronounGender, cast.contains(focus),
               namedOfGender.isEmpty || namedOfGender.contains(focus) {
                owner = focus
            }
            // Only one person of that gender has appeared in the story or this sentence so far.
            if owner == nil, !heroSubjectUnknown {
                let appeared = castOfGender.filter { name in
                    mentions(previous, name) || mentions(whole, name)
                        || (isObjectCase ? false : mentions(leadPart, name))
                }.filter { !(isObjectCase && $0 == subjectName && !Self.endsWithSpatialWord(beforeText)) }
                if appeared.count == 1 { owner = appeared[0] }
            }
            // "as he realized the weight of her words" in a slot about a man: with several women in
            // the cast and none named here, the woman is the hero when the hero is one.
            if owner == nil, !isObjectCase, ["his", "her"].contains(lower), hero != subjectName,
               genders[hero] == pronounGender, let subjectGender = genders[subjectName], subjectGender != pronounGender {
                owner = hero
            }
            // The hero's gender is known: never fall back to "they", "them" or "their" for anyone.
            let heroKnown = genders[hero] != nil

            var replacement: String
            if let owner {
                switch lower {
                case "he", "she":
                    // Keep it when the person is already named, or already referred to by a
                    // pronoun, earlier in the sentence ("His shoulders slumped as he thought"),
                    // or when the sentence goes on from one that was about this person alone
                    // ("Kevin frowned. He ..."). Only otherwise is the name written out.
                    let referredTo = mentions(beforeText, owner)
                        || Self.matches(beforeText, pronounGender == "man" ? "\\b(he|his|him)\\b" : "\\b(she|her)\\b")
                    let atSentenceStart = leadPart.isEmpty && ns.substring(to: match.range.location).trimmingCharacters(in: .whitespaces).isEmpty
                    let continuesPrevious = atSentenceStart && Self.previousSentenceIsAbout(owner, in: previous, cast: cast, genders: genders)
                    replacement = (referredTo || continuesPrevious) ? word : owner
                default:
                    replacement = word   // him, her, his: kept
                }
            } else {
                switch lower {
                case "he", "she":
                    if subjectName == hero, mentions(beforeText, hero) {
                        if heroKnown { return nil }
                        replacement = "they"
                        let trimmed = after.drop(while: { $0 == " " })
                        let verb = String(trimmed.prefix(while: { $0.isLetter || $0 == "'" || $0 == "\u{2019}" }))
                        let key = verb.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
                        if let fixed = theyVerbs[key] {
                            replacement += " " + fixed
                            resumeAt += (after as NSString).length - (String(trimmed.dropFirst(verb.count)) as NSString).length
                        }
                    } else {
                        replacement = subjectName
                    }
                case "his":
                    if (genders[subjectName] == nil && heroKnown) || (genders[subjectName] != nil && genders[subjectName] != pronounGender) { return nil }
                    replacement = genders[subjectName] != nil ? subjectName + "'s" : "their"
                default: // him, her
                    if isObjectCase {
                        let others = cast.filter { $0 != subjectName && mentions(sentence, $0) && (genders[$0] == nil || genders[$0] == pronounGender) }
                        if let other = others.first { replacement = other }
                        else if subjectName != hero { replacement = hero }
                        else if heroKnown { return nil }
                        else { replacement = "them" }
                    } else {
                        if (genders[subjectName] == nil && heroKnown) || (genders[subjectName] != nil && genders[subjectName] != pronounGender) { return nil }
                        replacement = genders[subjectName] != nil ? subjectName + "'s" : "their"
                    }
                }
                if replacement == "their" || replacement == "they", let first = word.first, first.isUppercase {
                    replacement = replacement.prefix(1).uppercased() + replacement.dropFirst()
                }
            }
            result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor)) + replacement
            cursor = resumeAt
        }
        result += ns.substring(from: cursor)
        return result
    }

    /// Words after which "him"/"her" means the person the sentence is about ("settling within him").
    private static let spatialWords: Set<String> = ["within", "inside", "around", "beside", "beneath", "below", "behind", "above", "over", "upon", "through", "across", "beyond", "near"]

    private static func endsWithSpatialWord(_ text: String) -> Bool {
        guard let last = text.split(whereSeparator: { !$0.isLetter }).last else { return false }
        return spatialWords.contains(last.lowercased())
    }

    /// True when the last sentence of `previous` is about `owner` alone among the cast of that
    /// gender (it starts with the name, or names no one else of that gender), so a "he"/"she"
    /// that starts the next sentence can only mean `owner`.
    static func previousSentenceIsAbout(_ owner: String, in previous: String, cast: [String], genders: [String: String]) -> Bool {
        guard let gender = genders[owner], let last = sentences(in: previous, limit: 60).last else { return false }
        if last.contains("\"") || last.contains("\u{201C}") || last.contains("\u{201D}") { return false }
        func names(_ name: String) -> Bool { matches(last, "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b") }
        let pronouns = gender == "man" ? "\\b(he|his|him)\\b" : "\\b(she|her)\\b"
        guard names(owner) || matches(last, pronouns) else { return false }
        // Another person of the same gender in that sentence ("Pilar ... and Nancy told Pilar the tale") makes "She" ambiguous, so the
        // sentence is not about one person. Only a possessive ("Jack's cousin") does not count as being named.
        func namedAsPerson(_ name: String) -> Bool {
            matches(last, "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b(?!['\u{2019}]s)")
        }
        return !cast.contains { $0 != owner && genders[$0] == gender && namedAsPerson($0) }
    }

    private func check(raw: String, request: SlotRequest) -> Verdict {
        let slot = request.slot
        // Line breaks inside the reply become spaces: a model often puts its second sentence on a
        // new line, and the sentence limit already stops it from writing more than was asked.
        var text = raw.replacingOccurrences(of: "\r", with: "")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        // Words the model leans on are swapped or dropped first (calloused -> rough, slightly gone), so the
        // word caps below only see what code cannot fix.
        text = LocalLLMGuard.withSwappedWords(text).text
        if slot.isSpeech {
            while let first = text.first, "\"\u{201C}\u{201D}".contains(first) { text.removeFirst() }
        }
        let found = Self.sentences(in: text, limit: slot.sentences)
        guard !found.isEmpty else { return .rejected("no complete sentence") }

        let startsSentence = slot.isSpeech || request.lead.trimmingCharacters(in: .whitespaces).isEmpty
        // A reply that continues a sentence starts with a word ("'s scarf" after a name would read
        // "Magnus 's scarf"; a dash is a different kind of sentence).
        if !startsSentence, let firstCharacter = found.first?.first, "'\u{2019}\u{2013}\u{2014}-".contains(firstCharacter) {
            return .rejected("starts with a mark instead of a word")
        }
        let culpritName = state.mystery.culprit
        let cast = Set(state.mystery.castNames.map { $0.lowercased() })
        let background = request.pieceSoFar + "\n" + earlierText
        let traitLines = TemplateCharacters.promptLine(state.mystery.character, order: castKeys)
        var allowed = cast.union(["north", "south", "east", "west"])   // "the North Side" is atmosphere, not a plot place
        for source in [background, setting] {
            for token in source.split(whereSeparator: { !$0.isLetter }) where token.first?.isUppercase == true {
                allowed.insert(token.lowercased())
            }
        }

        // What was written before this slot's own words (for working out who "she" means).
        var before = request.pieceSoFar
        if !startsSentence, before.hasSuffix(request.lead) { before = String(before.dropLast(request.lead.count)) }

        // The person this slot is about (its first `mention` option that is a cast member), so a
        // reply that starts with "She ..." is attached to that person and not to the hero.
        var focusPerson: String?
        if !slot.about.isEmpty {
            let aboutName = TemplateEvaluator.evaluate(slot.about, values: values).trimmingCharacters(in: .whitespaces)
            if state.mystery.castNames.contains(aboutName) { focusPerson = aboutName }
        }
        if focusPerson == nil, !slot.mention.isEmpty {
            let options = TemplateEvaluator.evaluate(slot.mention, values: values).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            focusPerson = options.first { state.mystery.castNames.contains($0) }
        }
        var accepted: [String] = []
        var repairedAny = false
        // A later sentence that fails a check is dropped, and the reply stands with the sentences
        // before it (a small model often writes a good sentence and then a stray one about the weather).
        var droppedNote: String?
        for (index, original) in found.enumerated() {
            var sentence = original
            // "offered them a handkerchief", "their eyes" for one person: every person in this
            // story has a name and a known (or a "he/she is repaired") gender, so a plural pronoun
            // is a slip. Allowed only for "they/their" when two or more people are named.
            if !slot.isSpeech, let reason = pluralPronounProblem(in: original, lead: index == 0 ? request.lead : "", focusPerson: focusPerson) {
                if index > 0, !accepted.isEmpty { droppedNote = "later sentence dropped: \(reason)"; break }
                return .rejected(reason)
            }
            if Self.matches(sentence, Self.pronounPattern) {
                // The small model writes "she" and "her" for a hero it only knows by name. The app
                // does not know the hero's gender, so these are replaced with names ("their" for
                // "his"/"her"); a pronoun that clearly belongs to a cast member whose gender is
                // known is kept. A sentence that cannot be fixed that way is rejected.
                let current = (index == 0 && !startsSentence ? request.lead : "") + sentence
                // The sentences before this one: the story, then (for a reply that continues the
                // template's sentence) the template's lead glued to the first words written.
                let leadPrefix = (!accepted.isEmpty && !startsSentence) ? request.lead + " " : ""
                let context = before + " " + leadPrefix + accepted.joined(separator: " ")
                guard !slot.isSpeech,
                      let fixed = Self.replacingPronouns(in: sentence, current: current, previous: context, hero: state.mystery.hero,
                                                   cast: state.mystery.castNames, genders: state.mystery.genders ?? [:], focus: focusPerson)
                else {
                    if index > 0, !accepted.isEmpty { droppedNote = "later sentence dropped: he/she wording"; break }
                    return .rejected("he/she wording")
                }
                sentence = fixed
                repairedAny = true
            }
            // A slot about one person stays about that person: no sentence of the reply may start
            // with another member of the cast ("Johnny stared at the counter" under Zeb's description).
            if let focus = focusPerson, !slot.about.isEmpty, index > 0 || startsSentence {
                let firstWord = sentence.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }).first.map(String.init) ?? ""
                var stripped = firstWord
                for suffix in ["'s", "\u{2019}s"] where stripped.hasSuffix(suffix) { stripped = String(stripped.dropLast(suffix.count)) }
                if let other = state.mystery.castNames.first(where: { $0.lowercased() == stripped.lowercased() }), other != focus {
                    if index > 0, !accepted.isEmpty { droppedNote = "later sentence dropped: about \(other)"; break }
                    return .rejected("starts a sentence about someone else (\(other))")
                }
            }
            if index > 0, let focus = focusPerson, !slot.about.isEmpty,
               !Self.matches(sentence, "\\b(he|she|they|his|her|him|them|their|" + NSRegularExpression.escapedPattern(for: focus) + ")\\b") {
                if !accepted.isEmpty { droppedNote = "later sentence dropped: not about \(focus)"; break }
                return .rejected("a later sentence is not about \(focus)")
            }
            if let reason = checkSentence(sentence, isFirst: index == 0, startsSentence: startsSentence, request: request,
                                          allowed: allowed, cast: cast, culpritName: culpritName, background: background, earlierInReply: accepted,
                                          traits: traitLines) {
                if index > 0, !accepted.isEmpty { droppedNote = "later sentence dropped: \(reason)"; break }
                return .rejected(reason)
            }
            accepted.append(sentence)
        }

        let combined = accepted.joined(separator: " ")
        // The reply must name what the slot is about (a person or place in the reader's choice, the
        // person responsible in the accusation ...).
        if !slot.mention.isEmpty {
            let wanted = TemplateEvaluator.evaluate(slot.mention, values: values)
                .split(separator: "|")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            if !wanted.isEmpty {
                let lowered = (request.lead + " " + combined).lowercased()   // the template's lead may already name it
                let named = wanted.contains { Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: $0.lowercased()) + "\\b") }
                if !named { return .rejected("does not name what it is about (\(wanted[0]))") }
            }
        }
        // Spoken words are spoken by someone: in the first or second person, and the speaker does
        // not call himself or herself by name ("Zeb's worried" said by Zeb).
        if slot.isSpeech {
            if !Self.matches(combined, Self.firstPersonPattern) { return .rejected("not spoken in the first or second person") }
            if !Self.matches(combined, Self.speechOpener) { return .rejected("does not open like speech") }
            let speaker = TemplateEvaluator.evaluate(slot.speaker, values: values).trimmingCharacters(in: .whitespaces)
            if !speaker.isEmpty, Self.matches(combined, "\\b" + NSRegularExpression.escapedPattern(for: speaker) + "\\b") {
                return .rejected("the speaker names himself or herself (\(speaker))")
            }
        }
        if !slot.require.isEmpty, !Self.matches(combined, slot.require) { return .rejected("does not say what the slot needs") }
        if !slot.avoid.isEmpty, let word = Self.firstMatch(combined, slot.avoid) { return .rejected("contradicts the lead (\(word))") }
        let wordCount = combined.split(whereSeparator: { $0.isWhitespace }).count
        // A slot that asks for two sentences but ended with one (the second was dropped or never written)
        // needs only half the minimum.
        let minimum = accepted.count < slot.sentences ? min(slot.minWords, max(4, slot.minWords / 2)) : slot.minWords
        if wordCount < minimum { return .rejected("too short (\(wordCount) words)") }
        if wordCount > slot.maxWords { return .rejected("too long (\(wordCount) words)") }
        if let category = LocalLLMGuard.screenOutput(request.lead + combined) { return .rejected("content screen: \(category.rawValue)") }
        if let word = Self.firstMatch(request.lead + combined, Self.allAgesPattern) { return .rejected("not for all ages (\(word))") }

        return .accepted(LocalLLMGuard.withSwappedWords(combined).text, repaired: repairedAny, note: droppedNote)
    }

    /// Returns the reason a sentence fails, or nil when it passes.
    private func checkSentence(_ sentence: String, isFirst: Bool, startsSentence: Bool, request: SlotRequest,
                               allowed: Set<String>, cast: Set<String>, culpritName: String, background: String,
                               earlierInReply: [String], traits: String = "") -> String? {
        let slot = request.slot
        if sentence.contains("\"") || sentence.contains("\u{201C}") || sentence.contains("\u{201D}") { return "quotation marks" }
        if sentence.rangeOfCharacter(from: CharacterSet(charactersIn: "*#_<>[]{}|\\()")) != nil { return "formatting characters" }
        if sentence.rangeOfCharacter(from: .decimalDigits) != nil { return "a number" }
        // (He/she wording was dealt with in `check` before this: kept only where it is clearly right.)
        if !slot.isSpeech, sentence.hasSuffix("?") { return "a question in the narration" }
        if let word = Self.firstMatch(sentence, Self.selfReference) { return "talks about the story's own text (\(word))" }
        if let word = era.anachronism(in: sentence) { return "does not fit the time period (\(word))" }
        // "the whole story" a person tells is not the writing ("listen to the whole story first").
        let forMeta = sentence.replacingOccurrences(of: #"\b(whole|entire|full|real|true|other|his|her|their|my|your|our)\s+stor(y|ies)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
        if let word = Self.firstMatch(forMeta, Self.metaWords) { return "talks about the writing (\(word))" }
        if let word = Self.firstMatch(sentence, Self.unnamedPeople) { return "adds an unnamed person or authority (\(word))" }

        let lowered = sentence.lowercased()
        // (A Romance has no person to keep hidden: its third person is only named by the slots about them.)
        if !slot.allowsCulprit && !isRomance && !isFantasy {
            if !slot.allowsCulpritName,
               Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: culpritName.lowercased()) + "\\b") {
                return "names the person responsible"
            }
            for word in ["culprit", "guilty"] where lowered.contains(word) { return "gives away who is responsible (\(word))" }
        }

        if !slot.allowsItem, let phrase = missingThingNamed(in: lowered) { return "names the missing thing (\(phrase))" }

        switch slot.tier.uppercased() {
        case "D":
            if let word = Self.firstMatch(sentence, Self.anyPeople) { return "a place description mentions people (\(word))" }
            for name in cast where Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: name) + "\\b") {
                return "a place description names a person (\(name))"
            }
            if let phrase = mentionedItem(in: lowered) { return "a place description mentions the missing thing (\(phrase))" }
        case "I":
            if let word = Self.firstMatch(sentence, Self.discoveryWords) { return "reports a discovery or an answer (\(word))" }
            if let word = Self.firstMatch(sentence, Self.anyPeople), word.lowercased() != "neighbors", word.lowercased() != "neighbor" {
                return "adds a person to the choice (\(word))"
            }
            if let phrase = Self.firstMatch(sentence, Self.movesToNewPlace), casePlaceNamed(in: lowered) == nil {
                return "moves to a place the story has not named (\(phrase))"
            }
        default:
            break
        }
        // The clues are code's: the model may not name one anywhere it could report a find.
        if ["I", "C"].contains(slot.tier.uppercased()), let pattern = clueWords, let word = Self.firstMatch(sentence, pattern) {
            return "names a clue (\(word))"
        }
        if slot.noDiscovery, let word = Self.firstMatch(sentence, Self.thoughtDiscoveryWords) {
            return "reports a new discovery (\(word))"
        }
        if slot.thought {
            if let word = Self.firstMatch(sentence, Self.sceneryWords) { return "describes scenery in a thought (\(word))" }
            if let word = Self.firstMatch(sentence, Self.examiningWords) { return "examines something in a thought (\(word))" }
        }
        if let reason = overusedWord(in: sentence, background: background, earlierInReply: earlierInReply) { return reason }
        if let reason = weatherProblem(in: sentence, background: background) { return reason }
        if slot.tier.uppercased() == "D", let reason = timeOfDayProblem(in: sentence, background: background) { return reason }
        if let word = Self.firstMatch(sentence, Self.weatherChange) { return "changes the weather (\(word))" }
        // The hero's choice and the character beats happen where the code has put them: a place of the
        // case that the passage has not named yet is a jump to somewhere else ("in the warehouse" while
        // the hero is on the garden path).
        if ["I", "C"].contains(slot.tier.uppercased()), !slot.guide.contains("{place"),
           let place = casePlaceNamed(in: lowered, forJump: true), !request.pieceSoFar.lowercased().contains(place) {
            return "jumps to a place the passage is not at (\(place))"
        }

        if let reason = checkPlacesAndItems(lowered, background: background.lowercased()) { return reason }

        // Capitalised words: only the cast, words already in the story, or a sentence's first word.
        let tokens = sentence.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let firstWordMayBeCapital = isFirst ? startsSentence : true
        for (index, token) in tokens.enumerated() {
            if index == 0 && firstWordMayBeCapital { continue }
            var word = token.trimmingCharacters(in: .punctuationCharacters)
            for suffix in ["'s", "\u{2019}s"] where word.hasSuffix(suffix) { word = String(word.dropLast(suffix.count)) }
            guard let first = word.first, first.isUppercase, word != "I", !Self.isIContraction(word) else { continue }
            if !allowed.contains(word.lowercased()) { return "new name or place: \(word)" }
        }
        // A sentence that continues the template's must not start with a capital (unless a name).
        if isFirst && !startsSentence, let firstToken = tokens.first {
            let word = firstToken.trimmingCharacters(in: .punctuationCharacters)
            if let first = word.first, first.isUppercase, word != "I", !Self.isIContraction(word), !cast.contains(word.lowercased()) {
                return "starts with a capital in the middle of a sentence (\(word))"
            }
        }
        // A sentence that starts a sentence should read like one.
        if (isFirst ? startsSentence : true), let first = sentence.first, first.isLetter, first.isLowercase {
            return "does not start with a capital"
        }

        if Self.sharesPhrase(sentence, with: background, length: 4) { return "repeats the story" }
        // A reply that copies a stretch of the slot's own instruction back ("..., such as the face, the eyes or the hands") is not a story sentence.
        if Self.sharesPhrase(sentence, with: Self.withoutParentheses(TemplateEvaluator.evaluate(slot.guide, values: values)), length: 6) { return "copies the instruction" }
        // A scenery line that opens the way an earlier part's did ("the air smelled faintly of ...").
        if isFirst, !startsSentence, ["W1", "W2", "W4", "ZW1", "ZW2", "ZW4", "JW1", "JW2", "JW4", "NW1", "NW2", "NW4"].contains(slot.id) {
            let tail = request.lead.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).suffix(2).joined(separator: " ")
            if !tail.isEmpty, Self.sharesPhrase(tail + " " + sentence, with: earlierText, length: 4) { return "repeats an opening used in an earlier part" }
        }
        if !traits.isEmpty, Self.sharesPhrase(sentence, with: traits, length: 4) { return "repeats a line about the characters" }
        for earlier in earlierInReply where Self.sharesPhrase(sentence, with: earlier, length: 4) { return "repeats its own sentence" }
        return nil
    }

    /// I'm, I'll, I've, I'd (straight or curly apostrophe).
    private static func isIContraction(_ word: String) -> Bool {
        word.hasPrefix("I'") || word.hasPrefix("I\u{2019}")
    }

    /// The missing thing, or its noun ("map"), named in a sentence. Only the slot where the hero says
    /// who took it may name it: elsewhere a small model "finds" it ("The folded map lay beneath ...").
    private func missingThingNamed(in lowered: String) -> String? {
        let item = Self.withoutArticle(state.mystery.item).lowercased()
        guard !item.isEmpty else { return nil }
        if Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: item) + "\\b") { return item }
        if let noun = item.split(separator: " ").last.map(String.init), noun.count >= 3,
           Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: noun) + "s?\\b") { return noun }
        return nil
    }

    /// A place of this case (the whole phrase, or its last word: "warehouse", "steps") named in a sentence.
    /// - forJump: true for the "jumps to another place" check. A Fantasy then only counts whole place names
    ///   ("stone" alone is scenery), and the far place may be named in parts 2 and 3 (the mentor named it as the destination).
    private func casePlaceNamed(in lowered: String, forJump: Bool = false) -> String? {
        let tooCommon: Set<String> = ["room", "hall", "house", "stairs", "study", "door", "yard", "shop", "street"]
        let wholeNamesOnly = forJump && isFantasy
        for (index, place) in state.mystery.places.enumerated() {
            if wholeNamesOnly, index == 2, (2...3).contains(partNumber) { continue }
            let phrase = Self.withoutArticle(place).lowercased()
            guard !phrase.isEmpty else { continue }
            var candidates = [phrase]
            if !wholeNamesOnly, let last = phrase.split(separator: " ").last.map(String.init), last != phrase, last.count >= 4, !tooCommon.contains(last) {
                candidates.append(last)
            }
            for candidate in candidates where Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: candidate) + "s?\\b") {
                return candidate
            }
        }
        return nil
    }

    /// The item named in a sentence (without its article), if any.
    private func mentionedItem(in lowered: String) -> String? {
        let item = Self.withoutArticle(state.mystery.item).lowercased()
        guard !item.isEmpty else { return nil }
        return Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: item) + "\\b") ? item : nil
    }

    /// A place or thing from the library that is not part of this case, or a
    /// case place the story has not reached yet, is a plot invention.
    private func checkPlacesAndItems(_ lowered: String, background: String) -> String? {
        let library = TemplateLibrary.shared
        let caseNames = Set((state.mystery.places + [state.mystery.item]).map { Self.withoutArticle($0).lowercased() })
        let genericEnds: Set<String> = ["room", "hall", "house", "stairs", "key", "map", "notebook", "envelope", "study", "pouch", "ledger"]
        let caseEnds = Set(caseNames.compactMap { $0.split(separator: " ").last.map(String.init) })
        for entry in library.pool("place") + library.pool("item") + (state.mystery.placeOptions ?? []) {
            let phrase = Self.withoutArticle(entry).lowercased()
            guard !phrase.isEmpty else { continue }
            let isCase = caseNames.contains(phrase)
            // A person's own workplace ("emerged from his workshop") is not a place the story goes to.
            let text = isCase ? lowered : lowered.replacingOccurrences(
                of: "\\b(his|her|their|its)\\s+" + NSRegularExpression.escapedPattern(for: phrase) + "\\b", with: " ", options: .regularExpression)
            if Self.matches(text, "\\b" + NSRegularExpression.escapedPattern(for: phrase) + "\\b") {
                if !isCase { return "invents a place or thing (\(phrase))" }
                if !background.contains(phrase) { return "mentions \(phrase) before the story does" }
            } else if !isCase, let last = phrase.split(separator: " ").last.map(String.init),
                      last.count >= 5, !genericEnds.contains(last), !caseEnds.contains(last), !background.contains(last),
                      Self.matches(text, "\\b" + NSRegularExpression.escapedPattern(for: last) + "\\b") {
                return "invents a place or thing (\(last))"
            }
        }
        // A Fantasy's or Science Fiction's places are its own lists (whole names only: "forest" or "tower" alone is ordinary scenery).
        if isFantasy {
            let prefix = isJourney ? journeyPrefix : "f"
            let pooled = library.pool("\(prefix).place.home") + library.pool("\(prefix).place.road") + library.pool("\(prefix).place.far")
            for entry in pooled + state.mystery.places {
                let phrase = Self.withoutArticle(entry).lowercased()
                guard !phrase.isEmpty, Self.matches(lowered, "\\b" + NSRegularExpression.escapedPattern(for: phrase) + "\\b") else { continue }
                if !caseNames.contains(phrase) { return "invents a place (\(phrase))" }
                if !background.contains(phrase) { return "mentions \(phrase) before the story does" }
            }
        }
        return nil
    }

    // MARK: Text helpers

    private static func withoutArticle(_ phrase: String) -> String {
        var result = phrase.trimmingCharacters(in: .whitespaces)
        for article in ["the ", "a ", "an "] where result.lowercased().hasPrefix(article) {
            result = String(result.dropFirst(article.count))
            break
        }
        return result
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func firstMatch(_ text: String, _ pattern: String) -> String? {
        guard let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(text[range])
    }

    private static let abbreviations: Set<String> = ["st", "mr", "mrs", "ms", "dr", "mt", "ft", "capt", "col", "gen", "lt", "sgt", "rev", "prof", "jr", "sr", "vs", "hon"]

    /// True when `part` ends with a capitalised abbreviation such as "St" or "Mrs" (the full stop after it is not a sentence end).
    static func endsWithAbbreviation<S: StringProtocol>(_ part: S) -> Bool {
        let word = String(part.reversed().prefix(while: { $0.isLetter }).reversed())
        guard let first = word.first, first.isUppercase else { return false }
        return abbreviations.contains(word.lowercased())
    }

    /// The complete sentences of `text` (each through its . ! or ?), up to `limit`.
    /// Text after the last complete sentence is dropped.
    static func sentences(in text: String, limit: Int) -> [String] {
        let closers: Set<Character> = ["\"", "\u{201D}", "\u{2019}", "'", ")"]
        var result: [String] = []
        var start = text.startIndex
        var index = text.startIndex
        while index < text.endIndex, result.count < limit {
            let character = text[index]
            if character == "." || character == "!" || character == "?" {
                let next = text.index(after: index)
                // "St.", "Mr." ...: an abbreviation does not end a sentence (a reply that stops after one is incomplete).
                if character == ".", endsWithAbbreviation(text[start..<index]) {
                    index = next
                    continue
                }
                // An ellipsis is not a sentence end.
                if character == "." && next < text.endIndex && text[next] == "." {
                    index = next
                    continue
                }
                var after = next
                while after < text.endIndex, closers.contains(text[after]) { after = text.index(after: after) }
                if after == text.endIndex || text[after].isWhitespace {
                    let sentence = String(text[start...index]).trimmingCharacters(in: .whitespaces)
                    if !sentence.isEmpty { result.append(sentence) }
                    while after < text.endIndex, text[after].isWhitespace { after = text.index(after: after) }
                    start = after
                    index = after
                    continue
                }
            }
            index = text.index(after: index)
        }
        return result
    }

    /// True when `text` and `other` share a run of `length` words.
    static func sharesPhrase(_ text: String, with other: String, length: Int) -> Bool {
        func words(_ value: String) -> [String] {
            value.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
        }
        func grams(_ list: [String]) -> Set<String> {
            guard list.count >= length else { return [] }
            return Set((0...(list.count - length)).map { list[$0..<($0 + length)].joined(separator: " ") })
        }
        return !grams(words(text)).isDisjoint(with: grams(words(other)))
    }
}
