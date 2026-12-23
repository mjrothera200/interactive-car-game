import Foundation

/// Spells numbers out as words, the way a narrator would say them, so the
/// phonemizer has something to pronounce. Before this existed every digit
/// was silently dropped ("Chapter 1" was spoken as just "Chapter"):
/// `KokoroG2P` only keeps letters, and the CMU dictionary has no digit
/// entries.
enum KokoroNumberWords {
    private static let ones = [
        "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
        "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
        "seventeen", "eighteen", "nineteen",
    ]
    private static let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
    private static let scaleNames = ["", "thousand", "million", "billion", "trillion"]

    /// 0..<1000 as words: 342 -> ["three", "hundred", "forty", "two"]. Tens
    /// and units are separate words ("forty two", not "forty-two") so each
    /// is a plain dictionary word rather than an unknown hyphenated one.
    private static func below1000(_ value: Int) -> [String] {
        var words: [String] = []
        var n = value
        if n >= 100 {
            words.append(ones[n / 100])
            words.append("hundred")
            n %= 100
        }
        if n >= 20 {
            words.append(tens[n / 10])
            n %= 10
            if n > 0 { words.append(ones[n]) }
        } else if n > 0 {
            words.append(ones[n])
        }
        return words
    }

    /// 1234 -> "one thousand two hundred thirty four" (American style, no
    /// "and").
    static func cardinal(_ value: Int) -> String {
        if value == 0 { return "zero" }
        if value < 0 { return "minus " + cardinal(-value) }
        var groups: [Int] = []
        var n = value
        while n > 0 {
            groups.append(n % 1000)
            n /= 1000
        }
        var parts: [String] = []
        for (index, group) in groups.enumerated().reversed() where group > 0 {
            var words = below1000(group)
            if index > 0 && index < scaleNames.count { words.append(scaleNames[index]) }
            parts.append(words.joined(separator: " "))
        }
        return parts.joined(separator: " ")
    }

    /// Cardinal from a digit string. Leading-zero strings ("007") and
    /// anything too long for the scale names are read digit by digit.
    static func cardinal(digits rawDigits: String) -> String {
        let digits = rawDigits.filter { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty else { return "" }
        if (digits.count > 1 && digits.first == "0") || digits.count > 15 {
            return digits.compactMap { $0.wholeNumberValue }.map { ones[$0] }.joined(separator: " ")
        }
        guard let value = Int(digits) else { return "" }
        return cardinal(value)
    }

    /// 3 -> "third", 21 -> "twenty first", 20 -> "twentieth".
    static func ordinal(_ value: Int) -> String {
        let words = cardinal(value).split(separator: " ").map(String.init)
        guard let lastWord = words.last else { return "zeroth" }
        let irregular = ["one": "first", "two": "second", "three": "third", "five": "fifth",
                         "eight": "eighth", "nine": "ninth", "twelve": "twelfth"]
        let converted: String
        if let special = irregular[lastWord] {
            converted = special
        } else if lastWord.hasSuffix("y") {
            converted = String(lastWord.dropLast()) + "ieth"
        } else {
            converted = lastWord + "th"
        }
        return (words.dropLast() + [converted]).joined(separator: " ")
    }

    /// Four-digit years the way people say them: 1984 -> "nineteen eighty
    /// four", 1905 -> "nineteen oh five", 1900 -> "nineteen hundred",
    /// 2026 -> "twenty twenty six". Callers only pass 1100...1999 and
    /// 2010...2099.
    static func year(_ value: Int) -> String {
        let high = value / 100
        let low = value % 100
        let highWords = cardinal(high)
        if low == 0 { return highWords + " hundred" }
        if low < 10 { return highWords + " oh " + ones[low] }
        return highWords + " " + cardinal(low)
    }

    /// A number token as it appears in text -- optional thousands commas and
    /// an optional decimal part: "1,250.5" -> "one thousand two hundred
    /// fifty point five".
    static func spoken(_ token: String) -> String {
        let cleaned = token.replacingOccurrences(of: ",", with: "")
        let parts = cleaned.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard let wholePart = parts.first else { return "" }
        let whole = cardinal(digits: String(wholePart))
        guard parts.count == 2, !parts[1].isEmpty else { return whole }
        let fraction = parts[1].compactMap { $0.wholeNumberValue }.map { ones[$0] }.joined(separator: " ")
        return whole + " point " + fraction
    }

    /// The plural of a spoken number's last word, for decades: "eighty" -> "eighties", "ten" -> "tens", "hundred" -> "hundreds".
    static func plural(_ words: String) -> String {
        words.hasSuffix("y") ? String(words.dropLast()) + "ies" : words + "s"
    }

    static func isExactlyOne(_ token: String) -> Bool {
        token.replacingOccurrences(of: ",", with: "") == "1"
    }

    static func digitWord(_ value: Int) -> String {
        ones[min(max(value, 0), 19)]
    }
}

/// Rewrites text so everything left in it is pronounceable by the
/// letters-only phonemizer: digits, currency, percentages, times,
/// ordinals, decimals and years become words, and "&" becomes "and".
/// Deliberately conservative -- it only touches things that are
/// unambiguously numeric, and leaves ordinary prose alone.
enum KokoroTextNormalizer {
    private static let number = #"(?:\d{1,3}(?:,\d{3})+|\d+)"#

    /// Bump when a change here alters how existing text is said, so saved narration clips are rendered again
    /// (`NarrationCache` folds it into every key).
    static let spokenTextVersion = 1

    static func normalize(_ text: String) -> String {
        var s = text.replacingOccurrences(of: "&", with: " and ")

        // "Starring" (the host's "Starring Ava as ...") came out "stare-ring" even with a pronunciation fix, so it is
        // said as the two words it sounds like, "star ring" (Matt, Dec 23). Only the spoken text changes.
        s = replace(#"\b([Ss])tarring\b"#, in: s) { match, ns in ns.substring(with: match.range(at: 1)) + "tar ring" }

        // Accented letters: "café", "fiancée", "naïve", "Zoë". The letter-to-sound rules have no sound for "é", so the
        // letter was dropped ("caf"). Without the accent the word is in the dictionary ("cafe" = "ka-FAY") for almost
        // every English word that keeps its accent; the few where the plain spelling sounds different are spelled by sound.
        s = foldAccents(s)

        // Titles and abbreviations first ("Dr. Hale", "St. Louis", "Main St."): the phonemizer would otherwise read "Dr" as
        // "drive", "St" as "street", and stop at the full stop after every title.
        s = expandAbbreviations(s)

        // $5, $1,250, $3.50
        s = replace(#"\$\s?("# + number + #")(?:\.(\d{1,2})\b)?"#, in: s) { match, ns in
            let dollars = ns.substring(with: match.range(at: 1))
            var out = KokoroNumberWords.spoken(dollars) + (KokoroNumberWords.isExactlyOne(dollars) ? " dollar" : " dollars")
            if match.range(at: 2).location != NSNotFound {
                let centsText = ns.substring(with: match.range(at: 2))
                let cents = Int(centsText.count == 1 ? centsText + "0" : centsText) ?? 0
                if cents > 0 {
                    out += " and " + KokoroNumberWords.cardinal(cents) + (cents == 1 ? " cent" : " cents")
                }
            }
            return out
        }

        // 50%, 12.5 %
        s = replace("(" + number + #"(?:\.\d+)?)\s?%"#, in: s) { match, ns in
            KokoroNumberWords.spoken(ns.substring(with: match.range(at: 1))) + " percent"
        }

        // 3:30 -> "three thirty", 10:05 -> "ten oh five", 7:00 -> "seven o'clock"
        s = replace(#"\b(\d{1,2}):(\d{2})\b"#, in: s) { match, ns in
            guard let hour = Int(ns.substring(with: match.range(at: 1))),
                  let minute = Int(ns.substring(with: match.range(at: 2))),
                  hour < 24, minute < 60 else {
                return ns.substring(with: match.range)
            }
            let hourWords = KokoroNumberWords.cardinal(hour)
            if minute == 0 { return hourWords + " o'clock" }
            if minute < 10 { return hourWords + " oh " + KokoroNumberWords.digitWord(minute) }
            return hourWords + " " + KokoroNumberWords.cardinal(minute)
        }

        // 1st, 2nd, 3rd, 4th, 21st
        s = replace(#"\b("# + number + #")(?:st|nd|rd|th)\b"#, in: s, options: [.caseInsensitive]) { match, ns in
            let digits = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
            guard let value = Int(digits) else { return ns.substring(with: match.range) }
            return KokoroNumberWords.ordinal(value)
        }

        // 3.14 -> "three point one four"
        s = replace(#"\b("# + number + #")\.(\d+)\b"#, in: s) { match, ns in
            KokoroNumberWords.spoken(ns.substring(with: match.range))
        }

        // Decades and centuries: 1880s -> "eighteen eighties", 1900s -> "nineteen hundreds", 2010s -> "twenty tens", also
        // 1880's, '80s and 40s ("eighties", "forties"). Without this the digits were dropped and only the "s" was spoken.
        s = replace(#"\b(1[1-9]\d0|20[0-9]0)(?:['’]?s)\b"#, in: s) { match, ns in
            guard let value = Int(ns.substring(with: match.range(at: 1))) else { return ns.substring(with: match.range) }
            let words = value == 2000 ? "two thousand" : KokoroNumberWords.year(value)
            return KokoroNumberWords.plural(words)
        }
        s = replace(#"(?<![\p{L}\p{N}])['’]?\b([1-9]0)(?:['’]?s)\b"#, in: s) { match, ns in
            guard let value = Int(ns.substring(with: match.range(at: 1))) else { return ns.substring(with: match.range) }
            return KokoroNumberWords.plural(KokoroNumberWords.cardinal(value))
        }

        // Years: 1100-1999 and 2010-2099, read the way people say years.
        s = replace(#"\b(1[1-9]\d{2}|20[1-9]\d)\b"#, in: s) { match, ns in
            guard let value = Int(ns.substring(with: match.range(at: 1))) else { return ns.substring(with: match.range) }
            return KokoroNumberWords.year(value)
        }

        // Everything else numeric: 7, 42, 1,000, 2005.
        s = replace(#"\b"# + number + #"\b"#, in: s) { match, ns in
            KokoroNumberWords.spoken(ns.substring(with: match.range))
        }

        return s
    }

    // MARK: Accents

    /// Words whose accent changes the sound, so the plain spelling would be read wrong ("résumé" is not the verb
    /// "resume"; "piñata" has a "ny" sound). Key: the word without any ending, lower case; value: a spelling the voice
    /// reads right (the sounds are in `KokoroPronunciationOverrides`). A plural "s" is carried over.
    private static let accentedSpecials: [String: String] = [
        "résumé": "rezumay", "resumé": "rezumay", "piñata": "pinyata", "mañana": "manyana",
    ]

    /// Takes the accents off every letter ("é" -> "e", "ñ" -> "n", "ü" -> "u"), after turning the words in
    /// `accentedSpecials` into their by-sound spellings. Only the spoken text is changed, never the story text.
    static func foldAccents(_ text: String) -> String {
        guard text.contains(where: { !$0.isASCII }) else { return text }
        // One form for every accent (an "e" followed by a combining accent becomes "é"), so the words below match.
        var s = text.precomposedStringWithCanonicalMapping
        let alternatives = accentedSpecials.keys.sorted { $0.count > $1.count }.joined(separator: "|")
        s = replace("(?<![\\p{L}])(" + alternatives + ")(s?)(?![\\p{L}])", in: s, options: [.caseInsensitive]) { match, ns in
            let written = ns.substring(with: match.range(at: 1))
            guard let spoken = accentedSpecials[written.lowercased()] else { return ns.substring(with: match.range) }
            let plural = ns.substring(with: match.range(at: 2))
            return (written.first?.isUppercase == true ? spoken.prefix(1).uppercased() + spoken.dropFirst() : spoken) + plural
        }
        return s.folding(options: .diacriticInsensitive, locale: nil)
    }

    // MARK: Titles and abbreviations

    /// The abbreviations handled below, with an optional full stop. A match must stand alone (no letter or digit on either side).
    private static let abbreviationPattern = #"(?<![\p{L}\p{N}'’.])(Mrs|Mr|Ms|Mme|Drs|Dr|Prof|Capt|Lt|Sgt|Cpl|Col|Gen|Rev|Maj|Adm|Cmdr|Gov|Sen|St|Mt|Ft|Jr|Sr|vs|etc)(\.?)(?![\p{L}\p{N}])"#

    /// Words that start a new sentence, so "Ocean Dr. The ..." is a street and "Meet Dr. Hale" is a doctor.
    private static let sentenceStarters: Set<String> = [
        "the", "he", "she", "it", "they", "we", "i", "a", "an", "there", "then", "this", "that", "his", "her", "their", "as", "at",
        "in", "on", "and", "but", "so", "when", "after", "before", "if", "nobody", "everyone", "inside", "outside", "later",
    ]

    private static let titleWords: [String: String] = [
        "mr": "Mister", "mrs": "Missus", "ms": "Ms", "mme": "Madame", "drs": "Doctors", "prof": "Professor", "capt": "Captain",
        "lt": "Lieutenant", "sgt": "Sergeant", "cpl": "Corporal", "adm": "Admiral", "cmdr": "Commander",
    ]
    /// These are also ordinary words or names without the full stop ("gen", "rev", "col"), so they need it.
    private static let titleWordsNeedingStop: [String: String] = [
        "col": "Colonel", "gen": "General", "rev": "Reverend", "maj": "Major", "sen": "Senator", "gov": "Governor",
    ]

    /// Initialisms written with full stops: "D.C.", "U.S.", "U.S.A.", "P.O.", "J.R.R.", and "a.m." / "p.m.". The phonemizer
    /// treated every full stop as the end of a sentence, so "D.C." came out as "dee. see." with a stop after each letter.
    /// They become the letters with spaces and no stops ("D C", "U S A"), which the voice reads as letter names; the one
    /// letter whose dictionary entry is the article, "A", is written "ay" ("A.I." -> "ay I", "a.m." -> "ay M"). A full stop is
    /// kept after the last letter only when it really ends the sentence: at the end of the text or a line, or (for "a.m." and
    /// "p.m.") before a capitalised word, or (for capital letters) before a word that starts a sentence ("in D.C. The next
    /// day"), but not before a name ("the U.S. Army", "D.C. Comics"). Needs two or more letters, so "J. K. Rowling" and a
    /// single "A." are left alone.
    private static func expandInitialisms(_ text: String) -> String {
        func spoken(_ letters: [Character]) -> String {
            letters.map { $0 == "A" || $0 == "a" ? "ay" : String($0).uppercased() }.joined(separator: " ")
        }
        func stopAfter(_ ns: NSString, _ match: NSTextCheckingResult, hasStop: Bool, anyCapitalWordStartsASentence: Bool) -> String {
            guard hasStop else { return "" }
            let after = ns.substring(from: match.range.location + match.range.length)
            if after.range(of: #"^["”’']*(?:\s*$|\s*\n)"#, options: .regularExpression) != nil { return "." }
            guard after.range(of: #"^\s+["“‘']?\p{Lu}"#, options: .regularExpression) != nil else { return "" }
            if anyCapitalWordStartsASentence { return "." }
            let nextWord = after.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isLetter }.lowercased()
            return sentenceStarters.contains(nextWord) ? "." : ""
        }
        var s = replace(#"(?<![\p{L}\p{N}.])((?:\p{Lu}\.){1,}\p{Lu})(\.?)(?![\p{L}\p{N}])"#, in: text) { match, ns in
            let letters = ns.substring(with: match.range(at: 1)).filter { $0 != "." }
            let hasStop = match.range(at: 2).length > 0
            return spoken(Array(letters)) + stopAfter(ns, match, hasStop: hasStop, anyCapitalWordStartsASentence: false)
        }
        s = replace(#"(?<![\p{L}\p{N}.])([ap])\.m(\.?)(?![\p{L}\p{N}])"#, in: s, options: [.caseInsensitive]) { match, ns in
            let letter = ns.substring(with: match.range(at: 1))
            let hasStop = match.range(at: 2).length > 0
            return spoken(Array(letter + "m")) + stopAfter(ns, match, hasStop: hasStop, anyCapitalWordStartsASentence: true)
        }
        return s
    }

    /// Titles and abbreviations as the words a narrator says, without the full stop (which would read as the end of a sentence).
    /// Mr / Mrs / Ms / Mme and the military and professional titles only when a name (or "and") follows: "Mr. Finch",
    /// "Capt. Reyes", "Mr. and Mrs. Hale". "Dr." is "Doctor" before a name and "Drive" after a capitalised word when no name
    /// follows ("Ocean Dr."); "St." is "Saint" before a name ("St. Louis") and "Street" after a capitalised word or number
    /// ("Main St."); "Mt." is "Mount" and "Ft." "Fort" before a name; "Jr." and "Sr." follow a name; "vs." is "versus";
    /// "etc." is "et cetera"; "e.g." and "i.e." become "for example" and "that is". A full stop that really ends the sentence
    /// ("... on Ocean Dr. The next day") is kept after "Drive", "Street", "Junior", "Senior" and "et cetera".
    private static func expandAbbreviations(_ text: String) -> String {
        var s = replace(#"\be\.g\."#, in: text, options: [.caseInsensitive]) { _, _ in "for example" }
        s = replace(#"\bi\.e\."#, in: s, options: [.caseInsensitive]) { _, _ in "that is" }
        s = expandInitialisms(s)
        return replace(abbreviationPattern, in: s, options: [.caseInsensitive]) { match, ns in
            let original = ns.substring(with: match.range)
            let written = ns.substring(with: match.range(at: 1))
            let key = written.lowercased()
            // "dr" or "st" in lower case is not a title; "vs" and "etc" are normally lower case.
            guard key == "vs" || key == "etc" || written == written.capitalized || written == written.uppercased() else { return original }
            let hasStop = match.range(at: 2).length > 0
            let after = ns.substring(from: match.range.location + match.range.length)
            let before = ns.substring(to: match.range.location).trimmingCharacters(in: .whitespaces)
            let followedByName = after.range(of: #"^\s+["“‘']?\p{Lu}"#, options: .regularExpression) != nil
            let followedByAnd = after.range(of: #"^\s+(?:and|AND)\b"#, options: .regularExpression) != nil
            let endsSentence = after.range(of: #"^["”’']*(?:\s*$|\s+["“‘']?\p{Lu}|\s*\n)"#, options: .regularExpression) != nil
            let nextWord = after.trimmingCharacters(in: .whitespacesAndNewlines).prefix { $0.isLetter }.lowercased()
            let previous = before.range(of: #"[\p{L}\p{N}'’\-]+$"#, options: .regularExpression).map { String(before[$0]) } ?? ""
            let afterCapitalOrNumber = previous.first.map { $0.isUppercase || $0.isNumber } ?? false
            let stop = hasStop && endsSentence ? "." : ""
            let beforeAName = followedByName || followedByAnd
            // "Ocean Dr." / "Main St.": a street when a capitalised word or number comes before and no name follows.
            let isStreet = afterCapitalOrNumber && !followedByAnd && (!followedByName || sentenceStarters.contains(nextWord))
            if let word = titleWords[key] { return beforeAName ? word : original }
            if let word = titleWordsNeedingStop[key] { return hasStop && followedByName ? word : original }
            switch key {
            case "dr":
                if isStreet { return "Drive" + stop }
                return "Doctor"
            case "st":
                if isStreet { return "Street" + stop }
                return followedByName ? "Saint" : original
            case "mt": return followedByName ? "Mount" : original
            case "ft": return followedByName ? "Fort" : original
            case "jr": return afterCapitalOrNumber ? "Junior" + stop : original
            case "sr": return hasStop && afterCapitalOrNumber ? "Senior" + stop : original
            case "vs": return "versus"
            case "etc": return hasStop ? "et cetera" + stop : original
            default: return original
            }
        }
    }

    private static func replace(
        _ pattern: String,
        in text: String,
        options: NSRegularExpression.Options = [],
        transform: (NSTextCheckingResult, NSString) -> String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return text }
        let ns = text as NSString
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length)) {
            output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += transform(match, ns)
            cursor = match.range.location + match.range.length
        }
        output += ns.substring(from: cursor)
        return output
    }
}
