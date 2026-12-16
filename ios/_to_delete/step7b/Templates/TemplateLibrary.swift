import Foundation

// MARK: - Template library (Mode 2, "Advanced Templating")
//
// The text files `template-slots.txt` and `template-mystery.txt` (in
// Resources/Templates) are read ONCE, the first time `TemplateLibrary.shared`
// is used, and parsed into the plain types below. Design:
// `design/local-llm-template-fill-v1.md`. The markup is described at the top of
// each text file.
//
// This file is Foundation-only on purpose (no MLX), so the parser and the
// renderer can be checked without the model.

/// One model slot from `template-slots.txt`.
struct TemplateSlot {
    enum Priority: Int {
        case may = 0, should = 1, must = 2
    }

    let id: String
    var tier = ""
    var priority: Priority = .should
    var minWords = 3
    var maxWords = 24
    var isSpeech = false
    var allowsCulprit = false
    /// True = the reply may NAME the person responsible (the slot is about that person) but may
    /// still not call them guilty or give them away ("allow: culprit-name").
    var allowsCulpritName = false
    /// True = the reply may name the missing thing (the slot where the hero says who took it).
    /// Every other slot may not: a small model that names it tends to find it.
    var allowsItem = false
    /// How many sentences the model may write (1 to 3).
    var sentences = 1
    /// Code values (with `|` between options) of which the reply must name at least one,
    /// e.g. "{idea.focus}" or "{culprit}". Empty = no requirement. A requirement that
    /// evaluates to nothing is not applied.
    var mention = ""
    /// True = the reply may not report finding, noticing or learning anything (a thought
    /// slot that must not invent a clue).
    var noDiscovery = false
    /// The person this slot is about (a code value such as "{decoy}"). The reply is attached to
    /// that person when it uses he/she/his/her, and no sentence of the reply may start with a
    /// different cast member ("about: {ally}" under a slot that describes the ally).
    var about = ""
    /// Who is speaking (a code value such as "{ally}") in a speech slot: the spoken words may
    /// not name the speaker, and must use I, me, my, we or you.
    var speaker = ""
    /// True = a thought or feeling slot: the reply may not describe scenery or examine things
    /// (so it cannot slip a new find or a new weather into a thought).
    var thought = false
    /// A pattern (regular expression) the model's reply must match, e.g. the person-responsible
    /// slot must say who took the item. Empty = no requirement.
    var require = ""
    /// A pattern the model's reply must not match (it would contradict the template's lead).
    var avoid = ""
    var guide = ""
    var stock: [String] = []
}

/// One piece of a template line.
enum TemplateSegment {
    /// Written by code exactly as it stands.
    case text(String)
    /// A code value or `pick:` (the text between the braces).
    case code(String)
    /// A model slot (its ID).
    case slot(String)
}

/// One template: a part of the story (1 to 5) with its lines.
struct TemplatePart {
    let number: Int
    let title: String
    var lines: [[TemplateSegment]] = []
}

/// A set of five templates. A set with a `fallback` and no parts of its own
/// uses the parts of the set it falls back to.
struct TemplateSet {
    let number: Int
    var fallback: Int?
    var parts: [Int: TemplatePart] = [:]
}

/// One of the reader's three choices for a part, before values are filled in:
/// the text shown to the reader and the story sentence it becomes.
struct TemplateIdeaForm {
    let present: String
    let past: String
}

final class TemplateLibrary {
    /// Loaded once, on first use.
    static let shared = TemplateLibrary.loadFromBundle()

    private(set) var slots: [String: TemplateSlot] = [:]
    private(set) var pools: [String: [String]] = [:]
    private(set) var ideas: [Int: [TemplateIdeaForm]] = [:]
    private(set) var sets: [Int: TemplateSet] = [:]
    /// Everything the parser or the checker found wrong, for the console.
    private(set) var problems: [String] = []

    /// The names a template or a guide may use between braces.
    static let knownNames: Set<String> = Set<String>([
        "hero", "setting", "ally", "ally.role", "decoy", "decoy.role", "culprit", "culprit.role",
        "ally.tasks", "decoy.tasks", "culprit.tasks", "culprit.intro", "item", "place1", "place2", "place3", "clue1", "clue2", "clue3", "alibi",
        "reason", "idea", "closing", "mood", "stage", "clue1.proof", "clue2.proof", "clue3.proof", "clue1.link", "clue2.link", "clue1.tell", "clue2.tell",
        "idea.focus", "idea.focus.note", "decoy.close",
        // Character details (template-common.txt) and the Mystery motive thread.
        "self", "hero.trait", "hero.habit", "hero.callback", "ally.trait", "decoy.trait", "culprit.trait",
        "culprit.hint", "reason.detail", "decoy.hint", "decoy.peace",
        // Extra background line per person, he/she/they forms (safe right after a sentence that
        // names only that person), and the setting's sounds, sights and smells.
        "hero.extra", "ally.extra", "decoy.extra", "culprit.extra",
        "hero.he", "hero.him", "hero.his", "ally.he", "ally.him", "ally.his",
        "decoy.he", "decoy.him", "decoy.his", "culprit.he", "culprit.him", "culprit.his",
        "self.he", "self.him", "self.his",
        "sound1", "sound2", "sound3", "sight1", "sight2", "sight3", "smell1", "smell2",
        // Romance (template-romance.txt): the cast, the mix-up and its truth.
        "partner", "partner.role", "partner.tasks", "partner.occupation", "partner.detail", "proof", "partner.trait", "partner.extra", "partner.he", "partner.him", "partner.his",
        "friend", "friend.role", "friend.trait", "friend.extra", "friend.he", "friend.him", "friend.his", "friend.close",
        "other", "other.role", "other.trait", "other.extra", "other.he", "other.him", "other.his",
        "place3.among", "place3.beyond", "place3.grew", "place3.nearby",
        "want", "spark", "plan", "incident", "belief", "cue1", "cue2", "misread1", "misread2", "real1", "real2", "truth", "mix.recap",
        // Fantasy flavor lists (see TemplateFlavorLists) and the flaw shown in dialogue.
        "clothes1", "clothes2", "clothes3", "food1", "food2", "food3", "food4", "task1", "task2", "plant1", "plant2", "plant3", "plant4", "animal1", "animal2", "animal3", "goods1", "goods2", "goods3", "greeting1", "greeting2", "farewell1", "farewell2", "offer",
        // Fantasy (template-fantasy.txt): the cast, the quest and the hero's flaw.
        "mentor", "mentor.role", "mentor.trait", "mentor.extra", "mentor.callback", "mentor.he", "mentor.him", "mentor.his",
        "companion", "companion.role", "companion.trait", "companion.extra", "companion.he", "companion.him", "companion.his",
        "guardian", "guardian.role", "guardian.trait", "guardian.extra", "guardian.he", "guardian.him", "guardian.his",
        "object", "giftname", "stake", "call", "gift", "trial", "setback", "finale", "reward",
        "warning", "condition", "act", "pass", "lesson", "ordinary", "homecoming", "journey.recap", "hero.job", "consequence", "peril", "tick1", "tick2", "tick3", "tick4", "press2", "press3", "press4", "press5",
        // Science Fiction (template-scifi.txt) uses the Fantasy names above, and more:
        "release", "world1", "world2", "world3", "world4", "job.trial", "job.peril", "job.close", "hero.parts", "hero.body",
        // Adventure (template-adventure.txt): the sidekick's running joke. Horror (template-horror.txt): the back story and the second disappearance.
        "quirk1", "quirk2", "quirk3", "payoff", "backstory", "vanish2",
        // Adventure: the hero's want (part 1) and what giving it up costs (part 5).
        "motive", "cost",
        // Science Fiction: the mentor had long noticed the flaw, and the hero's hesitation shows it (both in part 1).
        "notice", "hesitate", "aftermath", "rule", "wish",
        // The mentor's spoken advice at the farewell (part 2) and the hero's own words about what was learned (part 5).
        "parting", "confession",
        // Horror: the hero's first and second mistake (parts 2 and 3) and what the hero realizes after the second friend vanishes.
        "slip1", "slip2", "guilt"
    ]).union(TemplateFlavorLists.valueNames)

    /// True when there is at least one complete set of five parts.
    var isUsable: Bool {
        !slots.isEmpty && (1...5).allSatisfy { part(number: $0, inSet: 1) != nil }
    }

    /// The set number of the Romance genre's five templates.
    static let romanceSet = 11
    /// The set number of the Fantasy genre's five templates.
    static let fantasySet = 21
    /// The set number of the Science Fiction genre's five templates.
    static let scifiSet = 31
    /// The set number of the Adventure genre's five templates.
    static let adventureSet = 41
    /// The set number of the Horror genre's five templates.
    static let horrorSet = 51

    /// True when the Romance set is complete, with the pools it draws from.
    var isRomanceUsable: Bool {
        !slots.isEmpty && (1...5).allSatisfy { part(number: $0, inSet: Self.romanceSet) != nil }
            && !pool("r.mixup").isEmpty && !pool("r.spark").isEmpty && !pool("r.want").isEmpty
    }

    /// True when the Fantasy set is complete, with the pools it draws from.
    var isFantasyUsable: Bool {
        !slots.isEmpty && (1...5).allSatisfy { part(number: $0, inSet: Self.fantasySet) != nil }
            && !pool("f.quest").isEmpty && !pool("f.flaw").isEmpty && !pool("f.place.far").isEmpty
    }

    /// True when the Science Fiction set is complete, with the pools it draws from.
    var isScifiUsable: Bool {
        !slots.isEmpty && (1...5).allSatisfy { part(number: $0, inSet: Self.scifiSet) != nil }
            && !pool("x.mission").isEmpty && !pool("x.flaw").isEmpty && !pool("x.place.far").isEmpty
    }

    /// True when the Adventure set is complete, with the pools it draws from.
    var isAdventureUsable: Bool {
        !slots.isEmpty && (1...5).allSatisfy { part(number: $0, inSet: Self.adventureSet) != nil }
            && !pool("a.mission").isEmpty && !pool("a.flaw").isEmpty && !pool("a.quirk").isEmpty && !pool("a.place.far").isEmpty
    }

    /// True when the Horror set is complete, with the pools it draws from.
    var isHorrorUsable: Bool {
        !slots.isEmpty && (1...5).allSatisfy { part(number: $0, inSet: Self.horrorSet) != nil }
            && !pool("h.mission").isEmpty && !pool("h.flaw").isEmpty && !pool("h.place.far").isEmpty
    }

    // MARK: Loading

    private static func loadFromBundle() -> TemplateLibrary {
        func text(_ name: String) -> String {
            guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
                  let content = try? String(contentsOf: url, encoding: .utf8) else {
                print("[FamilyRoadShow/TEMPLATES] could not read \(name).txt from the app bundle.")
                return ""
            }
            return content
        }
        let library = TemplateLibrary(slotsText: text("template-slots"), mysteryText: text("template-mystery"), commonText: text("template-common"),
                                     romanceText: text("template-romance"), romanceSlotsText: text("template-romance-slots"),
                                     fantasyText: text("template-fantasy"), fantasySlotsText: text("template-fantasy-slots"),
                                     scifiText: text("template-scifi"), scifiSlotsText: text("template-scifi-slots"),
                                     adventureText: text("template-adventure"), adventureSlotsText: text("template-adventure-slots"),
                                     horrorText: text("template-horror"), horrorSlotsText: text("template-horror-slots"))
        library.validate()
        for problem in library.problems { print("[FamilyRoadShow/TEMPLATES] \(problem)") }
        print("[FamilyRoadShow/TEMPLATES] loaded \(library.slots.count) slots, \(library.pools.count) pools, \(library.sets.count) template sets (usable: \(library.isUsable)).")
        return library
    }

    /// - commonText: pools shared by every genre (`template-common.txt`); same markup as the
    ///   genre file, pools only. Optional so older callers and tests still work.
    /// - romanceText / romanceSlotsText: the Romance genre's files (`template-romance.txt`, `template-romance-slots.txt`);
    ///   same markup. Optional so older callers and tests still work.
    /// - fantasyText / fantasySlotsText: the Fantasy genre's files (`template-fantasy.txt`, `template-fantasy-slots.txt`); same markup.
    /// - scifiText / scifiSlotsText: the Science Fiction genre's files (`template-scifi.txt`, `template-scifi-slots.txt`); same markup.
    /// - adventureText / adventureSlotsText, horrorText / horrorSlotsText: the Adventure's and the Horror's files; same markup.
    init(slotsText: String, mysteryText: String, commonText: String = "", romanceText: String = "", romanceSlotsText: String = "",
         fantasyText: String = "", fantasySlotsText: String = "", scifiText: String = "", scifiSlotsText: String = "",
         adventureText: String = "", adventureSlotsText: String = "", horrorText: String = "", horrorSlotsText: String = "") {
        parseSlots(slotsText)
        parseSlots(romanceSlotsText)
        parseSlots(fantasySlotsText)
        parseSlots(scifiSlotsText)
        parseSlots(adventureSlotsText)
        parseSlots(horrorSlotsText)
        parseMystery(commonText)
        parseMystery(mysteryText)
        parseMystery(romanceText)
        parseMystery(fantasyText)
        parseMystery(scifiText)
        parseMystery(adventureText)
        parseMystery(horrorText)
    }

    // MARK: Lookups

    /// The template for a part in a set, following `fallback` when the set has none of its own.
    func part(number: Int, inSet setNumber: Int) -> TemplatePart? {
        var current = setNumber
        var visited = Set<Int>()
        while let set = sets[current], !visited.contains(current) {
            if let part = set.parts[number] { return part }
            visited.insert(current)
            guard let next = set.fallback else { return nil }
            current = next
        }
        return nil
    }

    func pool(_ name: String) -> [String] { pools[name] ?? [] }

    // MARK: Parsing the slot file

    private func parseSlots(_ text: String) {
        var current: TemplateSlot?
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("@slot") {
                let id = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                current = id.isEmpty ? nil : TemplateSlot(id: id)
                if id.isEmpty { problems.append("a @slot line has no ID.") }
                continue
            }
            if line == "@end" {
                if let slot = current { slots[slot.id] = slot }
                current = nil
                continue
            }
            guard var slot = current, let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "tier": slot.tier = value
            case "priority":
                switch value.lowercased() {
                case "must": slot.priority = .must
                case "may": slot.priority = .may
                default: slot.priority = .should
                }
            case "words":
                let bounds = value.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                if bounds.count == 2 { slot.minWords = bounds[0]; slot.maxWords = bounds[1] }
                else { problems.append("slot \(slot.id): \"words\" must look like 5-16.") }
            case "speech": slot.isSpeech = value.lowercased() == "yes"
            case "sentences": slot.sentences = min(max(Int(value) ?? 1, 1), 3)
            case "allow":
                let lowered = value.lowercased()
                if lowered.contains("culprit-name") { slot.allowsCulpritName = true }
                else if lowered.contains("culprit") { slot.allowsCulprit = true }
                if lowered.contains("item") { slot.allowsItem = true }
            case "mention": slot.mention = value
            case "nodiscovery": slot.noDiscovery = value.lowercased() == "yes"
            case "about": slot.about = value
            case "speaker": slot.speaker = value
            case "thought": slot.thought = value.lowercased() == "yes"
            case "require": slot.require = value
            case "avoid": slot.avoid = value
            case "guide": slot.guide = value
            case "stock": slot.stock.append(value)
            default: problems.append("slot \(slot.id): unknown field \"\(key)\".")
            }
            current = slot
        }
    }

    // MARK: Parsing the Mystery file

    private func parseMystery(_ text: String) {
        enum Section {
            case none
            case pool(String)
            case ideas(Int)
            case set(Int)
            case part(set: Int, number: Int)
        }
        var section = Section.none
        var currentSet = 0
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("@") {
                let words = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
                let directive = words[0]
                switch directive {
                case "@pool":
                    if words.count >= 2 { section = .pool(words[1]) } else { problems.append("a @pool line has no name.") }
                case "@ideas":
                    if words.count >= 2, let key = Int(words[1]) { section = .ideas(key) } else { problems.append("an @ideas line has no number.") }
                case "@set":
                    if words.count >= 2, let number = Int(words[1]) {
                        currentSet = number
                        if sets[number] == nil { sets[number] = TemplateSet(number: number) }
                        section = .set(number)
                    } else { problems.append("a @set line has no number.") }
                case "@fallback":
                    if words.count >= 2, let number = Int(words[1]), currentSet != 0 { sets[currentSet]?.fallback = number }
                    else { problems.append("a @fallback line is misplaced or has no number.") }
                case "@part":
                    if words.count >= 2, let number = Int(words[1]), currentSet != 0 {
                        let title = words.count >= 3 ? words[2] : "Part \(number)"
                        sets[currentSet]?.parts[number] = TemplatePart(number: number, title: title)
                        section = .part(set: currentSet, number: number)
                    } else { problems.append("a @part line is misplaced or has no number.") }
                default:
                    problems.append("unknown directive \(directive).")
                }
                continue
            }
            switch section {
            case .none, .set:
                problems.append("a line outside any section was ignored: \(line)")
            case .pool(let name):
                pools[name, default: []].append(line)
            case .ideas(let key):
                let pieces = line.components(separatedBy: " | ")
                if pieces.count == 2 {
                    ideas[key, default: []].append(TemplateIdeaForm(present: pieces[0].trimmingCharacters(in: .whitespaces), past: pieces[1].trimmingCharacters(in: .whitespaces)))
                } else {
                    problems.append("an @ideas \(key) line needs exactly one \" | \": \(line)")
                }
            case .part(let setNumber, let number):
                sets[setNumber]?.parts[number]?.lines.append(Self.segments(of: line))
            }
        }
    }

    // MARK: Segments

    /// Splits a line of template text into literal text, `{code}` and `[SLOT]` segments.
    static func segments(of line: String) -> [TemplateSegment] {
        var result: [TemplateSegment] = []
        var literal = ""
        func flush() {
            if !literal.isEmpty { result.append(.text(literal)); literal = "" }
        }
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "{" {
                var depth = 0
                var end: String.Index?
                var scan = index
                while scan < line.endIndex {
                    if line[scan] == "{" { depth += 1 }
                    else if line[scan] == "}" {
                        depth -= 1
                        if depth == 0 { end = scan; break }
                    }
                    scan = line.index(after: scan)
                }
                if let end {
                    flush()
                    result.append(.code(String(line[line.index(after: index)..<end])))
                    index = line.index(after: end)
                    continue
                }
            } else if character == "[" {
                if let close = line[index...].firstIndex(of: "]") {
                    let name = String(line[line.index(after: index)..<close])
                    if let first = name.first, first.isUppercase, name.count <= 10, name.allSatisfy({ $0.isLetter || $0.isNumber }) {
                        flush()
                        result.append(.slot(name))
                        index = line.index(after: close)
                        continue
                    }
                }
            }
            literal.append(character)
            index = line.index(after: index)
        }
        flush()
        return result
    }

    // MARK: Checking the files against each other

    private func validate() {
        func checkNames(in segments: [TemplateSegment], where label: String) {
            for segment in segments {
                switch segment {
                case .text: break
                case .slot(let id):
                    if slots[id] == nil, id != TemplateWorldBuilder.tag, id != TemplateCharacterBuilder.tag, !TemplateSceneryBuilder.tags.contains(id) { problems.append("\(label): slot [\(id)] is not in template-slots.txt.") }
                case .code(let expression):
                    checkExpression(expression, where: label)
                }
            }
        }
        func checkExpression(_ expression: String, where label: String) {
            let trimmed = expression.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("pick:") || trimmed.hasPrefix("choice:") {
                let body = trimmed.hasPrefix("pick:") ? String(trimmed.dropFirst(5)) : String(trimmed.dropFirst(7))
                for option in Self.splitTopLevel(body, on: "|") {
                    let segments = Self.segments(of: option.trimmingCharacters(in: .whitespaces))
                    if trimmed.hasPrefix("choice:"), segments.contains(where: { if case .slot = $0 { return true } else { return false } }) {
                        problems.append("\(label): a model slot cannot go inside {choice: ...}.")
                    }
                    checkNames(in: segments, where: label)
                }
                return
            }
            let lowered = trimmed.prefix(1).lowercased() + trimmed.dropFirst()
            if !Self.knownNames.contains(lowered) {
                problems.append("\(label): {\(trimmed)} is not a known value.")
            }
        }
        for set in sets.values {
            for part in set.parts.values {
                for line in part.lines { checkNames(in: line, where: "set \(set.number) part \(part.number)") }
            }
        }
        for (id, slot) in slots {
            checkNames(in: Self.segments(of: slot.guide), where: "slot \(id) guide")
            checkNames(in: Self.segments(of: slot.mention), where: "slot \(id) mention")
            checkNames(in: Self.segments(of: slot.about), where: "slot \(id) about")
            checkNames(in: Self.segments(of: slot.speaker), where: "slot \(id) speaker")
            if slot.isSpeech && slot.speaker.isEmpty { problems.append("slot \(id) is a speech slot with no speaker.") }
            for stock in slot.stock { checkNames(in: Self.segments(of: stock), where: "slot \(id) stock") }
            if slot.stock.isEmpty { problems.append("slot \(id) has no stock text.") }
        }
        for (name, entries) in pools {
            for entry in entries { checkNames(in: Self.segments(of: entry), where: "pool \(name)") }
        }
        for (key, forms) in ideas {
            for form in forms {
                checkNames(in: Self.segments(of: form.present), where: "ideas \(key)")
                checkNames(in: Self.segments(of: form.past), where: "ideas \(key)")
            }
        }
    }

    /// Splits on a separator that is not inside braces.
    static func splitTopLevel(_ text: String, on separator: Character) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        for character in text {
            if character == "{" { depth += 1 }
            if character == "}" { depth -= 1 }
            if character == separator && depth == 0 {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        parts.append(current)
        return parts
    }
}


// MARK: - Variety across stories (Mode 2, all genres)
//
// Every new story used to pick its mission, flaw, near miss and so on with a plain random draw, with no memory of the
// last story, so the same few shapes kept coming back (a Horror in a "house" setting has only two missions to draw from).
// This keeps a "shuffle bag" for each pool, saved on the device (UserDefaults, so it goes when the app is deleted):
// a draw prefers entries not used yet; when every entry that fits has been used, the marks for those entries are cleared and
// the draw is random again, avoiding the entry used last so the same story never comes twice in a row.
//
// A draw does not save anything. The builder keeps what it drew in the new story's state (`TemplateStoryState.variety`),
// and the service saves it with `record` once part 1 is written, so a case that is thrown away by the common-sense check
// (up to three are made per story) or a story that fails to start does not use up an entry.

struct TemplateVarietyPick: Codable, Equatable {
    /// The entry drawn (see `TemplateVariety.id(of:)`).
    var id: String
    /// Entries to forget before saving this one: set when every entry that fit had been used and a new round started.
    var reset: [String] = []
}

enum TemplateVariety {
    private static let defaultsKey = "FamilyRoadShow.templateVariety.v1"
    private static let keepPerAxis = 200

    /// A short stable id for a pool line: a hash of its first field (the title of a mission, the trait of a flaw, the whole
    /// of a one-field line). FNV-1a, because Swift's own hashing changes every launch.
    static func id(of line: String) -> String {
        let head = (line.components(separatedBy: " => ").first ?? line).trimmingCharacters(in: .whitespacesAndNewlines)
        var hash: UInt64 = 14695981039346656037
        for byte in head.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(hash, radix: 16)
    }

    private static func load() -> [String: [String]] {
        UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: [String]] ?? [:]
    }

    /// Draws one of `lines` for `axis` ("horror.mission"), preferring ones not used yet, and notes the draw in `picks`.
    /// Returns nil only for an empty list. Plain random (and nothing noted) when `AppConfig.localTemplateVariety` is off.
    static func draw(_ axis: String, from lines: [String], into picks: inout [String: TemplateVarietyPick]) -> String? {
        guard !lines.isEmpty else { return nil }
        guard AppConfig.localTemplateVariety else { return lines.randomElement() }
        let ids = lines.map(id(of:))
        let used = load()[axis] ?? []
        let unused = lines.indices.filter { !used.contains(ids[$0]) }
        if let index = unused.randomElement() {
            picks[axis] = TemplateVarietyPick(id: ids[index])
            if AppConfig.logTemplateRun { print("[FamilyRoadShow/TEMPLATES] VARIETY \(axis): \(unused.count) of \(lines.count) not used yet") }
            return lines[index]
        }
        // Every entry that fits has been used: a new round. Not the one used last, unless it is the only one.
        let last = used.last
        var allowed = lines.indices.filter { ids[$0] != last }
        if allowed.isEmpty { allowed = Array(lines.indices) }
        guard let index = allowed.randomElement() else { return lines.randomElement() }
        picks[axis] = TemplateVarietyPick(id: ids[index], reset: ids)
        if AppConfig.logTemplateRun { print("[FamilyRoadShow/TEMPLATES] VARIETY \(axis): all \(lines.count) used, starting a new round") }
        return lines[index]
    }

    /// Saves what a story drew. Called once part 1 of the story has been written.
    static func record(_ picks: [String: TemplateVarietyPick]?) {
        guard AppConfig.localTemplateVariety, let picks, !picks.isEmpty else { return }
        var all = load()
        for (axis, pick) in picks {
            var used = all[axis] ?? []
            if !pick.reset.isEmpty {
                let forget = Set(pick.reset)
                used.removeAll { forget.contains($0) }
            }
            used.removeAll { $0 == pick.id }
            used.append(pick.id)
            if used.count > keepPerAxis { used.removeFirst(used.count - keepPerAxis) }
            all[axis] = used
        }
        UserDefaults.standard.set(all, forKey: defaultsKey)
    }

    /// Forgets everything (for testing).
    static func reset() {
        UserDefaults.standard.removeObject(forKey: defaultsKey)
    }
}
