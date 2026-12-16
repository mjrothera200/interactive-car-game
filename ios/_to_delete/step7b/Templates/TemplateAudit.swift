import Foundation

// MARK: - Mode 2 test-run report
//
// Pure functions that turn one rendered part (or a whole story) into the lines
// the test-run log prints: who wrote what, and whether the part hangs together.
// Nothing here changes the story; it only measures it. The flags are the things a
// reader would notice (a fact named too early, the same sentence opener over and
// over) so a test log can be read for them quickly.
// General: what a genre cares about comes in as `TemplateFactRules` (Mystery's are
// built in `TemplateSanityMystery.swift`); nothing here knows a genre.

enum TemplateAudit {
    struct PartReport {
        var lines: [String]
        var flags: [String]
    }

    // MARK: One part

    static func auditPart(number: Int, clean: String, marked: String, slots: [RenderedSlot], rules: TemplateFactRules, earlier: String) -> PartReport {
        var lines: [String] = []
        var flags: [String] = []
        let hero = rules.hero
        let totalWords = wordCount(clean)
        let modelWords = slots.filter { $0.source == .model }.reduce(0) { $0 + wordCount($1.words) }
        let stockWords = slots.filter { $0.source == .stock }.reduce(0) { $0 + wordCount($1.words) }
        let modelCount = slots.filter { $0.source == .model }.count
        let stockCount = slots.filter { $0.source == .stock }.count
        let share = totalWords > 0 ? Int((Double(modelWords) / Double(totalWords) * 100).rounded()) : 0
        let paragraphs = clean.components(separatedBy: "\n\n").filter { !$0.isEmpty }.count
        lines.append("words \(totalWords) in \(paragraphs) paragraph(s); model words \(modelWords) (\(share)%), stock words \(stockWords); slots: \(modelCount) model, \(stockCount) stock")

        // Sentence openers.
        let sentenceList = splitSentences(clean)
        let heroStarts = sentenceList.filter { startsWithWord($0, hero) }.count
        let heroMentions = occurrences(of: hero, in: clean)
        lines.append("sentences \(sentenceList.count); starting with \(hero): \(heroStarts); \(hero) named \(heroMentions) time(s)")
        if sentenceList.count >= 6, Double(heroStarts) / Double(sentenceList.count) > 0.4 {
            flags.append("\(heroStarts) of \(sentenceList.count) sentences start with the hero's name")
        }
        var openers: [String: Int] = [:]
        for sentence in sentenceList {
            let first = sentence.split(separator: " ").prefix(2).joined(separator: " ").lowercased()
            if !first.isEmpty { openers[first, default: 0] += 1 }
        }
        for (opener, count) in openers where count >= 3 && opener.lowercased() != hero.lowercased() {
            flags.append("\"\(opener) ...\" opens \(count) sentences")
        }

        // Facts the genre's rules say must not appear yet, or must appear in this part.
        for fact in rules.withheld where number <= fact.untilPart && !fact.text.isEmpty && clean.range(of: fact.text, options: .caseInsensitive) != nil {
            flags.append("part \(number) names \(fact.label), which belongs to a later part")
        }
        for fact in rules.required where fact.part == number && !fact.text.isEmpty {
            if clean.range(of: TemplateSanity.factKey(fact.text), options: .caseInsensitive) == nil {
                flags.append("part \(number) never names \(fact.label)")
            }
        }
        if !TemplateSanity.unanchoredPronouns(in: clean, gendered: rules.gendered).isEmpty {
            flags.append("he/she wording that is not tied to a named person")
        }
        if !rules.tracked.isEmpty {
            var counts: [String] = []
            for fact in rules.tracked { counts.append("\(fact.label) \(occurrences(of: fact.text, in: clean))x") }
            lines.append("facts named: " + counts.joined(separator: "; "))
        }

        // Repetition inside the part and against earlier parts.
        let duplicates = duplicateSentences(sentenceList)
        for sentence in duplicates { flags.append("sentence repeated in this part: \"\(sentence.prefix(70))\"") }
        let shared = repeatedPhrases(clean, against: earlier, length: 5, limit: 3, ignoring: rules.recurring)
        for phrase in shared { flags.append("phrase repeated from an earlier part: \"\(phrase)\"") }

        // Words the model brought in that the template and the earlier story do not have.
        let modelOnly = modelSpans(in: marked).joined(separator: " ")
        let templateOnly = removingModelSpans(from: marked)
        let known = Set(tokens(templateOnly + " " + earlier))
        var seen = Set<String>()
        var newWords: [String] = []
        for token in tokens(modelOnly) where !known.contains(token) && token.count >= 4 && !seen.contains(token) {
            seen.insert(token)
            newWords.append(token)
        }
        if !newWords.isEmpty {
            lines.append("words new to the story (model only): \(newWords.prefix(24).joined(separator: ", "))")
        }

        if totalWords < 70 { flags.append("short part (\(totalWords) words)") }
        if totalWords > 230 { flags.append("long part (\(totalWords) words)") }
        let slotTotal = modelCount + stockCount
        if slotTotal >= 3, stockCount * 2 > slotTotal { flags.append("most slots fell back to stock text (\(stockCount) of \(slotTotal))") }
        return PartReport(lines: lines, flags: flags)
    }

    // MARK: Whole story

    /// Summary lines for the stored marked parts (index 0 = part 1).
    static func storySummary(markedParts: [String], state: TemplateStoryState, recurring: [String] = []) -> [String] {
        var lines: [String] = []
        var totalWords = 0
        var totalModel = 0
        for (index, marked) in markedParts.enumerated() where !marked.isEmpty {
            let clean = TemplateMark.strip(marked)
            let words = wordCount(clean)
            let model = modelSpans(in: marked).reduce(0) { $0 + wordCount($1) }
            totalWords += words
            totalModel += model
            let share = words > 0 ? Int((Double(model) / Double(words) * 100).rounded()) : 0
            lines.append("part \(index + 1): \(words) words, model \(model) (\(share)%)")
        }
        let share = totalWords > 0 ? Int((Double(totalModel) / Double(totalWords) * 100).rounded()) : 0
        lines.append("story: \(totalWords) words, model \(totalModel) (\(share)%), branches chosen (parts 2-5): \(state.branches.map { String($0 + 1) }.joined(separator: ", "))")
        // The same opener or phrase across the whole story.
        let full = markedParts.map(TemplateMark.strip).joined(separator: "\n\n")
        let repeats = repeatedPhrases(full, against: "", length: 5, limit: 6, ignoring: recurring)
        if !repeats.isEmpty { lines.append("phrases that occur more than once in the story: " + repeats.map { "\"\($0)\"" }.joined(separator: "; ")) }
        return lines
    }

    // MARK: Helpers

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    private static func tokens(_ text: String) -> [String] {
        text.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
    }

    static func splitSentences(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            current.append(character)
            if character == ".", TemplateSlotFiller.endsWithAbbreviation(current.dropLast()) {
                index += 1
                continue
            }
            if character == "." || character == "!" || character == "?" {
                var next = index + 1
                while next < characters.count, "\"\u{201D}\u{2019}')".contains(characters[next]) {
                    current.append(characters[next])
                    next += 1
                }
                if next >= characters.count || characters[next].isWhitespace {
                    let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { result.append(trimmed) }
                    current = ""
                    index = next
                    continue
                }
                index = next
                continue
            }
            index += 1
        }
        let rest = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rest.isEmpty { result.append(rest) }
        return result
    }

    private static func startsWithWord(_ sentence: String, _ word: String) -> Bool {
        let trimmed = sentence.trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C} "))
        return trimmed.lowercased().hasPrefix(word.lowercased() + " ") || trimmed.lowercased() == word.lowercased()
    }

    private static func occurrences(of needle: String, in text: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        return text.components(separatedBy: needle).count - 1
    }

    private static func duplicateSentences(_ sentences: [String]) -> [String] {
        var seen = Set<String>()
        var duplicates: [String] = []
        for sentence in sentences {
            let key = tokens(sentence).joined(separator: " ")
            guard key.count > 12 else { continue }
            if !seen.insert(key).inserted { duplicates.append(sentence) }
        }
        return duplicates
    }

    /// Runs of `length` words that occur in `text` and also in `other` (or, when
    /// `other` is empty, more than once in `text`), up to `limit`.
    private static func repeatedPhrases(_ text: String, against other: String, length: Int, limit: Int, ignoring recurring: [String] = []) -> [String] {
        let words = tokens(text)
        // Phrases inside the setting, a place name or a clue recap are meant to come back.
        let intended = recurring.map { tokens($0).joined(separator: " ") }.filter { !$0.isEmpty }
        func isIntended(_ gram: String) -> Bool {
            if intended.contains(where: { $0.contains(gram) || gram.contains($0) }) { return true }
            // A run that is the setting or a place name plus one more word ("in St. Louis, in early") is intended too.
            let parts = gram.split(separator: " ").map(String.init)
            guard parts.count >= 4 else { return false }
            let near = [parts.dropLast().joined(separator: " "), parts.dropFirst().joined(separator: " ")]
            return intended.contains { text in near.contains { text.contains($0) } }
        }
        guard words.count >= length else { return [] }
        func grams(_ list: [String]) -> [String] {
            guard list.count >= length else { return [] }
            return (0...(list.count - length)).map { list[$0..<($0 + length)].joined(separator: " ") }
        }
        var result: [String] = []
        if other.isEmpty {
            var counts: [String: Int] = [:]
            for gram in grams(words) { counts[gram, default: 0] += 1 }
            for gram in grams(words) where counts[gram, default: 0] > 1 && !result.contains(gram) && !isIntended(gram) {
                // Skip a run that only extends one already listed.
                if result.contains(where: { $0.contains(gram) || gram.contains($0) }) { continue }
                result.append(gram)
                if result.count >= limit { break }
            }
        } else {
            let otherGrams = Set(grams(tokens(other)))
            for gram in grams(words) where otherGrams.contains(gram) && !result.contains(gram) && !isIntended(gram) {
                if result.contains(where: { $0.contains(gram) || gram.contains($0) }) { continue }
                result.append(gram)
                if result.count >= limit { break }
            }
        }
        return result
    }

    /// The model's words in a marked part, one string per span.
    static func modelSpans(in marked: String) -> [String] {
        var spans: [String] = []
        var current: String?
        for character in marked {
            if character == TemplateMark.modelOpen { current = "" }
            else if character == TemplateMark.modelClose {
                if let span = current { spans.append(span) }
                current = nil
            } else if current != nil {
                current!.append(character)
            }
        }
        return spans
    }

    /// The marked part with the model's spans taken out (other markers removed).
    private static func removingModelSpans(from marked: String) -> String {
        var result = ""
        var inModel = false
        for character in marked {
            if character == TemplateMark.modelOpen { inModel = true; result += " " }
            else if character == TemplateMark.modelClose { inModel = false }
            else if !inModel && !TemplateMark.all.contains(character) { result.append(character) }
        }
        return result
    }
}
