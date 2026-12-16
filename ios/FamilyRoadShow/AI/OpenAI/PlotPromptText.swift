import Foundation

// The shared wording for the three-jobs-for-suggestions prompts and the "bridge" paragraph, used by every story that is
// written with a flow (the Mystery flows and the genre flows; see `MysteryFlowPromptText`, which builds the rest of
// their prompts). The old plot angle and twist plan that once lived here was removed on Dec 4, 2026, once every genre
// had its own flows; see `other/genre-flows-design-v1.md`.

enum PlotPromptText {
    // MARK: The bridge

    static let bridgeParagraph = [
        "When the reader's idea changes the story's direction, write the bridge:",
        "show why the hero would do or face this now, in terms of what has already happened,",
        "and say what becomes of the threads it leaves behind rather than dropping them.",
        "Every new event has a cause on the page, and every cause that has been set up has an effect."
    ].joined(separator: " ")

    // MARK: Block A4: the "suggestions" field description

    /// Replaces today's "suggestions" paragraph in the instructions for a story written with a flow.
    static let suggestionsField = [
        "\"suggestions\" holds exactly 3 concrete ideas for what could happen next, each phrased the way a reader would phrase their own idea,",
        "in under 25 words, grounded in this story's hero, setting and everything written so far,",
        "and never repeating a suggestion already offered earlier in this conversation.",
        "The three have different jobs, and a reader must be able to say how the story would differ under each one:\n",
        "(1) Stay the course: the natural next step of the story as it stands.\n",
        "(2) The turn: something unexpected happens that changes the situation or what the hero believes",
        "(a reveal, a betrayal, a reversal, an arrival, or a sudden rise in what is at stake). Describe what the hero sees or loses, not the secret behind it.\n",
        "(3) A new direction: the hero, or someone near them, takes a step that moves the story onto a different path",
        "(a different goal, ally, enemy, place or method): something they do, find, reach or face, such as going somewhere, taking a risk, changing the plan or confronting someone. It is never a favor asked of someone, and it does not begin with \"Ask\".\n",
        "All three must grow from something already in the story (a person, object, place, promise, fear, goal or open question that has appeared),",
        "so that a reader who asks \"why would that happen?\" can point to the page.",
        "A turn should be a surprise that, looking back, was explainable by what was already shown.",
        "A new direction needs a reason the hero has now, from their motivation, their flaw or a pressure already on them.",
        "None may drop an open thread without a stated reason, and none may be solved by coincidence or by a character who has not appeared.",
        "All three must be possible given what has been established, and none may be a smaller version of another.",
        "Each should make clear what is at stake or changes for the hero inside the idea itself (who is in danger, what could be lost or gained), not only what the hero does, and never by ending with a tacked-on clause that begins \"risking\", \"spending\", \"knowing\", \"gambling\" or \"even if\", or with a participle clause after a comma (\", giving up\", \", letting\", \", leaving\"). Say the stake as a plain fact inside the sentence instead (for example \"before the buyer arrives\" or \"while Earl is still watched\").",
        "Vary the shape of the three: let one end on what the hero does, one on what the hero sees or finds, one on what changes. Vary how the three begin: never start two with the same word (a name or a pronoun such as \"He\" or \"She\" counts as a word), and never start one with \"Instead\" or \"Rather than\" (say what the hero does, not what they skip).",
        "E.g. \"He confronts the railroad surveyor in front of the whole town, with the only copy of the survey in his hand\", \"She finds the missing foreman's cap in the unfinished tunnel, still warm\", or \"The twins swap coats at the gate, and only one of them knows why\", not the generic \"Something unexpected happens.\""
    ].joined(separator: " ").replacingOccurrences(of: "\n ", with: "\n")

    // MARK: The per-call suggestions item

    /// The developer item sent with every part-writing call. `phaseName` and `phaseGuidance` are nil for a story with no
    /// story flow. The caller only uses this when the fragment after next is not the ending (n < cap).
    static func suggestionsItem(
        fragmentAfterNext n: Int,
        cap: Int,
        phaseName: String?,
        phaseGuidance: String?
    ) -> String {
        let remaining = max(1, cap - n)
        let partsFollowing = "\(remaining) part\(remaining == 1 ? "" : "s")"
        var text: String
        if let phaseName, let phaseGuidance {
            text = "The fragment after next (fragment \(n) of \(cap)) falls in this flow's \"\(phaseName)\" phase, whose purpose is to \(purpose(from: phaseGuidance)). "
            text += "Write the three suggestions as the three jobs in your instructions. "
            text += "The \"stay the course\" suggestion should serve this phase directly; \"the turn\" and \"a new direction\" may bend it, "
            text += "as long as the story can still reach a satisfying ending in the \(partsFollowing) that follow. "
            text += "The story's opening situation and its stakes are already in play, so read the phase's purpose in that light."
        } else {
            text = "The fragment after next is fragment \(n) of \(cap). "
            text += "Write the three suggestions as the three jobs in your instructions; they may bend the story, "
            text += "as long as the story can still reach a satisfying ending in the \(partsFollowing) that follow."
        }
        text += " " + scopeLine(fragmentAfterNext: n, cap: cap)
        return text
    }

    /// The phase's own guidance recast as a purpose: first letter lower-cased, final full stop removed.
    private static func purpose(from guidance: String) -> String {
        var result = guidance.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasSuffix(".") { result.removeLast() }
        guard let first = result.first else { return result }
        return first.lowercased() + result.dropFirst()
    }

    /// Early, middle or late, by where the fragment after next sits in the story.
    private static func scopeLine(fragmentAfterNext n: Int, cap: Int) -> String {
        let earlyLimit = Int((Double(cap) / 3.0).rounded())
        let middleLimit = Int((Double(cap) * 2.0 / 3.0).rounded())
        if n <= earlyLimit {
            return "This is early in the story, so a new direction may change what the story is about: a different goal, a different ally or enemy, a different place."
        }
        if n <= middleLimit {
            return "This is the middle of the story, so a new direction may change how the hero pursues the goal, or who they pursue it with, but should not open an unrelated subplot."
        }
        return "This is late in the story, so a new direction may change how the story will be resolved, such as what the hero gives up or whose side they take, but not what the story is about."
    }

    // MARK: The ending item

    /// The per-call item when the fragment after next is the ending: the reader sees the separate ending ideas then, so
    /// these suggestions are never shown.
    static let endingSuggestionsItem = "The fragment after next ends the story, and the reader will be shown separate ideas for the ending, so keep the three suggestions brief."

    // MARK: Block E: the ending ideas

    /// Replaces the "Each suggestion should read the way a reader would phrase their own idea ..." paragraph of both
    /// ending-ideas prompts for a story written with a flow.
    /// Added to the ending-ideas paragraph for a Romance story (Dec 6, 2026): every ending idea has the two together.
    static let romanceEndingIdeasNote = "This is a Romance: every idea must end with the two main characters together and happy, and can show how they choose each other."

    static let endingIdeasParagraph = [
        "The three have different jobs:",
        "(1) The ending the story has been heading for: it resolves the central problem the way the story has set up.",
        "(2) An ending with a final turn or a cost: it resolves the central problem, but something the reader did not expect,",
        "or something the hero must give up, changes what the ending means.",
        "(3) A different resolution: the central problem is resolved in a different way,",
        "because the hero or someone near them makes a different choice from the one the story has been leading toward.",
        "Each must grow from something already in the story (a person, object, place, promise, fear, goal or open question),",
        "must not leave an open thread without a stated reason, and must not rely on coincidence or on a character who has not appeared.",
        "Each should read the way a reader would phrase their own idea for how the story wraps up",
        "(e.g. \"The hero finally makes peace with their rival\", \"The hero hands the prize to the person who needed it most\", or \"The hero walks away and the place carries on without them\"), in under 30 words,",
        "and when the story has a main opponent, every idea must also say what becomes of them (for example caught and charged, removed from power, driven out, or won over),",
        "and no two suggestions may resolve the story the same way."
    ].joined(separator: " ")

    // MARK: Shuffling

    /// The three suggestions are written as three different jobs; the reader sees them in a random order with no labels.
    static func shuffled(_ suggestions: [String]) -> [String] {
        suggestions.shuffled()
    }
}
