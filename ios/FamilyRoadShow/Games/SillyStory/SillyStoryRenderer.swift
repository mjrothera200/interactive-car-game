import Foundation
import SwiftUI

/// Fills a template's story in: the cast, the players' words, the trip flavor, the choices and the trip itself. The
/// result keeps every filled-in value as its own segment with what filled it, so the same render gives the clean
/// text (narration, sharing), the marked-up text (Markup Mode, the export) and the log of every input.
struct SillyStoryRenderer {
    let template: SillyStoryTemplate
    let trip: Trip?
    let players: [Player]
    /// Who plays each part (`SillyStoryTemplate.casting`).
    let casting: [String: Player?]
    /// The players' words by slot key; a slot with none uses its example (a short game, or a preview before play).
    let words: [String: String]
    /// Who was asked for each word, by slot key.
    let askedOf: [String: Player]
    /// The choice picked for each `choices` key; a missing one is picked here.
    let picks: [String: String]
    let flavor: SillyStoryFlavor
    let short: Bool

    struct Segment: Equatable {
        enum Kind: String { case text, cast, word, flavor, pick, setup }
        var kind: Kind
        var text: String
        /// The slot name: the cast key, word key, flavor key ("foods1"), choice key or setup key.
        var tag: String?
        /// For a word: "player" or "example"; for flavor: trip, model or fallback; for cast: "player" or "stand-in".
        var source: String?
    }

    struct Rendering {
        /// One list of segments per paragraph.
        var paragraphs: [[Segment]]
        /// The choice picked for each key, so a saved game reads the same next time.
        var picks: [String: String]

        var cleanText: String {
            paragraphs.map { $0.map(\.text).joined() }.joined(separator: "\n\n")
        }

        /// Inline tags, as in Wander Story's markup export: <c t="detective" src="player">Ava</c> (cast),
        /// <w t="animal" src="player">llama</w> (word), <f t="foods1" src="model">clam chowder</f> (trip flavor),
        /// <p t="alibi">…</p> (choice), <s t="to">Boston</s> (trip setup). Everything else is template text.
        var markupText: String {
            paragraphs.map { paragraph in
                paragraph.map { seg in
                    let letter: String
                    switch seg.kind {
                    case .text: return seg.text
                    case .cast: letter = "c"
                    case .word: letter = "w"
                    case .flavor: letter = "f"
                    case .pick: letter = "p"
                    case .setup: letter = "s"
                    }
                    let src = seg.source.map { " src=\"\($0)\"" } ?? ""
                    return "<\(letter) t=\"\(seg.tag ?? "")\"\(src)>\(seg.text)</\(letter)>"
                }.joined()
            }.joined(separator: "\n\n")
        }

        /// The story for the screen in Markup Mode: each filled-in value highlighted by kind, its slot name in small
        /// type just before it.
        var markupAttributed: AttributedString {
            var out = AttributedString()
            for (index, paragraph) in paragraphs.enumerated() {
                if index > 0 { out += AttributedString("\n\n") }
                for seg in paragraph {
                    guard seg.kind != .text else { out += AttributedString(seg.text); continue }
                    var tag = AttributedString("[\(seg.tag ?? seg.kind.rawValue)]")
                    tag.font = .system(size: 10, weight: .semibold)
                    tag.foregroundColor = .secondary
                    out += tag
                    var value = AttributedString(seg.text)
                    value.backgroundColor = Self.highlight(seg.kind).opacity(0.28)
                    out += value
                }
            }
            return out
        }

        static func highlight(_ kind: Segment.Kind) -> Color {
            switch kind {
            case .text: return .clear
            case .cast: return .green
            case .word: return .yellow
            case .flavor: return .blue
            case .pick: return .purple
            case .setup: return .orange
            }
        }
    }

    func render() -> Rendering {
        var chosen = picks
        for (key, options) in template.choices where chosen[key] == nil { chosen[key] = options.randomElement() }
        var metStandIns: Set<String> = []
        let paragraphs = template.story.map { renderParagraph($0, picks: chosen, metStandIns: &metStandIns) }
        return Rendering(paragraphs: paragraphs, picks: chosen)
    }

    /// `metStandIns`: stand-ins already named in full, so later mentions use their short name ("the raccoon").
    private func renderParagraph(_ text: String, picks: [String: String], metStandIns: inout Set<String>) -> [Segment] {
        var segments: [Segment] = []
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            if open > rest.startIndex { segments.append(Segment(kind: .text, text: String(rest[..<open]))) }
            let body = String(rest[rest.index(after: open)..<close])
            rest = rest[rest.index(after: close)...]
            let scan = SillyStoryPlaceholder.scan("{\(body)}")
            guard let p = scan.placeholders.first, var seg = value(for: p, picks: picks) else {
                segments.append(Segment(kind: .text, text: "{\(body)}"))
                continue
            }
            if p.kind == .word {
                // A player who types "the slushie machine" where the story already says "the", or "a tuxedo" where it
                // adds "a": drop theirs, so it doesn't read "the the".
                let before = segments.last?.kind == .text ? (segments.last?.text ?? "") : ""
                if p.withArticle || Self.endsWithArticle(before) { seg.text = Self.droppingArticle(seg.text) }
            }
            if p.kind == .cast, seg.source == "stand-in" {
                if metStandIns.contains(p.key),
                   let short = template.cast.first(where: { $0.key == p.key })?.fallbackShort?.trimmedText, !short.isEmpty {
                    seg.text = short
                }
                metStandIns.insert(p.key)
            }
            // "some cheese" from word fitting (SillyStoryWordFitter) takes the place of a/an.
            if p.withArticle, !Self.startsWithArticle(seg.text), !seg.text.lowercased().hasPrefix("some ") { seg.text = Self.article(for: seg.text) + " " + seg.text }
            // A value that starts a sentence starts with a capital ("A raccoon in a tiny trench coat gasped.").
            let before = segments.map(\.text).joined()
            if Self.startsSentence(after: before), let first = seg.text.first, first.isLowercase {
                seg.text = first.uppercased() + seg.text.dropFirst()
            }
            segments.append(seg)
        }
        if !rest.isEmpty { segments.append(Segment(kind: .text, text: String(rest))) }
        return segments
    }

    private func value(for p: SillyStoryPlaceholder, picks: [String: String]) -> Segment? {
        switch p.kind {
        case .cast:
            guard let member = template.cast.first(where: { $0.key == p.key }) else { return nil }
            if let player = casting[p.key] ?? nil {
                return Segment(kind: .cast, text: player.displayName, tag: p.key, source: "player")
            }
            return Segment(kind: .cast, text: member.fallback, tag: p.key, source: "stand-in")
        case .word:
            guard let slot = template.wordSlots.first(where: { $0.key == p.key }) else { return nil }
            if let word = words[p.key]?.trimmedText, !word.isEmpty {
                return Segment(kind: .word, text: word, tag: p.key, source: "player")
            }
            return Segment(kind: .word, text: slot.example, tag: p.key, source: "example")
        case .flavor:
            guard let flavorKey = SillyStoryPlaceholder.flavorKey(p.key) else { return nil }
            let items = flavor.sourcedItems(flavorKey.kind, trip: trip, template: template)
            let index = flavorKey.index - 1
            guard items.indices.contains(index) else { return nil }
            return Segment(kind: .flavor, text: items[index].text, tag: p.key, source: items[index].source.rawValue)
        case .pick:
            guard let text = picks[p.key] else { return nil }
            return Segment(kind: .pick, text: text, tag: p.key)
        case .setup:
            return Segment(kind: .setup, text: Self.setupValue(p.key, trip: trip), tag: p.key)
        }
    }

    static func setupValue(_ key: String, trip: Trip?) -> String {
        switch key {
        case "tripName": return trip?.name.trimmedText.nonEmpty ?? "this trip"
        case "from": return trip?.from.trimmedText.nonEmpty ?? "home"
        case "to": return trip?.to.trimmedText.nonEmpty ?? "the big destination"
        case "car", "ride": return trip?.rideName ?? "the car"
        case "went", "spot", "everyone", "stop": return (trip ?? Self.noTrip).storyWord(key) ?? key
        default: return key
        }
    }

    /// Stands in for a game with no trip: the words read as a road trip.
    private static let noTrip = Trip(name: "", from: "", to: "")

    /// `text` with its `{setup.…}` placeholders filled in for `trip`, for text that isn't the story, such as a word's
    /// ask ("Something you'd find {setup.spot}" -> "Something you'd find on the trail").
    static func fillSetup(_ text: String, trip: Trip?) -> String {
        guard text.contains("{") else { return text }
        var result = text
        for p in SillyStoryPlaceholder.scan(text).placeholders where p.kind == .setup {
            let value = setupValue(p.key, trip: trip)
            let token = "{" + (p.withArticle ? "a:" : "") + "setup." + p.key + "}"
            result = result.replacingOccurrences(of: token, with: p.withArticle ? article(for: value) + " " + value : value)
        }
        return result
    }

    private static let articles = ["the ", "a ", "an "]

    static func startsWithArticle(_ text: String) -> Bool {
        let lower = text.lowercased()
        return articles.contains { lower.hasPrefix($0) }
    }

    /// "the slushie machine" → "slushie machine"; anything else as it is.
    static func droppingArticle(_ text: String) -> String {
        let lower = text.lowercased()
        guard let article = articles.first(where: { lower.hasPrefix($0) }), text.count > article.count else { return text }
        return String(text.dropFirst(article.count))
    }

    /// True when template text ends with "the ", "a " or "an " (so the word after it needs none of its own).
    static func endsWithArticle(_ text: String) -> Bool {
        let lower = text.lowercased()
        return articles.contains { lower.hasSuffix(" " + $0) || lower == $0 }
    }

    /// "a" or "an" for the word that follows.
    /// True when text placed after `before` begins a sentence: the paragraph's start, or after ". ", "! ", "? ",
    /// possibly with an opening quote.
    static func startsSentence(after before: String) -> Bool {
        var text = before
        if let last = text.last, last == "\"" || last == "“" {
            text.removeLast()
            // An opening quote (after a space or at the start) begins a quotation: shouted, "Bananas!"
            if text.isEmpty || text.last == " " { return true }
        }
        if text.trimmingCharacters(in: .whitespaces).isEmpty { return true }
        guard text.last == " " else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let end = trimmed.last else { return true }
        if ".!?".contains(end) { return true }
        // After a closing quote that ends a sentence: "…the time!" Then…
        if end == "\"" || end == "”" { return trimmed.dropLast().last.map { ".!?".contains($0) } ?? false }
        return false
    }

    static func article(for word: String) -> String {
        let lower = word.lowercased()
        if ["hour", "honest", "honor", "heir"].contains(where: { lower.hasPrefix($0) }) { return "an" }
        if ["uni", "use", "eu", "one", "once"].contains(where: { lower.hasPrefix($0) }) { return "a" }
        return lower.first.map { "aeiou".contains($0) } == true ? "an" : "a"
    }

    // MARK: - The export

    /// The Markup Mode export: the marked-up story, then every input, so a template can be checked from one file.
    func exportText(_ rendering: Rendering, note: String? = nil, sections: [(title: String, lines: [String])] = []) -> String {
        var lines: [String] = []
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        lines.append("=== FAMILY ROAD SHOW · SILLY STORY MARKUP (debug export) ===")
        lines.append("exported: \(Date().formatted(.iso8601)); app \(version) (\(build)); \(ProcessInfo.processInfo.operatingSystemVersionString)")
        lines.append("template: \(template.id) \"\(template.title)\"; category \(template.category.rawValue); \(short ? "short (6 words)" : "long (\(template.wordSlots.count) words)")")
        if let note { lines.append("note: \(note)") }
        lines.append("")
        lines.append("LEGEND: <c t=\"part\" src=\"player|stand-in\"> cast · <w t=\"slot\" src=\"player|example\"> player word · <f t=\"list+N\" src=\"trip|model|fallback\"> trip flavor · <p t=\"choice\"> template choice · <s t=\"key\"> trip setup. Everything else is template text.")
        lines.append("")
        lines.append("=== MARKED-UP STORY ===")
        lines.append(rendering.markupText)
        lines.append("")
        lines.append("=== CLEAN STORY ===")
        lines.append(rendering.cleanText)
        lines.append("")
        lines.append("=== INPUTS ===")
        if let trip {
            lines.append("trip (\(trip.kind.label)\(trip.mode.isEmpty ? "" : ", " + trip.mode)): \"\(trip.name)\" from \"\(trip.from)\" to \"\(trip.to)\"; car \"\(trip.carNickname)\"; do there: \(trip.activities.joined(separator: "; ")); see on the way: \(trip.sights.joined(separator: "; "))")
        } else {
            lines.append("trip: none")
        }
        lines.append("players: " + players.map { "\($0.displayName) (\($0.age.map { "age \($0)" } ?? "grown-up"))" }.joined(separator: ", "))
        lines.append("cast:")
        for member in template.cast {
            let who = (casting[member.key] ?? nil)?.displayName ?? "stand-in: \(member.fallback)"
            lines.append("  \(member.key) [\(member.pick)] = \(who) — \(member.part)")
        }
        lines.append("words:")
        for slot in template.wordSlots {
            let player = askedOf[slot.key]
            let ask = Self.fillSetup(slot.asks.text(for: SillyStoryTemplate.band(forAge: player?.age)), trip: trip)
            let given = words[slot.key]?.trimmedText.nonEmpty
            let asked = short && !slot.core ? "not asked (short game)" : "asked of \(player?.displayName ?? "nobody yet"): \"\(ask)\""
            lines.append("  \(slot.key) (\(slot.type)\(slot.core ? ", core" : "")) \(asked) → \(given.map { "\"\($0)\"" } ?? "example \"\(slot.example)\"")")
        }
        lines.append("choices picked:")
        for key in template.choices.keys.sorted() { lines.append("  \(key) = \"\(rendering.picks[key] ?? "")\"") }
        lines.append("trip flavor lists (items 1 to \(SillyStoryFlavorKind.listSize) are usable):")
        for kind in SillyStoryFlavorKind.allCases {
            let items = flavor.sourcedItems(kind, trip: trip, template: template).prefix(SillyStoryFlavorKind.listSize + 2)
            lines.append("  \(kind.rawValue): " + items.enumerated().map { "\($0.offset + 1). \($0.element.text) [\($0.element.source.rawValue)]" }.joined(separator: "; "))
        }
        lines.append("")
        lines.append("=== ON-DEVICE MODEL CALLS ===")
        lines.append(flavor.modelLog.isEmpty ? "(none: the model hasn't been asked about this trip yet)" : flavor.modelLog.joined(separator: "\n"))
        lines.append("")
        for section in sections {
            lines.append("=== \(section.title) ===")
            lines.append(contentsOf: section.lines)
            lines.append("")
        }
        lines.append("=== TEMPLATE TEXT ===")
        lines.append(template.story.joined(separator: "\n\n"))
        return lines.joined(separator: "\n")
    }

    static func exportFilename(for template: SillyStoryTemplate) -> String {
        "\(template.id)-markup.txt"
    }
}

extension SillyStoryTemplate {
    /// Who is asked for each word: the players take turns in list order, so everyone gives about the same number.
    func wordAssignments(_ players: [Player], short: Bool) -> [String: Player] {
        guard !players.isEmpty else { return [:] }
        var result: [String: Player] = [:]
        for (index, slot) in slots(short: short).enumerated() { result[slot.key] = players[index % players.count] }
        return result
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
