import Foundation

// MARK: - Rendering a template (Mode 2)
//
// Walks one template line by line. Plain text and `{code}` are written by code;
// at a `[SLOT]` the renderer asks its `SlotFiller` for the words that finish the
// sentence the text before it started. When the filler has nothing usable, the
// slot's stock text is written instead, so a part can always be finished (with
// the filler always returning nil the whole story is code-written).
//
// The renderer also remembers WHO wrote each stretch of text: the text it builds
// carries private marker characters around the model's words and around stock
// replacements (`TemplateMark`). `Result.text` is the clean story text;
// `Result.marked` keeps the markers, for the test-run log.

/// Private-use characters that mark who wrote a stretch of a rendered part.
enum TemplateMark {
    static let modelOpen: Character = "\u{E000}"
    static let modelClose: Character = "\u{E001}"
    static let stockOpen: Character = "\u{E002}"
    static let stockClose: Character = "\u{E003}"

    /// Around the id of the slot (or tag) that wrote the model span that follows: `tagOpen`, the id's letters, `tagClose`,
    /// then `modelOpen`. The letters are stored as private-use characters too (U+E100 plus the ASCII code), so every
    /// piece of code that skips markers skips the whole tag, and a saved story decodes the same way on any launch.
    /// Read by Mini Story Markup Mode (`AppConfig.miniStoryMarkupMode`).
    static let tagOpen: Character = "\u{E004}"
    static let tagClose: Character = "\u{E005}"
    /// Around a value that code filled in (`{hero}`, `{pick: ...}`, `{choice: ...}`), written only while
    /// `AppConfig.miniStoryMarkupTemplate` is on. Like the model and stock markers, a tag (the value's name) goes just before it.
    static let codeOpen: Character = "\u{E006}"
    static let codeClose: Character = "\u{E007}"
    private static let tagLetterBase: UInt32 = 0xE100

    static let all: Set<Character> = {
        var marks: Set<Character> = [modelOpen, modelClose, stockOpen, stockClose, tagOpen, tagClose, codeOpen, codeClose]
        for code in 0..<128 {
            if let scalar = Unicode.Scalar(tagLetterBase + UInt32(code)) { marks.insert(Character(scalar)) }
        }
        return marks
    }()

    /// The tag for a `{...}` value: its name, or "pick" / "choice" for those two forms.
    static func codeLabel(_ expression: String) -> String {
        let trimmed = expression.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("pick:") { return "pick" }
        if trimmed.hasPrefix("choice:") { return "choice" }
        return trimmed
    }

    /// The marker text for a tag id such as "H2" or "WORLD" (ASCII only; anything else is dropped).
    static func tag(_ id: String) -> String {
        var text = String(tagOpen)
        for scalar in id.unicodeScalars where scalar.isASCII {
            if let encoded = Unicode.Scalar(tagLetterBase + scalar.value) { text.unicodeScalars.append(encoded) }
        }
        text.append(tagClose)
        return text
    }

    /// The ASCII letter a tag character stands for, or nil when it is not one.
    static func tagLetter(_ character: Character) -> Character? {
        guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first,
              scalar.value >= tagLetterBase, scalar.value < tagLetterBase + 128,
              let ascii = Unicode.Scalar(scalar.value - tagLetterBase) else { return nil }
        return Character(ascii)
    }

    /// Markup Mode only: says why a tagged model call (`[WORLD]`, `[HERO]`) is not made, when it is not. Writes nothing
    /// when none of the reasons applies (the call is made and its result is logged by `TemplateMarkupLog`).
    static func logSkippedCall(tag: String, reasons: [(applies: Bool, text: String)]) {
        let why = reasons.filter(\.applies).map(\.text)
        guard !why.isEmpty else { return }
        TemplateMarkupLog.shared.addLines(["[\(tag)] NOT called: \(why.joined(separator: "; "))"])
    }

    /// One stretch of a marked part: plain template text, the model's words, a stock replacement or a value filled in
    /// by code, with the tag of the slot or value that wrote it (nil for plain text and untagged spans).
    struct Run {
        enum Kind { case plain, model, stock, code }
        var text: String
        var kind: Kind
        var tag: String?
        var isModel: Bool { kind == .model }
    }

    /// Splits a marked part into runs, in order, for Mini Story Markup Mode.
    static func runs(of marked: String) -> [Run] {
        var runs: [Run] = []
        var text = ""
        var kind = Run.Kind.plain
        var building: String?
        var pending: String?
        var runTag: String?
        for character in marked {
            if character == tagOpen {
                building = ""
            } else if character == tagClose {
                pending = building
                building = nil
            } else if building != nil {
                if let letter = tagLetter(character) { building?.append(letter) }
            } else if character == modelOpen || character == stockOpen || character == codeOpen {
                if !text.isEmpty { runs.append(Run(text: text, kind: kind, tag: runTag)); text = "" }
                kind = character == modelOpen ? .model : (character == stockOpen ? .stock : .code)
                runTag = pending
                pending = nil
            } else if character == modelClose || character == stockClose || character == codeClose {
                if !text.isEmpty { runs.append(Run(text: text, kind: kind, tag: runTag)); text = "" }
                kind = .plain
                runTag = nil
            } else if !all.contains(character) {
                text.append(character)
            }
        }
        if !text.isEmpty { runs.append(Run(text: text, kind: kind, tag: runTag)) }
        return runs
    }

    /// The text without any marker.
    static func strip(_ text: String) -> String {
        String(text.filter { !all.contains($0) })
    }

    /// A readable version for the console: the model's words in «», stock text in ‹›.
    static func display(_ text: String) -> String {
        var result = ""
        for character in text {
            switch character {
            case modelOpen: result += "«"
            case modelClose: result += "»"
            case stockOpen: result += "‹"
            case stockClose: result += "›"
            case codeOpen: result += "\u{27E8}"
            case codeClose: result += "\u{27E9}"
            case tagOpen: result += "["
            case tagClose: result += "] "
            default: result.append(tagLetter(character) ?? character)
            }
        }
        return result
    }
}

/// What the filler is asked for at one slot.
struct SlotRequest {
    let slot: TemplateSlot
    /// The sentence started so far, from its first word to the slot (empty when
    /// the slot starts a new sentence). For a speech slot it ends with an open
    /// quotation mark.
    let lead: String
    /// Everything written in this piece up to the slot (the lead included).
    let pieceSoFar: String
}

/// Returns the checked words that finish the sentence, or nil to use stock text.
typealias SlotFiller = (SlotRequest) async -> String?

/// Where one slot's words came from.
struct RenderedSlot {
    enum Source { case model, stock }
    let id: String
    let source: Source
    /// The words as they appear in the part (for a stock slot, the replacement sentence).
    let words: String
}

/// Collects the values a template asked for that could not be filled in (unknown
/// name, or a name whose value is empty), so a part can be checked for holes.
final class TemplateMissLog {
    private(set) var entries: [String] = []

    func add(_ entry: String) {
        if !entries.contains(entry) { entries.append(entry) }
    }
}

enum TemplateEvaluator {
    /// Values that are allowed to be empty (the text around them is written for both cases).
    private static let mayBeEmpty: Set<String> = [
        "culprit.intro", "idea.focus", "idea.focus.note", "decoy.close",
        // Romance: empty before the story has reached them.
        "mix.recap", "friend.close", "partner.occupation", "partner.detail", "proof", "partner.trait", "partner.extra", "friend.trait", "friend.extra", "other.trait", "other.extra",
        // Fantasy: empty before the story has reached them, or when the reader gave no job.
        "journey.recap", "offer", "hero.job", "world1", "world2", "world3", "world4", "job.trial", "job.peril", "job.close", "consequence", "peril", "tick1", "tick2", "tick3", "tick4", "press2", "press3", "press4", "press5", "quirk1", "quirk2", "quirk3", "payoff", "backstory", "vanish2", "notice", "hesitate", "rule", "wish", "parting", "confession", "mentor.trait", "mentor.extra", "companion.trait", "companion.extra", "guardian.trait", "guardian.extra",
        // Details that a story saved by an earlier build does not have.
        "hero.trait", "hero.habit", "hero.callback", "mentor.callback", "ally.trait", "decoy.trait", "culprit.trait",
        "culprit.hint", "reason.detail", "decoy.hint", "decoy.peace",
        "hero.extra", "ally.extra", "decoy.extra", "culprit.extra",
        "sound1", "sound2", "sound3", "sight1", "sight2", "sight3", "smell1", "smell2"
    ]

    /// Fills in `{code}` values, `{pick: a | b}` and `{choice: a | b | c}` in a
    /// string. Model slots found in the string are dropped. An unknown name gives "".
    /// A value that could not be filled in is noted in `misses`, when given.
    static func evaluate(_ text: String, values: [String: String], misses: TemplateMissLog? = nil) -> String {
        evaluate(TemplateLibrary.segments(of: text), values: values, misses: misses)
    }

    static func evaluate(_ segments: [TemplateSegment], values: [String: String], misses: TemplateMissLog? = nil) -> String {
        var result = ""
        for segment in segments {
            switch segment {
            case .text(let text): result += text
            case .slot: break
            case .code(let expression): result += value(of: expression, values: values, misses: misses)
            }
        }
        return result
    }

    static func value(of expression: String, values: [String: String], misses: TemplateMissLog? = nil) -> String {
        let trimmed = expression.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("pick:") {
            let options = TemplateLibrary.splitTopLevel(String(trimmed.dropFirst(5)), on: "|")
            guard let chosen = options.randomElement() else { return "" }
            return evaluate(chosen.trimmingCharacters(in: .whitespaces), values: values, misses: misses)
        }
        if trimmed.hasPrefix("choice:") {
            // The option that matches the reader's choice for this part (0 = first).
            let options = TemplateLibrary.splitTopLevel(String(trimmed.dropFirst(7)), on: "|")
            guard !options.isEmpty else { return "" }
            let wanted = Int(values["#branch"] ?? "") ?? 0
            let index = min(max(wanted, 0), options.count - 1)
            return evaluate(options[index].trimmingCharacters(in: .whitespaces), values: values, misses: misses)
        }
        if let exact = values[trimmed] {
            if exact.isEmpty && !mayBeEmpty.contains(trimmed) { misses?.add("{\(trimmed)} is empty") }
            return exact
        }
        if let first = trimmed.first, first.isUppercase {
            let lowered = first.lowercased() + trimmed.dropFirst()
            if let found = values[lowered] {
                if found.isEmpty && !mayBeEmpty.contains(lowered) { misses?.add("{\(trimmed)} is empty") }
                return capitalizingFirst(found)
            }
        }
        misses?.add("{\(trimmed)} is not a known value")
        return ""
    }

    /// Markup Mode: the text of a {pick: ...} or {choice: ...} in pieces, so a value the model supplied (`modelValueNames`, lower-case
    /// first letter) can be shown as model text. Picks and values are drawn here, once, the same way `value(of:)` draws them.
    static func pieces(of expression: String, values: [String: String], modelValueNames: Set<String>, misses: TemplateMissLog? = nil) -> [(text: String, modelName: String?)] {
        var result: [(text: String, modelName: String?)] = []
        func add(_ text: String, _ name: String?) {
            if name == nil, let last = result.last, last.modelName == nil {
                result[result.count - 1].text += text
            } else {
                result.append((text, name))
            }
        }
        func walk(_ expression: String) {
            let trimmed = expression.trimmingCharacters(in: .whitespaces)
            var chosen: String?
            if trimmed.hasPrefix("pick:") {
                chosen = TemplateLibrary.splitTopLevel(String(trimmed.dropFirst(5)), on: "|").randomElement()
            } else if trimmed.hasPrefix("choice:") {
                let options = TemplateLibrary.splitTopLevel(String(trimmed.dropFirst(7)), on: "|")
                if !options.isEmpty {
                    let wanted = Int(values["#branch"] ?? "") ?? 0
                    chosen = options[min(max(wanted, 0), options.count - 1)]
                }
            } else {
                let text = value(of: trimmed, values: values, misses: misses)
                let lowerFirst = trimmed.prefix(1).lowercased() + trimmed.dropFirst()
                add(text, !text.isEmpty && modelValueNames.contains(lowerFirst) ? lowerFirst : nil)
                return
            }
            guard let chosen else { return }
            for segment in TemplateLibrary.segments(of: chosen.trimmingCharacters(in: .whitespaces)) {
                switch segment {
                case .text(let text): add(text, nil)
                case .slot: break
                case .code(let inner): walk(inner)
                }
            }
        }
        walk(expression)
        return result
    }

    static func capitalizingFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }
}

struct TemplateRenderer {
    let library: TemplateLibrary
    let values: [String: String]
    let fill: SlotFiller
    /// Every value a template line asked for that could not be filled in.
    let misses = TemplateMissLog()
    /// Values whose words the model supplied (see `TemplateStoryState.modelValueNames`): with Mini Story Markup Mode on they
    /// are marked as model text (yellow) instead of as code values (blue).
    var modelValueNames: Set<String> = []
    /// Words the model supplied that code wrote into a longer value (a place or a role inside {plan}, {incident}, {cue1} ...; see
    /// `TemplateStoryState.modelPhrases`): Markup Mode shows them as model text inside that value, which stays code for the rest.
    var modelPhrases: [(name: String, text: String)] = []

    private func hasModelPhrase(_ text: String) -> Bool {
        modelPhrases.contains { text.range(of: $0.text, options: .caseInsensitive) != nil }
    }

    /// A code value in Markup Mode: the model's words in it (`modelPhrases`) as model text, the rest as code (when code values are marked).
    private func markedCode(_ text: String, label: String) -> String {
        var result = ""
        var rest = Substring(text)
        func code(_ piece: Substring) {
            guard !piece.isEmpty else { return }
            if AppConfig.miniStoryMarkupTemplate {
                result += TemplateMark.tag(label) + String(TemplateMark.codeOpen) + piece + String(TemplateMark.codeClose)
            } else {
                result += piece
            }
        }
        while !rest.isEmpty {
            var best: (range: Range<Substring.Index>, name: String)?
            for phrase in modelPhrases {
                guard let found = rest.range(of: phrase.text, options: .caseInsensitive) else { continue }
                if let current = best, found.lowerBound > current.range.lowerBound || (found.lowerBound == current.range.lowerBound && found.upperBound <= current.range.upperBound) { continue }
                best = (found, phrase.name)
            }
            guard let hit = best else { code(rest); break }
            code(rest[..<hit.range.lowerBound])
            result += TemplateMark.tag(hit.name) + String(TemplateMark.modelOpen) + rest[hit.range] + String(TemplateMark.modelClose)
            rest = rest[hit.range.upperBound...]
        }
        return result
    }

    struct Result {
        /// The finished part, without markers.
        var text: String
        /// The same text with `TemplateMark` markers around the model's words and
        /// around stock replacements.
        var marked: String
        /// Every slot in the order it was reached.
        var slots: [RenderedSlot]
        /// One short line per slot: where its words came from.
        var log: [String]
        /// Values the template asked for that were unknown or empty (a hole in the text).
        var misses: [String]
        /// Where a `[WORLD]` tag stood: the number of paragraphs written before it (nil when the template has no
        /// such tag). The tag writes nothing here; `TemplateWorldBuilder` adds its paragraphs after the part has
        /// been checked.
        var worldAnchor: Int? = nil
        /// The same for a `[HERO]` tag (character development, see `TemplateCharacterBuilder`).
        var characterAnchor: Int? = nil
        /// The same for the scenery tags `[ROAD]`, `[PLACE]` and `[ROADHOME]` (see `TemplateSceneryBuilder`): tag -> paragraphs before it.
        var sceneryAnchors: [String: Int] = [:]
    }

    func render(_ part: TemplatePart) async -> Result {
        var paragraphs: [String] = []
        var slots: [RenderedSlot] = []
        var log: [String] = []
        var worldAnchor: Int?
        var characterAnchor: Int?
        var sceneryAnchors: [String: Int] = [:]
        for line in part.lines {
            var buffer = ""
            for segment in line {
                switch segment {
                case .text(let text):
                    buffer += text
                case .code(let expression):
                    // Markup Mode: a list item the model supplied that sits inside a {pick: ...} is shown as model text too (the rest of
                    // the pick stays code), so "{pick: ... {wayside1} ...}" is not one blue block.
                    let trimmedExpression = expression.trimmingCharacters(in: .whitespaces)
                    if AppConfig.miniStoryMarkupMode, !modelValueNames.isEmpty, trimmedExpression.hasPrefix("pick:") || trimmedExpression.hasPrefix("choice:") {
                        let pieces = TemplateEvaluator.pieces(of: expression, values: values, modelValueNames: modelValueNames, misses: misses)
                        if pieces.contains(where: { $0.modelName != nil }) {
                            let label = TemplateMark.codeLabel(expression)
                            for piece in pieces where !piece.text.isEmpty {
                                if let name = piece.modelName {
                                    buffer += TemplateMark.tag(name) + String(TemplateMark.modelOpen) + piece.text + String(TemplateMark.modelClose)
                                } else {
                                    buffer += markedCode(piece.text, label: label)
                                }
                            }
                            continue
                        }
                    }
                    let value = TemplateEvaluator.value(of: expression, values: values, misses: misses)
                    let valueName = TemplateMark.codeLabel(expression)
                    let lowerFirst = valueName.prefix(1).lowercased() + valueName.dropFirst()
                    if AppConfig.miniStoryMarkupMode, !value.isEmpty, modelValueNames.contains(lowerFirst) {
                        buffer += TemplateMark.tag(valueName) + String(TemplateMark.modelOpen) + value + String(TemplateMark.modelClose)
                    } else if AppConfig.miniStoryMarkupMode, !value.isEmpty, hasModelPhrase(value) {
                        buffer += markedCode(value, label: TemplateMark.codeLabel(expression))
                    } else if AppConfig.miniStoryMarkupTemplate, !value.isEmpty {
                        buffer += TemplateMark.tag(TemplateMark.codeLabel(expression)) + String(TemplateMark.codeOpen) + value + String(TemplateMark.codeClose)
                    } else {
                        buffer += value
                    }
                case .slot(let id):
                    // `[WORLD]` is not a slot: it only marks where the world-building paragraphs go (see TemplateWorldBuilder).
                    if id == TemplateWorldBuilder.tag {
                        worldAnchor = paragraphs.count + (TemplateMark.strip(buffer).trimmingCharacters(in: .whitespaces).isEmpty ? 0 : 1)
                        log.append("[\(id)] world building (added after the checks)")
                        continue
                    }
                    // `[HERO]` is not a slot either: it only marks where the character-development paragraphs go (see TemplateCharacterBuilder).
                    if id == TemplateCharacterBuilder.tag {
                        characterAnchor = paragraphs.count + (TemplateMark.strip(buffer).trimmingCharacters(in: .whitespaces).isEmpty ? 0 : 1)
                        log.append("[\(id)] character development (added after the checks)")
                        continue
                    }
                    // `[ROAD]`, `[PLACE]` and `[ROADHOME]` are not slots either: scenery paragraphs added after the checks (see TemplateSceneryBuilder).
                    if TemplateSceneryBuilder.tags.contains(id) {
                        sceneryAnchors[id] = paragraphs.count + (TemplateMark.strip(buffer).trimmingCharacters(in: .whitespaces).isEmpty ? 0 : 1)
                        log.append("[\(id)] scenery (added after the checks)")
                        continue
                    }
                    guard let slot = library.slots[id] else {
                        log.append("[\(id)] not in the slot library -- skipped")
                        continue
                    }
                    let start = Self.sentenceStart(in: buffer)
                    let lead = TemplateMark.strip(String(buffer[start...]))
                    let pieceSoFar = TemplateMark.strip((paragraphs + [buffer]).joined(separator: "\n\n"))
                    let request = SlotRequest(slot: slot, lead: lead, pieceSoFar: pieceSoFar)
                    if let completion = await fill(request) {
                        let words = completion.trimmingCharacters(in: .whitespacesAndNewlines)
                        buffer = Self.joined(buffer, words, speech: slot.isSpeech, tag: id)
                        slots.append(RenderedSlot(id: id, source: .model, words: words))
                        log.append("[\(id)] model")
                    } else {
                        let (text, stock) = stockText(for: slot, buffer: buffer, sentenceStart: start)
                        buffer = text
                        slots.append(RenderedSlot(id: id, source: .stock, words: stock))
                        log.append("[\(id)] stock")
                    }
                }
            }
            let tidy = Self.tidy(buffer)
            if !TemplateMark.strip(tidy).isEmpty { paragraphs.append(tidy) }
        }
        let marked = paragraphs.joined(separator: "\n\n")
        return Result(text: TemplateMark.strip(marked), marked: marked, slots: slots, log: log, misses: misses.entries, worldAnchor: worldAnchor, characterAnchor: characterAnchor, sceneryAnchors: sceneryAnchors)
    }

    // MARK: Pieces

    /// The stock text for a slot: for a speech slot, the spoken words are added
    /// after the lead; otherwise the stock sentence replaces the whole sentence
    /// the template had started. Returns the new buffer and the stock sentence.
    private func stockText(for slot: TemplateSlot, buffer: String, sentenceStart: String.Index) -> (String, String) {
        let chosen = slot.stock.randomElement() ?? ""
        let sentence = TemplateEvaluator.evaluate(chosen, values: values, misses: misses)
        let open = TemplateMark.tag(slot.id) + String(TemplateMark.stockOpen)
        let close = String(TemplateMark.stockClose)
        if slot.isSpeech {
            return (buffer + open + sentence + close + "\"", sentence)
        }
        return (String(buffer[..<sentenceStart]) + open + sentence + close, sentence)
    }

    /// Adds the model's words after the template's text.
    static func joined(_ buffer: String, _ words: String, speech: Bool, tag: String? = nil) -> String {
        // The tag marker sits just before the model's open marker (see `TemplateMark.tag`).
        let open = (tag.map { TemplateMark.tag($0) } ?? "") + String(TemplateMark.modelOpen)
        let close = String(TemplateMark.modelClose)
        if speech { return buffer + open + words + close + "\"" }
        if let first = words.first, ",.;:!?".contains(first) {
            return buffer.trimmingCharacters(in: .whitespaces) + open + words + close
        }
        let needsSpace = buffer.last(where: { !TemplateMark.all.contains($0) }).map { !$0.isWhitespace } ?? false
        return buffer + (needsSpace ? " " : "") + open + words + close
    }

    /// Where the sentence being written starts: after the last sentence end in
    /// the text (a . ! or ? followed by optional closing quotes or markers and a
    /// space), or the start of the text.
    static func sentenceStart(in text: String) -> String.Index {
        let closers: Set<Character> = ["\"", "\u{201D}", "\u{2019}", "'", ")", TemplateMark.modelClose, TemplateMark.stockClose, TemplateMark.codeClose]
        var start = text.startIndex
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if character == "." || character == "!" || character == "?" {
                var next = text.index(after: index)
                while next < text.endIndex, closers.contains(text[next]) { next = text.index(after: next) }
                if next < text.endIndex, text[next].isWhitespace {
                    while next < text.endIndex, text[next].isWhitespace { next = text.index(after: next) }
                    start = next
                    index = next
                    continue
                }
            }
            index = text.index(after: index)
        }
        return start
    }

    /// Light clean-up of one finished paragraph (markers are kept).
    static func tidy(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while result.contains("  ") { result = result.replacingOccurrences(of: "  ", with: " ") }
        for mark in [",", ".", ";", ":", "!", "?"] {
            result = result.replacingOccurrences(of: " \(mark)", with: mark)
        }
        // Capitalise the first letter, skipping any marker in front of it.
        var characters = Array(result)
        for index in characters.indices where !TemplateMark.all.contains(characters[index]) {
            let upper = characters[index].uppercased()
            if upper.count == 1, let single = upper.first { characters[index] = single }
            break
        }
        return String(characters)
    }
}

// MARK: - Mini Story Markup Mode: the model-call log and the marked-up export

/// Collects, while either Markup Mode switch is on, what every on-device model call of a part came to: its tag, the time
/// each try took, and the values it gave that were accepted or rejected (with the reason), so the part's debug log can be
/// saved with the story (`TemplateStoryState.debugLogs`) and written to the marked-up export. The prompts are NOT logged
/// (they were not useful). `drain` returns the text and empties the collector (the service calls it once per part).
final class TemplateMarkupLog {
    static let shared = TemplateMarkupLog()
    static var isOn: Bool { AppConfig.miniStoryMarkupMode || AppConfig.miniStoryMarkupTemplate }

    private let lock = NSLock()
    private var entries: [String] = []

    private func add(_ lines: [String]) {
        guard Self.isOn, !lines.isEmpty else { return }
        lock.lock()
        entries.append(contentsOf: lines)
        if entries.count > 600 { entries.removeFirst(entries.count - 600) }
        lock.unlock()
        if AppConfig.miniStoryMarkupMode {
            for line in lines { print("[FamilyRoadShow/MARKUP] \(line)") }
        }
    }

    /// "CLOTHES" or "PLEASANT REMARKS" as a purpose for the log: "Clothes", "Pleasant remarks".
    static func title(_ heading: String) -> String {
        let lower = heading.trimmingCharacters(in: .whitespaces).lowercased()
        return lower.prefix(1).uppercased() + lower.dropFirst()
    }

    /// " [4.9 s]": the time the model call took, in the log lines; nothing when it is not known.
    private static func timeTag(_ seconds: Double?) -> String {
        seconds.map { String(format: " [%.1f s]", $0) } ?? ""
    }

    /// What one try of a list or a slot gave that passed the checks, with the time of the call:
    /// "accepted Landmarks [4.9 s] (2): a; b". Only accepted and rejected values are logged (no prompts, no raw replies).
    func addAccepted(_ purpose: String, _ values: [String], seconds: Double? = nil) {
        add(["accepted \(purpose)\(Self.timeTag(seconds)) (\(values.count)): " + (values.isEmpty ? "none" : values.joined(separator: "; "))])
    }

    /// One value that failed the checks, or a whole try that failed, with the time of the call:
    /// `rejected Landmarks [4.9 s] "the old fort": copies the example`.
    func addRejected(_ purpose: String, value: String?, reason: String, seconds: Double? = nil) {
        add(["rejected \(purpose)\(Self.timeTag(seconds))" + (value.map { " \"\($0)\"" } ?? "") + ": \(reason)"])
    }

    /// The outcome of a call that is made once (`[WORLD]`, `[HERO]`, the scenery paragraphs, the name question), accepted or
    /// rejected, and why, with the time of the call: "accepted World building [3.7 s]: 97 words".
    func addResult(tag: String, seconds: Double, accepted: Bool, detail: String) {
        let purpose: String
        switch tag {
        case "WORLD": purpose = "World building"
        case "HERO": purpose = "Character development"
        case "ROAD", "PLACE", "ROADHOME": purpose = "Scenery (\(tag))"
        default: purpose = Self.title(tag)
        }
        add(["\(accepted ? "accepted" : "rejected") \(purpose)\(Self.timeTag(seconds)): \(detail)"])
    }

    /// The lines of a call that keeps its own log (landmarks, places, roles, the setting palette): only its accepted and rejected
    /// values are kept, each named with the purpose taken from the call's heading line ("===== PLACES for ..." gives "Places")
    /// and the time of the try they came from (the "(4.9 s)" of the try line before them); a failed call is a rejection, and
    /// a call that was skipped says why. Prompts, replies, tries and results are left out.
    func addLines(_ lines: [String]) {
        var purpose = "Call"
        var seconds: Double?
        var kept: [String] = []
        for line in lines {
            if line.contains("raw reply"), let found = line.range(of: #"\(\d+(?:\.\d+)?\s?s\)"#, options: .regularExpression) {
                seconds = Double(String(line[found].filter { $0.isNumber || $0 == "." }))
                continue
            }
            if let marker = line.range(of: "===== ") {
                let rest = line[marker.upperBound...]
                let end = rest.range(of: " for ")?.lowerBound ?? rest.range(of: " =====")?.lowerBound ?? rest.endIndex
                purpose = Self.title(String(rest[..<end]))
                continue
            }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("accepted (") {
                kept.append("accepted \(purpose)\(Self.timeTag(seconds)) " + trimmed.dropFirst("accepted ".count))
            } else if trimmed.hasPrefix("rejected \"") {
                kept.append("rejected \(purpose)\(Self.timeTag(seconds)) " + trimmed.dropFirst("rejected ".count))
            } else if trimmed.contains("the model call failed") {
                kept.append("rejected \(purpose): the model call failed")
            } else if trimmed.contains("NOT called") {
                kept.append(trimmed)
            }
        }
        add(kept)
    }

    func drain() -> String {
        lock.lock()
        defer { lock.unlock() }
        var lines = ["MODEL CALLS (the accepted and rejected values of each call, named by purpose, with the time of the call in brackets; prompts and replies are not logged)"]
        lines += entries.isEmpty ? ["(no model calls in this part)"] : entries
        entries = []
        return lines.joined(separator: "\n")
    }
}

/// The text file offered on the export page while a Markup Mode switch is on and the story is a Mini Story: the story
/// with the model's words, the code's values and the stock sentences tagged inline, the settings, and each part's
/// debug log (the case, the model calls and replies, the checks), for sharing back for analysis.
enum MiniStoryMarkupExport {
    static func isAvailable(for story: RoadGame) -> Bool {
        TemplateMarkupLog.isOn && story.templateState != nil
    }

    static func filename(for title: String) -> String {
        let cleaned = title.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined().trimmingCharacters(in: .whitespaces)
        return (cleaned.isEmpty ? "Story" : cleaned) + "-markup.txt"
    }

    /// A marked part with inline tags: <m t="H2">model</m>, <c t="hero">code value</c>, <s t="H2">stock sentence</s>.
    static func inlineMarkup(_ marked: String) -> String {
        var out = ""
        for run in TemplateMark.runs(of: marked) {
            let tag = run.tag.map { " t=\"\($0)\"" } ?? ""
            switch run.kind {
            case .plain: out += run.text
            case .model: out += "<m\(tag)>\(run.text)</m>"
            case .stock: out += "<s\(tag)>\(run.text)</s>"
            case .code: out += "<c\(tag)>\(run.text)</c>"
            }
        }
        return out
    }

    static func text(for story: RoadGame) -> String {
        guard let state = story.templateState else { return "" }
        var lines: [String] = []
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        lines.append("=== WANDER STORY MARKED-UP TEXT (debug export) ===")
        lines.append("exported: \(Date().formatted(.iso8601)); app \(version) (\(build)); \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("story: \"\(story.title)\"; genre \(state.genre); template set \(state.templateSet); hero \(story.heroName); setting \"\(story.setting)\"")
        lines.append("theme \(story.theme); tone \(story.tone); choices made (0-2, from part 2): \(state.branches.map(String.init).joined(separator: ", "))")
        lines.append("switches: miniStoryMarkupMode \(AppConfig.miniStoryMarkupMode); miniStoryMarkupTemplate \(AppConfig.miniStoryMarkupTemplate); mode \(AppConfig.localLLMMode); elaboration \(AppConfig.localTemplateElaboration.rawValue); variety \(AppConfig.localTemplateVariety); setting palette \(AppConfig.localTemplateSettingPalette)")
        lines.append("world building \(AppConfig.localWorldBuilding) (temp \(AppConfig.localWorldTemperature), \(AppConfig.localWorldSentences) sentences); character development \(AppConfig.localCharacterDevelopment) (temp \(AppConfig.localCharacterTemperature), \(AppConfig.localCharacterSentences) sentences); landmarks \(AppConfig.localLandmarks) (prose \(AppConfig.localLandmarkProse), invent \(AppConfig.localLandmarksInvent)); landmarks used: \((state.landmarks ?? []).joined(separator: "; "))")
        lines.append("slot tries at temperatures \(AppConfig.localSlotTemperatures.map { String($0) }.joined(separator: ", ")); topP \(AppConfig.localStoryTopP); topK \(AppConfig.localStoryTopK); repetition penalty \(AppConfig.localStoryRepetitionPenalty)")
        lines.append("")
        lines.append("LEGEND: <m t=\"TAG\">..</m> = written by the model for slot TAG (WORLD, HERO, ROAD, PLACE and ROADHOME are the world-building, character and scenery paragraphs); <c t=\"NAME\">..</c> = a value filled in by code ({NAME}, pick, choice); a model tag that is a value name (clothes1, food2, sound1 ...) is a list item the model supplied before the story, put in by the template; <s t=\"ID\">..</s> = the stock sentence used for slot ID; everything else is template text.")
        lines.append("A part written before a switch was on has no markup and is shown as plain text.")
        lines.append("")

        let fragments = story.chapters.flatMap { $0.fragments }
        let marked = state.markedParts ?? []
        let logs = state.debugLogs ?? []
        let count = max(fragments.count, marked.count)
        lines.append("=== MARKED-UP TEXT ===")
        for index in 0..<count {
            lines.append("")
            lines.append("--- PART \(index + 1) ---")
            if marked.indices.contains(index), !marked[index].isEmpty {
                lines.append(inlineMarkup(marked[index]))
            } else if fragments.indices.contains(index) {
                lines.append("(no markup saved for this part)")
                lines.append(fragments[index].text)
            }
        }
        lines.append("")
        lines.append("=== DEBUG DETAILS PER PART ===")
        for index in 0..<count {
            lines.append("")
            lines.append("--- PART \(index + 1) DEBUG ---")
            if logs.indices.contains(index), !logs[index].isEmpty {
                lines.append(logs[index])
            } else {
                lines.append("(no debug log saved for this part)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
