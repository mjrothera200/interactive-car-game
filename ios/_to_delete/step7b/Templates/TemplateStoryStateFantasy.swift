import Foundation

// MARK: - The Fantasy journey (Mode 2)
//
// A Fantasy is told in five parts from `template-fantasy.txt` ("The Hero's Journey"): the hero's
// ordinary world and the call, the answer and the first trial, the road, the ordeal (the hero's flaw
// causes a setback), and the return (the hero meets the guardian's condition, wins the quest object
// and goes home changed). Code decides the whole journey when the story begins (`FantasyJourney`):
// ONE quest (what is at stake, the object, the mentor's gift, how it is tested, how the setback and
// the finale look) is drawn together with ONE flaw (the hero's trait and habit, the companion's
// warning, what the guardian demands, what the hero does wrong, how the hero puts it right, and what
// is learned). The flaw is planted in part 1, shown in part 3, causes the setback in part 4 and is
// overcome in part 5, so the hero is really changed, and the model only writes feelings and manner.
//
// The Mystery engine is reused: a Fantasy keeps its cast in the same `MysteryCase` fields
//   ally = the mentor, decoy = the companion, culprit = the guardian (stern but fair, never a villain),
//   item = the quest object,
// and the Mystery-only fields (clues, alibi, reason ...) stay empty. `TemplateStoryState.genre` is
// "fantasy"; everything genre-specific branches on `isFantasy`.

/// The journey of one Fantasy, written by code. Saved with the story.
struct FantasyJourney: Codable, Equatable {
    /// The chapter title ("The Last Ember").
    var title: String
    /// The quest object and the mentor's gift, each with an article ("the Last Ember", "a small brass lantern").
    var object: String
    var giftName: String
    /// Part 1: the trouble and its deadline; the mentor's words (the call).
    var stake: String
    var call: String
    /// Part 1: what happens to the people the hero knows if the quest fails (and when).
    var consequence: String? = nil
    /// Part 3: a danger met on the road (a near miss that costs time).
    var peril: String? = nil
    /// The trouble at home growing worse: end of part 2, part 3, part 4 (the worst), and part 5 (just in time).
    var ticks: [String]? = nil
    /// Part 2: the mentor hands over the gift; the first trial, where the gift works and the companion joins.
    var gift: String
    var trial: String
    /// Part 4: the setback (the gift fails, the companion is cut off, the object is out of reach).
    var setback: String
    /// Part 5: the finale (the gift works again, the barrier falls) and the reward (the land is saved).
    var finale: String
    var reward: String
    /// Part 3: the companion's warning. Part 4: what the hero does wrong, and the guardian's condition.
    /// Part 5: what the hero does instead, and the lesson in one sentence.
    var warning: String
    var condition: String
    var act: String
    var pass: String
    var lesson: String
    /// What the reader typed for the hero after the name, as a job ("the wandering magician"), or nil.
    var heroJob: String? = nil
    /// Facts that tie the cast to the story: "notice" (the mentor had long noticed the flaw, no longer said), "hesitate" (the flaw in the hero's
    /// hesitation, part 1), "parting" (the mentor's spoken advice at the farewell, part 2), "confession" (what the hero says aloud about
    /// what was learned, part 5) and "aftermath" (a calm sight of this quest being won, for the closing slot). nil in a story saved by an earlier build.
    var extra: [String: String]? = nil
}

extension TemplateStoryState {
    var isFantasy: Bool { genre == "fantasy" }

    // MARK: Making a new Fantasy

    /// Decides everything for a new Fantasy: the cast, three places, one quest and one flaw.
    /// The ordinary world (place 1) comes from the reader's setting when the model suggested places for
    /// it; the road and the far place are built-in lists (the journey leaves the ordinary world).
    static func newFantasy(hero fullHeroName: String, heroGender: String? = nil, heroOccupation: String = "", namePool: [String], excluding: [String],
                           library: TemplateLibrary, suggestedPlaces: [String] = [],
                           suggestedPalette: TemplateSettingPalette.Suggestion? = nil, suggestedFlavor: TemplateFlavor? = nil, era: StoryEra? = nil) -> TemplateStoryState {
        let hero = LocalLLMGuard.firstName(of: fullHeroName)
        let blocked = Set(([hero, fullHeroName] + excluding).map { $0.lowercased() })
        func eraPool(_ name: String) -> [String] {
            let all = library.pool(name)
            guard let era else { return all }
            let fitting = all.filter { era.anachronism(in: $0) == nil }
            return fitting.isEmpty ? all : fitting
        }

        // Names: the mentor, the companion and the guardian (three different names).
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
        let mentor = take(0)
        let companion = take(1)
        let guardianPerson = take(2)
        var genders: [String: String] = [:]
        for person in [mentor, companion, guardianPerson] { if let gender = person.gender { genders[person.name] = gender } }
        if let heroGender { genders[hero] = heroGender }

        // Roles: from the built-in lists (the guardian's is a title, "the Warden"); three different ones.
        func role(_ pool: String, _ fallback: String, avoiding taken: [String]) -> String {
            let ends = Set(taken.map { $0.lowercased().split(separator: " ").last.map(String.init) ?? "" })
            let options = eraPool(pool).filter { !ends.contains($0.lowercased().split(separator: " ").last.map(String.init) ?? "") }
            return options.randomElement() ?? fallback
        }
        let mentorRole = role("f.role.mentor", "the old hermit", avoiding: [])
        let companionRole = role("f.role.companion", "the young shepherd", avoiding: [mentorRole])
        var guardianRole = role("f.role.guardian", "the Warden", avoiding: [mentorRole, companionRole])

        // Three places: the ordinary world (the reader's setting, when the model gave places for it),
        // somewhere on the road, and the far place the quest object lies in. All different.
        var places: [String] = []
        let suggested = suggestedPlaces.shuffled()
        places.append(suggested.count >= 2 ? suggested[0] : (eraPool("f.place.home").randomElement() ?? "the village green"))
        func distinct(_ pool: String, fallback: String) -> String {
            let taken = Set(places.map { $0.lowercased() })
            let options = eraPool(pool).filter { !taken.contains($0.lowercased()) }
            return options.randomElement() ?? fallback
        }
        places.append(distinct("f.place.road", fallback: "the long grey road"))
        places.append(distinct("f.place.far", fallback: "the Standing Stones"))

        // The journey. Fields are evaluated one at a time so later ones can use {object} and {giftname}.
        var values: [String: String] = [
            "hero": hero, "self": hero, "mentor": mentor.name, "companion": companion.name, "guardian": guardianPerson.name,
            "mentor.role": mentorRole, "companion.role": companionRole, "guardian.role": guardianRole,
            "place1": places[0], "place2": places[1], "place3": places[2]
        ]
        let fallbackQuest = "The Last Ember => the Last Ember => a small brass lantern => Every hearth in the land had begun to cool. => If {object} was not carried home before the longest night, the last fires would die and the winter would never end. => \"{Object} lies far away at {place3}, and {guardian}, {guardian.role}, has charge of it,\" {mentor} said. \"Someone must bring it home in time.\" => Before {hero} left, {mentor} pressed {giftname} into {hero}'s hands. => When {hero} came to {place2}, {giftname} showed the way, and {companion}, {companion.role}, joined {hero}. => At once, {giftname} went dark in {hero}'s hand, and a wall rose between {hero} and {companion}. => Then {giftname} shone again, the wall fell away, and {hero} took up {object} at last. => When {hero} carried {object} home, the long winter let go of the land at last. => Behind them, the oldest hearths were already growing cold. => By now, hearth after hearth at home had gone dark. => Far away, only one hearth in the village still glowed, and it was dimming fast. => They reached the village on the longest night, and one small hearth was still glowing."
        let fallbackFlaw = "{self} was capable and brave, but never asked anyone for help. => {self} waved away every offer of help. => {self} accepted a helping hand gladly. => {companion} said, \"Folk say that no one gets past {guardian} alone.\" => {guardian} said, \"I let no one take what I guard who comes here alone.\" => {hero} reached for {object} alone. => {hero} called for {companion}, and the two of them went forward together. => {hero} understood that two could carry what one could not."
        var picks: [String: TemplateVarietyPick] = [:]
        var quest = (TemplateVariety.draw("fantasy.quest", from: eraPool("f.quest"), into: &picks) ?? fallbackQuest).components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        while quest.count < 15 { quest.append("") }
        var flaw = (TemplateVariety.draw("fantasy.flaw", from: eraPool("f.flaw"), into: &picks) ?? fallbackFlaw).components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        while flaw.count < 15 { flaw.append("") }   // fields 9 to 15 (notice, hesitate, foil, keeper, offer, parting, confession) tie the cast to the story
        // This story's own lines for the cast (pool "f.link": title => hero => mentor => companion => guardian => aftermath => guardian's role => rule).
        var missionLink: [String]? = nil
        for line in library.pool("f.link") {
            let fields = line.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
            if fields.count >= 3 && fields[0].lowercased() == quest[0].lowercased() { missionLink = fields; break }
        }
        // The guardian's name fits the object (7th field), instead of a random one.
        if let link = missionLink, link.count >= 7, !link[6].isEmpty { guardianRole = link[6]; values["guardian.role"] = guardianRole }
        values["object"] = TemplateEvaluator.evaluate(quest[1], values: values)
        values["giftname"] = TemplateEvaluator.evaluate(quest[2], values: values)
        func written(_ text: String) -> String { TemplateEvaluator.evaluate(text, values: values) }
        values.merge(TemplateCharacters.pronounValues(people: [("hero", hero)], genders: genders)) { _, new in new }
        let peril = TemplateEvaluator.evaluate(TemplateVariety.draw("fantasy.peril", from: eraPool("f.peril"), into: &picks) ?? "", values: values)
        var journeyExtra: [String: String] = [:]
        if !flaw[8].isEmpty { journeyExtra["notice"] = written(flaw[8]) }
        if !flaw[9].isEmpty { journeyExtra["hesitate"] = written(flaw[9]) }
        // The flaw shown in a short exchange on the road (part 3): the companion offers, the hero answers in the flaw's way.
        if !flaw[12].isEmpty { journeyExtra["offer"] = written(flaw[12]) }
        // What the mentor says at the farewell (part 2), and what the hero says aloud about it at the end (part 5), both in speech.
        if !flaw[13].isEmpty { journeyExtra["parting"] = written(flaw[13]) }
        if !flaw[14].isEmpty { journeyExtra["confession"] = written(flaw[14]) }
        if let link = missionLink, link.count >= 6, !link[5].isEmpty { journeyExtra["aftermath"] = written(link[5]) }
        // Why the object is guarded so closely (8th field), said in part 3 right after the guardian is named.
        if let link = missionLink, link.count >= 8, !link[7].isEmpty { journeyExtra["rule"] = written(link[7]) }
        let journey = FantasyJourney(
            title: written(quest[0]), object: values["object"] ?? "", giftName: values["giftname"] ?? "",
            stake: written(quest[3]), call: written(quest[5]), consequence: written(quest[4]), peril: peril,
            ticks: (11...14).map { written(quest[$0]) },
            gift: written(quest[6]), trial: written(quest[7]),
            setback: written(quest[8]), finale: written(quest[9]), reward: written(quest[10]),
            warning: written(flaw[3]), condition: written(flaw[4]), act: written(flaw[5]), pass: written(flaw[6]), lesson: written(flaw[7]),
            heroJob: asJob(heroOccupation),
            extra: journeyExtra.isEmpty ? nil : journeyExtra
        )

        // Who each person is. The hero's trait, habit and callback come from the flaw; the others from
        // the Fantasy pools; every background line is a Fantasy one (the common pool is not).
        var character = TemplateCharacters.draw(
            people: [("hero", hero), ("mentor", mentor.name), ("companion", companion.name), ("guardian", guardianPerson.name)],
            genders: genders, library: library,
            traitPools: ["mentor": "f.trait.mentor", "companion": "f.trait.companion", "guardian": "f.trait.guardian"]
        ) ?? TemplateCharacterProfile()
        character.traits["hero"] = written(flaw[0])
        // The companion's trait is the strength the hero lacks and the guardian's is what the guardian values, so both bear on the story.
        if !flaw[10].isEmpty { character.traits["companion"] = written(flaw[10]) }
        if !flaw[11].isEmpty { character.traits["guardian"] = written(flaw[11]) }
        character.habit = written(flaw[1])
        character.callback = written(flaw[2])
        var extras: [String: String] = [:]
        let others = library.pool("f.extra.other").shuffled()
        var nextOther = 0
        for (key, name) in [("hero", hero), ("mentor", mentor.name), ("companion", companion.name), ("guardian", guardianPerson.name)] {
            var forms = TemplateCharacters.pronouns(name: name, isHero: key == "hero", gender: genders[name])
            forms["self"] = name
            let linkIndex = ["hero": 1, "mentor": 2, "companion": 3, "guardian": 4][key] ?? 0
            if let link = missionLink, linkIndex > 0, link.count > linkIndex, !link[linkIndex].isEmpty {
                extras[key] = written(link[linkIndex])
            } else if key == "hero" {
                if let line = library.pool("f.extra.hero").randomElement() { extras[key] = TemplateEvaluator.evaluate(line, values: forms) }
            } else if !others.isEmpty {
                extras[key] = TemplateEvaluator.evaluate(others[nextOther % others.count], values: forms)
                nextOther += 1
            }
        }
        if !extras.isEmpty { character.extras = extras }
        let palette = TemplateSettingPalette.draw(from: suggestedPalette, library: library, era: era)
        let flavor = TemplateFlavorLists.draw(from: suggestedFlavor, era: era)
        // The mentor's habit (planted in part 1, shown again at the farewell in part 2) may use the flavor lists, so it is written now that they are drawn.
        var habitValues = TemplateFlavorLists.values(flavor)
        habitValues["hero"] = hero
        habitValues["mentor"] = mentor.name
        TemplateCharacters.linkPairedTrait(&character, key: "mentor", name: mentor.name, gender: genders[mentor.name],
                                           pool: library.pool("f.trait.mentor"), values: habitValues)

        let useSuggested = suggestedPlaces.count >= 2
        let mystery = MysteryCase(
            hero: hero, ally: mentor.name, allyRole: mentorRole, decoy: companion.name, decoyRole: companionRole,
            culprit: guardianPerson.name, culpritRole: guardianRole, item: journey.object,
            places: places, clues: [], alibi: "", reason: "", proofs: nil,
            placeOptions: useSuggested ? suggestedPlaces : nil,
            rolesFromModel: false,
            genders: genders,
            character: character,
            palette: palette,
            fantasy: journey,
            flavor: flavor
        )
        var built = TemplateStoryState(genre: "fantasy", templateSet: TemplateLibrary.fantasySet, mystery: mystery)
        built.variety = picks
        return built
    }

    /// "a Wandering Magician" becomes "the wandering magician"; nil for nothing, or for a description of a
    /// person ("a woman who keeps bees") rather than a job.
    static func asJob(_ occupation: String) -> String? {
        if describesPersonNotJob(occupation) { return nil }
        var text = occupation.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        for article in ["a ", "an ", "the "] where text.hasPrefix(article) {
            text = String(text.dropFirst(article.count))
            break
        }
        return text.isEmpty ? nil : "the " + text
    }

    // MARK: Values for a Fantasy template

    /// The code values for rendering one part of a Fantasy (see `values(setting:partsWritten:idea:library:)`).
    func fantasyValues(setting: String, partsWritten: Int, idea: String?, library: TemplateLibrary) -> [String: String] {
        let m = mystery
        let f = m.fantasy
        let ticks = f?.ticks ?? []
        func place(_ index: Int) -> String { m.places.indices.contains(index) ? m.places[index] : "the old road" }
        var values: [String: String] = [
            "hero": m.hero, "setting": setting,
            "mentor": m.ally, "mentor.role": m.allyRole,
            "companion": m.decoy, "companion.role": m.decoyRole,
            "guardian": m.culprit, "guardian.role": m.culpritRole,
            "object": f?.object ?? m.item, "giftname": f?.giftName ?? "",
            "place1": place(0), "place2": place(1), "place3": place(2),
            "idea": idea ?? "",
            "stake": f?.stake ?? "", "call": f?.call ?? "", "gift": f?.gift ?? "", "trial": f?.trial ?? "",
            "consequence": f?.consequence ?? "", "peril": f?.peril ?? "",
            "tick1": ticks.indices.contains(0) ? ticks[0] : "", "tick2": ticks.indices.contains(1) ? ticks[1] : "",
            "tick3": ticks.indices.contains(2) ? ticks[2] : "", "tick4": ticks.indices.contains(3) ? ticks[3] : "",
            "setback": f?.setback ?? "", "finale": f?.finale ?? "", "reward": f?.reward ?? "",
            "warning": f?.warning ?? "", "condition": f?.condition ?? "", "act": f?.act ?? "", "pass": f?.pass ?? "", "lesson": f?.lesson ?? "",
            "hero.job": f?.heroJob ?? "",
            "notice": f?.extra?["notice"] ?? "", "hesitate": f?.extra?["hesitate"] ?? "",
            "aftermath": f?.extra?["aftermath"] ?? "the quiet settling in",
            "rule": f?.extra?["rule"] ?? "",
            "offer": f?.extra?["offer"] ?? "",
            "parting": f?.extra?["parting"] ?? "",
            "confession": f?.extra?["confession"] ?? f?.lesson ?? ""   // a story saved by an earlier build has only the narrator's lesson
        ]
        values.merge(TemplateCharacters.values(m.character, keys: ["hero", "mentor", "companion", "guardian"])) { _, new in new }
        values.merge(TemplateCharacters.pronounValues(
            people: [("hero", m.hero), ("mentor", m.ally), ("companion", m.decoy), ("guardian", m.culprit)], genders: m.genders ?? [:]
        )) { _, new in new }
        values.merge(TemplateSettingPalette.values(m.palette ?? TemplateSettingPalette.draw(from: nil, library: library))) { _, new in new }
        // The flavor lists (clothes, food, tasks, plants, animals, goods, greetings, farewells); a story saved earlier gets built-in ones.
        values.merge(TemplateFlavorLists.values(m.flavor)) { _, new in new }

        // The ordinary world: with the hero's own job when the reader gave one.
        let jobLines = library.pool("f.ordinary.job")
        if let job = f?.heroJob, !job.isEmpty, let line = jobLines.randomElement() {
            values["ordinary"] = TemplateEvaluator.evaluate(line, values: values)
        } else {
            values["ordinary"] = TemplateEvaluator.evaluate(library.pool("f.ordinary").randomElement() ?? "", values: values)
        }
        values["homecoming"] = TemplateEvaluator.evaluate(library.pool("f.homecoming").randomElement() ?? "", values: values)
        values["closing"] = TemplateEvaluator.evaluate(library.pool("f.closing").randomElement() ?? "", values: values)

        // An ending written before the ordeal brings the earlier turns of the journey in first.
        if partsWritten >= 4 {
            values["journey.recap"] = ""
        } else {
            var recap = ""
            if partsWritten < 2 {
                recap += "So \(m.hero) set out with \(f?.giftName ?? "the gift") from \(m.ally), and on the road, \(m.decoy), \(m.decoyRole), joined \(m.hero). "
            }
            if let peril = f?.peril, !peril.isEmpty { recap += peril + " " }
            recap += "At last the road led to \(place(2)), where \(m.culprit), \(m.culpritRole), had charge of \(f?.object ?? m.item). "
            recap += [f?.act, f?.setback, f?.condition, ticks.indices.contains(2) ? ticks[2] : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") + " "
            values["journey.recap"] = recap
        }

        // What the reader's choice is about (a person or a place in it), so a slot can insist on it.
        let focus = ideaFocus(idea ?? "")
        values["idea.focus"] = focus.options.joined(separator: "|")
        values["idea.focus.note"] = focus.note
        return values
    }
}
