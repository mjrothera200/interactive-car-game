import Foundation

// MARK: - What a Mode 2 story remembers
//
// A story written by templates needs no reading back of its own text: code
// decided everything that matters when the story began (who, what, where, which
// clues), and keeps only that, plus which choice the reader made for each part.
// Saved with the story (`Story.templateState`) so it survives a relaunch.

/// The hidden solution and the cast of one Mystery, decided by code at the start.
struct MysteryCase: Codable, Equatable {
    /// The hero's first name (the premise may have a longer name).
    var hero: String
    var ally: String
    var allyRole: String
    /// The decoy: looks suspicious in the middle, has an alibi.
    var decoy: String
    var decoyRole: String
    /// The person responsible. First on the page in part 3.
    var culprit: String
    var culpritRole: String
    /// What is missing, with its article ("the small brass key").
    var item: String
    /// Three places, with articles ("the old study").
    var places: [String]
    /// The three clues as finished sentences, shown in parts 2, 3 and 4.
    var clues: [String]
    /// A finished sentence that clears the decoy.
    var alibi: String
    /// Why the culprit did it, as a clause with the culprit's name in it.
    var reason: String
    /// A short form of each clue for the recap of the proof ("the smell of pipe
    /// smoke near the old study"). Optional so stories saved by an earlier build
    /// still load.
    var proofs: [String]? = nil
    /// Every place the model suggested for this setting that passed the checks (the
    /// case uses three of them). Nil when the built-in list was used. Optional so
    /// stories saved by an earlier build still load.
    var placeOptions: [String]? = nil
    /// True when the roles (the ally's, the decoy's and the culprit's) came from the model
    /// for this setting, false or nil when the built-in list was used. Optional so stories
    /// saved by an earlier build still load.
    var rolesFromModel: Bool? = nil
    /// The gender ("woman" or "man") of each cast member the name pool tagged, by plain name.
    /// The hero has none (the reader types the name). Used to keep "her" and "his" right when
    /// the model writes a pronoun. Optional so stories saved by an earlier build still load.
    var genders: [String: String]? = nil
    /// Who each person is: a trait for every person and a habit for the hero (see
    /// `TemplateCharacters`). Optional so stories saved by an earlier build still load.
    var character: TemplateCharacterProfile? = nil
    /// A hint at the culprit's motive, shown when the culprit appears (part 3), and the detail
    /// that confirms it after the reason is given (part 5). Optional so older saves load.
    var reasonHint: String? = nil
    var reasonDetail: String? = nil
    /// A false motive for the decoy (part 2) and the line that settles it at the end (part 5).
    var decoyHint: String? = nil
    var decoyPeace: String? = nil
    /// The sounds, sights and smells of the setting chosen for this story (the model's phrases,
    /// topped up from the built-in pools; see `TemplateSettingPalette`). Optional so older saves load.
    var palette: TemplatePalette? = nil
    /// What each of the three works at, as "baking bread and selling loaves" (the model's, when it gave
    /// good ones for the role). Optional so stories saved by an earlier build still load.
    var allyTasks: String? = nil
    var decoyTasks: String? = nil
    var culpritTasks: String? = nil
    /// Used when a role has no tasks of its own.
    static let genericTasks = "the ordinary daily tasks that go with that job"
    /// What the first two clues say about whoever left them ("a pipe smoker") and how the culprit
    /// matches ("was never seen without a pipe"), for clues 1 and 2 (clue 3 names the culprit). Optional
    /// so stories saved by an earlier build still load (see `clueLinkFallbacks`).
    var clueLinks: [String]? = nil
    var clueTells: [String]? = nil
    /// A Romance's mix-up (see `RomanceThread`); nil for a Mystery. In a Romance the cast fields above hold
    /// ally = the love interest, decoy = the hero's friend, culprit = the third person in the mix-up.
    var romance: RomanceThread? = nil
    /// A Fantasy's journey (see `FantasyJourney`); nil for a Mystery or a Romance. In a Fantasy the cast fields above hold
    /// ally = the mentor, decoy = the companion, culprit = the guardian, and `item` is the quest object.
    var fantasy: FantasyJourney? = nil
    /// A Science Fiction's (or an Adventure's or a Horror's) mission (see `ScifiMission`); nil for the other genres. In a Science Fiction the cast fields above hold
    /// ally = the mentor, decoy = the companion, culprit = the keeper, and `item` is the part the hero must fetch.
    var scifi: ScifiMission? = nil
    /// The flavor lists of this story (clothes, food, tasks, plants, animals, goods, greetings, farewells; see `TemplateFlavorLists`). Every genre's own set (see `TemplateFlavorLists.Kind.genres`). Optional so older saves load.
    var flavor: TemplateFlavor? = nil
    /// Plain lines for a clue that has no link of its own (an older saved story).
    static let clueLinkFallbacks: [(link: String, tell: String)] = [
        (link: "someone who knew the place well", tell: "knew the place better than anyone"),
        (link: "someone who knew the way in", tell: "knew every door and window in the place")
    ]

    /// "woman", "man", or nil when not known.
    func gender(of name: String) -> String? { genders?[name] }

    /// Every name in the cast, for checking what the model writes.
    var castNames: [String] { [hero, ally, decoy, culprit] }
}

struct TemplateStoryState: Codable, Equatable {
    /// Only "mystery" so far; the other genres follow once Mystery is confirmed.
    var genre: String = "mystery"
    /// Which of the three sets of five templates this story uses.
    var templateSet: Int
    var mystery: MysteryCase
    /// The choice (0, 1 or 2) the reader made for each part from part 2 on:
    /// `branches[0]` is part 2's, `branches[3]` is part 5's.
    var branches: [Int] = []
    /// The finished parts with markers around the model's words and the stock
    /// replacements (`TemplateMark`), kept only while `AppConfig.logTemplateRun` is
    /// on, for the story summary after part 5. Optional so stories saved by an
    /// earlier build still load. Every field added to this type from now on must be
    /// optional for the same reason: a story that cannot be decoded is lost.
    var markedParts: [String]? = nil
    /// The world-building paragraphs added to part 1 by the `[WORLD]` tag (see `TemplateWorldBuilder`), kept so
    /// later parts can leave them out of the model's background text. Optional like every field added after the
    /// first release.
    var worldText: String? = nil
    /// The same for the character-development paragraphs the `[HERO]` tag adds to part 2 (see `TemplateCharacterBuilder`).
    var characterText: String? = nil
    /// The named places of the story's location (see `TemplateLandmarks`), offered to the world-building and character
    /// prompts. Nil when none were found or the feature is off. Optional so older saved stories still load.
    var landmarks: [String]? = nil
    /// What this story drew from each pool that is rotated across stories (see `TemplateVariety`), saved to the device
    /// once part 1 is written. Optional so older saved stories still load.
    var variety: [String: TemplateVarietyPick]? = nil
    /// Mini Story Markup Mode only (`AppConfig.miniStoryMarkupMode` / `miniStoryMarkupTemplate`): one debug text per part
    /// (the case, the slots, every model call with its prompt, replies and verdicts, the checks), written to the
    /// marked-up export (`MiniStoryMarkupExport`). Nil otherwise. Optional so older saved stories still load.
    var debugLogs: [String]? = nil
    /// The headings of the flavor lists the model has not been asked for yet (every genre asks for the lists that part 1
    /// does not use just before part 2; see `TemplateFlavorLists.deferredKinds`). Until then the story holds a built-in draw of them. Nil
    /// when nothing is waiting, and in every story saved before this existed. Optional so older saved stories still load.
    var deferredFlavor: [String]? = nil

    // MARK: Making a new case

    /// Decides everything for a new Mystery. `namePool` is the story's pool of
    /// names (may be empty); `excluding` are words that must not be used as names.
    static func newMystery(hero fullHeroName: String, heroGender: String? = nil, namePool: [String], excluding: [String], templateSet: Int, library: TemplateLibrary, suggestedPlaces: [String] = [], suggestedRoles: [String] = [], suggestedRoleTasks: [String: String] = [:], suggestedPalette: TemplateSettingPalette.Suggestion? = nil, suggestedFlavor: TemplateFlavor? = nil, era: StoryEra? = nil) -> TemplateStoryState {
        let hero = LocalLLMGuard.firstName(of: fullHeroName)
        let blocked = Set(([hero, fullHeroName] + excluding).map { $0.lowercased() })
        // The built-in lists (places, jobs, the missing thing, clues ...) without entries that did not
        // exist in the story's time period ("machine oil" in medieval times). The whole list is
        // used when nothing would be left.
        func eraPool(_ name: String) -> [String] {
            let all = library.pool(name)
            guard let era else { return all }
            let fitting = all.filter { era.anachronism(in: $0) == nil }
            return fitting.isEmpty ? all : fitting
        }
        // The pool's entries carry a gender tag ("Winifred (woman)"): the story text uses the
        // plain name, and the gender is kept for the pronouns.
        var candidates: [(name: String, gender: String?)] = []
        var seenNames = Set<String>()
        for entry in namePool.shuffled() {
            let parsed = parsedName(entry)
            let key = parsed.name.lowercased()
            if parsed.name.isEmpty || blocked.contains(key) || seenNames.contains(key) { continue }
            seenNames.insert(key)
            candidates.append(parsed)
        }
        if candidates.count < 3 {
            let women = LocalNameVariety.womenNames.map { (name: $0, gender: Optional("woman")) }
            let men = LocalNameVariety.menNames.map { (name: $0, gender: Optional("man")) }
            for extra in (women + men).shuffled() where !blocked.contains(extra.name.lowercased()) && !seenNames.contains(extra.name.lowercased()) {
                seenNames.insert(extra.name.lowercased())
                candidates.append(extra)
            }
        }
        // Three distinct names; the built-in lists are long enough, but never trust that.
        let fallbackNames: [(name: String, gender: String?)] = [("Ada", "woman"), ("Ben", "man"), ("Cora", "woman")]
        func cast(_ index: Int) -> (name: String, gender: String?) {
            candidates.indices.contains(index) ? candidates[index] : fallbackNames[index]
        }
        let ally = cast(0).name
        let decoy = cast(1).name
        let culprit = cast(2).name
        var genders: [String: String] = [:]
        for index in 0..<3 { if let gender = cast(index).gender { genders[cast(index).name] = gender } }
        // The hero's gender comes from the name list or the model (`TemplateNameGender`); nil = "they".
        if let heroGender { genders[hero] = heroGender }

        // Three roles: from the ones the model suggested for this setting when it gave at
        // least three good ones, else from the built-in list.
        let useSuggestedRoles = suggestedRoles.count >= 3
        var roles = useSuggestedRoles ? suggestedRoles.shuffled() : eraPool("role").shuffled()
        while roles.count < 3 { roles.append("a neighbor") }
        let roleTasks: [String?] = (0..<3).map { useSuggestedRoles ? suggestedRoleTasks[roles[$0]] : nil }
        // Three places: drawn from the ones the model suggested for this setting when it
        // gave at least three good ones, else from the built-in list.
        let useSuggested = suggestedPlaces.count >= 3
        var places = useSuggested ? suggestedPlaces.shuffled() : eraPool("place").shuffled()
        while places.count < 3 { places.append("the old house") }
        // The missing thing must not be named like one of the places ("the map room" and "the folded map").
        let placeWords = Set(places.prefix(3).flatMap { $0.lowercased().split(separator: " ").map(String.init) })
        let itemChoices = eraPool("item").filter { item in
            let last = item.lowercased().split(separator: " ").last.map(String.init) ?? ""
            return !placeWords.contains(last)
        }
        var picks: [String: TemplateVarietyPick] = [:]
        let item = TemplateVariety.draw("mystery.item", from: itemChoices, into: &picks) ?? eraPool("item").randomElement() ?? "the small brass key"

        var values: [String: String] = [
            "hero": hero, "ally": ally, "decoy": decoy, "culprit": culprit,
            "ally.role": roles[0], "decoy.role": roles[1], "culprit.role": roles[2],
            "ally.tasks": roleTasks[0] ?? MysteryCase.genericTasks, "decoy.tasks": roleTasks[1] ?? MysteryCase.genericTasks,
            "culprit.tasks": roleTasks[2] ?? MysteryCase.genericTasks,
            "item": item, "place1": places[0], "place2": places[1], "place3": places[2]
        ]
        func drawn(_ pool: String, fallback: String) -> String {
            TemplateEvaluator.evaluate(eraPool(pool).randomElement() ?? fallback, values: values)
        }
        /// A clue pool entry is "the clue sentence => the short form for the recap".
        func drawnClue(_ pool: String, fallback: String, fallbackProof: String) -> (clue: String, proof: String, link: String, tell: String) {
            guard let raw = eraPool(pool).randomElement() else { return (fallback, fallbackProof, "", "") }
            let pieces = raw.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
            let clue = TemplateEvaluator.evaluate(pieces[0], values: values)
            let proof = pieces.count > 1 ? TemplateEvaluator.evaluate(pieces[1], values: values) : fallbackProof
            // A clue line is "the clue => its short form => what it says about whoever left it => how the culprit matches".
            let link = pieces.count > 3 ? TemplateEvaluator.evaluate(pieces[2], values: values) : ""
            let tell = pieces.count > 3 ? TemplateEvaluator.evaluate(pieces[3], values: values) : ""
            return (clue, proof, link, tell)
        }
        let clue1 = drawnClue("clue1", fallback: "A faint smell of pipe smoke lingered near \(places[0]).", fallbackProof: "the smell of pipe smoke near \(places[0])")
        let clue2 = drawnClue("clue2", fallback: "Something in \(places[1]) had been moved, though everyone said no one had touched it.", fallbackProof: "the thing that was moved in \(places[1])")
        let clue3 = drawnClue("clue3", fallback: "\(culprit)'s glove was found on the ground beside \(places[2]).", fallbackProof: "\(culprit)'s glove beside \(places[2])")
        let clues = [clue1.clue, clue2.clue, clue3.clue]
        let proofs = [clue1.proof, clue2.proof, clue3.proof]
        // Clues 1 and 2 must say what they mean; a clue without that uses a plain line (see `MysteryCase.clueLinkFallbacks`).
        let linkFallbacks = MysteryCase.clueLinkFallbacks
        let clueLinks = [clue1.link.isEmpty ? linkFallbacks[0].link : clue1.link, clue2.link.isEmpty ? linkFallbacks[1].link : clue2.link]
        let clueTells = [clue1.tell.isEmpty ? linkFallbacks[0].tell : clue1.tell, clue2.tell.isEmpty ? linkFallbacks[1].tell : clue2.tell]
        let alibi = drawn("alibi", fallback: "\(decoy) had been at the market the whole time.")
        // A reason line is "the reason => a hint at it, shown when the culprit appears => the
        // detail that confirms it at the end". A line with only the reason still works.
        let reasonRaw = TemplateVariety.draw("mystery.reason", from: eraPool("reason"), into: &picks) ?? "{culprit} needed the money at once"
        let reasonPieces = reasonRaw.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        let reason = TemplateEvaluator.evaluate(reasonPieces[0], values: values)
        let reasonHint = reasonPieces.count > 1 ? TemplateEvaluator.evaluate(reasonPieces[1], values: values) : nil
        let reasonDetail = reasonPieces.count > 2 ? TemplateEvaluator.evaluate(reasonPieces[2], values: values) : nil
        // The decoy's false motive is "a hint => the line that settles it at the end".
        let decoyRaw = eraPool("decoy.hint").randomElement()
        let decoyPieces = (decoyRaw ?? "").components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        let decoyHint = decoyRaw == nil ? nil : TemplateEvaluator.evaluate(decoyPieces[0], values: values)
        let decoyPeace = decoyPieces.count > 1 ? TemplateEvaluator.evaluate(decoyPieces[1], values: values) : nil
        values["alibi"] = alibi
        // Who each person is (a trait for everyone, a habit for the hero): see TemplateCharacters.
        var character = TemplateCharacters.draw(
            people: [("hero", hero), ("ally", ally), ("decoy", decoy), ("culprit", culprit)], genders: genders, library: library
        )
        // Tie the cast to this case: the culprit's manner fits the drawn reason, the decoy's fits the false motive, and the ally's
        // second line is about the missing thing (see the end of the reason, decoy.hint and item.link pools).
        func piece(_ pieces: [String], _ index: Int) -> String? { pieces.indices.contains(index) ? pieces[index] : nil }
        TemplateCharacters.link(&character, key: "culprit", name: culprit, trait: piece(reasonPieces, 3), extra: piece(reasonPieces, 4), genders: genders, values: values)
        TemplateCharacters.link(&character, key: "decoy", name: decoy, trait: piece(decoyPieces, 2), extra: nil, genders: genders, values: values)
        let itemLine = library.pool("item.link")
            .map { $0.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) } }
            .first { $0.count >= 2 && $0[0].lowercased() == item.lowercased() }
        TemplateCharacters.link(&character, key: "ally", name: ally, trait: nil, extra: itemLine?[1], genders: genders, values: values)
        let palette = TemplateSettingPalette.draw(from: suggestedPalette, library: library, era: era)
        var flavor = TemplateFlavorLists.draw(from: suggestedFlavor, era: era, genre: "mystery")
        // A trade that is also a role in the cast would be mistaken for that person, and a desk item for the missing thing.
        flavor = TemplateFlavorLists.avoiding(flavor, kind: .trade, words: Set(roles.prefix(3).flatMap { $0.lowercased().split(separator: " ").map(String.init) }), genre: "mystery")
        flavor = TemplateFlavorLists.avoiding(flavor, kind: .desk, words: Set(item.lowercased().split(separator: " ").map(String.init)).union(["key", "keys", "notebook", "envelope", "ledger", "map", "pouch", "letter", "letters"]), genre: "mystery")

        var built = TemplateStoryState(
            templateSet: templateSet,
            mystery: MysteryCase(
                hero: hero, ally: ally, allyRole: roles[0], decoy: decoy, decoyRole: roles[1],
                culprit: culprit, culpritRole: roles[2], item: item,
                places: Array(places.prefix(3)), clues: clues, alibi: alibi, reason: reason, proofs: proofs,
                placeOptions: useSuggested ? suggestedPlaces : nil,
                rolesFromModel: useSuggestedRoles,
                genders: genders,
                character: character,
                reasonHint: reasonHint,
                reasonDetail: reasonDetail,
                decoyHint: decoyHint,
                decoyPeace: decoyPeace,
                palette: palette,
                allyTasks: roleTasks[0], decoyTasks: roleTasks[1], culpritTasks: roleTasks[2],
                clueLinks: clueLinks, clueTells: clueTells,
                flavor: flavor
            )
        )
        built.variety = picks
        return built
    }

    /// Splits a name-pool entry such as "Winifred (woman)" into the plain name and the gender
    /// ("woman" or "man"; nil when the entry has no tag).
    static func parsedName(_ entry: String) -> (name: String, gender: String?) {
        var text = entry.trimmingCharacters(in: .whitespaces)
        var gender: String?
        if let open = text.firstIndex(of: "(") {
            let tag = text[text.index(after: open)...].trimmingCharacters(in: CharacterSet(charactersIn: ") ")).lowercased()
            switch tag {
            case "woman", "girl", "female": gender = "woman"
            case "man", "boy", "male": gender = "man"
            default: break
            }
            text = String(text[..<open]).trimmingCharacters(in: .whitespaces)
        }
        return (text, gender)
    }

    // MARK: Values for a template

    /// The names of the values (`{food1}`, `{sound2}` ...) whose words the model supplied (flavor lists, setting palette), so
    /// Markup Mode can show them as model text instead of code.
    var modelValueNames: Set<String> {
        TemplateFlavorLists.modelValueNames(mystery.flavor, genre: genre).union(TemplateSettingPalette.modelValueNames(mystery.palette))
            .union(Set(modelPhrases.map(\.name)))
    }

    /// Words the model supplied that code writes into the story: the places the model suggested for the setting, and (Mystery and Romance) the
    /// roles it suggested and the tasks that go with them. A role the reader typed is not the model's. Markup Mode shows them as model text,
    /// by value name (`{place3}`, `{friend.role}` ...) and by the words themselves inside composed lines such as {plan} or {incident}.
    var modelPhrases: [(name: String, text: String)] {
        let m = mystery
        var result: [(name: String, text: String)] = []
        func add(_ name: String, _ text: String?) {
            guard let text, text.count >= 4 else { return }
            result.append((name, text))
        }
        let options = Set((m.placeOptions ?? []).map { $0.lowercased() })
        for (index, place) in m.places.prefix(3).enumerated() where options.contains(place.lowercased()) { add("place\(index + 1)", place) }
        guard m.rolesFromModel == true else { return result }
        if genre == "romance" {
            let typed = (m.romance?.partnerOccupation ?? "").lowercased().split(separator: " ").last.map(String.init) ?? ""
            if typed.isEmpty || !m.allyRole.lowercased().contains(typed) {
                add("partner.role", m.allyRole)
                add("partner.tasks", m.allyTasks)
            }
            add("friend.role", m.decoyRole)
            add("friend.tasks", m.decoyTasks)
            add("other.role", m.culpritRole)
            add("other.tasks", m.culpritTasks)
        } else {
            add("ally.role", m.allyRole)
            add("ally.tasks", m.allyTasks)
            add("decoy.role", m.decoyRole)
            add("decoy.tasks", m.decoyTasks)
            add("culprit.role", m.culpritRole)
            add("culprit.tasks", m.culpritTasks)
        }
        return result
    }

    /// The code values for rendering one part. `partsWritten` is how many parts
    /// of the story exist before this one (0 for the opening). `idea` is the
    /// story sentence for the reader's choice, when the part has one.
    func values(setting: String, partsWritten: Int, idea: String?, library: TemplateLibrary) -> [String: String] {
        if isRomance { return romanceValues(setting: setting, partsWritten: partsWritten, idea: idea, library: library) }
        if isFantasy { return fantasyValues(setting: setting, partsWritten: partsWritten, idea: idea, library: library) }
        if isJourney { return scifiValues(setting: setting, partsWritten: partsWritten, idea: idea, library: library) }
        let m = mystery
        func proof(_ index: Int) -> String {
            guard let proofs = m.proofs, proofs.indices.contains(index) else { return "" }
            return proofs[index]
        }
        let fallbacks = MysteryCase.clueLinkFallbacks
        func link(_ index: Int) -> String {
            if let links = m.clueLinks, links.indices.contains(index), !links[index].isEmpty { return links[index] }
            return fallbacks[index].link
        }
        func tell(_ index: Int) -> String {
            if let tells = m.clueTells, tells.indices.contains(index), !tells[index].isEmpty { return tells[index] }
            return fallbacks[index].tell
        }
        var values: [String: String] = [
            "hero": m.hero, "setting": setting,
            "ally": m.ally, "ally.role": m.allyRole,
            "decoy": m.decoy, "decoy.role": m.decoyRole,
            "culprit": m.culprit, "culprit.role": m.culpritRole,
            "ally.tasks": m.allyTasks ?? MysteryCase.genericTasks,
            "decoy.tasks": m.decoyTasks ?? MysteryCase.genericTasks,
            "culprit.tasks": m.culpritTasks ?? MysteryCase.genericTasks,
            "item": m.item,
            "place1": m.places.indices.contains(0) ? m.places[0] : "the old house",
            "place2": m.places.indices.contains(1) ? m.places[1] : "the old house",
            "place3": m.places.indices.contains(2) ? m.places[2] : "the old house",
            "clue1": m.clues.indices.contains(0) ? m.clues[0] : "",
            "clue2": m.clues.indices.contains(1) ? m.clues[1] : "",
            "clue3": m.clues.indices.contains(2) ? m.clues[2] : "",
            "clue1.proof": proof(0), "clue2.proof": proof(1), "clue3.proof": proof(2),
            "clue1.link": link(0), "clue2.link": link(1), "clue1.tell": tell(0), "clue2.tell": tell(1),
            "alibi": m.alibi, "reason": m.reason,
            "idea": idea ?? "",
            "culprit.hint": m.reasonHint ?? "", "reason.detail": m.reasonDetail ?? "",
            "decoy.hint": m.decoyHint ?? "", "decoy.peace": m.decoyPeace ?? ""
        ]
        // Who each person is (empty for a story saved before these existed).
        values.merge(TemplateCharacters.values(m.character, keys: ["hero", "ally", "decoy", "culprit"])) { _, new in new }
        // he / him / his for each person (a template uses them only right after a sentence that
        // names only that person), and the setting's sounds, sights and smells.
        values.merge(TemplateCharacters.pronounValues(
            people: [("hero", m.hero), ("ally", m.ally), ("decoy", m.decoy), ("culprit", m.culprit)], genders: m.genders ?? [:]
        )) { _, new in new }
        values.merge(TemplateSettingPalette.values(m.palette ?? TemplateSettingPalette.draw(from: nil, library: library))) { _, new in new }
        // The flavor lists (clothes, food, desk items, shops, street sights, trades ...); a story saved earlier gets built-in ones.
        values.merge(TemplateFlavorLists.values(m.flavor, genre: "mystery")) { _, new in new }
        // The person responsible has been on the page since part 3. An ending
        // written earlier brings them in first.
        if partsWritten >= 3 {
            values["culprit.intro"] = ""
        } else {
            values["culprit.intro"] = "Soon \(m.hero) learned that \(m.culprit), \(m.culpritRole), was behind it. "
        }
        values["closing"] = TemplateEvaluator.evaluate(library.pool("closing").randomElement() ?? "", values: values)

        // What the reader's choice is about (a person or a place in it), so a slot can insist on it.
        let focus = ideaFocus(idea ?? "")
        values["idea.focus"] = focus.options.joined(separator: "|")
        values["idea.focus.note"] = focus.note

        // The decoy's loose end for the ending: only once the decoy has been on the page.
        if partsWritten >= 3 {
            let lines = [
                "\(m.decoy), who had been under suspicion for a while, was glad the matter was settled at last.",
                "\(m.decoy) was relieved to be cleared of all suspicion.",
                "\(m.decoy) let out a long breath, glad that the truth had come out."
            ]
            values["decoy.close"] = lines.randomElement() ?? ""
        } else {
            values["decoy.close"] = ""
        }
        return values
    }

    /// The people and places the reader's choice is about: the names (and the place phrases and
    /// their last words) that occur in the sentence, and a short instruction that asks the model
    /// to mention the first one. Both are empty when the choice is about neither.
    func ideaFocus(_ idea: String) -> (options: [String], note: String) {
        let lowered = idea.lowercased()
        guard !lowered.isEmpty else { return ([], "") }
        func has(_ phrase: String) -> Bool {
            lowered.range(of: "\\b" + NSRegularExpression.escapedPattern(for: phrase.lowercased()) + "\\b", options: .regularExpression) != nil
        }
        let m = mystery
        var options: [String] = []
        var first = ""
        for name in [m.ally, m.decoy, m.culprit] where !name.isEmpty && has(name) {
            options.append(name)
            if first.isEmpty { first = name }
        }
        for place in m.places {
            var bare = place.trimmingCharacters(in: .whitespaces)
            for article in ["the ", "a ", "an "] where bare.lowercased().hasPrefix(article) {
                bare = String(bare.dropFirst(article.count))
                break
            }
            guard !bare.isEmpty, has(bare) else { continue }
            options.append(bare)
            if let last = bare.split(separator: " ").last.map(String.init), last.count >= 4 { options.append(last) }
            if first.isEmpty { first = place }
        }
        guard !first.isEmpty else { return ([], "") }
        return (options, "Name \(first) in one of the sentences.")
    }

    // MARK: The reader's choices

    /// The three choices for a part (2...5): the text the reader taps and the
    /// story sentence it becomes. Empty when the part has none.
    func ideaForms(forPart part: Int, library: TemplateLibrary, setting: String) -> [(present: String, past: String)] {
        let values = self.values(setting: setting, partsWritten: max(part - 1, 0), idea: nil, library: library)
        // (A Fantasy's choices are keyed 22 to 25 and a Science Fiction's 32 to 35, so they do not mix with the Mystery's 2 to 5 or the Romance's 12 to 15.)
        return (library.ideas[isFantasy ? part + 20 : (isJourney ? part + journeyGenre.ideaBase : ideaKey(forPart: part))] ?? []).map {
            (TemplateEvaluator.evaluate($0.present, values: values), TemplateEvaluator.evaluate($0.past, values: values))
        }
    }

    /// Which of a part's three choices a piece of text means: an exact match of
    /// a choice, else the closest by shared words, else nil.
    func branchIndex(for idea: String, part: Int, library: TemplateLibrary, setting: String) -> Int? {
        let forms = ideaForms(forPart: part, library: library, setting: setting)
        guard !forms.isEmpty else { return nil }
        func words(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count > 2 })
        }
        let wanted = words(idea)
        guard !wanted.isEmpty else { return nil }
        var best: (index: Int, score: Double)?
        for (index, form) in forms.enumerated() {
            let candidate = words(form.present)
            let union = wanted.union(candidate).count
            guard union > 0 else { continue }
            let score = Double(wanted.intersection(candidate).count) / Double(union)
            if best == nil || score > best!.score { best = (index, score) }
        }
        guard let best, best.score >= 0.3 else { return nil }
        return best.index
    }

    /// Notes the reader's choice for a part (2...5).
    mutating func recordBranch(_ branch: Int, forPart part: Int) {
        let slot = part - 2
        guard slot >= 0 else { return }
        while branches.count <= slot { branches.append(0) }
        branches[slot] = branch
    }

    func branch(forPart part: Int) -> Int? {
        let slot = part - 2
        return branches.indices.contains(slot) && slot >= 0 ? branches[slot] : nil
    }

    /// A title for the first chapter, from what is missing ("The Missing Small Brass Key").
    var chapterTitle: String {
        if isRomance, let title = mystery.romance?.title, !title.isEmpty { return title }
        if isFantasy, let title = mystery.fantasy?.title, !title.isEmpty { return title }
        if isJourney, let title = mystery.scifi?.title, !title.isEmpty { return title }
        var item = mystery.item
        for article in ["the ", "a ", "an "] where item.lowercased().hasPrefix(article) {
            item = String(item.dropFirst(article.count))
            break
        }
        let words = item.split(separator: " ").map { TemplateEvaluator.capitalizingFirst(String($0)) }
        return "The Missing " + words.joined(separator: " ")
    }
}
