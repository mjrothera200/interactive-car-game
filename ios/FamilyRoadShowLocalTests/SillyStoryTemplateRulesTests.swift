import XCTest
@testable import FamilyRoadShow

/// The Silly Story template rules, checked against every template file in the app bundle. A failure names the template
/// and the rule it broke, so a new template can be fixed before it ships. The rules, in short:
///
///  1. The template owns the story (the local model only adds trip flavor and the title).
///  2. Placeholders are valid and everything defined is used (`SillyStoryTemplateLibrary.problems`).
///  3. The story fits one PDF page: 2,000 characters or fewer, even with long names and places.
///  4. Exactly 4 parts, each with a part, a pick and a stand-in (`problems`).
///  5. It reads right with 1, 2, 3 or 4 players: every player is in it, stand-ins fill the rest.
///  6. Stand-ins are trip-neutral (no car words).
///  7. No car words anywhere in the template; trips speak through {setup.…}.
///  8. It renders cleanly for every kind of trip and every mode.
///  9. Flavor questions are valid for every kind of trip, and the story reads well on fallbacks alone.
/// 10. 6 to 12 word slots, 6 of them core, each with an example and asks (`problems`).
/// 11. Asks use only {setup.…} placeholders (`problems`).
/// 12. Every word slot has 2 extra examples.
/// 13. Asks are 20 words or fewer.
/// 14. A short game (core words only, examples for the rest) reads correctly.
/// 15. Grammar: a/an agree, no doubled words, nothing left in braces, no stray spaces.
/// 16. All template text passes the on-device safety screen.
/// 17. minAge, id, folder and formatVersion are right (`problems`).
/// 18. Audio Mode: plain characters only, no ALL-CAPS words, no "-ing"/"-ly" style asks, and no made-up or silly
///     words asked for or given as examples, because speech recognition swaps them for real words.
@MainActor
final class SillyStoryTemplateRulesTests: XCTestCase {
    static let maxStoryCharacters = 2000
    static let maxAskWords = 20
    static let extraExamplesNeeded = 2

    private var templates: [SillyStoryTemplate] { SillyStoryTemplateLibrary(bundle: .main).templates }

    // MARK: - Fixtures

    /// Long names, so the length rule is checked against a full car.
    private static let players = [
        Player(name: "Grandma Rosalind"), Player(name: "Uncle Bartholomew"),
        Player(name: "Penelope", age: 9), Player(name: "Maximilian", age: 5),
    ]

    /// One trip for every kind of trip and mode, with long places.
    private static var allTrips: [Trip] {
        TripKind.allCases.flatMap { kind -> [Trip] in
            let modes = kind.modes.isEmpty ? [""] : kind.modes
            return modes.map { mode in
                Trip(kind: kind, mode: mode, goal: kind == .workout || kind == .hike ? "reach the very top" : "",
                     name: "The Great Big \(kind.label) Adventure", from: kind.needsFrom ? "Philadelphia" : "",
                     to: kind == .roadTrip ? "Myrtle Beach" : "Riverside Park", carNickname: kind == .roadTrip ? "the Silver Rocket" : "")
            }
        }
    }

    private static let roadTrip = Trip(name: "Grandpa's Big Birthday Road Trip", from: "Philadelphia", to: "Myrtle Beach",
                                       carNickname: "the Silver Rocket")

    private func render(_ t: SillyStoryTemplate, trip: Trip?, players: [Player], short: Bool) -> String {
        SillyStoryRenderer(template: t, trip: trip, players: players, casting: t.casting(players), words: [:],
                           askedOf: t.wordAssignments(players, short: short), picks: [:], flavor: SillyStoryFlavor(),
                           short: short).render().cleanText
    }

    // MARK: - Text checks

    /// Words that only fit a car trip. Templates say {setup.ride}, {setup.spot} and friends instead.
    static let carWords = ["car", "cars", "back seat", "backseat", "seatbelt", "seat belt", "gas station", "highway",
                           "freeway", "gps", "trunk", "windshield", "steering wheel", "glove box", "road trip", "driver",
                           "trucker", "minivan", "rest stop", "dashboard", "license plate"]

    static func carWordsIn(_ text: String) -> [String] {
        let plain = withoutPlaceholders(text).lowercased()
        return carWords.filter { plain.range(of: "\\b\($0)\\b", options: .regularExpression) != nil }
    }

    static func withoutPlaceholders(_ text: String) -> String {
        text.replacingOccurrences(of: "\\{[^}]*\\}", with: " ", options: .regularExpression)
    }

    /// Characters the narrator and the host read cleanly.
    static let speakable = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " .,!?'\":;-()’“”"))

    static func unspeakableCharacters(_ text: String) -> [String] {
        let plain = withoutPlaceholders(text)
        var odd: [String] = []
        for scalar in plain.unicodeScalars where !speakable.contains(scalar) && !odd.contains(String(scalar)) {
            odd.append(String(scalar))
        }
        // Letters outside plain A to Z (accents, other alphabets) can trip up the narrator too.
        for scalar in plain.unicodeScalars where CharacterSet.letters.contains(scalar) && !scalar.isASCII
            && !odd.contains(String(scalar)) {
            odd.append(String(scalar))
        }
        return odd
    }

    /// ALL-CAPS words get spelled out letter by letter by the narrator.
    static func allCapsWords(_ text: String) -> [String] {
        withoutPlaceholders(text).split(whereSeparator: { !$0.isLetter }).map(String.init)
            .filter { $0.count >= 2 && $0 == $0.uppercased() && $0 != $0.lowercased() }
    }

    static func grammarProblems(_ text: String) -> [String] {
        var issues: [String] = []
        if text.contains("{") || text.contains("}") { issues.append("a placeholder was left unfilled") }
        if text.contains("  ") { issues.append("double space") }
        if text.range(of: " [,.!?;:]", options: .regularExpression) != nil { issues.append("space before punctuation") }
        if text.contains("..") { issues.append("doubled period") }
        let lower = text.lowercased()
        if let r = lower.range(of: "\\b([a-z']+) \\1\\b", options: .regularExpression) {
            issues.append("doubled word \"\(lower[r])\"")
        }
        if let r = lower.range(of: "\\ba [aeiou][a-z]*", options: .regularExpression),
           !["uni", "use", "usu", "uti", "one", "onc", "eu"].contains(where: { lower[r].dropFirst(2).hasPrefix($0) }) {
            issues.append("\"\(lower[r])\" should be \"an\"")
        }
        if let r = lower.range(of: "\\ban [b-df-gj-np-tv-z][a-z]*", options: .regularExpression) {
            issues.append("\"\(lower[r])\" should be \"a\"")
        }
        return issues
    }

    /// Every bit of template text a player hears or reads, with where it came from.
    static func allText(_ t: SillyStoryTemplate) -> [(where: String, text: String)] {
        var out: [(String, String)] = [("title", t.title)]
        for (i, p) in t.story.enumerated() { out.append(("story paragraph \(i + 1)", p)) }
        for c in t.cast {
            out.append(("cast \(c.key) part", c.part)); out.append(("cast \(c.key) stand-in", c.fallback))
            if let short = c.fallbackShort { out.append(("cast \(c.key) short stand-in", short)) }
        }
        for s in t.wordSlots {
            for (band, ask) in [("young", s.asks.young), ("middle", s.asks.middle), ("older", s.asks.older)] {
                if let ask { out.append(("word \(s.key) \(band) ask", ask)) }
            }
            for e in s.allExamples { out.append(("word \(s.key) example", e)) }
        }
        for (key, options) in t.choices.sorted(by: { $0.key < $1.key }) {
            for o in options { out.append(("choice \(key)", o)) }
        }
        return out
    }

    private func check(_ name: String, _ issues: (SillyStoryTemplate) -> [String]) {
        let all = templates
        XCTAssertFalse(all.isEmpty, "no templates found")
        for t in all {
            let found = issues(t)
            XCTAssertTrue(found.isEmpty, "\(t.id) breaks the rule \"\(name)\":\n- " + found.joined(separator: "\n- "))
        }
    }

    // MARK: - Rules

    func testRules2_4_10_11_17_FormatCheckPasses() {
        check("format check") { SillyStoryTemplateLibrary.problems(in: $0) }
    }

    func testRule3_FitsOnePage() {
        check("fits one page (\(Self.maxStoryCharacters) characters)") { t in
            let text = render(t, trip: Self.roadTrip, players: Self.players, short: false)
            return text.count > Self.maxStoryCharacters ? ["the long game is \(text.count) characters"] : []
        }
    }

    func testRule5_ReadsRightWithOneToFourPlayers() {
        check("works with 1 to 4 players") { t in
            var issues: [String] = []
            for count in 1...4 {
                let players = Array(Self.players.prefix(count))
                let text = render(t, trip: Self.roadTrip, players: players, short: false)
                for p in players where !text.contains(p.name) { issues.append("\(count) players: \(p.name) never appears") }
                let casting = t.casting(players)
                for member in t.cast where (casting[member.key] ?? nil) == nil && !text.lowercased().contains(member.fallback.lowercased()) {
                    issues.append("\(count) players: stand-in \(member.fallback) never appears")
                }
                issues += Self.grammarProblems(text).map { "\(count) players: \($0)" }
            }
            return issues
        }
    }

    func testRules6_7_NoCarWords() {
        check("no car words, use {setup.…}") { t in
            Self.allText(t).compactMap { item in
                let words = Self.carWordsIn(item.text)
                return words.isEmpty ? nil : "\(item.where) says \(words.joined(separator: ", ")): \(item.text)"
            }
        }
    }

    func testRule8_RendersForEveryKindOfTripAndMode() {
        check("works for every kind of trip") { t in
            var issues: [String] = []
            for trip in Self.allTrips {
                let label = trip.mode.isEmpty ? trip.kind.label : "\(trip.kind.label) (\(trip.mode))"
                for short in [false, true] {
                    let text = render(t, trip: trip, players: Self.players, short: short)
                    issues += Self.grammarProblems(text).map { "\(label): \($0)" }
                    if trip.kind == .workout || trip.kind == .hike {
                        issues += Self.carWordsIn(text).map { "\(label): the story says \"\($0)\"" }
                    }
                    if trip.kind != .roadTrip, text.count > Self.maxStoryCharacters {
                        issues.append("\(label): \(text.count) characters")
                    }
                }
            }
            return issues
        }
    }

    func testRule9_FlavorQuestionsWorkForEveryKindOfTrip() {
        check("flavor questions and fallbacks") { t in
            var issues = SillyStoryTemplateLibrary.flavorQuestionProblems(t.flavorQuestions ?? [:], label: "flavorQuestions")
            for trip in Self.allTrips {
                for q in SillyStoryFlavorQuestions.questions(for: trip, template: t) where q.question.contains("{") {
                    issues.append("\(trip.kind.label): the \(q.kind.rawValue) question has a leftover placeholder: \(q.question)")
                }
            }
            // No trip and no model answers at all: fallbacks alone.
            issues += Self.grammarProblems(render(t, trip: nil, players: Self.players, short: false)).map { "no trip: \($0)" }
            return issues
        }
    }

    func testRule12_EverySlotHasTwoExtraExamples() {
        check("2 extra examples per word") { t in
            t.wordSlots.compactMap { s in
                s.allExamples.count < 1 + Self.extraExamplesNeeded
                    ? "word \(s.key) has \(s.allExamples.count - 1) extra examples, needs \(Self.extraExamplesNeeded)" : nil
            }
        }
    }

    func testRule13_AsksAreShort() {
        check("asks of \(Self.maxAskWords) words or fewer") { t in
            var issues: [String] = []
            for s in t.wordSlots {
                for ask in [s.asks.young, s.asks.middle, s.asks.older].compactMap({ $0 }) {
                    for trip in Self.allTrips {
                        let filled = SillyStoryRenderer.fillSetup(ask, trip: trip)
                        let words = filled.split(whereSeparator: \.isWhitespace).count
                        if words > Self.maxAskWords { issues.append("word \(s.key) (\(trip.kind.label)): \(words) words: \(filled)"); break }
                    }
                }
            }
            return issues
        }
    }

    func testRule14_ShortGameReadsCorrectly() {
        check("short game reads correctly") { t in
            var issues: [String] = []
            if t.slots(short: true).count != 6 { issues.append("a short game asks \(t.slots(short: true).count) words, not 6") }
            for count in 1...4 {
                let text = render(t, trip: Self.roadTrip, players: Array(Self.players.prefix(count)), short: true)
                issues += Self.grammarProblems(text).map { "short, \(count) players: \($0)" }
            }
            return issues
        }
    }

    func testRule16_PassesTheSafetyScreen() {
        check("passes the safety screen") { t in
            var issues: [String] = []
            for item in Self.allText(t) {
                if let c = LocalLLMGuard.screenOutput(item.text) ?? LocalLLMGuard.screenInput(item.text) {
                    issues.append("\(item.where) fails \(c): \(item.text)")
                }
            }
            for trip in [Self.roadTrip] + Self.allTrips {
                let text = render(t, trip: trip, players: Self.players, short: false)
                if let c = LocalLLMGuard.screenOutput(text) { issues.append("\(trip.kind.label) story fails \(c)") }
            }
            return issues
        }
    }

    func testRule18_SuitsAudioMode() {
        check("suits Audio Mode") { t in
            var issues: [String] = []
            for item in Self.allText(t) {
                let odd = Self.unspeakableCharacters(item.text)
                if !odd.isEmpty { issues.append("\(item.where) has \(odd.joined(separator: " ")): \(item.text)") }
                let caps = Self.allCapsWords(item.text)
                if !caps.isEmpty { issues.append("\(item.where) has ALL-CAPS \(caps.joined(separator: ", ")): \(item.text)") }
            }
            let madeUp = ["made-up", "made up", "make up", "make-up", "silly word", "nonsense", "invent", "gibberish", "not a real"]
            for s in t.wordSlots {
                if s.type.lowercased().contains("silly") || s.type.lowercased().contains("made") {
                    issues.append("word \(s.key) is a \(s.type); speech recognition can't hear made-up words")
                }
                for ask in [s.asks.young, s.asks.middle, s.asks.older].compactMap({ $0 }) {
                    let lower = ask.lowercased()
                    if let hit = madeUp.first(where: { lower.contains($0) }) {
                        issues.append("word \(s.key) asks for a \(hit) word: \(ask)")
                    }
                    if ask.range(of: "(^|\\s)-[a-z]", options: .regularExpression) != nil {
                        issues.append("word \(s.key) ask reads a word ending out loud (\"-ing\", \"-ly\"); give examples instead: \(ask)")
                    }
                }
                for e in s.allExamples {
                    if e.range(of: "^[A-Za-z][A-Za-z' -]*$", options: .regularExpression) == nil {
                        issues.append("word \(s.key) example \"\(e)\" should be plain letters")
                    }
                    if e.split(separator: " ").count > 3 { issues.append("word \(s.key) example \"\(e)\" is more than 3 words") }
                }
            }
            return issues
        }
    }

    // MARK: - The checks themselves

    func testTheChecksCatchWhatTheyShould() {
        XCTAssertEqual(Self.carWordsIn("Hide it in the trunk of {setup.car}"), ["trunk"])
        XCTAssertEqual(Self.carWordsIn("Scarlet ran past a carousel {setup.spot}"), [])
        XCTAssertEqual(Self.unspeakableCharacters("Snacks & {word.animal} #1"), ["&", "#"])
        XCTAssertEqual(Self.unspeakableCharacters("Crème brûlée"), ["è", "û", "é"])
        XCTAssertEqual(Self.allCapsWords("A note that said NOT ME, said I"), ["NOT", "ME"])
        XCTAssertTrue(Self.grammarProblems("They saw a owl.").contains { $0.contains("an") })
        XCTAssertTrue(Self.grammarProblems("They saw an llama.").contains { $0.contains("\"a\"") })
        XCTAssertTrue(Self.grammarProblems("They saw the the llama.").contains { $0.contains("doubled") })
        XCTAssertEqual(Self.grammarProblems("They saw a unicorn and an hour hand, then a one-eyed owl."), [])
    }
}
