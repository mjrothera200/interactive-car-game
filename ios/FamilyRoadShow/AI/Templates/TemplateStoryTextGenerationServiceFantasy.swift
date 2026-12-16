import Foundation

// MARK: - Fantasy: stage and lines for evaluating a run
//
// The Fantasy parts of the Mode 2 story service that are not about starting a story (that is
// `generateFantasyOpening` in the main file, which needs the service's private helpers): the feeling of
// each part, and the lines of the test-run log that show the whole journey and where each of its facts
// ended up. Mystery's and Romance's counterparts are in the main file.

extension TemplateStoryTextGenerationService {
    /// The feeling of each part of a Fantasy, for scene-setting slots.
    static func fantasyStage(forPart number: Int) -> String {
        switch number {
        case 1: return "calm and ordinary, with a hint of trouble"
        case 2: return "hopeful but anxious, with the clock already ticking"
        case 3: return "tense and weary, with danger close and time running short"
        case 4: return "very still and heavy, as if everything is holding its breath"
        default: return "calm and warm, with a sense of peace"
        }
    }

    /// Lowercase, straight quotes, single spaces, no end punctuation: for "is this fact in that text" checks.
    private static func fantasyNormalized(_ text: String, names: [String] = []) -> String {
        var t = text.lowercased()
        for (curly, plain) in [("\u{2019}", "'"), ("\u{2018}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\"")] {
            t = t.replacingOccurrences(of: curly, with: plain)
        }
        for name in names where !name.isEmpty {
            t = t.replacingOccurrences(of: "\\b" + NSRegularExpression.escapedPattern(for: name.lowercased()) + "\\b", with: "~", options: .regularExpression)
        }
        t = t.replacingOccurrences(of: #"\b(he|she|him|his|her|hers|they|them|their|theirs)\b"#, with: "~", options: .regularExpression)
        t = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,;:"))
    }

    /// Every code-written fact of the journey and the part it belongs in.
    static func fantasyFacts(state: TemplateStoryState, partsWritten: Int? = nil) -> [(label: String, part: Int, text: String)] {
        let m = state.mystery
        guard let f = m.fantasy else { return [] }
        func tick(_ i: Int) -> String { (f.ticks ?? []).indices.contains(i) ? (f.ticks ?? [])[i] : "" }
        var facts: [(label: String, part: Int, text: String)] = [
            ("mentor named", 1, m.ally), ("trouble in the land", 1, f.stake), ("what if it fails", 1, f.consequence ?? ""), ("the call", 1, f.call),
            ("the gift", 2, f.gift), ("first trial", 2, f.trial), ("trouble at home 1", 2, tick(0)), ("companion named", 2, m.decoy),
            ("danger on the road", 3, f.peril ?? ""), ("trouble at home 2", 3, tick(1)),
            ("guardian named", 3, m.culprit), ("warning", 3, f.warning),
            ("trouble at home 3", 4, tick(2)), ("arrival just in time", 5, tick(3)),
            ("the hero's act", 4, f.act), ("the setback", 4, f.setback), ("the condition", 4, f.condition),
            ("what the hero does instead", 5, f.pass), ("the finale", 5, f.finale), ("the reward", 5, f.reward)
        ]
        // The flaw shown on the road (part 3), the mentor's spoken advice (part 2) and the hero's spoken lesson (part 5); an older story has only the narrator's lesson.
        facts.append(("the flaw shown on the road", 3, f.extra?["offer"] ?? ""))
        facts.append(("the mentor's parting advice", 2, f.extra?["parting"] ?? ""))
        facts.append(("the hero says what was learned", 5, (f.extra?["confession"]).flatMap { $0.isEmpty ? nil : $0 } ?? f.lesson))
        if let character = m.character {
            facts.append(("hero's flaw planted", 1, character.traits["hero"] ?? ""))
            facts.append(("habit comes back changed", 5, character.callback))
        }
        if let partsWritten, partsWritten > 0, partsWritten < 4 {
            facts.append(("act recap (story ended early)", 5, f.act))
            facts.append(("setback recap (story ended early)", 5, f.setback))
        }
        return facts.filter { !$0.text.isEmpty }
    }

    /// The part-1 lines of the test-run log for a Fantasy: who, where, and the whole journey.
    static func fantasyCaseLines(state: TemplateStoryState, setting: String) -> [String] {
        let m = state.mystery
        var lines: [String] = []
        lines.append("CASE (fantasy) hero \(m.hero); mentor \(m.ally), \(m.allyRole); companion \(m.decoy), \(m.decoyRole); guardian \(m.culprit), \(m.culpritRole); quest object \(m.item); setting \(setting)")
        let placeSource = m.placeOptions == nil ? "built-in lists" : "ordinary world from the model (all that passed: \((m.placeOptions ?? []).joined(separator: "; ")))"
        lines.append("     places (\(placeSource)): ordinary world \(m.places.first ?? "?") / first trial \(m.places.dropFirst().first ?? "?") / far place \(m.places.last ?? "?")")
        lines.append("     genders: " + (["hero": m.hero, "mentor": m.ally, "companion": m.decoy, "guardian": m.culprit].sorted { $0.key < $1.key }
            .map { "\($0.key) \($0.value) = \(m.gender(of: $0.value) ?? "unknown")" }.joined(separator: "; ")))
        if let character = m.character {
            for key in ["hero", "mentor", "companion", "guardian"] { lines.append("     \(key) trait: \(character.traits[key] ?? "(none)")") }
            lines.append("     hero habit: \(character.habit)  [at the end: \(character.callback)]")
            for key in ["hero", "mentor", "companion", "guardian"] { lines.append("     \(key) background: \(character.extras?[key] ?? "(none)")") }
        }
        if let palette = m.palette {
            lines.append("     sounds: \(palette.sounds.joined(separator: " / "))")
            lines.append("     sights: \(palette.sights.joined(separator: " / "))")
            lines.append("     smells: \(palette.smells.joined(separator: " / "))")
        }
        if let flavor = m.flavor {
            for kind in TemplateFlavorLists.Kind.allCases where kind.appliesTo(genre: "fantasy") {
                lines.append("     \(kind.heading.lowercased()): \(flavor.list(for: kind).joined(separator: " / "))")
            }
        }
        if let f = m.fantasy {
            lines.append("     hero's typed job: \(f.heroJob ?? "(none)")")
            lines.append("     QUEST \"\(f.title)\": object \(f.object); gift \(f.giftName)")
            lines.append("       trouble (part 1): \(f.stake)")
            lines.append("       if it fails (part 1): \(f.consequence ?? "(none)")")
            for (i, t) in (f.ticks ?? []).enumerated() { lines.append("       trouble at home \(i + 1) (part \([2, 3, 4, 5][min(i, 3)])): \(t)") }
            lines.append("       danger on the road (part 3): \(f.peril ?? "(none)")")
            lines.append("       call (part 1): \(f.call)")
            lines.append("       gift (part 2): \(f.gift)")
            lines.append("       first trial (part 2): \(f.trial)")
            lines.append("       warning (part 3): \(f.warning)")
            lines.append("       hero's act (part 4): \(f.act)")
            lines.append("       setback (part 4): \(f.setback)")
            lines.append("       condition (part 4): \(f.condition)")
            lines.append("       pass (part 5): \(f.pass)")
            lines.append("       finale (part 5): \(f.finale)")
            lines.append("       lesson (part 5): \(f.lesson)")
            lines.append("       reward (part 5): \(f.reward)")
        }
        return lines
    }

    /// After a Fantasy part's AUDIT: which of the journey's facts that belong in this part are in its text,
    /// how often "they/them/their" appears, and the three choices the reader was offered.
    static func fantasyCheckLines(number: Int, text: String, state: TemplateStoryState, setting: String, partsWritten: Int) -> [String] {
        var lines = ["FANTASY CHECK (part \(number), \(partsWritten) part(s) written before it)"]
        let names = state.mystery.castNames
        let body = fantasyNormalized(text, names: names)
        let here = fantasyFacts(state: state, partsWritten: partsWritten).filter { $0.part == number }
        if here.isEmpty {
            lines.append("  facts expected in this part: none")
        } else {
            let marks = here.map { "\($0.label): \(body.contains(fantasyNormalized($0.text, names: names)) ? "yes" : "NO")" }
            lines.append("  facts expected in this part: " + marks.joined(separator: "; "))
        }
        let theyCount = (try? NSRegularExpression(pattern: #"\b(they|them|their|theirs|themselves)\b"#, options: [.caseInsensitive]))
            .map { $0.numberOfMatches(in: text, options: [], range: NSRange(text.startIndex..., in: text)) } ?? 0
        let m = state.mystery
        let genders = [("hero", m.hero), ("mentor", m.ally), ("companion", m.decoy), ("guardian", m.culprit)]
            .map { "\($0.0) \(m.gender(of: $0.1) ?? "unknown")" }.joined(separator: ", ")
        lines.append("  they/them/their words (speech included): \(theyCount); genders: \(genders)")
        let offered = state.ideaForms(forPart: number, library: TemplateLibrary.shared, setting: setting).map(\.present)
        if !offered.isEmpty {
            lines.append("  choices offered: " + offered.enumerated().map { "\($0.offset + 1)) \($0.element)" }.joined(separator: " | "))
        }
        return lines
    }

    /// At the end of the story: where each fact of the journey actually ended up across all the parts.
    static func fantasyChainLines(state: TemplateStoryState) -> [String] {
        let names = state.mystery.castNames
        let parts = (state.markedParts ?? []).map { fantasyNormalized(TemplateMark.strip($0), names: names) }
        var lines = ["FANTASY CAUSAL CHAIN (fact: expected part -> found in)"]
        var missing = 0
        for fact in fantasyFacts(state: state, partsWritten: nil) {
            let needle = fantasyNormalized(fact.text, names: names)
            let foundIn = parts.indices.filter { !parts[$0].isEmpty && parts[$0].contains(needle) }.map { $0 + 1 }
            let expectedWritten = parts.indices.contains(fact.part - 1) && !parts[fact.part - 1].isEmpty
            let verdict: String
            if foundIn.contains(fact.part) {
                verdict = "ok"
            } else if !foundIn.isEmpty {
                verdict = "found in part \(foundIn.map(String.init).joined(separator: ", ")) only"
            } else if !expectedWritten {
                verdict = "part \(fact.part) was not written (story ended early)"
            } else {
                verdict = "MISSING"
                missing += 1
            }
            lines.append("  \(fact.label): part \(fact.part) -> \(verdict)")
        }
        lines.append(missing == 0 ? "  chain complete" : "  \(missing) fact(s) MISSING from the part they belong in")
        return lines
    }
}
