import Foundation

// MARK: - Romance's part of the common-sense checks (Mode 2)
//
// `TemplateSanity` and `TemplateAudit` are general; this file tells them which facts matter in a
// Romance: what the code must have written in each part (the spark, the incident, both cues, the
// truth and what each cue really was ...), and the check of a new case (names, places, a complete
// mix-up with no template syntax left in it). Mystery's counterpart is `MysterySanity`.

enum RomanceSanity {
    /// The facts the general checks use for this story.
    static func rules(for m: MysteryCase, setting: String = "") -> TemplateFactRules {
        var rules = TemplateFactRules(hero: m.hero)
        rules.gendered = m.genders ?? [:]
        let thread = m.romance

        // What the code writes in each part.
        rules.required.append(TemplateFactRules.Required(text: m.ally, part: 1, label: "the love interest"))
        if let thread {
            rules.required.append(TemplateFactRules.Required(text: thread.spark, part: 1, label: "the spark"))
            rules.required.append(TemplateFactRules.Required(text: thread.plan, part: 1, label: "the hero's plan"))
            rules.required.append(TemplateFactRules.Required(text: thread.incident, part: 2, label: "the incident"))
            rules.required.append(TemplateFactRules.Required(text: thread.belief, part: 2, label: "the hero's false belief"))
            for (index, cue) in thread.cues.enumerated() where !cue.isEmpty {
                rules.required.append(TemplateFactRules.Required(text: cue, part: 3, label: "cue \(index + 1)"))
            }
            for (index, misread) in thread.misreads.enumerated() where !misread.isEmpty {
                rules.required.append(TemplateFactRules.Required(text: misread, part: 3, label: "what the hero takes cue \(index + 1) to mean"))
            }
            rules.required.append(TemplateFactRules.Required(text: thread.truth, part: 4, label: "the truth"))
            if let proof = thread.proof, !proof.isEmpty {
                rules.required.append(TemplateFactRules.Required(text: proof, part: 4, label: "the proof that shows the truth"))
            }
            for (index, real) in thread.reals.enumerated() where !real.isEmpty {
                rules.required.append(TemplateFactRules.Required(text: real, part: 4, label: "what cue \(index + 1) really was"))
            }
        }
        rules.required.append(TemplateFactRules.Required(text: m.decoy, part: 3, label: "the friend"))
        if let character = m.character {
            let parts: [(key: String, part: Int, label: String)] = [("hero", 1, "the hero's trait"), ("partner", 1, "the love interest's trait"), ("friend", 3, "the friend's trait")]
            for item in parts {
                if let trait = character.traits[item.key], !trait.isEmpty {
                    rules.required.append(TemplateFactRules.Required(text: trait, part: item.part, label: item.label))
                }
                if let extra = character.extras?[item.key], !extra.isEmpty {
                    rules.required.append(TemplateFactRules.Required(text: extra, part: item.part, label: "\(item.key)'s background line"))
                }
            }
            if !character.habit.isEmpty {
                rules.required.append(TemplateFactRules.Required(text: character.habit, part: 3, label: "the hero's habit"))
            }
            if !character.callback.isEmpty {
                rules.required.append(TemplateFactRules.Required(text: character.callback, part: 5, label: "the habit coming back changed"))
            }
        }

        // Phrases that are meant to come back (the repetition checks skip them).
        rules.recurring = [setting] + m.places + [m.item]
        if let thread { rules.recurring += [thread.belief, thread.truth] }

        // What the audit counts.
        rules.tracked.append(TemplateFactRules.Tracked(text: m.item, label: "item"))
        for place in m.places { rules.tracked.append(TemplateFactRules.Tracked(text: place, label: place)) }
        rules.tracked.append(TemplateFactRules.Tracked(text: m.ally, label: "love interest"))
        rules.tracked.append(TemplateFactRules.Tracked(text: m.decoy, label: "friend"))
        rules.tracked.append(TemplateFactRules.Tracked(text: m.culprit, label: "third person"))
        return rules
    }

    /// Problems in a new Romance (empty or shared names, repeated places, a mix-up that is not
    /// complete, left-over braces ...). An empty list means the story is sound.
    static func caseProblems(_ m: MysteryCase) -> [String] {
        var problems: [String] = []
        let names: [(String, String)] = [("hero", m.hero), ("love interest", m.ally), ("friend", m.decoy), ("third person", m.culprit)]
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
        if !(article.hasPrefix("the ") || article.hasPrefix("a ") || article.hasPrefix("an ")) { problems.append("the item has no article (\(m.item))") }

        guard let thread = m.romance else {
            problems.append("the story has no mix-up")
            return problems
        }
        let single: [(String, String)] = [
            ("title", thread.title), ("plan", thread.plan), ("want", thread.want), ("spark", thread.spark),
            ("incident", thread.incident), ("belief", thread.belief), ("truth", thread.truth)
        ]
        if (thread.proof ?? "").trimmingCharacters(in: .whitespaces).isEmpty { problems.append("the mix-up's proof is empty") }
        let lists: [(String, [String])] = [("cue", thread.cues), ("misread", thread.misreads), ("real", thread.reals)]
        var everything: [String] = []
        for (label, value) in single {
            if value.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("the mix-up's \(label) is empty") }
            everything.append(value)
        }
        everything.append(thread.proof ?? "")
        for (label, values) in lists {
            if values.count != 2 || values.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                problems.append("the mix-up needs two non-empty \(label)s")
            }
            everything += values
        }
        if everything.contains(where: { $0.contains("{") || $0.contains("}") || $0.contains("[") || $0.contains(" => ") }) {
            problems.append("a mix-up value still has template syntax in it")
        }
        for text in everything where text.filter({ $0 == "\"" }).count % 2 != 0 {
            problems.append("a mix-up value has an odd number of quotation marks")
            break
        }
        if !thread.belief.lowercased().hasPrefix("that ") { problems.append("the false belief does not start with \"that\"") }
        for (index, misread) in thread.misreads.enumerated() where !misread.lowercased().hasPrefix("that ") {
            problems.append("misread \(index + 1) does not start with \"that\"")
        }
        if thread.cues.count == 2, thread.cues[0].lowercased() == thread.cues[1].lowercased() { problems.append("the two cues are the same") }
        if !thread.incident.contains(m.ally) { problems.append("the incident does not name the love interest") }
        if !thread.truth.contains(m.culprit) { problems.append("the truth does not name the third person") }
        let characterTexts: [String] = m.character.map { profile in
            Array(profile.traits.values) + Array((profile.extras ?? [:]).values) + [profile.habit, profile.callback]
        } ?? []
        if (characterTexts + (m.palette.map { $0.sounds + $0.sights + $0.smells } ?? [])).contains(where: { $0.contains("{") || $0.contains("}") || $0.contains("[") }) {
            problems.append("a character or setting value still has template syntax in it")
        }
        return problems
    }
}
