import Foundation

// MARK: - The Romance case (Mode 2)
//
// A Romance is told in five parts from `template-romance.txt` ("Miscommunication / Comedy of
// Errors"): the hero and the love interest meet and feel a spark, a mix-up makes the hero believe
// something false, the hero acts on it while the reader can tell better, the hero confronts the love
// interest, and the truth comes out with a laugh. Code decides the whole mix-up when the story begins
// (`RomanceThread`), so every misread cue in part 3 is explained by name in part 4.
//
// The Mystery engine is reused: a Romance keeps its cast in the same `MysteryCase` fields
//   ally = the love interest ("partner"), decoy = the hero's friend ("friend"),
//   culprit = the third person in the mix-up, always innocent ("other"),
// and the Mystery-only fields (clues, alibi, reason ...) stay empty. `TemplateStoryState.genre` is
// "romance"; everything genre-specific branches on `isRomance`.

/// The mix-up of one Romance, written by code. Saved with the story.
struct RomanceThread: Codable, Equatable {
    /// The chapter title ("The Swapped Parcel").
    var title: String
    /// The hero's plan to impress, the end of part 1.
    var plan: String
    /// Why the hero wants to impress, and the moment of the spark (part 1).
    var want: String
    var spark: String
    /// Part 2: what the hero sees or hears, and the false conclusion ("that ...").
    var incident: String
    var belief: String
    /// Part 3: two later events, and what the hero takes each to mean ("that ...").
    var cues: [String]
    var misreads: [String]
    /// Part 4: what each event really was (whole sentences), and the one-sentence truth.
    var reals: [String]
    var truth: String
    /// What the reader typed for the love interest after the name: the job ("a baker") and anything more.
    /// Exposed to templates as {partner.occupation} and {partner.detail}. Optional so older saves load.
    var partnerOccupation: String? = nil
    /// Part 4: a moment that shows the truth (the cousin arrives with the lanterns ...). Optional so older saves load.
    var proof: String? = nil
    var partnerDetail: String? = nil
}

extension TemplateStoryState {
    var isRomance: Bool { genre == "romance" }

    /// The key of a part's choices in `TemplateLibrary.ideas` (a Romance's are 12 to 15, so they do
    /// not mix with the Mystery's 2 to 5).
    func ideaKey(forPart part: Int) -> Int { isRomance ? part + 10 : part }

    // MARK: Making a new Romance

    /// Decides everything for a new Romance. The love interest is the one the reader typed (name,
    /// maybe a job), else a name from `namePool`.
    static func newRomance(hero fullHeroName: String, heroGender: String? = nil, partnerName: String? = nil, partnerOccupation: String = "", partnerDetail: String = "",
                           partnerGender: String? = nil, namePool: [String], excluding: [String], library: TemplateLibrary,
                           suggestedPlaces: [String] = [], suggestedRoles: [String] = [], suggestedRoleTasks: [String: String] = [:],
                           suggestedPalette: TemplateSettingPalette.Suggestion? = nil, suggestedFlavor: TemplateFlavor? = nil, era: StoryEra? = nil) -> TemplateStoryState {
        let hero = LocalLLMGuard.firstName(of: fullHeroName)
        let typed = LocalLLMGuard.firstName(of: partnerName ?? "")
        let blocked = Set(([hero, fullHeroName, typed] + excluding).map { $0.lowercased() })
        func eraPool(_ name: String) -> [String] {
            let all = library.pool(name)
            guard let era else { return all }
            let fitting = all.filter { era.anachronism(in: $0) == nil }
            return fitting.isEmpty ? all : fitting
        }

        // Names: the love interest, the friend and the third person (three different names).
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
        let fallbackNames: [(name: String, gender: String?)] = [("Ada", "woman"), ("Ben", "man"), ("Cora", "woman")]
        var used = Set<String>([hero.lowercased()])
        func take(_ index: Int) -> (name: String, gender: String?) {
            while !candidates.isEmpty {
                let next = candidates.removeFirst()
                if !used.contains(next.name.lowercased()) { used.insert(next.name.lowercased()); return next }
            }
            let fallback = fallbackNames[index % fallbackNames.count]
            used.insert(fallback.name.lowercased())
            return fallback
        }
        let partner: (name: String, gender: String?)
        if !typed.isEmpty {
            partner = (typed, partnerGender)
            used.insert(typed.lowercased())
        } else {
            partner = take(0)
        }
        let friend = take(1)
        let other = take(2)
        var genders: [String: String] = [:]
        if let gender = partner.gender { genders[partner.name] = gender }
        if let gender = friend.gender { genders[friend.name] = gender }
        if let gender = other.gender { genders[other.name] = gender }
        if let heroGender { genders[hero] = heroGender }

        // Jobs: the love interest's own job when the reader gave one ("a shepherd" becomes "the shepherd"),
        // else from the model's list for this setting, else the built-in list.
        func asRole(_ occupation: String) -> String {
            var text = occupation.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            for article in ["a ", "an ", "the "] where text.hasPrefix(article) {
                text = String(text.dropFirst(article.count))
                break
            }
            return text.isEmpty ? "" : "the " + text
        }
        let useSuggestedRoles = suggestedRoles.count >= 3
        var roles = useSuggestedRoles ? suggestedRoles.shuffled() : eraPool("role").shuffled()
        // "a woman who runs the inn" describes the person, not a job: that case takes a job from the list.
        let typedRole = Self.describesPersonNotJob(partnerOccupation) ? "" : asRole(partnerOccupation)
        let partnerRole: String
        if !typedRole.isEmpty {
            partnerRole = typedRole
            let typedEnd = typedRole.split(separator: " ").last.map(String.init) ?? ""
            roles.removeAll { ($0.lowercased().split(separator: " ").last.map(String.init) ?? "") == typedEnd }
        } else {
            partnerRole = roles.isEmpty ? "the neighbor" : roles.removeFirst()
        }
        while roles.count < 2 { roles.append(roles.isEmpty ? "the neighbor" : "the traveler") }
        let friendRole = roles[0]
        let otherRole = roles[1]
        let partnerTasks = useSuggestedRoles ? suggestedRoleTasks[partnerRole] : nil
        let friendTasks = useSuggestedRoles ? suggestedRoleTasks[friendRole] : nil
        let otherTasks = useSuggestedRoles ? suggestedRoleTasks[otherRole] : nil

        // Three places: where they meet, where the mix-up happens, where they meet again.
        let useSuggested = suggestedPlaces.count >= 3
        var places = useSuggested ? suggestedPlaces.shuffled() : eraPool("r.place").shuffled()
        if places.count < 3 { places = eraPool("place").shuffled() }
        while places.count < 3 { places.append("the old square") }

        // The mix-up: one line of the pool, "title => item => plan => incident => belief => cue1 =>
        // misread1 => real1 => cue2 => misread2 => real2 => truth".
        var values: [String: String] = [
            "hero": hero, "partner": partner.name, "friend": friend.name, "other": other.name,
            "partner.role": partnerRole, "friend.role": friendRole, "other.role": otherRole,
            "place1": places[0], "place2": places[1], "place3": places[2]
        ]
        // The he / him / his forms ({hero.he}, {partner.him} ...): the mix-up lines may use them, and they were left empty before.
        values.merge(TemplateCharacters.pronounValues(people: [("hero", hero), ("partner", partner.name), ("friend", friend.name), ("other", other.name)], genders: genders)) { _, new in new }
        let fallbackLine = "The Mix-Up => the folded note => {hero} had written {partner} a short note, and meant to give it at {place3}. => At {place2}, {hero} overheard {partner} talking quietly with {other}. => that {partner} cared for {other} => Later, {hero} saw {partner} and {other} together again. => that they were hiding something => {partner} and {other} had only been talking about a surprise. => Later still, {partner} spoke kindly to {hero}. => that it was a farewell => It was only a friendly word. => {other} was {partner}'s cousin, and there had never been anything to worry about. => At that very moment, {other} came up and smiled at {hero}."
        var picks: [String: TemplateVarietyPick] = [:]
        let raw = TemplateVariety.draw("romance.mixup", from: eraPool("r.mixup"), into: &picks) ?? fallbackLine
        var pieces = raw.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        while pieces.count < 17 { pieces.append("") }
        let item = TemplateEvaluator.evaluate(pieces[1], values: values)
        values["item"] = item
        func written(_ index: Int) -> String { TemplateEvaluator.evaluate(pieces[index], values: values) }
        let want = TemplateEvaluator.evaluate(TemplateVariety.draw("romance.want", from: eraPool("r.want"), into: &picks) ?? "{hero} wanted very much to make a good impression on {partner}.", values: values)
        let spark = TemplateEvaluator.evaluate(TemplateVariety.draw("romance.spark", from: eraPool("r.spark"), into: &picks) ?? "{partner} smiled at {hero}, and {hero} smiled back.", values: values)
        let thread = RomanceThread(
            title: written(0), plan: written(2), want: want, spark: spark, incident: written(3), belief: written(4),
            cues: [written(5), written(8)], misreads: [written(6), written(9)], reals: [written(7), written(10)], truth: written(11),
            partnerOccupation: partnerOccupation, proof: written(12), partnerDetail: partnerDetail
        )

        // Who each person is: the hero's tendencies (and the habit that comes back changed at the end),
        // the love interest's charm, and a trait for the friend and the third person.
        var character = TemplateCharacters.draw(
            people: [("hero", hero), ("partner", partner.name), ("friend", friend.name), ("other", other.name)], genders: genders, library: library,
            traitPools: ["hero": "r.trait.hero", "partner": "r.trait.partner"], habitPool: "r.habit.hero"
        )
        // The love interest's and the friend's lines fit this mix-up (the last four fields of the r.mixup line).
        TemplateCharacters.link(&character, key: "partner", name: partner.name, trait: pieces[13], extra: pieces[14], genders: genders, values: values)
        TemplateCharacters.link(&character, key: "friend", name: friend.name, trait: pieces[15], extra: pieces[16], genders: genders, values: values)
        let palette = TemplateSettingPalette.draw(from: suggestedPalette, library: library, era: era)
        var flavor = TemplateFlavorLists.draw(from: suggestedFlavor, era: era, genre: "romance")
        // A small gift in the scenery must not be mistaken for the thing the mix-up is about (a note, a bouquet, a parcel, a ring of keys).
        flavor = TemplateFlavorLists.avoiding(flavor, kind: .gift, words: Set(item.lowercased().split(separator: " ").map(String.init)).union(["note", "bouquet", "flower", "flowers", "parcel", "package", "key", "keys", "ring", "letter", "card", "card"]), genre: "romance")

        let mystery = MysteryCase(
            hero: hero, ally: partner.name, allyRole: partnerRole, decoy: friend.name, decoyRole: friendRole,
            culprit: other.name, culpritRole: otherRole, item: item,
            places: Array(places.prefix(3)), clues: [], alibi: "", reason: "", proofs: nil,
            placeOptions: useSuggested ? suggestedPlaces : nil,
            rolesFromModel: useSuggestedRoles,
            genders: genders,
            character: character,
            palette: palette,
            allyTasks: partnerTasks, decoyTasks: friendTasks, culpritTasks: otherTasks,
            romance: thread,
            flavor: flavor
        )
        var built = TemplateStoryState(genre: "romance", templateSet: TemplateLibrary.romanceSet, mystery: mystery)
        built.variety = picks
        return built
    }

    /// True for a description of the person ("a woman who runs the inn") rather than a job ("a baker").
    static func describesPersonNotJob(_ text: String) -> Bool {
        text.range(of: #"^\s*(?:an?\s+|the\s+)?(?:woman|man|girl|boy|lady|gentleman|person|someone|one)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Values for a Romance template

    /// The code values for rendering one part of a Romance (see `values(setting:partsWritten:idea:library:)`).
    func romanceValues(setting: String, partsWritten: Int, idea: String?, library: TemplateLibrary) -> [String: String] {
        let m = mystery
        let r = m.romance
        func cue(_ list: [String]?, _ index: Int) -> String {
            guard let list, list.indices.contains(index) else { return "" }
            return list[index]
        }
        // The place where they meet again: outdoors (stones, plants and animals close by) or indoors (seen through a window).
        let meetingPlace = m.places.indices.contains(2) ? m.places[2] : "the old square"
        let outdoors = TemplateSceneryBuilder.isOutdoorPlace(meetingPlace)
        var values: [String: String] = [
            "hero": m.hero, "setting": setting,
            "place3.among": outdoors ? "Among the stones grew" : "Through a window could be seen",
            "place3.beyond": outdoors ? "a little way off," : "beyond the glass,",
            "place3.grew": outdoors ? "grew close by" : "showed through the window",
            "place3.nearby": outdoors ? "Nearby," : "Outside the window,",
            "partner": m.ally, "partner.role": m.allyRole, "partner.tasks": m.allyTasks ?? MysteryCase.genericTasks,
            "friend": m.decoy, "friend.role": m.decoyRole,
            "other": m.culprit, "other.role": m.culpritRole,
            "item": m.item,
            "place1": m.places.indices.contains(0) ? m.places[0] : "the old square",
            "place2": m.places.indices.contains(1) ? m.places[1] : "the old square",
            "place3": m.places.indices.contains(2) ? m.places[2] : "the old square",
            "idea": idea ?? "",
            "plan": r?.plan ?? "", "want": r?.want ?? "", "spark": r?.spark ?? "",
            "incident": r?.incident ?? "", "belief": r?.belief ?? "",
            "cue1": cue(r?.cues, 0), "cue2": cue(r?.cues, 1),
            "misread1": cue(r?.misreads, 0), "misread2": cue(r?.misreads, 1),
            "real1": cue(r?.reals, 0), "real2": cue(r?.reals, 1),
            "truth": r?.truth ?? "",
            "proof": r?.proof ?? "", "partner.occupation": r?.partnerOccupation ?? "", "partner.detail": r?.partnerDetail ?? ""
        ]
        // Who each person is (empty for a story saved before these existed).
        values.merge(TemplateCharacters.values(m.character, keys: ["hero", "partner", "friend", "other"])) { _, new in new }
        values.merge(TemplateCharacters.pronounValues(
            people: [("hero", m.hero), ("partner", m.ally), ("friend", m.decoy), ("other", m.culprit)], genders: m.genders ?? [:]
        )) { _, new in new }
        values.merge(TemplateSettingPalette.values(m.palette ?? TemplateSettingPalette.draw(from: nil, library: library))) { _, new in new }
        // The flavor lists (clothes, food, plants, animals, gifts, treats, pastimes, remarks, gatherings ...); a story saved earlier gets built-in ones.
        values.merge(TemplateFlavorLists.values(m.flavor, genre: "romance")) { _, new in new }

        // An ending written before the mix-up was explained brings the truth in first.
        if partsWritten >= 4 {
            values["mix.recap"] = ""
        } else {
            let truth = r?.truth ?? ""
            values["mix.recap"] = truth.isEmpty ? "" : "By the end of that day, \(m.hero) learned the truth. \(truth) "
        }
        values["closing"] = TemplateEvaluator.evaluate(library.pool("r.closing").randomElement() ?? "", values: values)
        // The friend's loose end, once the friend has been on the page.
        values["friend.close"] = partsWritten >= 3
            ? TemplateEvaluator.evaluate(library.pool("r.friend.close").randomElement() ?? "", values: values)
            : ""

        // What the reader's choice is about (a person or a place in it), so a slot can insist on it.
        let focus = ideaFocus(idea ?? "")
        values["idea.focus"] = focus.options.joined(separator: "|")
        values["idea.focus.note"] = focus.note
        return values
    }
}
