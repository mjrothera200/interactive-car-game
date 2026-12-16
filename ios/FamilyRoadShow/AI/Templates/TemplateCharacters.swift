import Foundation

// MARK: - Character details (Mode 2, all genres)
//
// A story that only says "Nico, the sculptor" gives the reader nothing to hold on to. When a
// new case is made, every person gets a short, code-written line about who they are (the
// hero also gets a habit that comes back at the end). The template writes those lines and
// lets the model add manner and detail around them (see the K slots in
// template-slots.txt); code owns the facts, the model only decorates.
//
// The pools are in `template-common.txt`, not in any genre's file, and nothing here knows
// about Mystery: a genre calls `draw` with its own cast and puts the values (`values`) into
// its templates.

/// The drawn details of one story's cast. Saved with the story; stored properties added later
/// must be optional.
struct TemplateCharacterProfile: Codable, Equatable {
    /// One sentence per role key ("hero", "ally", "decoy", "culprit" ...), with the name in it.
    var traits: [String: String] = [:]
    /// The hero's habit, and the same habit shown again at the end of the story.
    var habit: String = ""
    var callback: String = ""
    /// One more line per person (where they have lived, an everyday habit ...), starting with
    /// he / she / they. Optional so a story saved by an earlier build still loads.
    var extras: [String: String]? = nil
    /// A line per person that shows their habit again later (the mentor's, at the farewell in part 2). Optional so a story
    /// saved by an earlier build still loads.
    var callbacks: [String: String]? = nil
}

enum TemplateCharacters {
    /// Draws a trait for every person (different ones for different people), and a habit for
    /// the hero. `people` is the cast in order; the key "hero" uses the hero pool and gets a
    /// habit, every other key uses the pool for other people. Returns nil when the pools are
    /// missing (an old template file), so the story simply has no character lines.
    static func draw(people: [(key: String, name: String)], genders: [String: String] = [:], library: TemplateLibrary,
                     traitPools: [String: String] = [:], habitPool: String = "habit.hero") -> TemplateCharacterProfile? {
        let heroTraits = library.pool(traitPools["hero"] ?? "trait.hero")
        let personTraits = library.pool("trait.person").shuffled()
        let habits = library.pool(habitPool)
        guard !heroTraits.isEmpty || !personTraits.isEmpty else { return nil }

        var profile = TemplateCharacterProfile()
        var extras: [String: String] = [:]
        let extraPool = library.pool("trait.extra").shuffled()
        var nextExtra = 0
        var nextPerson = 0
        for person in people {
            let entry: String?
            if person.key == "hero" {
                entry = heroTraits.randomElement()
            } else if let pool = traitPools[person.key], let chosen = library.pool(pool).randomElement() {
                // A genre's own pool for this person (a Romance's love interest).
                entry = chosen
            } else {
                entry = personTraits.isEmpty ? nil : personTraits[nextPerson % personTraits.count]
                nextPerson += 1
            }
            if let entry {
                profile.traits[person.key] = TemplateEvaluator.evaluate(entry, values: ["self": person.name])
            }
            // A second line about the person (background, not temperament, so it never
            // contradicts the trait). It starts with he / she / they: it is written right after
            // the trait sentence, which names only this person.
            if !extraPool.isEmpty {
                var forms = pronouns(name: person.name, isHero: person.key == "hero", gender: genders[person.name])
                forms["self"] = person.name
                extras[person.key] = TemplateEvaluator.evaluate(extraPool[nextExtra % extraPool.count], values: forms)
                nextExtra += 1
            }
        }
        if !extras.isEmpty { profile.extras = extras }
        if let hero = people.first(where: { $0.key == "hero" }), let raw = habits.randomElement() {
            let pieces = raw.components(separatedBy: " => ")
            profile.habit = TemplateEvaluator.evaluate(pieces[0].trimmingCharacters(in: .whitespaces), values: ["self": hero.name])
            if pieces.count > 1 {
                profile.callback = TemplateEvaluator.evaluate(pieces[1].trimmingCharacters(in: .whitespaces), values: ["self": hero.name])
            }
        }
        return profile
    }

    /// Puts a genre's own trait and / or second line for one person over the random ones drawn by `draw` (a culprit's manner
    /// that fits the reason, an ally's tie to the missing thing). A blank or missing line leaves the drawn one. `values` are the
    /// code values the line may use ({culprit}, {item} ...); the person's own forms ({self}, {Self.he}, {self.his}) are added.
    static func link(_ profile: inout TemplateCharacterProfile?, key: String, name: String, trait: String?, extra: String?,
                     genders: [String: String], values: [String: String]) {
        guard profile != nil else { return }
        var forms = pronouns(name: name, isHero: key == "hero", gender: genders[name])
        forms["self"] = name
        let merged = values.merging(forms) { _, new in new }
        if let trait, !trait.trimmingCharacters(in: .whitespaces).isEmpty {
            profile?.traits[key] = TemplateEvaluator.evaluate(trait, values: merged)
        }
        if let extra, !extra.trimmingCharacters(in: .whitespaces).isEmpty {
            var all = profile?.extras ?? [:]
            all[key] = TemplateEvaluator.evaluate(extra, values: merged)
            profile?.extras = all
        }
    }

    /// Puts a habit and its callback over the random trait drawn for one person, from the pool lines of the form
    /// `habit => callback` ("{self} was quick to offer {food5} to anyone who looked worried. => {mentor} would not let {hero} leave
    /// without {food5}."). The habit is planted in part 1 (`{mentor.trait}`) and the callback is shown again at the farewell in part 2
    /// (`{mentor.callback}`). Both may use the flavor lists, so `values` has to hold them ({food5} ...) as well as the names the lines use.
    /// A pool without such lines leaves the drawn trait as it was.
    static func linkPairedTrait(_ profile: inout TemplateCharacterProfile, key: String, name: String, gender: String?,
                                pool: [String], values: [String: String]) {
        guard let entry = pool.filter({ $0.contains(" => ") }).randomElement() else { return }
        let pieces = entry.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        var merged = values.merging(pronouns(name: name, isHero: key == "hero", gender: gender)) { _, new in new }
        merged["self"] = name
        profile.traits[key] = TemplateEvaluator.evaluate(pieces[0], values: merged)
        if pieces.count > 1, !pieces[1].isEmpty {
            var all = profile.callbacks ?? [:]
            all[key] = TemplateEvaluator.evaluate(pieces[1], values: merged)
            profile.callbacks = all
        }
    }

    /// The template values for a profile: `{hero.trait}`, `{ally.trait}` ..., `{hero.habit}`,
    /// `{hero.callback}`. Empty strings when the story has no profile (a story saved by an
    /// earlier build).
    static func values(_ profile: TemplateCharacterProfile?, keys: [String]) -> [String: String] {
        var values: [String: String] = [:]
        for key in keys {
            values["\(key).trait"] = profile?.traits[key] ?? ""
            values["\(key).extra"] = profile?.extras?[key] ?? ""
            values["\(key).callback"] = profile?.callbacks?[key] ?? ""
        }
        values["hero.habit"] = profile?.habit ?? ""
        values["hero.callback"] = profile?.callback ?? ""
        return values
    }

    /// The he / him / his forms for a person, as template values (`self.he`, `self.him`,
    /// `self.his`; `{Self.he}` capitalises). A woman: she, her, her. A man: he, him, his. A hero
    /// whose gender is not known: they, them, their. Anyone else with no known gender: the name.
    /// Use them only in the sentence right after one that names only this person, so the
    /// pronoun cannot mean anyone else. Write the verb after "they" so it also fits a plural
    /// ("had", "kept", "spent": not "was", "has").
    static func pronouns(name: String, isHero: Bool, gender: String?) -> [String: String] {
        let he: String
        let him: String
        let his: String
        switch gender {
        case "woman":
            he = "she"; him = "her"; his = "her"
        case "man":
            he = "he"; him = "him"; his = "his"
        default:
            if isHero {
                he = "they"; him = "them"; his = "their"
            } else {
                he = name; him = name; his = name + "'s"
            }
        }
        return ["self.he": he, "self.him": him, "self.his": his]
    }

    /// The same forms for a cast, as `hero.he`, `ally.his` ... (keys with the role name).
    static func pronounValues(people: [(key: String, name: String)], genders: [String: String]) -> [String: String] {
        var values: [String: String] = [:]
        for person in people {
            let forms = pronouns(name: person.name, isHero: person.key == "hero", gender: genders[person.name])
            values["\(person.key).he"] = forms["self.he"] ?? person.name
            values["\(person.key).him"] = forms["self.him"] ?? person.name
            values["\(person.key).his"] = forms["self.his"] ?? person.name
        }
        return values
    }

    /// The sentences, for the model's system prompt (consistent manner in the model's words).
    static func promptLine(_ profile: TemplateCharacterProfile?, order: [String]) -> String {
        guard let profile else { return "" }
        let sentences = order.compactMap { profile.traits[$0] }.filter { !$0.isEmpty }
        return sentences.isEmpty ? "" : "About the people: " + sentences.joined(separator: " ")
    }
}


// MARK: - Renaming a character (Mode 2, all genres)
//
// The Change dialog's Adjustments tab for a Mini Story offers exactly one adjustment: give one of the story's
// characters (never the hero) a new name. It is done by code, with no model call: the cast's names are plain
// values in the saved story state (`MysteryCase.ally`, `.decoy`, `.culprit`, which every genre uses), so every part
// written afterwards picks up the new name by itself, and the finished parts, the saved state and the offered
// choices get an exact whole-word replacement. The character keeps their gender, so "she" and "his" stay right.

enum TemplateCharacterRenamer {
    /// One character who can be renamed.
    struct Candidate: Identifiable, Equatable {
        var name: String
        var role: String
        /// "woman", "man" or nil.
        var gender: String?
        var id: String { name }
    }

    static let maxNameLength = 24

    /// The pattern for `word` standing alone: not inside a longer word ("Zeb" is not found in "Zebra"), but found in
    /// "Zeb's" and "Zeb,".
    private static func wordRegex(_ word: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}_])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{N}_])")
    }

    static func contains(_ text: String, word: String) -> Bool {
        guard !word.isEmpty, let regex = wordRegex(word) else { return false }
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func containsIgnoringCase(_ text: String, word: String) -> Bool {
        guard !word.isEmpty,
              let regex = try? NSRegularExpression(pattern: "(?<![\\p{L}\\p{N}_])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{N}_])", options: [.caseInsensitive]) else { return false }
        return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// `text` with every whole-word `old` replaced by `new`, for each rename in turn.
    static func replacing(_ renames: [(old: String, new: String)], in text: String) -> String {
        var result = text
        for rename in renames {
            guard let regex = wordRegex(rename.old) else { continue }
            result = regex.stringByReplacingMatches(
                in: result, range: NSRange(result.startIndex..., in: result),
                withTemplate: NSRegularExpression.escapedTemplate(for: rename.new)
            )
        }
        return result
    }

    /// The characters the reader has already met, in the order ally, decoy, culprit. A name that has not appeared in
    /// the story yet (the culprit before the reveal) is not offered, so nothing is given away.
    static func candidates(in state: TemplateStoryState, storyText: [String]) -> [Candidate] {
        let m = state.mystery
        let cast: [(name: String, role: String)] = [(m.ally, m.allyRole), (m.decoy, m.decoyRole), (m.culprit, m.culpritRole)]
        var seen = Set<String>()
        var found: [Candidate] = []
        for person in cast where !person.name.isEmpty && !seen.contains(person.name) {
            guard storyText.contains(where: { contains($0, word: person.name) }) else { continue }
            seen.insert(person.name)
            found.append(Candidate(name: person.name, role: person.role, gender: m.gender(of: person.name)))
        }
        return found
    }

    /// Cleans what the reader typed: letters, an inner apostrophe or hyphen, and single spaces, each word starting
    /// with a capital except "of", "the" and the like after the first word. Called as they type. Spaces are kept so a
    /// full name such as "Matt Smith" stays visible for `NameCheck` to turn away, while "Captain James" and
    /// "James of Avalon" are allowed.
    static func cleanedTyping(_ raw: String) -> String {
        var out = ""
        for ch in raw {
            if ch.isLetter { out.append(ch) }
            else if ch.isWhitespace, let last = out.last, last != " " { out.append(" ") }
            else if (ch == "'" || ch == "\u{2019}" || ch == "-"), !out.isEmpty { out.append(ch == "\u{2019}" ? "'" : ch) }
            if out.count >= maxNameLength { break }
        }
        guard !out.isEmpty else { return "" }
        let endsWithSpace = out.hasSuffix(" ")
        var words = out.split(separator: " ").map(String.init)
        for index in words.indices {
            let word = words[index]
            if index > 0, NameCheckData.connectors.contains(word.lowercased()) { words[index] = word.lowercased(); continue }
            words[index] = word.prefix(1).uppercased() + word.dropFirst()
        }
        return words.joined(separator: " ") + (endsWithSpace ? " " : "")
    }

    /// nil when `name` is fine as the new name for `old`; otherwise the message to show. `otherNewNames` are the
    /// names typed for the other characters in the same go.
    static func problem(with name: String, replacing old: String, state: TemplateStoryState, storyText: [String], otherNewNames: [String]) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        if trimmed.count < 2 { return "A name needs at least two letters." }
        if let last = trimmed.last, !last.isLetter { return "A name has to end with a letter." }
        if trimmed == old { return "That is already this character's name." }
        let m = state.mystery
        // "Captain James" and "James of Avalon" are judged by the name in them ("James"), so they cannot double up on
        // another character's name or on a word the story already uses; the character's own name may be kept inside.
        let core = NameCheck.coreName(of: trimmed)
        let oldCore = NameCheck.coreName(of: old)
        let taken = [m.hero, m.ally, m.decoy, m.culprit].filter { $0 != old } + otherNewNames
        if taken.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame || NameCheck.coreName(of: $0).caseInsensitiveCompare(core) == .orderedSame }) {
            return "Another character already has that name."
        }
        if core.caseInsensitiveCompare(oldCore) != .orderedSame, storyText.contains(where: { containsIgnoringCase($0, word: core) }) {
            return "That word is already used in your story. Please pick another name."
        }
        if LocalLLMGuard.screenInput(trimmed) != nil {
            return "That name can't be used in this story. Please pick another."
        }
        return nil
    }

    /// A random built-in name of the character's gender that is not used anywhere in the story or in `excluding`.
    static func suggestion(gender: String?, storyText: [String], excluding: [String]) -> String? {
        let women = LocalNameVariety.womenNames, men = LocalNameVariety.menNames
        let pool: [String] = gender == "woman" ? women : (gender == "man" ? men : (women + men))
        let blocked = Set(excluding.map { $0.lowercased() })
        return pool.shuffled().first { name in
            !blocked.contains(name.lowercased()) && !storyText.contains(where: { containsIgnoringCase($0, word: name) })
        }
    }

    /// The saved state with every rename applied everywhere in it: the cast, clues and reasons that carry a name, the
    /// character lines, the model's world and character text, and the gender tags (which are keyed by name). Nil if the
    /// state could not be rebuilt, in which case nothing should be changed.
    static func renamed(_ state: TemplateStoryState, renames: [(old: String, new: String)]) -> TemplateStoryState? {
        guard let data = try? JSONEncoder().encode(state),
              let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        func walk(_ value: Any) -> Any {
            if let text = value as? String { return replacing(renames, in: text) }
            if let list = value as? [Any] { return list.map(walk) }
            if let dict = value as? [String: Any] {
                var out: [String: Any] = [:]
                for (key, inner) in dict {
                    // Only a capitalised key can be a person's name (the structure's own field names start lower case).
                    let isName = key.first?.isUppercase ?? false
                    out[isName ? replacing(renames, in: key) : key] = walk(inner)
                }
                return out
            }
            return value
        }
        guard let rebuilt = try? JSONSerialization.data(withJSONObject: walk(object)),
              let decoded = try? JSONDecoder().decode(TemplateStoryState.self, from: rebuilt) else { return nil }
        return decoded
    }
}

enum CharacterRenameError: LocalizedError {
    case notAvailable
    case invalid(String)
    case failed

    var errorDescription: String? {
        switch self {
        case .notAvailable: return "Characters can't be renamed in this story."
        case .invalid(let message): return message
        case .failed: return "The new names couldn't be saved. Nothing was changed."
        }
    }
}
