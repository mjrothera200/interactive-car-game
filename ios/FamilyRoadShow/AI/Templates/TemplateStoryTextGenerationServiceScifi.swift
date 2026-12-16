import Foundation

// MARK: - Science Fiction: stage and lines for evaluating a run
//
// The Science Fiction parts of the Mode 2 story service that are not about starting a story (that is
// `generateScifiOpening` in the main file, which needs the service's private helpers): the feeling of
// each part, and the lines of the test-run log that show the whole mission and where each of its facts
// ended up. Mystery's and Romance's counterparts are in the main file.

extension TemplateStoryTextGenerationService {
    /// The feeling of each part of an Adventure, a Horror or a Science Fiction, for scene-setting slots.
    static func journeyStage(genre: String, forPart number: Int) -> String {
        switch genre {
        case "adventure":
            switch number {
            case 1: return "calm and dusty, then suddenly eager as the old map arrives"
            case 2: return "tense but hopeful, with the clock already ticking"
            case 3: return "strained and weary, with the old traps close and the minutes running out"
            case 4: return "very quiet and heavy, as if the whole temple is holding its breath"
            default: return "relieved and calm, with the dust settling at last"
            }
        case "horror":
            switch number {
            case 1: return "cozy and excited at first, with a faint chill creeping in at the edges"
            case 2: return "uneasy, with the dark gathering and small things going wrong"
            case 3: return "tense and hushed, with the night wearing on and the house listening"
            case 4: return "very still and cold, as if the whole house is holding its breath"
            default: return "relieved and calm, with the first gray light of morning"
            }
        default:
            return scifiStage(forPart: number)
        }
    }

    /// The feeling of each part of a Science Fiction, for scene-setting slots.
    static func scifiStage(forPart number: Int) -> String {
        switch number {
        case 1: return "steady and ordinary, then suddenly urgent as the alarm sounds"
        case 2: return "tense but hopeful, with the clock already ticking"
        case 3: return "strained and weary, with trouble close and the reserves running low"
        case 4: return "very quiet and heavy, as if the whole ship is holding its breath"
        default: return "relieved and calm, with the hum of everything working again"
        }
    }

    /// Lowercase, straight quotes, single spaces, no end punctuation: for "is this fact in that text" checks.
    private static func scifiNormalized(_ text: String, names: [String] = []) -> String {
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

    /// Every code-written fact of the mission and the part it belongs in.
    static func scifiFacts(state: TemplateStoryState, partsWritten: Int? = nil) -> [(label: String, part: Int, text: String)] {
        let m = state.mystery
        guard let f = m.scifi else { return [] }
        func tick(_ i: Int) -> String { (f.ticks ?? []).indices.contains(i) ? (f.ticks ?? [])[i] : "" }
        func press(_ i: Int) -> String { (f.presses ?? []).indices.contains(i) ? (f.presses ?? [])[i] : "" }
        var facts: [(label: String, part: Int, text: String)] = [
            ("mentor named", 1, m.ally), ("the crisis", 1, f.stake), ("what if it fails", 1, f.consequence ?? ""), ("the orders", 1, f.call),
            ("the gadget scene", 2, f.gift), ("first trial", 2, f.trial), ("clock 1", 2, tick(0)), ("companion named", 2, m.decoy),
            ("danger on the way", 3, f.peril ?? ""), ("clock 2", 3, tick(1)),
            ("keeper named", 3, m.culprit), ("warning", 3, f.warning),
            ("clock 3", 4, tick(2)), ("arrival just in time", 5, tick(3)),
            ("stakes again (2)", 2, press(0)), ("stakes again (3)", 3, press(1)), ("stakes again (4)", 4, press(2)), ("stakes again (5)", 5, press(3)),
            ("the hero's act", 4, f.act), ("the setback", 4, f.setback), ("the condition", 4, f.condition),
            ("the keeper lets go", 5, f.release),
            ("what the hero does instead", 5, f.pass), ("the finale", 5, f.finale), ("the reward", 5, f.reward)
        ]
        // The mentor's spoken advice at the farewell (part 2; the Horror has none) and the hero's spoken lesson (part 5); an older story has only the narrator's lesson.
        facts.append(("the mentor's parting advice", 2, f.extra?["parting"] ?? ""))
        facts.append(("the hero says what was learned", 5, (f.extra?["confession"]).flatMap { $0.isEmpty ? nil : $0 } ?? f.lesson))
        // The facts a genre adds: the Adventure's sidekick joke, the Horror's back story and second disappearance.
        for (label, part, key) in [("sidekick joke 1", 2, "quirk1"), ("sidekick joke 2", 3, "quirk2"), ("sidekick joke 3", 4, "quirk3"), ("joke pays off", 5, "payoff"),
                                    ("back story", 3, "backstory"), ("second friend vanishes", 3, "vanish2"),
                                    ("hero's first mistake", 2, "slip1"), ("hero's second mistake", 3, "slip2"), ("hero knows whose fault it was", 3, "guilt")] {
            if let text = f.extra?[key], !text.isEmpty { facts.append((label, part, text)) }
        }
        if let character = m.character {
            facts.append(("hero's flaw planted", 1, character.traits["hero"] ?? ""))
            facts.append(("hero habit shown", 3, character.habit))
            facts.append(("habit comes back changed", 5, character.callback))
        }
        if let partsWritten, partsWritten > 0, partsWritten < 4 {
            facts.append(("act recap (story ended early)", 5, f.act))
            facts.append(("setback recap (story ended early)", 5, f.setback))
        }
        return facts.filter { !$0.text.isEmpty }
    }

    /// The part-1 lines of the test-run log for a Science Fiction: who, where, and the whole mission.
    static func scifiCaseLines(state: TemplateStoryState, setting: String) -> [String] {
        let m = state.mystery
        var lines: [String] = []
        lines.append("CASE (\(state.journeyGenre.name)) hero \(m.hero); mentor \(m.ally), \(m.allyRole); companion \(m.decoy), \(m.decoyRole); keeper \(m.culprit), \(m.culpritRole); part \(m.item); setting \(setting)")
        let placeSource = m.placeOptions == nil ? "built-in lists" : "ordinary world from the model (\((m.placeOptions ?? []).joined(separator: "; ")))"
        lines.append("     places (\(placeSource)): ordinary world \(m.places.first ?? "?") / the way \(m.places.dropFirst().first ?? "?") / the keeper's place \(m.places.last ?? "?")")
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
        lines += TemplateFlavorLists.logLines(m.flavor, genre: state.genre)
        if let f = m.scifi {
            lines.append("     hero's typed job: \(f.heroJob ?? "(none)")")
            lines.append("     MISSION \"\(f.title)\": part \(f.object); gadget \(f.giftName)")
            lines.append("       setting kind: \(f.kind ?? "(story from an earlier build)"); hero is a machine: \(f.heroIsMachine == true ? "yes" : "no"); hero's job in the prompt: \(f.heroJobText ?? "(none)")")
            lines.append("       world details (parts 1, 2, 3, 5): " + (f.world ?? []).joined(separator: " / "))
            lines.append("       job lines (trial, peril, close): " + ((f.jobLines ?? []).isEmpty ? "(none)" : (f.jobLines ?? []).joined(separator: " / ")))
            lines.append("       crisis (part 1): \(f.stake)")
            lines.append("       if it fails (part 1): \(f.consequence ?? "(none)")")
            for (i, t) in (f.ticks ?? []).enumerated() { lines.append("       clock \(i + 1) (part \([2, 3, 4, 5][min(i, 3)])): \(t)") }
            for (i, t) in (f.presses ?? []).enumerated() { lines.append("       stakes again (part \([2, 3, 4, 5][min(i, 3)])): \(t)") }
            lines.append("       danger on the way (part 3): \(f.peril ?? "(none)")")
            lines.append("       orders (part 1): \(f.call)")
            lines.append("       gadget scene (part 2): \(f.gift)")
            lines.append("       first trial (part 2): \(f.trial)")
            lines.append("       warning (part 3): \(f.warning)")
            lines.append("       hero's act (part 4): \(f.act)")
            lines.append("       setback (part 4): \(f.setback)")
            lines.append("       condition (part 4): \(f.condition)")
            lines.append("       release (part 5): \(f.release)")
            lines.append("       pass (part 5): \(f.pass)")
            lines.append("       finale (part 5): \(f.finale)")
            lines.append("       lesson (part 5): \(f.lesson)")
            lines.append("       reward (part 5): \(f.reward)")
            for key in (f.extra ?? [:]).keys.sorted() { lines.append("       \(key): \(f.extra?[key] ?? "")") }
        }
        return lines
    }

    /// After a Science Fiction part's AUDIT: which of the mission's facts that belong in this part are in its text,
    /// how often "they/them/their" appears, and the three choices the reader was offered.
    static func scifiCheckLines(number: Int, text: String, state: TemplateStoryState, setting: String, partsWritten: Int) -> [String] {
        var lines = ["\(state.journeyGenre.name.uppercased()) CHECK (part \(number), \(partsWritten) part(s) written before it)"]
        let names = state.mystery.castNames
        let body = scifiNormalized(text, names: names)
        let here = scifiFacts(state: state, partsWritten: partsWritten).filter { $0.part == number }
        if here.isEmpty {
            lines.append("  facts expected in this part: none")
        } else {
            let marks = here.map { "\($0.label): \(body.contains(scifiNormalized($0.text, names: names)) ? "yes" : "NO")" }
            lines.append("  facts expected in this part: " + marks.joined(separator: "; "))
        }
        let theyCount = (try? NSRegularExpression(pattern: #"\b(they|them|their|theirs|themselves)\b"#, options: [.caseInsensitive]))
            .map { $0.numberOfMatches(in: text, options: [], range: NSRange(text.startIndex..., in: text)) } ?? 0
        let m = state.mystery
        let genders = [("hero", m.hero), ("mentor", m.ally), ("companion", m.decoy), ("keeper", m.culprit)]
            .map { "\($0.0) \(m.gender(of: $0.1) ?? "unknown")" }.joined(separator: ", ")
        lines.append("  they/them/their words (speech included): \(theyCount); genders: \(genders)")
        let offered = state.ideaForms(forPart: number, library: TemplateLibrary.shared, setting: setting).map(\.present)
        if !offered.isEmpty {
            lines.append("  choices offered: " + offered.enumerated().map { "\($0.offset + 1)) \($0.element)" }.joined(separator: " | "))
        }
        return lines
    }

    /// At the end of the story: where each fact of the mission actually ended up across all the parts.
    static func scifiChainLines(state: TemplateStoryState) -> [String] {
        let names = state.mystery.castNames
        let parts = (state.markedParts ?? []).map { scifiNormalized(TemplateMark.strip($0), names: names) }
        var lines = ["\(state.journeyGenre.name.uppercased()) CAUSAL CHAIN (fact: expected part -> found in)"]
        var missing = 0
        for fact in scifiFacts(state: state, partsWritten: nil) {
            let needle = scifiNormalized(fact.text, names: names)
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
