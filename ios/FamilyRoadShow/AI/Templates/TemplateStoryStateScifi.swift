import Foundation

// MARK: - The Science Fiction mission (Mode 2)
//
// A Science Fiction is told in five parts from `template-scifi.txt` ("The Crisis"): the alarm and the
// orders, plunged in (the gadget and the first trial), against the odds, the breaking point (the hero's
// flaw causes a setback and the gadget fails), and back to safety (the hero meets the keeper's condition,
// gets the part, races home against the clock and uses the gadget's secret mode to fit it). Code decides
// the whole story when it begins (`ScifiMission`): ONE mission (the crisis, the part, the gadget with a
// plain use and a secret mode, the setback, the finale and a clock of four ticks) is drawn together with
// ONE flaw (the hero's trait and habit, the companion's warning, what the keeper demands, what the hero
// does wrong, how the hero puts it right, and what is learned). The mission's kind (ship / colony / any)
// is matched against the reader's Setting box, so a colony story is not given a ship's engines.
//
// The Mystery engine is reused: a Science Fiction keeps its cast in the same `MysteryCase` fields
//   ally = the mentor, decoy = the companion, culprit = the keeper (strict but fair, never a villain),
//   item = the part,
// and the Mystery-only fields (clues, alibi, reason ...) stay empty. `TemplateStoryState.genre` is
// "scifi"; everything genre-specific branches on `isScifi`.

/// The mission of one Science Fiction, written by code. Saved with the story.
struct ScifiMission: Codable, Equatable {
    /// The chapter title ("The Silent Engines").
    var title: String
    /// The part and the gadget, each with an article ("the ignition coil", "a palm-sized repair drone").
    var object: String
    var giftName: String
    /// Part 1: the crisis; the mentor's orders (the call).
    var stake: String
    var call: String
    /// Part 1: what happens to the people the hero knows if the mission fails (and when).
    var consequence: String? = nil
    /// Part 3: a danger met on the way (a near miss that costs time).
    var peril: String? = nil
    /// The clock running down: end of part 2, part 3, part 4 (the worst), and part 5 (the arrival, just in time).
    var ticks: [String]? = nil
    /// The stakes said again: part 2 (after the decision), part 3 (before the entrance), part 4 (the last line) and part 5 (after the keeper lets go). Empty in a story saved by an earlier build.
    var presses: [String]? = nil
    /// Part 2: the mentor hands over the gadget and tells its plain use and its secret mode; the first trial, where the plain use works and the companion joins.
    var gift: String
    var trial: String
    /// Part 4: the setback (the gadget fails, the companion is cut off, the part is out of reach).
    var setback: String
    /// Part 5: the keeper lets the part go (the barrier lifts and the gadget wakes again).
    var release: String
    /// Part 5: the finale (the gadget's secret mode fits the part) and the reward (the crisis ends).
    var finale: String
    var reward: String
    /// Part 3: the companion's warning. Part 4: what the hero does wrong, and the keeper's condition.
    /// Part 5: what the hero does instead, and the lesson in one sentence.
    var warning: String
    var condition: String
    var act: String
    var pass: String
    var lesson: String
    /// What the reader typed for the hero after the name, as a job ("the ship's mechanic"), or nil.
    var heroJob: String? = nil
    /// The kind of setting the mission was drawn for ("ship", "station", "colony" or "city"); nil in a story saved by an earlier build.
    var kind: String? = nil
    /// Four lines of everyday futuristic detail for parts 1, 2, 3 and 5, drawn for the kind of setting.
    var world: [String]? = nil
    /// Three lines that make use of the hero's job (after the first trial, after the peril, near the end); empty without a job.
    var jobLines: [String]? = nil
    /// What the reader typed for the hero's job, with an article ("a robot"), for the cast line of the prompt; nil without a job.
    var heroJobText: String? = nil
    /// True when the hero's job says the hero is a machine (a robot, an android ...).
    var heroIsMachine: Bool? = nil
    /// The facts a genre adds to the common ones, by name: Adventure keeps the sidekick's running joke here (quirk1, quirk2,
    /// quirk3, payoff), Horror the back story and the second disappearance (backstory, vanish2). nil in a Science Fiction and in a
    /// story saved by an earlier build.
    var extra: [String: String]? = nil
}

/// What differs between the genres that share the Science Fiction engine (`newScifi`, `scifiValues`, `ScifiSanity` ...): the Adventure and the
/// Horror run on it with their own data files (template-adventure.txt, template-horror.txt). Everything else is the same code.
struct JourneyGenre {
    /// `TemplateStoryState.genre`.
    let genre: String
    /// The prefix of the genre's pools ("x" for Science Fiction, "a" for Adventure, "h" for Horror).
    let prefix: String
    /// The template set, and the number added to the part number for the reader's choices (`@ideas`).
    let set: Int
    let ideaBase: Int
    /// The genre's name in a prompt.
    let name: String
    /// The fields of a mission line between the 21 common ones and the last one (the kind), by name.
    let extraFields: [String]
    /// True when the genre draws a running joke for the companion (pool "<prefix>.quirk": quirk1 => quirk2 => quirk3 => payoff).
    let quirkPool: Bool
    /// How many fields a flaw line has before the plot-linking ones, and the names of those, in order: "notice" (the mentor had long
    /// noticed the flaw, part 1), "hesitate" (the flaw in the hero's hesitation, part 1), "foil" (the companion's trait: the strength the
    /// hero lacks), "keeper" (the keeper's trait: what the keeper values), "parting" (the mentor's spoken advice at the farewell, part 2; the
    /// Horror has none, its mentor's spoken warning comes in part 3) and "confession" (what the hero says aloud about what was learned, part 5).
    /// A flaw line without them leaves the random traits.
    let flawFields: Int
    let flawExtras: [String]
    /// The names of the link line's fields after the first six (title ... aftermath), in order: "role" is the keeper's role (replaces the
    /// random one); any other name is a value for the templates ("rule": why the part is kept under lock; "wish": what the ghost asks).
    let linkExtras: [String]

    static let scifi = JourneyGenre(genre: "scifi", prefix: "x", set: TemplateLibrary.scifiSet, ideaBase: 30, name: "science fiction", extraFields: [], quirkPool: false, flawFields: 8, flawExtras: ["notice", "hesitate", "foil", "keeper", "parting", "confession"], linkExtras: ["role", "rule"])
    static let adventure = JourneyGenre(genre: "adventure", prefix: "a", set: TemplateLibrary.adventureSet, ideaBase: 40, name: "adventure", extraFields: ["place2"], quirkPool: true, flawFields: 10, flawExtras: ["notice", "foil", "keeper", "parting", "confession"], linkExtras: ["role", "rule"])
    static let horror = JourneyGenre(genre: "horror", prefix: "h", set: TemplateLibrary.horrorSet, ideaBase: 50, name: "horror", extraFields: ["place2", "backstory", "vanish2", "ghostrole"], quirkPool: false, flawFields: 11, flawExtras: ["notice", "confession"], linkExtras: ["wish"])

    static func of(_ genre: String) -> JourneyGenre {
        switch genre {
        case "adventure": return .adventure
        case "horror": return .horror
        default: return .scifi
        }
    }
}

extension TemplateStoryState {
    var isScifi: Bool { genre == "scifi" }
    var isAdventure: Bool { genre == "adventure" }
    var isHorror: Bool { genre == "horror" }
    /// True for the genres that run on the Science Fiction engine: Science Fiction, Adventure and Horror.
    var isJourney: Bool { isScifi || isAdventure || isHorror }
    var journeyGenre: JourneyGenre { JourneyGenre.of(genre) }

    /// Which kind of place the reader's Setting box describes, for the genres that share the Science Fiction engine.
    static func journeyKind(of setting: String, genre: String) -> String {
        switch genre {
        case "adventure": return adventureKind(of: setting)
        case "horror": return horrorKind(of: setting)
        default: return scifiKind(of: setting)
        }
    }

    /// "sea", "mountain", "desert" or "jungle" (checked in that order); a setting with none of those words gets one of them at random.
    static func adventureKind(of setting: String) -> String {
        let text = setting.lowercased()
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has(#"\b(sea|seas|ocean|island|islands|coast|coastal|beach|reef|pirate|pirates|harbor|harbour|lighthouse|cove|bay|shore|lagoon|archipelago|caribbean|boat|ship|ships|sail\w*)\b"#) { return "sea" }
        if has(#"\b(mountain|mountains|peak|peaks|himalaya\w*|alps|alpine|andes|monastery|snow|snowy|glacier|summit|tibet\w*|nepal|plateau|highland\w*|ridge|volcano)\b"#) { return "mountain" }
        if has(#"\b(desert|deserts|dune|dunes|sahara|egypt\w*|pyramid\w*|sand|sands|sandy|oasis|cairo|arabia\w*|sphinx|nile|tomb|tombs|mesa|badlands|petra|camel\w*)\b"#) { return "desert" }
        if has(#"\b(jungle|jungles|rainforest|rain forest|amazon|swamp|river|congo|tropical|vine|vines|borneo|forest)\b"#) { return "jungle" }
        return ["desert", "jungle", "mountain", "sea"].randomElement() ?? "jungle"
    }

    /// "cabin", "house" or "shore" (checked in that order); a setting with none of those words is a "house".
    static func horrorKind(of setting: String) -> String { horrorKindMatch(of: setting) ?? "house" }

    /// The same, but nil when the setting has none of the words, so a setting that says nothing about the place (a town
    /// name, "a quiet street") can draw from every haunting rather than always the house ones.
    static func horrorKindMatch(of setting: String) -> String? {
        let text = setting.lowercased()
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has(#"\b(cabin|cabins|woods|forest|lake|campground|camp|campsite|lodge|wilderness|trail|mountain|mountains|ski|hunting)\b"#) { return "cabin" }
        if has(#"\b(mansion|manor|house|houses|inn|hotel|motel|castle|estate|hall|farmhouse|abbey|mill|school|church|asylum|cottage|villa|boarding)\b"#) { return "house" }
        if has(#"\b(lighthouse|beach|seaside|coast|coastal|harbor|harbour|island|pier|boardwalk|ocean|sea|shore|cliff|cliffs|carnival|fairground|fair|cove|bay)\b"#) { return "shore" }
        return nil
    }

    // MARK: Making a new Science Fiction

    /// Which kind of place the reader's Setting box describes: "ship", "station", "colony" or "city". A ship word wins
    /// over a station word, which wins over a colony word; a setting with none of them (a real city, "San Francisco")
    /// is a "city". Used to pick a mission, places and world details that fit ("The Silent Engines" is a ship's story).
    static func scifiKind(of setting: String) -> String {
        let text = setting.lowercased()
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
        if has(#"\b(ship|starship|spaceship|spacecraft|freighter|vessel|cruiser|liner|shuttle|hauler|frigate|barge|starliner)\b"#) { return "ship" }
        if has(#"\b(station|space station|orbital|orbit|platform|habitat|spaceport|space port|skyport|space dock|dock|docks)\b"#) { return "station" }
        if has(#"\b(colony|colonies|planet|moon|mars|venus|europa|titan|settlement|dome|domes|outpost|base|asteroid|frontier)\b"#) { return "colony" }
        return "city"
    }

    /// True when a job the reader typed for the hero says the hero is a machine ("a robot", "an android").
    static func jobIsMachine(_ occupation: String) -> Bool {
        occupation.lowercased().range(of: #"\b(robot|robots|android|droid|cyborg|automaton|mech|bot|ai|artificial intelligence|synthetic)\b"#, options: .regularExpression) != nil
    }

    /// Decides everything for a new Science Fiction: the cast, three places, one mission and one flaw.
    /// The ordinary world and the way (places 1 and 2) are built-in lists; the keeper's place (place 3) is the
    /// mission's own. The mission is drawn from those whose kind fits `settingText`.
    static func newScifi(hero fullHeroName: String, heroGender: String? = nil, heroOccupation: String = "", namePool: [String], excluding: [String],
                         library: TemplateLibrary, suggestedPalette: TemplateSettingPalette.Suggestion? = nil, suggestedFlavor: TemplateFlavor? = nil, era: StoryEra? = nil,
                         settingText: String = "", genre: String = "scifi") -> TemplateStoryState {
        let cfg = JourneyGenre.of(genre)
        let p = cfg.prefix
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

        // Roles: from the built-in lists (the keeper's is a title, "the Quartermaster"); three different ones.
        func role(_ pool: String, _ fallback: String, avoiding taken: [String]) -> String {
            let ends = Set(taken.map { $0.lowercased().split(separator: " ").last.map(String.init) ?? "" })
            let options = eraPool(pool).filter { !ends.contains($0.lowercased().split(separator: " ").last.map(String.init) ?? "") }
            return options.randomElement() ?? fallback
        }
        let mentorRole = role("\(p).role.mentor", "the chief engineer", avoiding: [])
        let companionRole = role("\(p).role.companion", "the young cadet", avoiding: [mentorRole])
        var guardianRole = role("\(p).role.guardian", "the Quartermaster", avoiding: [mentorRole, companionRole])

        // The mission: one line of x.mission whose kind fits the reader's setting (all of them when none does).
        let fallbackQuest = "The Silent Engines => the ignition coil => a palm-sized repair drone => the spares vault => Without warning, the great engines had fallen silent, and the ship was drifting slowly off its course into the dark. => If {object} was not fitted before the reserve power ran out, the ship would drift beyond the reach of every rescue beacon, and everyone {hero} knew would be stranded far from home. => \"{Object} is locked away in {place3}, and {guardian}, {guardian.role}, has charge of it,\" {mentor} said. \"Someone must bring it back in time.\" => Before {hero} left, {mentor} pressed {giftname} into {hero}'s hands. \"It will light the way around any fault,\" {mentor} said. \"And if you ever must, hold the small blue button down for a slow count of three, and it will carry whatever you set on it into places too narrow for any hand.\" => When {hero} came to {place2}, every light went out at once, and the drone traced a line of pale light to {companion}, {companion.role}, who had been feeling along the walls for hours. \"Come with me,\" {hero} said, and {companion} gladly did. => A hush fell over {place3}, and the drone's hum died away, and its small light went dark. A heavy hatch slammed shut between {hero} and {companion}, and {object} slid back out of reach. => The heavy hatch rose again, and the drone's small light blinked back on. {guardian} stepped aside, and {hero} lifted {object} out with both hands. => There, the housing for {object} lay in a space too narrow for any hand. {hero} laid {object} on the drone, remembered {mentor}'s words, and held the small blue button down for a slow count of three. The drone slid into the narrow space and settled the coil into its housing with a soft click. => The coil caught, the engines woke with a deep, rising hum, and the ship swung slowly back onto its course for home. => Behind them, the reserve gauge had already dropped to three quarters. => By now, the reserve had fallen to half. => Far away, the gauge sank to its last red sliver. => They reached the engine room with only a sliver of reserve power left. => Every moment counted, for the reserve was draining. => The time lost on the way could not be won back. => And all the while the ship drifted on into the dark. => Not a moment was left to spare, and both of them knew it. => ship"
        let fallbackFlaw = "{self} was capable and quick, but never asked anyone for help. => {self} waved away every offer of help. => {self} accepted a helping hand gladly. => {companion} said, \"The lock opens for two people, never for one.\" => {guardian} said, \"The lock opens only for two. You have not yet learned what that means.\" => {hero} reached for the lock alone. => {hero} called for {companion}, and the two of them went forward together. => {hero} understood that two could carry what one could not."
        var picks: [String: TemplateVarietyPick] = [:]
        var detected = journeyKind(of: settingText, genre: genre)
        // A Horror setting with no place words at all draws from every haunting (the kind then follows the one drawn).
        let horrorUnmatched = genre == "horror" && TemplateStoryState.horrorKindMatch(of: settingText) == nil
        let missions = eraPool("\(p).mission")
        func kind(of line: String) -> String { line.components(separatedBy: " => ").last?.trimmingCharacters(in: .whitespaces).lowercased() ?? "any" }
        let fitting = missions.filter { line in
            let k = kind(of: line)
            return k == "any" || k == detected
        }
        // The places for this kind of setting (the plain list holds every kind's, for the checks).
        func kindPool(_ name: String) -> [String] {
            let specific = eraPool("\(name).\(detected)")
            return specific.isEmpty ? eraPool(name) : specific
        }
        let questLine = TemplateVariety.draw("\(genre).mission", from: (horrorUnmatched || fitting.isEmpty) ? missions : fitting, into: &picks) ?? fallbackQuest
        if horrorUnmatched {
            let drawnKind = kind(of: questLine)
            if ["house", "cabin", "shore"].contains(drawnKind) { detected = drawnKind }
        }
        var quest = questLine.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        while quest.count < 22 + cfg.extraFields.count { quest.append("") }
        // The fields the genre adds sit between the common ones and the kind (the last field): see `JourneyGenre.extraFields`.
        var extraRaw: [String: String] = [:]
        for (index, name) in cfg.extraFields.enumerated() { extraRaw[name] = quest[21 + index] }
        if let ghost = extraRaw["ghostrole"], !ghost.isEmpty { guardianRole = ghost }
        // This story's own lines for the cast (pool "<p>.link": title => hero => mentor => companion => keeper => aftermath => keeper's role => rule), when the genre has them.
        var missionLink: [String]? = nil
        for line in library.pool("\(p).link") {
            let fields = line.components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
            if fields.count >= 3 && fields[0].lowercased() == quest[0].lowercased() { missionLink = fields; break }
        }
        // The keeper's job fits the part that is kept (7th field), instead of a random one.
        if let link = missionLink, let at = cfg.linkExtras.firstIndex(of: "role"), link.count > 6 + at, !link[6 + at].isEmpty { guardianRole = link[6 + at] }

        // Three places: the ordinary world and the way are built-in lists; the keeper's place is the mission's. All different.
        var places: [String] = []
        places.append(kindPool("\(p).place.home").randomElement() ?? "the crew mess")
        func distinct(_ pool: String, fallback: String) -> String {
            let taken = Set(places.map { $0.lowercased() })
            let options = kindPool(pool).filter { !taken.contains($0.lowercased()) }
            return options.randomElement() ?? fallback
        }
        if let own = extraRaw["place2"], !own.isEmpty {
            places.append(own)
        } else {
            places.append(distinct("\(p).place.road", fallback: "the long corridor"))
        }
        places.append(quest[3].isEmpty ? "the spares vault" : quest[3])

        // The story's facts. Fields are evaluated one at a time so later ones can use {object} and {giftname}.
        var values: [String: String] = [
            "hero": hero, "self": hero, "mentor": mentor.name, "companion": companion.name, "guardian": guardianPerson.name,
            "mentor.role": mentorRole, "companion.role": companionRole, "guardian.role": guardianRole,
            "place1": places[0], "place2": places[1], "place3": places[2]
        ]
        var flaw = (TemplateVariety.draw("\(genre).flaw", from: eraPool("\(p).flaw"), into: &picks) ?? fallbackFlaw).components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
        while flaw.count < max(11, cfg.flawFields + cfg.flawExtras.count) { flaw.append("") }   // fields 9 and 10 (motive, cost) exist only in the Adventure's flaw lines; fields 9 to 11 (slip1, slip2, guilt) only in the Horror's
        values["object"] = TemplateEvaluator.evaluate(quest[1], values: values)
        values["giftname"] = TemplateEvaluator.evaluate(quest[2], values: values)
        func written(_ text: String) -> String { TemplateEvaluator.evaluate(text, values: values) }
        values.merge(TemplateCharacters.pronounValues(people: [("hero", hero)], genders: genders)) { _, new in new }
        // The hero's job: its words for the prompt's cast line, whether it makes the hero a machine, and the lines that use it.
        let job = asJob(heroOccupation)
        values["hero.job"] = job ?? ""
        var jobText: String? = nil
        if job != nil {
            var typed = heroOccupation.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !(typed.hasPrefix("a ") || typed.hasPrefix("an ") || typed.hasPrefix("the ")) { typed = "a " + typed }
            jobText = typed
        }
        let isMachine = job != nil && genre == "scifi" && jobIsMachine(heroOccupation)
        let jobLines: [String] = job == nil ? [] : ["\(p).job.trial", "\(p).job.peril", "\(p).job.close"].map { written(library.pool($0).randomElement() ?? "") }
        let worldLines = Array(eraPool("\(p).world.\(detected)").shuffled().prefix(4)).map { written($0) }
        let peril = TemplateEvaluator.evaluate(TemplateVariety.draw("\(genre).peril", from: eraPool("\(p).peril"), into: &picks) ?? "", values: values)
        // The genre's own facts (Adventure: the sidekick's running joke; Horror: the back story and the second disappearance), written once.
        var extraValues: [String: String] = [:]
        for (name, raw) in extraRaw where name != "place2" && name != "ghostrole" { extraValues[name] = written(raw) }
        if cfg.quirkPool {
            let quirk = (eraPool("\(p).quirk").randomElement() ?? "").components(separatedBy: " => ").map { $0.trimmingCharacters(in: .whitespaces) }
            for (index, key) in ["quirk1", "quirk2", "quirk3", "payoff"].enumerated() where quirk.indices.contains(index) { extraValues[key] = written(quirk[index]) }
        }
        // The hero's want (part 1) and what giving it up costs (part 5), when the genre's flaw lines have them (the Adventure's).
        if p == "h" {
            // Horror: the hero's two mistakes (each is followed at once by a friend vanishing) and the hero's realization.
            if !flaw[8].isEmpty { extraValues["slip1"] = written(flaw[8]) }
            if !flaw[9].isEmpty { extraValues["slip2"] = written(flaw[9]) }
            if !flaw[10].isEmpty { extraValues["guilt"] = written(flaw[10]) }
        } else if p == "a" {
            if !flaw[8].isEmpty { extraValues["motive"] = written(flaw[8]) }
            if !flaw[9].isEmpty { extraValues["cost"] = written(flaw[9]) }
        }
        // The plot-linking fields at the end of the flaw line: notice and hesitate are said in part 1; foil and keeper are traits (below).
        var flawExtra: [String: String] = [:]
        for (index, name) in cfg.flawExtras.enumerated() { flawExtra[name] = flaw[cfg.flawFields + index] }
        for key in ["notice", "hesitate", "parting", "confession"] {
            if let text = flawExtra[key], !text.isEmpty { extraValues[key] = written(text) }
        }
        if let link = missionLink, link.count >= 6, !link[5].isEmpty { extraValues["aftermath"] = written(link[5]) }
        // The link line's other fields after the first six: why the part is kept under lock ("rule", part 3) or what the ghost asks ("wish", part 4).
        if let link = missionLink {
            for (index, name) in cfg.linkExtras.enumerated() where name != "role" && link.count > 6 + index && !link[6 + index].isEmpty {
                extraValues[name] = written(link[6 + index])
                values[name] = extraValues[name] ?? ""   // the flaw's lines (the ghost's condition) may use it, and they are written next
            }
        }
        let journey = ScifiMission(
            title: written(quest[0]), object: values["object"] ?? "", giftName: values["giftname"] ?? "",
            stake: written(quest[4]), call: written(quest[6]), consequence: written(quest[5]), peril: peril,
            ticks: (13...16).map { written(quest[$0]) },
            presses: (17...20).map { written(quest[$0]) },
            gift: written(quest[7]), trial: written(quest[8]),
            setback: written(quest[9]), release: written(quest[10]), finale: written(quest[11]), reward: written(quest[12]),
            warning: written(flaw[3]), condition: written(flaw[4]), act: written(flaw[5]), pass: written(flaw[6]), lesson: written(flaw[7]),
            heroJob: job,
            kind: detected, world: worldLines, jobLines: jobLines, heroJobText: jobText, heroIsMachine: isMachine,
            extra: extraValues.isEmpty ? nil : extraValues
        )

        // Who each person is. The hero's trait, habit and callback come from the flaw; the others from
        // the Science Fiction pools; every background line is a Science Fiction one (the common pool is not).
        var character = TemplateCharacters.draw(
            people: [("hero", hero), ("mentor", mentor.name), ("companion", companion.name), ("guardian", guardianPerson.name)],
            genders: genders, library: library,
            traitPools: ["mentor": "\(p).trait.mentor", "companion": "\(p).trait.companion", "guardian": "\(p).trait.guardian"]
        ) ?? TemplateCharacterProfile()
        character.traits["hero"] = written(flaw[0])
        // The companion's trait is the strength the hero lacks and the keeper's is what the keeper values (the flaw line's last fields), so both bear on the story.
        if let text = flawExtra["foil"], !text.isEmpty { character.traits["companion"] = written(text) }
        if let text = flawExtra["keeper"], !text.isEmpty { character.traits["guardian"] = written(text) }
        character.habit = written(flaw[1])
        character.callback = written(flaw[2])
        var extras: [String: String] = [:]
        let others = library.pool("\(p).extra.other").shuffled()
        var nextOther = 0
        // The second lines come from this story's own link line (see `missionLink`), when it has them, so they tie to the crisis instead of being random background.
        for (key, name) in [("hero", hero), ("mentor", mentor.name), ("companion", companion.name), ("guardian", guardianPerson.name)] {
            var forms = TemplateCharacters.pronouns(name: name, isHero: key == "hero", gender: genders[name])
            forms["self"] = name
            if key == "hero" && !isMachine, let link = missionLink, !link[1].isEmpty {
                extras[key] = written(link[1])
            } else if key == "mentor", let link = missionLink, !link[2].isEmpty {
                extras[key] = written(link[2])
            } else if key == "companion", let link = missionLink, link.count >= 4, !link[3].isEmpty {
                extras[key] = written(link[3])
            } else if key == "guardian", let link = missionLink, link.count >= 5, !link[4].isEmpty {
                extras[key] = written(link[4])
            } else if key == "hero" {
                if let line = library.pool(isMachine ? "x.extra.machine" : "\(p).extra.hero").randomElement() { extras[key] = TemplateEvaluator.evaluate(line, values: forms) }
            } else if !others.isEmpty {
                extras[key] = TemplateEvaluator.evaluate(others[nextOther % others.count], values: forms)
                nextOther += 1
            }
        }
        if !extras.isEmpty { character.extras = extras }
        let palette = TemplateSettingPalette.draw(from: suggestedPalette, library: library, era: era, poolPrefix: "\(p).")
        var flavor = TemplateFlavorLists.draw(from: suggestedFlavor, era: era, genre: genre)
        // Set dressing (devices, vehicles, gear, legends, old things, keepsakes, tales) must not repeat what the story is about.
        let storyWords = TemplateFlavorLists.contentWords([journey.object, journey.giftName] + (journey.extra ?? [:]).values.map { $0 })
        for kind in TemplateFlavorLists.Kind.allCases where TemplateFlavorLists.setDressing.contains(kind) && kind.appliesTo(genre: genre) {
            flavor = TemplateFlavorLists.avoiding(flavor, kind: kind, words: storyWords, genre: genre)
        }
        // The mentor's habit (planted in part 1, shown again at the farewell in part 2) may use the flavor lists, so it is written now that they are final.
        // A genre whose mentor pool has no "habit => callback" lines (Horror) keeps the drawn trait.
        var habitValues = TemplateFlavorLists.values(flavor, genre: genre)
        habitValues["hero"] = hero
        habitValues["mentor"] = mentor.name
        TemplateCharacters.linkPairedTrait(&character, key: "mentor", name: mentor.name, gender: genders[mentor.name],
                                           pool: library.pool("\(p).trait.mentor"), values: habitValues)

        let mystery = MysteryCase(
            hero: hero, ally: mentor.name, allyRole: mentorRole, decoy: companion.name, decoyRole: companionRole,
            culprit: guardianPerson.name, culpritRole: guardianRole, item: journey.object,
            places: places, clues: [], alibi: "", reason: "", proofs: nil,
            placeOptions: nil,
            rolesFromModel: false,
            genders: genders,
            character: character,
            palette: palette,
            scifi: journey,
            flavor: flavor
        )
        var built = TemplateStoryState(genre: genre, templateSet: cfg.set, mystery: mystery)
        built.variety = picks
        return built
    }

    // (`asJob` is shared with the Fantasy: see TemplateStoryStateFantasy.swift.)

    // MARK: Values for a Science Fiction template

    /// The code values for rendering one part of a Science Fiction (see `values(setting:partsWritten:idea:library:)`).
    func scifiValues(setting: String, partsWritten: Int, idea: String?, library: TemplateLibrary) -> [String: String] {
        let m = mystery
        let f = m.scifi
        let p = journeyGenre.prefix
        let ticks = f?.ticks ?? []
        func place(_ index: Int) -> String { m.places.indices.contains(index) ? m.places[index] : "the long corridor" }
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
            "press2": (f?.presses ?? []).indices.contains(0) ? (f?.presses ?? [])[0] : "", "press3": (f?.presses ?? []).indices.contains(1) ? (f?.presses ?? [])[1] : "",
            "press4": (f?.presses ?? []).indices.contains(2) ? (f?.presses ?? [])[2] : "", "press5": (f?.presses ?? []).indices.contains(3) ? (f?.presses ?? [])[3] : "",
            "setback": f?.setback ?? "", "release": f?.release ?? "", "finale": f?.finale ?? "", "reward": f?.reward ?? "",
            "warning": f?.warning ?? "", "condition": f?.condition ?? "", "act": f?.act ?? "", "pass": f?.pass ?? "", "lesson": f?.lesson ?? "",
            "hero.job": f?.heroJob ?? "",
            // Everyday detail of the world, and the lines that use the hero's job (empty in a story saved by an earlier build).
            "world1": (f?.world ?? []).indices.contains(0) ? (f?.world ?? [])[0] : "",
            "world2": (f?.world ?? []).indices.contains(1) ? (f?.world ?? [])[1] : "",
            "world3": (f?.world ?? []).indices.contains(2) ? (f?.world ?? [])[2] : "",
            "world4": (f?.world ?? []).indices.contains(3) ? (f?.world ?? [])[3] : "",
            "job.trial": (f?.jobLines ?? []).indices.contains(0) ? (f?.jobLines ?? [])[0] : "",
            "job.peril": (f?.jobLines ?? []).indices.contains(1) ? (f?.jobLines ?? [])[1] : "",
            "job.close": (f?.jobLines ?? []).indices.contains(2) ? (f?.jobLines ?? [])[2] : "",
            // What a "looks" slot and a "posture" slot may mention: a robot has a casing and a hum, not clothes and breath.
            "hero.parts": f?.heroIsMachine == true ? "casing, joints or sensors" : "face, hands or clothes",
            "hero.body": f?.heroIsMachine == true ? "steps, hum or posture" : "steps, breath or posture"
        ]
        values.merge(TemplateCharacters.values(m.character, keys: ["hero", "mentor", "companion", "guardian"])) { _, new in new }
        values.merge(TemplateCharacters.pronounValues(
            people: [("hero", m.hero), ("mentor", m.ally), ("companion", m.decoy), ("guardian", m.culprit)], genders: m.genders ?? [:]
        )) { _, new in new }
        values.merge(TemplateSettingPalette.values(m.palette ?? TemplateSettingPalette.draw(from: nil, library: library, poolPrefix: "\(p)."))) { _, new in new }
        // The flavor lists (clothes, food, tasks, greetings, farewells and the genre's own); a story saved earlier gets built-in ones.
        values.merge(TemplateFlavorLists.values(m.flavor, genre: genre)) { _, new in new }
        // The genre's own facts (the sidekick's joke, the back story ...).
        values["motive"] = ""; values["cost"] = ""; values["slip1"] = ""; values["slip2"] = ""; values["guilt"] = ""; values["notice"] = ""; values["hesitate"] = ""; values["parting"] = ""; values["confession"] = f?.lesson ?? ""; values["aftermath"] = "the quiet settling in"; values["rule"] = ""; values["wish"] = ""   // empty in a story saved by an earlier build, and in the genres without them
        for (key, value) in f?.extra ?? [:] { values[key] = value }

        // The ordinary world: with the hero's own job when the reader gave one.
        let jobLines = library.pool("\(p).ordinary.job")
        if let job = f?.heroJob, !job.isEmpty, let line = jobLines.randomElement() {
            values["ordinary"] = TemplateEvaluator.evaluate(line, values: values)
        } else {
            values["ordinary"] = TemplateEvaluator.evaluate(library.pool("\(p).ordinary").randomElement() ?? "", values: values)
        }
        values["homecoming"] = TemplateEvaluator.evaluate(library.pool("\(p).homecoming").randomElement() ?? "", values: values)
        values["closing"] = TemplateEvaluator.evaluate(library.pool("\(p).closing").randomElement() ?? "", values: values)

        // An ending written before the breaking point brings the earlier turns of the mission in first.
        if partsWritten >= 4 {
            values["journey.recap"] = ""
        } else if isHorror {
            let e = f?.extra ?? [:]
            var recap = ""
            if partsWritten < 2 { recap += (f?.trial ?? "") + " " }
            recap += [e["backstory"], e["vanish2"], f?.act, f?.setback, f?.condition, ticks.indices.contains(2) ? ticks[2] : nil].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") + " "
            values["journey.recap"] = recap
        } else {
            var recap = ""
            if partsWritten < 2 {
                recap += "So \(m.hero) set out with \(f?.giftName ?? "the gadget") from \(m.ally), and along the way, \(m.decoy), \(m.decoyRole), joined \(m.hero). "
            }
            if let peril = f?.peril, !peril.isEmpty { recap += peril + " " }
            recap += "At last the way led to \(place(2)), where \(m.culprit), \(m.culpritRole), had charge of \(f?.object ?? m.item). "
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
