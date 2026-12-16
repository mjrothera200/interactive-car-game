import Foundation

// MARK: - Common-sense checks after a part is written (Mode 2)
//
// The slot checks look at one model reply at a time. This looks at the FINISHED part
// the way a reader would, and at the case before the story starts:
//
//  * repairs (safe, mechanical, done silently and logged): "a ancient" -> "an ancient",
//    "the the", doubled or stray punctuation, a sentence that starts in lower case,
//    a paragraph with no full stop at its end.
//  * errors (something is wrong that a reader would see): a value in the template that
//    was never filled in, a left-over { } or [ID], a sentence that stops mid-thought,
//    an odd number of quotation marks, a repeated sentence, the person responsible named
//    too early, a later place named too soon, a fact that the code must write is missing.
//    An error the model may have caused (`retryable`) makes the service write the part
//    again, and, if that fails too, write it from code only. An error in the template or
//    the case cannot be fixed by writing again; it is shown loudly in the log instead.
//  * warnings (worth a look in the log, not worth a re-write): he/she wording in the
//    narration, the hero never named, a one- or two-word paragraph.
//
// This file is the GENERAL part: everything here works for any genre. What is
// genre-specific is passed in as `TemplateFactRules` (which facts must not appear
// before which part, which must appear in which part, who the hero is); Mystery's
// rules, and Mystery's check of a new case, are in `TemplateSanityMystery.swift`.
// A new genre supplies its own rules and its own case check and changes nothing here.
//
// General checks: repairs (a/an, doubled words, punctuation, capitals, end marks), values
// the template could not fill in, left-over template syntax, placeholder words, stray
// characters, part length, quotation marks, sentences that stop mid-thought, repeated
// sentences, he/she wording, the hero being named. Rule-driven checks: "withheld" and
// "required" facts.

enum TemplateSanity {
    struct Issue {
        let text: String
        /// True when writing the part again might fix it (the model wrote it); false for
        /// a hole in the template or the case, which only a code change can fix.
        let retryable: Bool
    }

    struct Report {
        /// The part after repairs, with markers.
        var marked: String
        /// The same without markers.
        var text: String
        var repairs: [String]
        var errors: [Issue]
        var warnings: [String]

        var needsRetry: Bool { errors.contains { $0.retryable } }
        /// Lower is better; an error counts far more than a warning.
        var score: Int { errors.count * 100 + warnings.count }
    }

    /// Markers that may sit between two words (zero or more).
    private static let marks = "[\u{E000}-\u{E007}\u{E100}-\u{E17F}]*"

    // MARK: One finished part

    static func check(number: Int, marked rawMarked: String, misses: [String], rules: TemplateFactRules) -> Report {
        var repairs: [String] = []
        let marked = repaired(rawMarked, repairs: &repairs)
        let text = TemplateMark.strip(marked)
        let lower = text.lowercased()
        var errors: [Issue] = []
        var warnings: [String] = []

        // 1. Holes in the template: a value that was never filled in.
        for miss in misses {
            errors.append(Issue(text: "template value not filled in: \(miss)", retryable: false))
        }
        if text.range(of: #"[{}]|\[[A-Z][0-9A-Z]*\]|#branch|@(pool|part|ideas|set|fallback)"#, options: .regularExpression) != nil {
            errors.append(Issue(text: "template syntax left in the text ({ } or a [slot])", retryable: false))
        }
        if text.range(of: #"\(null\)|%@|%d|\bnull\b|\bnil\b|\bundefined\b|\bTBD\b|\bXXX\b|lorem ipsum"#, options: [.regularExpression, .caseInsensitive]) != nil {
            errors.append(Issue(text: "placeholder wording in the text (null, nil, undefined, TBD ...)", retryable: false))
        }
        if text.unicodeScalars.contains(where: { $0.value >= 0xE000 && $0.value <= 0xF8FF }) {
            errors.append(Issue(text: "a private marker character is left in the story text", retryable: false))
        }
        if text.range(of: "[<>*_`|\\\\^~\u{FFFD}]", options: .regularExpression) != nil {
            errors.append(Issue(text: "formatting characters in the text", retryable: true))
        }
        // Brackets never belong in the story; the slot checks stop the model from writing them,
        // so they come from code (for example a name still carrying a "(woman)" tag).
        if text.contains("(") || text.contains(")") {
            let snippet = text.range(of: #"[^.!?\n]{0,24}[()][^.!?\n]{0,24}"#, options: .regularExpression).map { String(text[$0]) } ?? ""
            errors.append(Issue(text: "brackets in the story text: \"\(snippet)\"", retryable: false))
        }

        // 2. Size.
        let words = TemplateAudit.wordCount(text)
        if words < 40 { errors.append(Issue(text: "the part is only \(words) words", retryable: true)) }
        if words > 450 { warnings.append("the part is \(words) words long") }

        // 3. Paragraphs: quotation marks balanced, nothing tiny.
        for (index, paragraph) in text.components(separatedBy: "\n\n").enumerated() where !paragraph.isEmpty {
            let quotes = paragraph.filter { $0 == "\"" }.count
            if quotes % 2 != 0 {
                errors.append(Issue(text: "paragraph \(index + 1) has an odd number of quotation marks", retryable: true))
            }
            if TemplateAudit.wordCount(paragraph) < 3 {
                warnings.append("paragraph \(index + 1) is only \(TemplateAudit.wordCount(paragraph)) word(s): \"\(paragraph)\"")
            }
        }

        // 4. Sentences: none stops mid-thought, none is repeated.
        let sentences = TemplateAudit.splitSentences(text)
        // Words no sentence can end on. (Not "on", "by", "to", "her" ... : "the day went on" is fine.)
        let danglers: Set<String> = ["a", "an", "the", "and", "or", "but", "of", "with", "their", "into", "onto", "than", "if", "because", "while", "when"]
        var seen = Set<String>()
        for sentence in sentences {
            let trimmed = sentence.trimmingCharacters(in: CharacterSet(charactersIn: ".!?,;:\"\u{201D}\u{2019}' "))
            // Speech that ends at its closing quote ("...everywhere I can think of.") is finished.
            let endsAtQuote = sentence.trimmingCharacters(in: .whitespaces).last.map { "\"\u{201D}".contains($0) } ?? false
            // "for a good while." ends on a noun, not a conjunction.
            let wordsBeforeLast = trimmed.split(separator: " ").dropLast().last.map { String($0).lowercased() } ?? ""
            if !endsAtQuote, let last = trimmed.split(separator: " ").last.map({ String($0).lowercased() }), danglers.contains(last),
               !(last == "while" && ["a", "good", "long", "little", "short", "whole", "great", "while"].contains(wordsBeforeLast)) {
                errors.append(Issue(text: "a sentence stops mid-thought: \"\(String(sentence.suffix(60)))\"", retryable: true))
            }
            let key = sentence.lowercased().filter { $0.isLetter || $0 == " " }
            if key.count > 12, !seen.insert(key).inserted {
                errors.append(Issue(text: "a sentence is repeated: \"\(String(sentence.prefix(60)))\"", retryable: true))
            }
        }

        // 5. Facts the genre's rules say the story must not reach yet.
        for fact in rules.withheld where number <= fact.untilPart && !fact.text.isEmpty && lower.contains(fact.text.lowercased()) {
            errors.append(Issue(text: "\(fact.label) is named in part \(number), before the story reaches it", retryable: true))
        }

        // 6. Facts the genre's rules say the code must have written in this part.
        for fact in rules.required where fact.part == number {
            let key = factKey(fact.text)
            if !key.isEmpty, !lower.contains(key) {
                errors.append(Issue(text: "a code-written fact is missing: \(fact.label) (\"\(key)\")", retryable: false))
            }
        }

        // 7. Warnings.
        if !rules.hero.isEmpty, !lower.contains(rules.hero.lowercased()) { warnings.append("the hero (\(rules.hero)) is never named") }
        for snippet in unanchoredPronouns(in: text, gendered: rules.gendered).prefix(3) {
            warnings.append("he/she wording that is not tied to a named person: \"\(snippet)\"")
        }
        for snippet in theirForKnownGender(in: text, hero: rules.hero, gendered: rules.gendered).prefix(3) {
            warnings.append("\"their/them\" used where the person's gender is known: \"\(snippet)\"")
        }
        for gram in repeatedAcrossNeighbours(sentences, ignoring: rules.recurring).prefix(3) {
            warnings.append("the phrase \"\(gram)\" is in two sentences in a row")
        }

        // Last of all (so no check above is affected): a name that starts several sentences in a
        // row is written as he or she, where that cannot mean anyone else.
        let varied = variedNames(in: marked, gendered: rules.gendered)
        if varied.count > 0 { repairs.append("a repeated name written as he/she (\(varied.count)x)") }
        return Report(marked: varied.marked, text: TemplateMark.strip(varied.marked), repairs: repairs, errors: errors, warnings: warnings)
    }

    // MARK: Variety in names (general)

    /// "Kevin frowned. Kevin stepped forward." reads better as "Kevin frowned. He stepped forward."
    /// A sentence that starts with the name of a cast member of KNOWN gender becomes "He"/"She" when
    /// the sentence before it (in the same paragraph, outside speech) is about that person alone,
    /// and no more than two sentences in a row start with a pronoun. The hero with no known gender
    /// is left alone. Text between markers is changed like any other.
    /// The start of a required fact without its first word (usually a name, which the name-variety
    /// pass may have turned into "She"), for finding it in the text.
    static func factKey(_ text: String) -> String {
        let parts = text.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let rest = parts.count == 2 ? String(parts[1]) : text
        return String(rest.prefix(30)).lowercased()
    }

    static func variedNames(in marked: String, gendered: [String: String]) -> (marked: String, count: Int) {
        let known = gendered.filter { $0.value == "man" || $0.value == "woman" }
        guard !known.isEmpty,
              let boundary = try? NSRegularExpression(pattern: "[.!?][\"\u{201D}\u{2019}']*[\u{E000}-\u{E007}\u{E100}-\u{E17F}]*[ \\t]+[\u{E000}-\u{E007}\u{E100}-\u{E17F}]*", options: []),
              let pronounStart = try? NSRegularExpression(pattern: "^[\u{E000}-\u{E007}\u{E100}-\u{E17F}]*(He|She|His|Her)\\b", options: [])
        else { return (marked, 0) }
        let cast = Array(known.keys)
        var total = 0
        var paragraphs = marked.components(separatedBy: "\n\n")
        for index in paragraphs.indices {
            let paragraph = paragraphs[index]
            let ns = paragraph as NSString
            let cuts = boundary.matches(in: paragraph, range: NSRange(location: 0, length: ns.length)).map { $0.range.location + $0.range.length }
            if cuts.isEmpty { continue }
            let starts = [0] + cuts
            func piece(_ i: Int) -> String {
                let end = i + 1 < starts.count ? starts[i + 1] : ns.length
                return ns.substring(with: NSRange(location: starts[i], length: end - starts[i]))
            }
            var edits: [(range: NSRange, word: String)] = []
            var run = 0   // sentences in a row that start with a pronoun
            func startsWithPronoun(_ text: String) -> Bool {
                pronounStart.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) != nil
            }
            run = startsWithPronoun(piece(0)) ? 1 : 0
            for i in 1..<starts.count {
                let text = piece(i)
                let before = TemplateMark.strip(ns.substring(to: starts[i]))
                var replaced = false
                if before.filter({ $0 == "\"" }).count % 2 == 0, run < 2 {
                    for name in cast {
                        guard let regex = try? NSRegularExpression(pattern: "^[\u{E000}-\u{E007}\u{E100}-\u{E17F}]*(" + NSRegularExpression.escapedPattern(for: name) + ")(?=[ \\t])", options: []),
                              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))
                        else { continue }
                        let afterName = TemplateMark.strip((text as NSString).substring(from: match.range.location + match.range.length)).trimmingCharacters(in: .whitespaces)
                        let nextWord = afterName.split(separator: " ").first.map { $0.lowercased() } ?? ""
                        if nextWord == "and" || nextWord == "or" || nextWord.hasPrefix("'") { continue }
                        let previous = TemplateMark.strip(piece(i - 1))
                        guard TemplateSlotFiller.previousSentenceIsAbout(name, in: previous, cast: cast, genders: known) else { continue }
                        let nameRange = match.range(at: 1)
                        edits.append((NSRange(location: starts[i] + nameRange.location, length: nameRange.length), known[name] == "man" ? "He" : "She"))
                        replaced = true
                        break
                    }
                }
                run = (replaced || startsWithPronoun(text)) ? run + 1 : 0
            }
            if edits.isEmpty { continue }
            var result = ns
            for edit in edits.reversed() { result = result.replacingCharacters(in: edit.range, with: edit.word) as NSString }
            paragraphs[index] = result as String
            total += edits.count
        }
        return (paragraphs.joined(separator: "\n\n"), total)
    }

    // MARK: Warning helpers (general)

    /// Sentences of the narration (outside quotation marks) with a he/she/him/her/his in them but no
    /// name of a cast member whose gender is known, so nothing says who the pronoun means.
    static func unanchoredPronouns(in text: String, gendered: [String: String]) -> [String] {
        let pieces = text.components(separatedBy: "\"")
        var found: [String] = []
        for (index, piece) in pieces.enumerated() where index % 2 == 0 {
            var previousNamed = false   // the sentence before names a cast member, so a pronoun here is tied to it
            for sentence in TemplateAudit.splitSentences(piece) {
                let lowered = sentence.lowercased()
                let namesCast = gendered.keys.contains(where: { lowered.contains($0.lowercased()) })
                let hasPronoun = sentence.range(of: #"\b(he|she|him|her|his|hers|himself|herself)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
                // A run of sentences that go on about a person named at the start of the run
                // ("Thaddeus watched ... He had lived ... He spent ...") stays tied to that person.
                defer { previousNamed = namesCast || (hasPronoun && previousNamed) }
                guard hasPronoun else { continue }
                if namesCast || previousNamed { continue }
                found.append(String(sentence.prefix(70)))
            }
        }
        return found
    }

    /// Sentences with "their/them" in which exactly one cast member of known gender is named and
    /// the hero is not: "their" probably means that person, and a pronoun would be right.
    static func theirForKnownGender(in text: String, hero: String, gendered: [String: String]) -> [String] {
        var found: [String] = []
        for sentence in TemplateAudit.splitSentences(text) {
            // A real plural ("the two of them", "both of them", "set them all down") is fine.
            let withoutPlurals = sentence.replacingOccurrences(
                of: #"\b(?:two|three|four|both|all|each|several|some|many|most|few|one|none|neither|either)\s+of\s+(?:them|their)\b|\bthem\s+(?:all|both|together)\b"#,
                with: "", options: [.regularExpression, .caseInsensitive])
            guard withoutPlurals.range(of: #"\b(their|them)\b"#, options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            let lowered = sentence.lowercased()
            // The hero with no known gender is "they"; a hero of known gender is checked like anyone else.
            if !hero.isEmpty, gendered[hero] == nil, lowered.contains(hero.lowercased()) { continue }
            let named = gendered.keys.filter { lowered.contains($0.lowercased()) }
            if named.count == 1 { found.append(String(sentence.prefix(70))) }
        }
        return found
    }

    /// Three-word runs (not made only of small words) that occur in two sentences next to each
    /// other: "the Blackwood Street" twice in a row.
    static func repeatedAcrossNeighbours(_ sentences: [String], ignoring recurring: [String] = []) -> [String] {
        let intended = recurring.map { $0.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).joined(separator: " ") }.filter { !$0.isEmpty }
        let small: Set<String> = ["the", "a", "an", "of", "to", "in", "on", "at", "and", "with", "for", "from", "by", "was", "were", "is", "it", "that", "as", "but", "or", "had", "has", "his", "her", "their", "they", "he", "she"]
        func grams(_ sentence: String) -> Set<String> {
            let words = sentence.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
            guard words.count >= 3 else { return [] }
            var result = Set<String>()
            for start in 0...(words.count - 3) {
                let run = Array(words[start..<(start + 3)])
                if run.allSatisfy({ small.contains($0) }) { continue }
                result.insert(run.joined(separator: " "))
            }
            return result
        }
        var found: [String] = []
        var previous = Set<String>()
        for sentence in sentences {
            let current = grams(sentence)
            for gram in current.intersection(previous).sorted() where !found.contains(gram) && !intended.contains(where: { $0.contains(gram) }) { found.append(gram) }
            previous = current
        }
        return found
    }

    // MARK: Repairs

    private static func repaired(_ input: String, repairs: inout [String]) -> String {
        let mk = marks
        var text = input

        // "the the" (markers may sit between the two).
        text = transform(text, pattern: "\\b(the|a|an|of|to|and|in|on|at|with|for|from|by|was|were|is|his|her|their)([ \\t]+)(\(mk))\\1\\b[ \\t]?", options: [.caseInsensitive], note: "doubled word", repairs: &repairs) { match, source in
            source.substring(with: match.range(at: 1)) + source.substring(with: match.range(at: 2)) + source.substring(with: match.range(at: 3))
        }
        // "end.." and ", ." -> one mark.
        text = transform(text, pattern: "(?<![.!?])([.!?])(\(mk))([.!?])(?![.!?])", note: "doubled full stop", repairs: &repairs) { match, source in
            source.substring(with: match.range(at: 1)) + source.substring(with: match.range(at: 2))
        }
        text = transform(text, pattern: "([,;:])(\(mk))([.!?])", note: "comma before a full stop", repairs: &repairs) { match, source in
            source.substring(with: match.range(at: 3)) + source.substring(with: match.range(at: 2))
        }
        text = transform(text, pattern: "(,)(\(mk)),", note: "doubled comma", repairs: &repairs) { match, source in
            source.substring(with: match.range(at: 1)) + source.substring(with: match.range(at: 2))
        }
        // A space in front of punctuation, and double spaces.
        text = transform(text, pattern: "[ \\t]+(\(mk)[,;:.!?])", note: "space before punctuation", repairs: &repairs) { match, source in
            source.substring(with: match.range(at: 1))
        }
        text = transform(text, pattern: "[ \\t]{2,}", note: "double space", repairs: &repairs) { _, _ in " " }
        // A sentence that starts in lower case.
        text = transform(text, pattern: "(?<!\\.)([.!?]\(mk)[ \\t]+\(mk))([a-z])", note: "sentence starting in lower case", repairs: &repairs) { match, source in
            source.substring(with: match.range(at: 1)) + source.substring(with: match.range(at: 2)).uppercased()
        }
        // a / an.
        text = transform(text, pattern: "\\b([Aa]n?)(\(mk)[ \\t]+\(mk))([A-Za-z][A-Za-z'\\-]*)", note: "a / an", repairs: &repairs) { match, source in
            let article = source.substring(with: match.range(at: 1))
            let gap = source.substring(with: match.range(at: 2))
            let word = source.substring(with: match.range(at: 3))
            guard let first = word.first, first.isLowercase else { return nil }
            let wantsAn = needsAn(word.lowercased())
            if wantsAn == (article.lowercased() == "an") { return nil }
            var fixed = wantsAn ? "an" : "a"
            if article.first?.isUppercase == true { fixed = fixed.capitalized }
            return fixed + gap + word
        }
        // Every paragraph ends with a full stop (or other end mark).
        var paragraphs = text.components(separatedBy: "\n\n")
        var endings = 0
        for index in paragraphs.indices {
            if let fixed = terminated(paragraphs[index]) {
                paragraphs[index] = fixed
                endings += 1
            }
        }
        if endings > 0 { repairs.append("paragraph without an end mark (\(endings)x)") }
        text = paragraphs.joined(separator: "\n\n")
        return text
    }

    /// Applies `build` to every match of `pattern`; a nil result leaves the match as it is.
    private static func transform(_ text: String, pattern: String, options: NSRegularExpression.Options = [], note: String, repairs: inout [String], _ build: (NSTextCheckingResult, NSString) -> String?) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        let source = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: source.length))
        var result = source
        var changed = 0
        for match in matches.reversed() {
            guard let replacement = build(match, source) else { continue }
            if replacement == source.substring(with: match.range) { continue }
            result = result.replacingCharacters(in: match.range, with: replacement) as NSString
            changed += 1
        }
        if changed > 0 { repairs.append("\(note) (\(changed)x)") }
        return result as String
    }

    /// Does the word (lower case) take "an"?
    private static func needsAn(_ word: String) -> Bool {
        guard let first = word.first else { return false }
        if "aeio".contains(first) {
            for sounded in ["one", "once", "ouija", "eu", "ewe"] where word.hasPrefix(sounded) { return false }
            return true
        }
        if first == "u" {
            for sounded in ["unicorn", "uniform", "union", "unit", "unique", "univers", "use", "usual", "utensil", "utility", "uranium", "ukulele"] where word.hasPrefix(sounded) { return false }
            return true
        }
        if first == "h" {
            for silent in ["hour", "honest", "honor", "honour", "heir", "herb"] where word.hasPrefix(silent) { return true }
            return false
        }
        return false
    }

    /// The paragraph with an end mark added, or nil when it already has one.
    private static func terminated(_ paragraph: String) -> String? {
        var characters = Array(paragraph)
        var index = characters.count
        while index > 0 {
            let c = characters[index - 1]
            if TemplateMark.all.contains(c) || c == "\"" || c == "\u{201D}" || c.isWhitespace { index -= 1 } else { break }
        }
        guard index > 0 else { return nil }
        let last = characters[index - 1]
        if last.isLetter || last.isNumber {
            characters.insert(".", at: index)
            return String(characters)
        }
        if last == "," || last == ";" || last == ":" {
            characters[index - 1] = "."
            return String(characters)
        }
        return nil
    }
}
