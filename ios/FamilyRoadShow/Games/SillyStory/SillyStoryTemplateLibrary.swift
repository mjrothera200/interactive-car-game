import Foundation

/// Loads every Silly Story template bundled with the app, checks it, and draws one for a game.
///
/// Templates are JSON files in the `SillyStoryTemplates` folder of the app bundle (a folder reference in
/// project.yml, so adding a template is just adding a file: no `xcodegen generate` needed). A file that can't be read
/// or fails `problems(in:)` is skipped in the app (and fails `SillyStoryTemplateTests`), so one bad file never breaks
/// the game.
@MainActor
final class SillyStoryTemplateLibrary {
    static let shared = SillyStoryTemplateLibrary()

    /// The good templates, sorted by category, then title.
    private(set) var templates: [SillyStoryTemplate] = []
    /// Files that couldn't be used, with why. Empty in a healthy build; shown by the test.
    private(set) var loadErrors: [String] = []

    static let folderName = "SillyStoryTemplates"

    init(bundle: Bundle = .main) {
        reload(from: bundle)
    }

    func reload(from bundle: Bundle = .main) {
        let loaded = Self.load(from: bundle)
        templates = loaded.templates.sorted { ($0.category.rawValue, $0.title) < ($1.category.rawValue, $1.title) }
        loadErrors = loaded.errors
    }

    func templates(in category: SillyStoryCategory) -> [SillyStoryTemplate] {
        templates.filter { $0.category == category }
    }

    func template(id: String) -> SillyStoryTemplate? { templates.first { $0.id == id } }

    /// Templates in `category` that suit these players: the youngest kid is old enough, and when everyone is a kid,
    /// the oldest isn't too old. Every template fits 1 to 4 players (its cast of four covers the rest).
    func eligible(in category: SillyStoryCategory, players: [Player]) -> [SillyStoryTemplate] {
        let kidAges = players.compactMap(\.age)
        let youngest = kidAges.min()
        return templates(in: category).filter { template in
            if let youngest, youngest < template.minAge { return false }
            if let maxAge = template.maxAge, let oldest = kidAges.max(), oldest > maxAge, kidAges.count == players.count { return false }
            return true
        }
    }

    /// A random template from `category` for these players, skipping ones already played on this trip
    /// (`playedOnTrip`, template ids). When every eligible template has been played, any of them may come back.
    func draw(in category: SillyStoryCategory, players: [Player], playedOnTrip: Set<String>) -> SillyStoryTemplate? {
        let fits = eligible(in: category, players: players)
        let fresh = fits.filter { !playedOnTrip.contains($0.id) }
        return (fresh.isEmpty ? fits : fresh).randomElement()
    }

    // MARK: - Loading

    static func load(from bundle: Bundle) -> (templates: [SillyStoryTemplate], errors: [String]) {
        guard let folder = bundle.url(forResource: folderName, withExtension: nil) else {
            return ([], ["The \(folderName) folder is missing from the app bundle (check project.yml)."])
        }
        let files = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.path < $1.path }
        var templates: [SillyStoryTemplate] = []
        var errors: [String] = []
        var seenIDs: Set<String> = []
        for file in files {
            let name = file.lastPathComponent
            do {
                let template = try JSONDecoder().decode(SillyStoryTemplate.self, from: Data(contentsOf: file))
                var issues = problems(in: template)
                if seenIDs.contains(template.id) { issues.append("id \"\(template.id)\" is used by another template") }
                if file.deletingPathExtension().lastPathComponent != template.id { issues.append("file name should be \(template.id).json") }
                if file.deletingLastPathComponent().lastPathComponent != template.category.rawValue {
                    issues.append("file should be in the \(template.category.rawValue) folder")
                }
                if issues.isEmpty {
                    templates.append(template)
                    seenIDs.insert(template.id)
                } else {
                    errors.append("\(name): " + issues.joined(separator: "; "))
                }
            } catch {
                errors.append("\(name): can't be read (\(error))")
            }
        }
        return (templates, errors)
    }

    // MARK: - Checking a template

    /// Everything wrong with a template, in plain words; empty when it is good to use.
    static func problems(in t: SillyStoryTemplate) -> [String] {
        var issues: [String] = []
        if t.formatVersion > SillyStoryTemplate.currentFormatVersion { issues.append("formatVersion \(t.formatVersion) is newer than this app") }
        if t.id.isEmpty || t.id.contains(where: { !($0.isLowercase || $0.isNumber || $0 == "-") }) {
            issues.append("id must be lowercase letters, numbers and dashes")
        }
        if t.title.trimmingCharacters(in: .whitespaces).isEmpty { issues.append("title is empty") }
        if t.category.isOlderShelf {
            if t.minAge != SillyStoryCategory.olderShelfAge { issues.append("minAge must be \(SillyStoryCategory.olderShelfAge) on a 13+ shelf") }
        } else if !(3...12).contains(t.minAge) { issues.append("minAge should be 3 to 12") }
        if t.story.isEmpty { issues.append("story is empty") }

        let wordKeys = t.wordSlots.map(\.key)
        let castKeys = t.cast.map(\.key)
        for (label, keys) in [("word slot", wordKeys), ("cast", castKeys)] {
            let dupes = Dictionary(grouping: keys, by: { $0 }).filter { $1.count > 1 }.keys
            if !dupes.isEmpty { issues.append("\(label) keys used twice: \(dupes.sorted().joined(separator: ", "))") }
        }
        if t.cast.count != SillyStoryTemplate.castSize { issues.append("needs exactly \(SillyStoryTemplate.castSize) cast members, has \(t.cast.count)") }
        for member in t.cast {
            if !["youngest", "oldest", "any"].contains(member.pick) { issues.append("cast \(member.key) pick must be youngest, oldest or any") }
            if member.fallback.isEmpty || member.part.isEmpty { issues.append("cast \(member.key) needs a part and a fallback") }
        }
        let core = t.wordSlots.filter(\.core).count
        if core != 6 { issues.append("needs exactly 6 core word slots (the short game), has \(core)") }
        if !(6...12).contains(t.wordSlots.count) { issues.append("needs 6 to 12 word slots, has \(t.wordSlots.count)") }
        for slot in t.wordSlots {
            if slot.asks.young == nil { issues.append("word slot \(slot.key) has no ask for ages 4 to 6") }
            if slot.example.isEmpty { issues.append("word slot \(slot.key) has no example") }
            if slot.examples?.contains(where: { $0.trimmedText.isEmpty }) == true { issues.append("word slot \(slot.key) has an empty example") }
            // An ask may use only the trip's words ({setup.spot} and friends), filled in when it is asked.
            for ask in [slot.asks.young, slot.asks.middle, slot.asks.older].compactMap({ $0 }) {
                let scan = SillyStoryPlaceholder.scan(ask)
                let bad = scan.invalid + scan.placeholders
                    .filter { $0.kind != .setup || !SillyStoryPlaceholder.setupKeys.contains($0.key) }
                    .map { "{\($0.kind.rawValue).\($0.key)}" }
                for placeholder in bad { issues.append("word slot \(slot.key) ask uses \(placeholder); asks may only use {setup.…}") }
            }
        }
        // Its own flavor questions: a real kind of trip and list, a question, enough fallbacks, only {from}/{to}.
        issues += flavorQuestionProblems(t.flavorQuestions ?? [:], label: "flavorQuestions")
        for (key, options) in t.choices where options.count < 2 || options.contains(where: \.isEmpty) {
            issues.append("choice \(key) needs at least 2 options, none empty")
        }

        // Every placeholder must point at something that exists, and everything defined must be used.
        var used: Set<String> = []
        for (number, paragraph) in t.story.enumerated() {
            let scan = SillyStoryPlaceholder.scan(paragraph)
            for bad in scan.invalid { issues.append("story paragraph \(number + 1) has an unknown placeholder \(bad)") }
            for p in scan.placeholders {
                let ok: Bool
                switch p.kind {
                case .word: ok = wordKeys.contains(p.key)
                case .cast: ok = castKeys.contains(p.key)
                case .pick: ok = t.choices[p.key] != nil
                case .flavor: ok = SillyStoryPlaceholder.flavorKey(p.key) != nil
                case .setup: ok = SillyStoryPlaceholder.setupKeys.contains(p.key)
                }
                if !ok { issues.append("story paragraph \(number + 1) uses {\(p.kind.rawValue).\(p.key)}, which isn't defined") }
                used.insert("\(p.kind.rawValue).\(p.key)")
            }
        }
        // Every character is in the story (so every player is), and every word and choice is used.
        for key in castKeys where !used.contains("cast.\(key)") { issues.append("cast \(key) never appears in the story") }
        for key in wordKeys where !used.contains("word.\(key)") { issues.append("word \(key) never appears in the story") }
        for key in t.choices.keys.sorted() where !used.contains("pick.\(key)") { issues.append("choice \(key) never appears in the story") }
        return issues
    }

    /// Problems with a set of flavor questions (a template's `flavorQuestions`, or the shared file).
    static func flavorQuestionProblems(_ set: SillyStoryFlavorQuestionSet, label: String) -> [String] {
        var issues: [String] = []
        for (tripKey, lists) in set.sorted(by: { $0.key < $1.key }) {
            guard TripKind(rawValue: tripKey) != nil else { issues.append("\(label) has an unknown kind of trip \(tripKey)"); continue }
            for (listKey, entry) in lists.sorted(by: { $0.key < $1.key }) {
                let at = "\(label).\(tripKey).\(listKey)"
                guard SillyStoryFlavorKind(rawValue: listKey) != nil else { issues.append("\(at) isn't a flavor list"); continue }
                if entry.question.trimmedText.isEmpty { issues.append("\(at) has no question") }
                let leftover = entry.question.replacingOccurrences(of: "{from}", with: "").replacingOccurrences(of: "{to}", with: "")
                if leftover.contains("{") { issues.append("\(at) question may only use {from} and {to}") }
                if let lead = entry.lead,
                   lead.replacingOccurrences(of: "{from}", with: "").replacingOccurrences(of: "{to}", with: "").contains("{") {
                    issues.append("\(at) lead may only use {from} and {to}")
                }
                if entry.fallbacks.filter({ !$0.trimmedText.isEmpty }).count < SillyStoryFlavorKind.listSize {
                    issues.append("\(at) needs at least \(SillyStoryFlavorKind.listSize) fallbacks")
                }
            }
        }
        return issues
    }
}
