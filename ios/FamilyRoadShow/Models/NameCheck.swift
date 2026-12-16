import Foundation

/// The "first names only" check on the Hero and the romantic interest (and a safety net on character renames).
/// A full real name (a first name plus a surname) in a story invites misuse against real people, so a name that
/// looks like one is turned away with a message that says how to fix it. It cannot stop a determined reader (a
/// misspelled surname gets through), so it is a speed bump, not a wall.
///
/// What is allowed (rules 1 to 4) and blocked (5 and 6):
/// 1. One word: always fine.
/// 2. Leading titles ("Sir", "Captain", "Dr", "Aunt" ... see `NameCheckData.titles`) followed by one word:
///    "Sir James", "Captain Smith". Mr, Mrs, Ms and Miss are not titles here: they go with a surname.
/// 3. A name, then "of" / "the" / "from" ..., then anything: "James of Avalon", "Conan the Bold".
/// 4. Two words where the second is itself a first name: double first names ("Billy Bob", "Mary Ann"). A hyphenated
///    word counts as one word ("Mary-Ann", "Ruby-Stone").
/// 5. BLOCKED: two words where the second is anything else, a common surname ("James Johnson") or a word the lists
///    do not know ("Matt Foobar"), or where either word is an initial ("James J", "J. Smith"). Made-up two-word
///    names are caught too; "Kael-Ironheart" or "Kael the Bold" get through.
/// 6. BLOCKED: three or more words with no title in front and no "of" / "the" ("James Robert Johnson").
/// Titles in front are removed first, so "Sir James Johnson" is judged as "James Johnson".
enum NameCheck {
    /// nil when `entry` is fine, else the message to show. `entry` is the whole box text ("Name, who they are"):
    /// only the part before the first comma is looked at, so the description after it is left alone.
    static func problem(inEntry entry: String) -> String? {
        guard let name = StoryInput.commaParts(entry).first else { return nil }
        return problem(forName: name)
    }

    /// nil when `name` is fine, else the message to show.
    static func problem(forName name: String) -> String? {
        let all = words(in: name)
        guard let onlyWord = all.first else { return nil }
        if all.count == 1 { return isJoinedFullName(onlyWord) ? genericMessage : nil }

        // Leading titles (at most two) come off first.
        var start = 0
        while start < all.count, start < 2, NameCheckData.titles.contains(all[start].key) { start += 1 }
        let core = Array(all[start...])
        guard core.count >= 2 else { return core.first.map(isJoinedFullName) == true ? genericMessage : nil }

        // "James of Avalon": the part before the connector is judged, what follows it is free.
        if let connector = core.indices.dropFirst().first(where: { NameCheckData.connectors.contains(core[$0].key) }) {
            let head = Array(core[..<connector])
            if head.count == 1 { return nil }
            if head.count == 2, !looksLikeFullName(head[0], head[1]) { return nil }
            return message(first: core[0])
        }
        if core.count >= 3 { return message(first: core[0]) }
        return looksLikeFullName(core[0], core[1]) ? message(first: core[0]) : nil
    }

    /// The name itself, without leading titles and what follows an "of" / "the": "Captain James" and "James of Avalon"
    /// both give "James". Used to keep a new name from doubling up on a name already in the story.
    static func coreName(of name: String) -> String {
        let all = words(in: name)
        var start = 0
        while start < all.count - 1, start < 2, NameCheckData.titles.contains(all[start].key) { start += 1 }
        return all.indices.contains(start) ? all[start].shown : name
    }

    // MARK: - Pieces

    private struct Word {
        let shown: String      // as typed, without the punctuation around it
        let key: String        // lowercase a to z only, accents removed: "O'Brien" is "obrien"
        let parts: [String]    // keys of the pieces of a hyphenated word
        var isInitial: Bool { key.count == 1 }
    }

    /// Two words that read as first name + surname. The second word has to be a known first name that is not
    /// also a common surname ("Billy Bob", "Mary Ann"); anything else, known or unknown ("James Johnson",
    /// "Matt Foobar"), is taken to be a surname.
    private static func looksLikeFullName(_ first: Word, _ second: Word) -> Bool {
        if first.isInitial || second.isInitial { return true }
        // "Smith-Jones" is a surname; "Mary-Ann" is fine because every piece is a first name.
        return !second.parts.allSatisfy(isPlainFirstName)
    }

    /// A first name and a surname typed as one word to get round the check. Caught when the capital letter in the
    /// middle gives it away ("MattRothera", handled in `words(in:)`), or when the word is a known first name followed
    /// by a known surname ("Mattjohnson"). A joined name with a surname the lists do not know, all in lower case
    /// ("Mattrothera"), cannot be told from an invented name and gets through.
    private static func isJoinedFullName(_ word: Word) -> Bool {
        let key = word.key
        guard word.parts.count == 1, key.count >= 7, !NameCheckData.firstNames.contains(key) else { return false }
        let letters = Array(key)
        for split in 3...(letters.count - 4) {
            let head = String(letters[..<split]), tail = String(letters[split...])
            if NameCheckData.firstNames.contains(head), NameCheckData.surnames.contains(tail), !NameCheckData.firstNames.contains(tail) { return true }
        }
        return false
    }

    /// "MattRothera" read as "Matt" and "Rothera": split where a capital follows a lower-case letter, but only when
    /// every piece has three or more letters, so "McDonald", "DeShawn" and "LaToya" are left alone.
    private static func camelPieces(_ text: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        var previous: Character?
        for ch in text {
            if let previous, previous.isLowercase, ch.isUppercase { pieces.append(current); current = "" }
            current.append(ch)
            previous = ch
        }
        pieces.append(current)
        let longEnough = pieces.allSatisfy { $0.filter(\.isLetter).count >= 3 }
        return pieces.count > 1 && longEnough ? pieces : [text]
    }

    private static func isPlainFirstName(_ key: String) -> Bool {
        NameCheckData.firstNames.contains(key) && !NameCheckData.surnames.contains(key)
    }

    private static func words(in text: String) -> [Word] {
        let separators = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
        let hyphens = Set<Character>(["-", "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}"])
        return text.components(separatedBy: separators).flatMap { piece -> [Word] in
            let trimmed = piece.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            return camelPieces(trimmed).compactMap { shown in
                let wordKey = key(of: shown)
                guard !wordKey.isEmpty else { return nil }
                let parts = shown.split(whereSeparator: { hyphens.contains($0) }).map { key(of: String($0)) }.filter { !$0.isEmpty }
                return Word(shown: shown, key: wordKey, parts: parts)
            }
        }
    }

    private static func key(of text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).lowercased()
        return String(folded.filter { $0 >= "a" && $0 <= "z" })
    }

    // MARK: - Message

    /// Says what to do, using the reader's own first word when it looks like a name.
    private static let genericMessage = "Please use first names only. Titles and places are fine, like \"Captain James\" or \"James of Avalon\"."

    private static func message(first: Word) -> String {
        let name = first.shown
        if name.count >= 2, !first.isInitial, !NameCheckData.titles.contains(first.key) {
            let shown = name.prefix(1).uppercased() + name.dropFirst()
            return "Please use first names only. Titles and places are fine, like \"Captain \(shown)\" or \"\(shown) of Avalon\"."
        }
        return "Please use first names only. Titles and places are fine, like \"Captain James\" or \"James of Avalon\"."
    }
}
