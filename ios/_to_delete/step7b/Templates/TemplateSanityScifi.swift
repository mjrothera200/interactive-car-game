import Foundation

// MARK: - Science Fiction's part of the common-sense checks (Mode 2)
//
// `TemplateSanity` and `TemplateAudit` are general; this file tells them which facts matter in a
// Science Fiction: what the code must have written in each part (the crisis, the orders, the gadget, the
// trial, the warning, the act that causes the setback, the condition, the release, the pass, the finale,
// the lesson ...), and the check of a new mission (names, places, a complete mission and flaw with no
// template syntax left in them). Mystery's counterpart is `MysterySanity`, Romance's is `RomanceSanity`.

enum ScifiSanity {
    /// The facts the general checks use for this story.
    static func rules(for m: MysteryCase, setting: String = "") -> TemplateFactRules {
        var rules = TemplateFactRules(hero: m.hero)
        rules.gendered = m.genders ?? [:]
        let journey = m.scifi

        func require(_ text: String?, _ part: Int, _ label: String) {
            guard let text, !text.isEmpty else { return }
            rules.required.append(TemplateFactRules.Required(text: text, part: part, label: label))
        }
        require(m.ally, 1, "the mentor")
        require(journey?.stake, 1, "the crisis")
        require(journey?.consequence, 1, "what happens if the mission fails")
        require(journey?.call, 1, "the mentor's orders")
        require(journey?.gift, 2, "the gadget scene")
        require(journey?.trial, 2, "the first trial")
        require(journey?.ticks?.first, 2, "the clock, ticking")
        require(m.decoy, 2, "the companion")
        require(journey?.peril, 3, "the danger on the way")
        if let ticks = journey?.ticks, ticks.count >= 4 {
            require(ticks[1], 3, "the clock, running down")
            require(ticks[2], 4, "the clock, at its worst")
            require(ticks[3], 5, "the arrival just in time")
        }
        if let presses = journey?.presses, presses.count >= 4 {
            for (i, text) in presses.enumerated() { require(text, i + 2, "the stakes, said again") }
        }
        require(m.culprit, 3, "the keeper")
        require(journey?.warning, 3, "the companion's warning")
        require(journey?.act, 4, "what the hero does wrong")
        require(journey?.setback, 4, "the setback")
        require(journey?.condition, 4, "the keeper's condition")
        require(journey?.release, 5, "the keeper lets the part go")
        require(journey?.pass, 5, "what the hero does instead")
        require(journey?.finale, 5, "the finale")
        // The lesson is no longer a sentence of its own (the hero's spoken confession replaced it), so it is not required here.
        require(journey?.reward, 5, "the reward")
        // What a genre adds: the Adventure's sidekick joke, the Horror's back story and second disappearance.
        for (label, part, key) in [("the sidekick's first joke", 2, "quirk1"), ("the sidekick's second joke", 3, "quirk2"), ("the sidekick's third joke", 4, "quirk3"),
                                    ("the joke paying off", 5, "payoff"), ("the back story", 3, "backstory"), ("the second friend vanishing", 3, "vanish2")] {
            require(journey?.extra?[key], part, label)
        }
        if let character = m.character {
            let parts: [(key: String, part: Int, label: String)] = [
                ("hero", 1, "the hero's flaw"), ("mentor", 1, "the mentor's trait"), ("companion", 2, "the companion's trait"), ("guardian", 3, "the keeper's trait")
            ]
            for item in parts {
                require(character.traits[item.key], item.part, item.label)
                require(character.extras?[item.key], item.part, "\(item.key)'s background line")
            }
            require(character.habit, 3, "the hero's habit")
            require(character.callback, 5, "the habit coming back changed")
        }

        // Phrases that are meant to come back (the repetition checks skip them).
        rules.recurring = [setting] + m.places + [m.item]
        if let journey { rules.recurring += [journey.giftName, journey.object] }

        // What the audit counts.
        rules.tracked.append(TemplateFactRules.Tracked(text: m.item, label: "part"))
        if let gift = journey?.giftName, !gift.isEmpty { rules.tracked.append(TemplateFactRules.Tracked(text: gift, label: "gadget")) }
        for place in m.places { rules.tracked.append(TemplateFactRules.Tracked(text: place, label: place)) }
        rules.tracked.append(TemplateFactRules.Tracked(text: m.ally, label: "mentor"))
        rules.tracked.append(TemplateFactRules.Tracked(text: m.decoy, label: "companion"))
        rules.tracked.append(TemplateFactRules.Tracked(text: m.culprit, label: "keeper"))
        return rules
    }

    /// Problems in a new Science Fiction (empty or shared names, repeated places, an incomplete mission or flaw,
    /// left-over braces ...). An empty list means the story is sound.
    static func caseProblems(_ m: MysteryCase) -> [String] {
        var problems: [String] = []
        let names: [(String, String)] = [("hero", m.hero), ("mentor", m.ally), ("companion", m.decoy), ("guardian", m.culprit)]
        for (label, value) in names where value.trimmingCharacters(in: .whitespaces).isEmpty {
            problems.append("the \(label) has no name")
        }
        for (label, value) in names where !value.isEmpty && value.range(of: #"^[A-Za-z][A-Za-z'\-]*$"#, options: .regularExpression) == nil {
            problems.append("the \(label)'s name has odd characters (\(value))")
        }
        if Set(names.map { $0.1.lowercased() }).count < names.count { problems.append("two characters share a name") }

        let roles = [m.allyRole, m.decoyRole, m.culpritRole]
        if roles.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) { problems.append("a role is empty") }
        let roleEnds = roles.map { $0.lowercased().split(separator: " ").last.map(String.init) ?? "" }
        if Set(roleEnds).count < roles.count { problems.append("two characters have the same role (\(roles.joined(separator: " / ")))") }

        if m.places.count != 3 || Set(m.places.map { $0.lowercased() }).count != 3 || m.places.contains(where: { $0.isEmpty }) {
            problems.append("the three places are not three different places (\(m.places.joined(separator: " / ")))")
        }
        let article = m.item.lowercased()
        if !(article.hasPrefix("the ") || article.hasPrefix("a ") || article.hasPrefix("an ")) { problems.append("the part has no article (\(m.item))") }
        // The part's last word is the one the model may not use, so no place may end with it.
        let objectNoun = m.item.lowercased().split(separator: " ").last.map(String.init) ?? ""
        if m.places.contains(where: { $0.lowercased().split(separator: " ").last.map(String.init) == objectNoun }) {
            problems.append("the part is named like a place (\(m.item))")
        }

        guard let journey = m.scifi else {
            problems.append("the story has no mission")
            return problems
        }
        let single: [(String, String)] = [
            ("title", journey.title), ("object", journey.object), ("gift", journey.giftName), ("stake", journey.stake), ("call", journey.call),
            ("consequence", journey.consequence ?? ""), ("peril", journey.peril ?? ""),
            ("tick 1", journey.ticks?.first ?? ""), ("tick 2", (journey.ticks ?? []).dropFirst().first ?? ""),
            ("tick 3", (journey.ticks ?? []).dropFirst(2).first ?? ""), ("tick 4", (journey.ticks ?? []).dropFirst(3).first ?? ""),
            ("gadget scene", journey.gift), ("trial", journey.trial), ("setback", journey.setback), ("release", journey.release), ("finale", journey.finale), ("reward", journey.reward),
            ("warning", journey.warning), ("condition", journey.condition), ("act", journey.act), ("pass", journey.pass), ("lesson", journey.lesson)
        ]
        var everything: [String] = []
        for (label, value) in single {
            if value.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("the mission's \(label) is empty") }
            everything.append(value)
        }
        for (key, value) in (journey.extra ?? [:]).sorted(by: { $0.key < $1.key }) {
            if value.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("the mission's \(key) is empty") }
            everything.append(value)
        }
        if everything.contains(where: { $0.contains("{") || $0.contains("}") || $0.contains("[") || $0.contains(" => ") }) {
            problems.append("a mission value still has template syntax in it")
        }
        for text in everything where text.filter({ $0 == "\"" }).count % 2 != 0 {
            problems.append("a mission value has an odd number of quotation marks")
            break
        }
        if (journey.ticks ?? []).count != 4 { problems.append("the mission does not have four ticks of the clock") }
        if let presses = journey.presses, presses.count != 4 || presses.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            problems.append("the mission does not have four lines that say the stakes again")
        }
        if !journey.act.contains(m.hero) { problems.append("the hero's act does not name the hero") }
        if !journey.pass.contains(m.hero) { problems.append("the hero's pass does not name the hero") }
        if !journey.trial.contains(m.decoy) { problems.append("the trial does not name the companion") }
        if !journey.call.lowercased().contains(m.culprit.lowercased()) { problems.append("the orders do not name the keeper") }
        if !journey.condition.contains(m.culprit) { problems.append("the condition does not name the keeper") }
        let characterTexts: [String] = m.character.map { profile in
            Array(profile.traits.values) + Array((profile.extras ?? [:]).values) + [profile.habit, profile.callback]
        } ?? []
        if (characterTexts + (m.palette.map { $0.sounds + $0.sights + $0.smells } ?? [])).contains(where: { $0.contains("{") || $0.contains("}") || $0.contains("[") }) {
            problems.append("a character or setting value still has template syntax in it")
        }
        return problems
    }
}
