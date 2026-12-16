import Foundation

// MARK: - Mystery's part of the common-sense checks (Mode 2)
//
// Everything in `TemplateSanity` and `TemplateAudit` is general. This file holds the
// parts that only make sense for a Mystery: which facts the story must not name yet
// (the person responsible, the second and third place), which facts the code must have
// written in each part (the missing item, the clue recaps, the reason ...), and the
// check of a new case (clues that name the culprit, an alibi, a reason ...).
// Another genre gets its own file like this one.

enum MysterySanity {
    /// Words that make a role unusable in a Mystery (it would give the case away), and the
    /// same thing said to the model in the role prompt.
    static let avoidedRoleWords: Set<String> = [
        "thief", "thieves", "burglar", "robber", "criminal", "culprit", "suspect", "villain", "crook", "outlaw",
        "killer", "murderer", "spy", "smuggler", "bandit", "kidnapper", "pickpocket", "assassin", "traitor",
        // Not for a story for everyone.
        "bartender", "bartenders", "barkeep", "barkeeper", "barmaid", "brewer", "bouncer"
    ]
    static let roleRule = "Do not list thieves or other criminals."

    /// The facts the general checks use for this case.
    static func rules(for m: MysteryCase, setting: String = "") -> TemplateFactRules {
        var rules = TemplateFactRules(hero: m.hero)
        rules.gendered = m.genders ?? [:]

        // Not before part 3: the person responsible and the second and third places.
        rules.withheld.append(TemplateFactRules.Withheld(text: m.culprit, untilPart: 2, label: "the person responsible (\(m.culprit))"))
        for place in m.places.dropFirst() {
            rules.withheld.append(TemplateFactRules.Withheld(text: place, untilPart: 2, label: place))
        }

        // What the code writes in each part.
        rules.required.append(TemplateFactRules.Required(text: m.item, part: 1, label: "the missing item"))
        rules.required.append(TemplateFactRules.Required(text: m.ally, part: 1, label: "the ally"))
        rules.required.append(TemplateFactRules.Required(text: m.decoy, part: 2, label: "the decoy"))
        for part in 3...5 {
            rules.required.append(TemplateFactRules.Required(text: m.culprit, part: part, label: "the person responsible"))
        }
        for (index, proof) in (m.proofs ?? []).enumerated() {
            rules.required.append(TemplateFactRules.Required(text: proof, part: 4, label: "the recap of clue \(index + 1)"))
        }
        for (index, tell) in (m.clueTells ?? []).enumerated() where !tell.isEmpty {
            rules.required.append(TemplateFactRules.Required(text: tell, part: 3, label: "what clue \(index + 1) says about the culprit"))
        }
        rules.required.append(TemplateFactRules.Required(text: m.reason, part: 5, label: "the reason"))
        // The character lines and the motive thread (present only in a story made by this build).
        if let character = m.character {
            let parts: [(key: String, part: Int, label: String)] = [("hero", 1, "the hero's trait"), ("ally", 1, "the ally's trait"), ("decoy", 2, "the decoy's trait"), ("culprit", 3, "the culprit's trait")]
            for item in parts {
                if let trait = character.traits[item.key], !trait.isEmpty {
                    rules.required.append(TemplateFactRules.Required(text: trait, part: item.part, label: item.label))
                }
                if let extra = character.extras?[item.key], !extra.isEmpty {
                    rules.required.append(TemplateFactRules.Required(text: extra, part: item.part, label: "\(item.key)'s background line"))
                }
            }
        }
        if let hint = m.decoyHint, !hint.isEmpty { rules.required.append(TemplateFactRules.Required(text: hint, part: 2, label: "the decoy's false motive")) }
        if let hint = m.reasonHint, !hint.isEmpty { rules.required.append(TemplateFactRules.Required(text: hint, part: 3, label: "the hint at the culprit's motive")) }
        if let detail = m.reasonDetail, !detail.isEmpty { rules.required.append(TemplateFactRules.Required(text: detail, part: 5, label: "the detail that confirms the motive")) }
        if let peace = m.decoyPeace, !peace.isEmpty { rules.required.append(TemplateFactRules.Required(text: peace, part: 5, label: "the line that settles the decoy's quarrel")) }

        // Phrases that are meant to come back (the repetition checks skip them).
        rules.recurring = [setting] + m.places + (m.proofs ?? []) + (m.clueLinks ?? []) + (m.clueTells ?? []) + [m.item]

        // What the audit counts.
        rules.tracked.append(TemplateFactRules.Tracked(text: m.item, label: "item"))
        for place in m.places { rules.tracked.append(TemplateFactRules.Tracked(text: place, label: place)) }
        rules.tracked.append(TemplateFactRules.Tracked(text: m.culprit, label: "culprit"))
        rules.tracked.append(TemplateFactRules.Tracked(text: m.decoy, label: "decoy"))
        rules.tracked.append(TemplateFactRules.Tracked(text: m.ally, label: "ally"))
        return rules
    }

    /// Problems in a new case (empty or shared names, repeated places, clues that give
    /// the culprit away early, left-over braces ...). An empty list means the case is sound.
    static func caseProblems(_ m: MysteryCase) -> [String] {
        var problems: [String] = []
        let names: [(String, String)] = [("hero", m.hero), ("ally", m.ally), ("decoy", m.decoy), ("culprit", m.culprit)]
        for (label, value) in names where value.trimmingCharacters(in: .whitespaces).isEmpty {
            problems.append("the \(label) has no name")
        }
        // A name is letters only: a pool tag such as "(woman)" must never get into the story.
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
        let proofs = m.proofs ?? []
        if m.clues.count != 3 || m.clues.contains(where: { $0.isEmpty }) || Set(m.clues).count < 3 { problems.append("the three clues are not three different clues") }
        if proofs.count != 3 || proofs.contains(where: { $0.isEmpty }) { problems.append("a clue has no recap form") }
        if let links = m.clueLinks, let tells = m.clueTells {
            if links.count != 2 || tells.count != 2 || links.contains(where: { $0.isEmpty }) || tells.contains(where: { $0.isEmpty }) {
                problems.append("a clue does not say what it points to")
            } else if links[0].lowercased() == links[1].lowercased() || tells[0].lowercased() == tells[1].lowercased() {
                problems.append("the first two clues point to the same thing")
            }
        }
        for (index, clue) in m.clues.enumerated() where index < 2 && !m.culprit.isEmpty && clue.lowercased().contains(m.culprit.lowercased()) {
            problems.append("clue \(index + 1) names the person responsible")
        }
        if let hint = m.reasonHint, hint.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("the hint at the motive is empty") }
        if m.reasonHint != nil, (m.reasonDetail ?? "").trimmingCharacters(in: .whitespaces).isEmpty { problems.append("the motive has a hint but no detail") }
        if let character = m.character {
            for key in ["hero", "ally", "decoy", "culprit"] where (character.traits[key] ?? "").isEmpty { problems.append("the \(key) has no trait") }
            if Set(character.traits.values).count < character.traits.count { problems.append("two people have the same trait") }
        }
        if m.alibi.isEmpty { problems.append("the alibi is empty") }
        if m.reason.isEmpty { problems.append("the reason is empty") }

        let characterTexts: [String] = m.character.map { profile in
            Array(profile.traits.values) + Array((profile.extras ?? [:]).values) + [profile.habit, profile.callback]
        } ?? []
        let paletteTexts: [String] = m.palette.map { palette in palette.sounds + palette.sights + palette.smells } ?? []
        let extras: [String] = [m.reasonHint, m.reasonDetail, m.decoyHint, m.decoyPeace].compactMap { $0 } + characterTexts + paletteTexts
        let everything = [m.item, m.alibi, m.reason, m.allyRole, m.decoyRole, m.culpritRole] + m.places + m.clues + proofs + (m.clueLinks ?? []) + (m.clueTells ?? []) + extras
        if everything.contains(where: { $0.contains("{") || $0.contains("}") || $0.contains("[") }) { problems.append("a case value still has template syntax in it") }

        let article = m.item.lowercased()
        if !(article.hasPrefix("the ") || article.hasPrefix("a ") || article.hasPrefix("an ")) { problems.append("the missing item has no article (\(m.item))") }
        let dangling: Set<String> = ["against", "of", "in", "on", "at", "by", "with", "from", "to", "into", "and", "or", "the", "a", "an", "for", "near", "over", "under", "through", "behind", "beyond", "toward", "towards", "as", "than", "that", "which", "while", "where", "but"]
        for place in m.places {
            if let end = place.lowercased().split(separator: " ").last.map(String.init), dangling.contains(end) {
                problems.append("a place ends in a small word, so it is a cut-off or a sentence (\(place))")
            }
        }
        let placeWords = Set(m.places.flatMap { $0.lowercased().split(separator: " ").map(String.init) })
        if let itemEnd = m.item.lowercased().split(separator: " ").last.map(String.init), placeWords.contains(itemEnd) {
            problems.append("the missing item (\(m.item)) is named like a place")
        }
        return problems
    }
}
