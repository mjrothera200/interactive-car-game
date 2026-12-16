import Foundation

// MARK: - What a genre tells the general checks (Mode 2)
//
// The common-sense checks (`TemplateSanity`) and the test-run audit (`TemplateAudit`)
// work for every genre. What differs between genres is only WHICH facts matter:
// the hero's name, facts the story must not name before a certain part, facts the
// code must have written in a certain part, and facts worth counting in the log.
// Each genre builds one of these from its own case (Mystery: `MysterySanity.rules`).

struct TemplateFactRules {
    /// A fact that must not appear in any part up to and including `untilPart`.
    struct Withheld {
        let text: String
        let untilPart: Int
        /// How the log names it ("the person responsible (Cora)").
        let label: String
    }

    /// A fact the code writes, which must appear in part `part`.
    struct Required {
        let text: String
        let part: Int
        let label: String
    }

    /// A fact whose number of mentions is printed in the audit.
    struct Tracked {
        let text: String
        let label: String
    }

    /// The hero's first name (the audit counts it; the check warns when it never appears).
    var hero: String
    /// The known gender ("woman" or "man") of cast members, by name (the hero's is not known).
    /// A he/she/her/his in the narration is expected to be tied to one of these names.
    var gendered: [String: String] = [:]
    var withheld: [Withheld] = []
    var required: [Required] = []
    var tracked: [Tracked] = []
    /// Texts that are MEANT to come back (the setting, the place names, the recap of a clue):
    /// a repeated phrase that lies inside one of them is not reported as a repetition.
    var recurring: [String] = []
}
