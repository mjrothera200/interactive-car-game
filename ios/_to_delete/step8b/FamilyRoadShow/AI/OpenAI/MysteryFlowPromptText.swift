import Foundation

// The wording of the Mystery flow prompts that is not part of the flows themselves (those are in MysteryFlows.swift): what
// the system prompt says about clarity, the problem, the people and the answer, and the short note added to each part.
// Kept in one place so it can be read and tuned without touching the story service.
//
// Used ONLY for a story that has a saved `StoryFlowPlan` (`StoryRichSetupDetails.flowPlan`): a Short or Long story set up
// with one of the Mystery flows or (with `isMystery` false) one of the genre flows of GenreFlowLibrary.swift. A genre-flow story
// is written with the same clarity-first rules but with no opening situation or reveal kind, and a general "payoff" paragraph
// in place of the Mystery "answer". Every other story gets exactly the prompts it had before.
//
// One rule, one home:
//   - How to write (clear, plain, who is who): the craft bullets and the "Clarity" paragraph below, once, in the system prompt.
//   - The central problem and the stakes: the "problem" paragraph below, once; each part's note carries one short reminder.
//   - What each phase must do: the phase's own instruction (MysteryFlows.swift), sent only for the part being written.
//   - The answer (opening situation, reveal kind, fairness): the "answer" paragraph below, once.

enum MysteryFlowPromptText {
    // MARK: Premise lines

    /// Lines for the story premise, placed after the literary-theme line.
    static func premiseLines(for plan: StoryFlowPlan, flow: StoryFlowKind, subgenre: String?) -> [String] {
        // A genre-flow story with a central trouble (GenreSeeds.swift) states it, and has no reveal kind.
        if plan.hasGenreSeed {
            return [
                "- Central trouble: \(plan.seedText) This decides what the story is about: make it the connected problem stated in the first two parts, and invent the names, places and details to suit the hero and the setting. If the hero, setting or goal given here clash with it, keep them and adapt the trouble to fit. The story flow decides what happens in each part."
            ]
        }
        // A genre-flow story with no seed has no opening situation or reveal kind to state.
        guard plan.hasOpening else { return [] }
        var lines = [
            "- Opening situation: \(plan.seedText)",
            "- Reveal kind: \(plan.revealName). \(plan.revealText)"
        ]
        if let flavor = MysteryFlowLibrary.flavorNote(for: subgenre) {
            lines.append("- Kind of mystery: \(flavor)")
        }
        if let note = lightFitNote(flow: flow, subgenre: subgenre) {
            lines.append("- Note: \(note)")
        }
        return lines
    }

    private static func lightFitNote(flow: StoryFlowKind, subgenre: String?) -> String? {
        guard MysteryFlowLibrary.fit(flow, subgenre: subgenre) == .light else { return nil }
        return MysteryFlowLibrary.lightFitNote(for: flow)
    }

    // MARK: The story flow overview (replaces the general one for a Mystery flow)

    /// What the flow is, and what each phase is for, with the parts each spans. Told once, in the system prompt.
    static func overview(for flow: StoryFlowKind, fragmentCap: Int) -> String {
        let ranges = flow.phaseRanges(fragmentCap: fragmentCap)
        let phaseLines = ranges.map { entry -> String in
            let span = entry.range.lowerBound == entry.range.upperBound
                ? "part \(entry.range.lowerBound)"
                : "parts \(entry.range.lowerBound) to \(entry.range.upperBound)"
            return "- \(entry.phase.name) (\(span)): \(entry.phase.guidance)"
        }.joined(separator: "\n")
        let isMystery = flow.isMysteryFlow
        let description = isMystery ? flow.mysteryDescription : (GenreFlowLibrary.definition(for: flow)?.description ?? "")
        let closing = isMystery
            ? "A message may name which phase the part you are about to write falls in and what that phase must accomplish. When present, write the part and the \"stay the course\" suggestion to that phase, without ever naming the phase, the flow, the opening situation or the reveal kind; when absent, write and suggest normally."
            : "A message may name which phase the part you are about to write falls in and what that phase must accomplish. When present, write the part and the \"stay the course\" suggestion to that phase, without ever naming the phase or the flow; when absent, write and suggest normally."
        return [
            "This story follows the \"\(flow.displayName)\" story flow. \(description)",
            "It moves through these phases across its \(fragmentCap) parts:",
            phaseLines,
            closing
        ].joined(separator: "\n")
    }

    // MARK: The craft bullets a Mystery-flow story uses in place of the general ones

    /// Replaces "Show, don't tell ...".
    static let clearWritingBullet =
        "- Be clear and explicit before anything else: this story must be easy to follow by ear. Say plainly what is happening, who is doing it, what each person wants and what it means for the hero, and say what a character feels when it matters to the plot. Add a concrete detail only when it helps the reader follow the scene or see what is at stake, and keep it to one or two details a scene. Keep the prose style in the premise, but never at the cost of clarity."

    /// Replaces "Let dialogue carry subtext ...".
    static let plainDialogueBullet =
        "- Let characters say plainly what they know, want and have done when it matters to the plot. A character may lie or dodge, but then the narration says so (the narration might say plainly that a character dodged a question or hid the truth)."

    /// Replaces "Introduce a new character with one vivid, specific detail ...".
    static let characterIntroBullet =
        "- The first time a person appears, name them and say in plain words, in the same or the next sentence, who they are to the hero and why they matter to the problem (for example: \"Ruth Bell, the harbour clerk who kept the keys\", \"Doyle, a rival who owed the hero a favour\", \"Ines, a stranger who knew the old road\", or \"Old Marsh, the hero's first teacher\"). Introduce at most three new people in one part, and keep the cast small: the hero, the four or five people who could be responsible, and no more than two others in the whole story. When a person comes back after several parts, remind the reader in a few words who they are. Give a person a vivid detail only if it matters to the story later."

    /// Replaces "Write 1 to 3 short paragraphs per response."
    static let lengthLine =
        "Write 2 to 4 short paragraphs per response; the opening part and the part that reveals the answer may use up to 5."

    /// The same, for a genre-flow story, which has no reveal of an answer.
    static let genreLengthLine =
        "Write 2 to 4 short paragraphs per response; the opening part and the part with the turn may use up to 5."

    /// Replaces "Introduce a new character with one vivid, specific detail ..." in a genre-flow story.
    static let genreCharacterIntroBullet =
        "- The first time a person appears, name them and say in plain words, in the same or the next sentence, who they are to the hero and why they matter to the problem (for example: \"Ruth Bell, the harbour clerk who kept the keys\", \"Doyle, a rival who owed the hero a favour\", \"Ines, a stranger who knew the old road\", or \"Old Marsh, the hero's first teacher\"). Introduce at most three new people in one part, and keep the cast small: the hero, the four or five people who matter most to the problem, and only a few others in the whole story. When a person comes back after several parts, remind the reader in a few words who they are. Give a person a vivid detail only if it matters to the story later."

    // MARK: Block A: the instructions (system prompt)

    /// The clarity, problem and answer paragraphs, the bridge, then the Children's and Romance lines when they apply.
    static func instructionBlock(isChildrens: Bool, isRomance: Bool, isMystery: Bool = true, lightEndingCategory: StoryGenreCategory? = nil, flow: StoryFlowKind? = nil) -> String {
        var paragraphs = isMystery
            ? [clarityParagraph, problemParagraph, oppositionParagraph, answerParagraph, freshClueParagraph, PlotPromptText.bridgeParagraph]
            : [clarityParagraph, genreProblemParagraph, oppositionParagraph, payoffParagraph, genreFreshClueParagraph, PlotPromptText.bridgeParagraph]
        // The adventure-type genres get an explicit antagonist: someone or something alive, not a hill, a flood or a rule.
        if antagonistApplies(flow: flow, category: lightEndingCategory, isChildrens: isChildrens, isMystery: isMystery),
           let category = lightEndingCategory, let antagonist = antagonistLine(for: category),
           let at = paragraphs.firstIndex(of: oppositionParagraph) {
            paragraphs.insert(antagonist, at: at + 1)
        }
        if isChildrens { paragraphs.append(isMystery ? childrensLine : genreChildrensLine) }
        if isRomance { paragraphs.append(romanceLine) }
        if let category = lightEndingCategory, let line = lightEndingLine(for: category) { paragraphs.append(line) }
        // A Children's story gets a small scare; any other genre that has a peril line gets real danger.
        if isChildrens {
            paragraphs.append(childrensPerilLine)
        } else if let category = lightEndingCategory, let line = perilLine(for: category) {
            paragraphs.append(line)
        }
        return paragraphs.joined(separator: "\n\n")
    }

    /// Whoever or whatever stands in the way acts in every part and does not simply give in when asked. Found necessary in
    /// the Dec 5, 2026 Fantasy run, where the villain agreed to everything the hero asked.
    private static let oppositionParagraph = [
        "The opposition. Whoever or whatever stands in the way (a villain, a rival, a creature, a misunderstanding, a suspect who lies, a rule) acts in every part: it moves, blocks, hides or pushes back.",
        "It gives nothing because it is asked. Whatever the hero gets from it costs something, and when it finally gives way, it is the hero's own choice, at a real cost, that moves it.",
        "It pushes back in a different way each part, never the same move two parts running, and the obstacle in each part differs in kind from the one before.",
        "What it wants stays the same until the turn; if the turn changes what it wants, the story shows why.",
        "If the threat or the strange thing works by a rule (what it takes, how it takes it, what it cannot do), state the rule plainly once, early, and keep it the same afterward unless the story shows why it changed."
    ].joined(separator: " ")

    private static let clarityParagraph = [
        "Clarity comes first. A reader listening in a car must be able to follow every part without working anything out.",
        "In each part, say what happens, who does it and why it matters, in plain sentences, and use a name instead of \"he\", \"she\" or \"they\" whenever more than one person could be meant.",
        "State what people did, what they want and what has changed. Clues may be quiet, but facts are never left to be guessed.",
        "Mention nothing odd (an object, a gesture, a habit, a sum of money) that will not matter later.",
        "Characters can only do what their age, health and situation allow, and who was where, and when, must hold together.",
        "Settle the days and times of the main events in the first two parts (who left when, what happened before or after) and keep them.",
        "When the trouble is something strange, say in the first two sentences what it is and what has changed from the ordinary, and the first time a place or thing is named, say what it is (for example: \"the Copper Gate, the only way into the old town\"); never use a name as if the reader already knew it."
    ].joined(separator: " ")

    private static let problemParagraph = [
        "The problem. In the first two parts, state the central problem as one connected line a reader could repeat to a friend:",
        "what is wrong or missing, why that matters to a named person, and by when",
        "(for example: \"Mara must learn who poisoned the prize orchard before the judges arrive on Friday, because the old gardener will be blamed\", or \"Jonas must find out who has been opening the museum at night before the board meets on Monday, or the museum will close\").",
        "Add no second problem in the opening; any other trouble comes later and is tied to the first.",
        "Then keep it in view: each part moves the hero toward the goal, raises the cost of failing or shows a price being paid,",
        "and when the stakes change, say so plainly.",
        "If the premise gives no flaw for the hero, choose one ordinary flaw that bears on this problem and state it plainly in the first two parts; show it at most three times in the whole story: named in the first two parts, costing the hero once in the middle, and overcome or lived with at the end, and do not repeat the same beat of it in between.",
        "Do not let the second half become a hunt for an object."
    ].joined(separator: " ")

    private static let answerParagraph = [
        "The answer. The premise gives an opening situation and a reveal kind.",
        "Open on the situation; where it names a person, place or object that does not fit the hero, setting or timeframe, translate it into one that does, and use no technology that does not fit the timeframe. Where the opening situation names a time, such as the day before, work out the full timeline now and keep it.",
        "Build toward an answer of the given kind that is fair to the reader: it is worked out in the first phase, its clues are on the page before the reveal, and it is never given early.",
        "If the reader's choices change the story, re-fit the answer to what is on the page.",
        "Never explain it as a dream, a simulation, amnesia or coincidence, and do not make the central clue a paper record such as a receipt, ledger, letter, map or log."
    ].joined(separator: " ")

    /// The problem paragraph for a genre-flow story: the same rule as the Mystery one, worded for any kind of story.
    private static let genreProblemParagraph = [
        "The problem. In the first two parts, state what the story is about as one connected line a reader could repeat to a friend:",
        "what the hero wants or must face, what stands in the way, why that matters to a named person, and by when if there is a deadline",
        "(for example: \"Kell must warn the outpost before the signal fire dies out three nights from now, or the traders camped there will be caught unawares\", \"Imre must finish the bridge design before the council votes on Monday, or the old quarter will be torn down\", or \"Sol must reach the station before the supply ship leaves in two days, or the crew sleeping in the cold dock will freeze\").",
        "Add no second problem in the opening; any other trouble comes later and is tied to the first.",
        "Then keep it in view: each part moves the hero toward the goal, raises the cost of failing or shows a price being paid,",
        "and when the stakes change, say so plainly.",
        "If the premise gives no flaw for the hero, choose one ordinary flaw that bears on this problem and state it plainly in the first two parts; show it at most three times in the whole story: named in the first two parts, costing the hero once in the middle, and overcome or lived with at the end, and do not repeat the same beat of it in between.",
        "Do not let the second half drift into a different story."
    ].joined(separator: " ")

    /// The payoff paragraph for a genre-flow story, in place of the Mystery "answer" paragraph.
    /// One line for every flow story: keeps the AI from building the plot around the same paperwork clue every time
    /// (ledgers, receipts and the like), which it reaches for when the central clue or object is left to it.
    private static let freshClueParagraph =
        "Choose a fresh central clue, object or secret for this story. Do not build the plot around paperwork such as ledgers, receipts, accounts, letters, diaries or maps unless the hero's own world is about them; prefer something physical, personal or visible in people's behavior, and make it specific to this hero and this place."

    /// The fresh-clue rule for a genre-flow story: the central trouble may need no clue or object at all.
    private static let genreFreshClueParagraph =
        "Choose a fresh central clue, object or secret for this story if it needs one. Do not build the plot around paperwork such as ledgers, receipts, accounts, letters, diaries or maps unless the hero's own world is about them; prefer something physical, personal or visible in people's behavior, and make it specific to this hero and this place."

    private static let payoffParagraph = [
        "The payoff. Build toward an ending the reader can see was earned.",
        "Plant what the ending depends on early and quietly (a skill, a rule of the world, a person, an object),",
        "never solve the problem with a power, rule, ally or coincidence that first appears in the last phase,",
        "and let the hero's own choices, at a real cost, decide the outcome.",
        "The turn in the middle of the story changes what the hero or the reader believed, and rests on facts already on the page.",
        "If the reader's choices change the story, re-fit the ending to what is on the page.",
        "Never explain it as a dream, a simulation, amnesia or coincidence."
    ].joined(separator: " ")

    private static let genreChildrensLine =
        "- In this Children's story, the problem is small and gentle: nobody is truly harmed, anyone who causes trouble is understood, outwitted or helped, and no part ends on peril. \"The turn\" is a happy surprise or a revealed kindness, never a betrayal, a blame or a fright."

    private static let childrensLine =
        "- In this Children's story, the mystery is gentle: what is hidden is a kindness, a mix-up or a secret that is not wicked, nobody is truly harmed, the person responsible is understood and forgiven or helped, and no part ends on peril. \"The turn\" is a happy surprise or a revealed kindness, never a betrayal, a blame or a fright."

    /// The "light ending" rule for the darker genres: the fear, danger or crime is part of the fun, nobody is killed or truly
    /// harmed on the page, anyone lost is found, and the ending is warm. One short line per genre, added to the instructions
    /// of a flow story. nil for every other genre.
    static func lightEndingLine(for category: StoryGenreCategory) -> String? {
        switch category {
        case .fantasy:
            return "- In this Fantasy, keep the peril exciting but light: monsters, dark magic, duels, chases and sieges can threaten the hero and the realm, and the hero can lose a place, an object or a battle, but nobody is killed or seriously hurt on the page, there is no gore or cruelty, anyone taken, lost or enchanted is found or freed by the end, the villain is beaten, outwitted, redeemed or set free, and the ending is warm and hopeful."
        case .scienceFiction:
            return "- In this Science Fiction story, keep the danger exciting but light: failing systems, hostile aliens, disasters and close calls can threaten the hero and the community, but nobody the reader has come to know is killed or seriously hurt on the page, there is no gore or cruelty, anyone missing or stranded is found or rescued by the end, misunderstandings and threats are resolved by wit and understanding, and the ending is warm and hopeful."
        case .horror:
            return "- In this Horror story, keep the fear light and spooky, in the way of a campfire tale, never cruel or gory: nobody is killed or truly harmed on the page, there are no bodies, and anyone who vanishes, is taken or seems lost is alive and is found safe by the end. The thing causing the trouble is understood, outwitted, helped or set free rather than destroyed in a bloodbath. \"The turn\" shows that the threat is not quite what it seemed, and the ending is warm and relieved, with at most one small, gentle spooky detail left over."
        case .thriller:
            return "- In this Thriller, keep the tension fast and fun, never grim: nobody is killed or seriously hurt on the page, there is no gore or cruelty, the people causing the trouble are outwitted, caught or stopped by the hero's wits, anyone who goes missing is found safe, and the ending is warm and relieved."
        case .crime:
            return "- In this Crime story, the hero is never the villain: either the hero helps solve the crime and bring the culprit to justice, or, if the hero begins on the wrong side, they turn good and make things right before the end, returning what was taken and helping to catch the real wrongdoers. The crimes are the clever, nonviolent kind (thefts, cons, schemes, smuggling, forgery): nobody is killed or seriously hurt on the page, there is no violence or gore, anyone who goes missing is found safe, the wrongdoers are caught, outwitted or reform, and the ending is satisfying and warm."
        case .western:
            return "- In this Western, keep it adventurous, never grim: a gunfight is a standoff settled by nerve and wits, nobody is killed or seriously hurt on the page, there is no gore or cruelty, the villain is beaten, shamed or arrested, and the ending is warm."
        case .warAndMilitary:
            return "- In this War story, show courage, comradeship and hope, never cruelty: bullets can fly overhead, shells can burst nearby and the ground can shake, but nobody is shot or hit on the page, there is no graphic violence or gore, and nobody the reader has come to know is killed. Lean on troop movements, positions, maps and strategy for tension. Anyone who is lost or cut off is found or comes home by the end, and the ending is warm and hopeful."
        case .historicalFiction:
            return "- In this Historical story, show the period honestly but gently, never grimly: hardship, danger and upheaval are real, but nobody is killed or seriously hurt on the page, there is no graphic violence, atrocity or cruelty, anyone who is lost, taken or separated is found or comes home by the end, and the ending is warm and hopeful."
        case .adventure:
            return "- In this Adventure, keep the danger exciting but light: the hero can be threatened by booby traps, falls, storms, chases and close calls, and must escape and survive, but nobody is killed or seriously hurt on the page, there is no gore or cruelty, anyone who is lost, stranded or captured is found or freed, rivals are outwitted, caught or reformed, and the ending is warm and triumphant."
        case .literaryFiction:
            return "- In this Literary story, keep the feeling gentle and hopeful: hard feelings are real, such as regret, an old rift, shyness or a small loss, but there is no tragedy, cruelty or abuse, nobody dies or is badly hurt on the page, and the story ends in understanding and warmth, quietly happy."
        case .drama:
            return "- In this Drama, the feelings are real but the story is hopeful: conflicts, secrets and hard choices hurt feelings and strain bonds, but there is no violence, cruelty or abuse, nobody dies or is badly hurt on the page, relationships are mended or understood by the end, and the story ends in hope, even if it is a Tragedy in name."
        case .comedy:
            return "- In this Comedy, keep the humor kind and the trouble silly, never cruel or mean-spirited: nobody is humiliated for real, hurt or put in real danger, even when the story is dark or satirical in style, the mess is cleaned up and everyone is forgiven, and the ending is warm and funny."
        case .mystery:
            return "- In this Mystery, the puzzle is a theft, a disappearance, a forgery, a hoax or a mix-up rather than a killing: nobody is killed or seriously hurt on the page, there are no bodies or gore, anyone who is missing is found safe, and the answer is satisfying and warm."
        default:
            return nil
        }
    }

    /// The antagonist rule, for the genres that run on a struggle against an opponent. The main opponent must be alive and able
    /// to want and choose (a person, creature, animal, spirit or intelligence that fits the world), named or described plainly
    /// early, and acting in every part. Weather, landscape, fire, a fault or a rule may add trouble but is never the main
    /// opponent unless a living being drives it. nil for the genres that run on feelings (Romance, Drama, Literary, Comedy,
    /// Young Adult, Children's) and for Mystery, which has its culprit. Added Dec 5, 2026 after a Fantasy run whose opponent
    /// was a walking hill that nobody had set walking.
    static func antagonistLine(for category: StoryGenreCategory) -> String? {
        switch category {
        case .fantasy, .scienceFiction, .adventure, .thriller, .horror, .crime, .western, .warAndMilitary, .historicalFiction:
            return [
                "- The antagonist. The main opponent is someone or something alive that can want things and choose: a person, a creature, an animal, a spirit or an intelligence that fits this world.",
                "In the first two parts, say plainly who or what it is, what it wants, and why that puts it against the hero. It makes its own choices in every part, and some of them cost the hero.",
                "A storm, flood, fire, landscape, machine fault or rule can add trouble, but it is never the main opponent unless a living being sends it or controls it, and the story says who and why.",
                "By the end the hero overcomes the opponent by their own choice, at a real cost: it is beaten, outwitted, stopped, won over or set free.",
                "The story says plainly what becomes of the opponent and of anyone who helped it, in a sentence a reader could repeat. Where the opponent broke the law or abused power, the world answers it: it is caught and charged, put under investigation, removed from power, driven out or forced to resign, and this can happen offstage with nobody hurt.",
                "Where the story is gentle, the opponent can be gentle too: a rival or a trickster rather than a monster."
            ].joined(separator: " ")
        default:
            return nil
        }
    }

    /// Whether this story gets the antagonist rule and the part-1, part-2 and ending reminders: a genre flow story (not
    /// Mystery, which has its culprit) in one of the adventure-type genres, not a Children's story, and not one of the flows
    /// whose opposition is the land, a system or the community by design.
    static func antagonistApplies(flow: StoryFlowKind?, category: StoryGenreCategory?, isChildrens: Bool, isMystery: Bool) -> Bool {
        guard !isMystery, !isChildrens, let category, antagonistLine(for: category) != nil else { return false }
        return flow?.hasLivingAntagonist ?? true
    }

    /// The "make the danger real" rule, for the genres where physical peril is part of what the reader expects. It sits next
    /// to the light-ending rule: danger is real and the hero is in it, but nobody is killed or seriously hurt. nil for every
    /// genre that runs on feelings (Romance, Drama, Literary, Comedy, Young Adult). Added Dec 5, 2026 after a Fantasy run that
    /// never put the hero in danger.
    static func perilLine(for category: StoryGenreCategory) -> String? {
        let examples: String
        switch category {
        case .fantasy: examples = "a bridge giving way, a creature closing in, a rockslide, a fire spreading, a trapdoor, a slip off a ledge"
        case .scienceFiction: examples = "a failing airlock, a drifting pod, a collapsing corridor, an alarm counting down, a runaway machine"
        case .adventure: examples = "a rope bridge snapping, rapids, a rockfall, a floor that gives way, a cave-in, a charging animal"
        case .thriller: examples = "a chase over rooftops, a locked room filling with smoke, a near capture, a car out of control"
        case .horror: examples = "being trapped in the dark while something closes in, a floor that gives way, a door that will not open, a rotting stair, a lamp going out"
        case .warAndMilitary: examples = "being pinned down while shells burst nearby, a trench wall collapsing, a bridge under fire, a flooded cellar"
        case .western: examples = "a runaway wagon, a flash flood, a stampede, a cliff path giving way, a snapped rope"
        case .crime: examples = "a chase over rooftops, a near capture, a fire escape giving way, a vault door closing"
        case .historicalFiction: examples = "a storm at sea, a fire, a river crossing, a collapsing bridge, a runaway cart"
        case .mystery: examples = "a trap, a chase, being locked in a cellar"
        default: return nil
        }
        return "- Make the danger real. The app marks the parts in which the hero is in danger. In those parts, put the hero in sudden physical danger the reader can picture (for example \(examples)), and let them get free by their own effort or a companion's help, at a cost such as a lost item, scraped palms or lost time. Every danger comes out of the story's problem. Either the opponent, or someone working for them, causes it to stop, catch or scare the hero (for example a brake released, a door locked from outside, a fire set to destroy the evidence, a rope cut, a tip-off to the hunters), or it is the direct result of something the hero chose to do in an earlier part. The same part names who did it and what they did, or shows the hero seeing the sign of it. Never a bare accident that no one caused and nothing set up (a light that pops, a truck that rolls, a floor that gives way). When the story has an opponent, make each danger their doing, or at least the first one. For a story with no living opponent (the land, a failing ship), the danger must follow from a hazard the story named earlier, and the part says which. Make each danger a different kind from the last (not two falls, two floods or two hangs from an edge). Nobody is killed or seriously hurt."
    }

    /// The parts in which the app asks for sudden physical danger (Dec 7, 2026). The standing peril line says what an acceptable
    /// danger is; this says when. A standing "first half and near the end" rule left a 24-part story with no danger between
    /// parts 7 and 18, so the app now names the parts. A Short Story gets parts 4 and 10 (the second and fifth phases); a Long
    /// Story gets about one every six parts (3, 9, 15, 20), never in the closing phase; a Mystery gets one, in the middle.
    /// Empty for a Children's story (its small scare has its own line) and for genres with no peril line.
    static func perilParts(fragmentCap: Int, category: StoryGenreCategory?, isChildrens: Bool) -> Set<Int> {
        guard !isChildrens, let category, perilLine(for: category) != nil, fragmentCap >= 6 else { return [] }
        if category == .mystery { return [fragmentCap / 2] }
        if fragmentCap <= 12 { return [fragmentCap / 3, fragmentCap - 2] }
        var parts = Set<Int>()
        var part = 3
        while part <= fragmentCap - 6 { parts.insert(part); part += 6 }
        parts.insert(fragmentCap - 4)
        return parts
    }

    /// The sentence added to the part note on a scheduled danger part.
    static let perilPartSentence = "In this part, put the hero in sudden physical danger, following the rules for danger in your instructions, and make it a different kind from the last one."

    /// What each part of a four-part phase does in a Long Story, so the middle parts do not repeat the same beat.
    static func longPhaseCue(position: Int) -> String? {
        switch position {
        case 2: return "carry its work forward: complicate or escalate it, so that something new goes wrong or is learned"
        case 3: return "carry its work forward: change the situation with a loss, a reveal or a move to a new place, so the story is not where it was two parts ago"
        default: return nil
        }
    }

    private static let childrensPerilLine =
        "- In this Children's story, add one small scare that the hero gets through by the end of the same part: for example slipping on a muddy bank and being pulled out by a friend, or being lost in the dark for a moment and found. Nobody is hurt, and it is never frightening for long."

    private static let romanceLine =
        "- In this Romance, \"the turn\" and the reveal change how the hero sees the other person or themselves, never cruelty for its own sake. Every Romance story ends with the two main characters together as a couple, happy and committed: whatever keeps them apart (a misunderstanding, a fear, distance, duty, family or timing) is overcome by the end, and nothing cruel, abusive or tragic ends the love story. Make the reader feel these two genuinely enjoy each other's company, not only that they are drawn together: give them time that is not about the problem (a shared meal, a walk, a job done side by side, play or teasing), show in a scene, not in a summary, each discovering something about the other that contradicts what they assumed (a gruff person who writes songs, a careful one who can dance) and let the other react and see them differently, and give them a small private joke, habit or phrase that comes back at the end. Each of them has one small flaw or quirk that the other notices and forgives or likes. Vary where their scenes happen and what they are doing, and do not carry more than one part by phone call, letter or message. At the low point they are really apart for a while with something lost that they can see, and the reader should wonder whether they will find their way back. Once the obstacle is cleared, play at least one full scene of the two together before skipping any time, and never summarize their first days or weeks as a couple. At the end one of them says plainly what they are to the other, the story names them a couple, and they are shown happy and committed."

    // MARK: The per-part note

    /// The note placed at the start of the instruction for each part being written: the part, the phase, what it must
    /// accomplish, where this part sits inside the phase, and one short reminder of the problem. `phasePosition` is nil when
    /// the flow has no fixed ranges. `isEnding` (the ending call) gets the ending wording of the reminder.
    static func partNote(
        phase: StoryFlowPhase,
        partNumber: Int,
        fragmentCap: Int,
        phasePosition: (index: Int, count: Int)?,
        isEnding: Bool,
        isMystery: Bool = true,
        antagonist: Bool = false,
        perilPart: Bool = false
    ) -> String {
        var text = "The next segment you're about to write is part \(partNumber) of \(fragmentCap), in this story's \"\(phase.name)\" phase."
        if !phase.instruction.isEmpty {
            text += " In this phase: \(phase.instruction)"
            if fragmentCap > 12, !phase.longNote.isEmpty { text += " \(phase.longNote)" }
        }
        if let position = phasePosition, position.count > 1 {
            if position.index == 1 {
                text += " This is the first of the \(position.count) parts of this phase: begin its work here, and leave the rest for the later part\(position.count > 2 ? "s" : "")."
            } else if position.index == position.count {
                text += " This is the last part of this phase: finish what the phase must accomplish."
            } else if fragmentCap > 12, position.count == 4, let cue = longPhaseCue(position: position.index) {
                text += " This is part \(position.index) of the \(position.count) parts of this phase: \(cue)."
            } else {
                text += " This is part \(position.index) of the \(position.count) parts of this phase: carry its work forward."
            }
        }
        text += " " + stakesReminder(partNumber: partNumber, isEnding: isEnding, isMystery: isMystery)
        if antagonist {
            let reminder = antagonistReminder(partNumber: partNumber, isEnding: isEnding)
            if !reminder.isEmpty { text += " " + reminder }
        }
        if perilPart, !isEnding { text += " " + perilPartSentence }
        return text
    }

    /// One short sentence added to the instruction for every part.
    /// The antagonist reminder for parts 1 and 2 and the ending (nil text for every other part).
    static func antagonistReminder(partNumber: Int, isEnding: Bool) -> String {
        if isEnding {
            return "Show the opponent overcome by the hero's own choice, at a cost, and say plainly what became of it and of anyone who helped it (for example caught and charged, under investigation, removed from power, driven out, banished or won over), even if it happens offstage."
        }
        switch partNumber {
        case ...1:
            return "Bring in the opponent: say plainly who or what it is, what it wants, and why that puts it against the hero."
        case 2:
            return "Show the opponent acting, and if it has not yet been made plain who or what it is, what it wants and why it opposes the hero, say so now."
        default:
            return ""
        }
    }

    static func stakesReminder(partNumber: Int, isEnding: Bool, isMystery: Bool = true) -> String {
        if isEnding {
            return "Show plainly how the story's problem is resolved: what the hero gained and what it cost them."
        }
        switch partNumber {
        case ...1:
            return isMystery
                ? "Open on the opening situation, and state the central problem now as one connected line, as in your instructions."
                : "Open the story, and state the central problem now as one connected line, as in your instructions."
        case 2:
            return "If the central problem has not yet been stated as one connected line, state it in this part."
        default:
            return "Keep the problem in view: move the hero toward the goal, raise the cost of failing or show a price being paid, and say plainly anything that has changed. If there is a deadline, say how much time is left only when it has changed or a character brings it up, and count it correctly against the days and nights that have passed; never repeat the same sentence about it from one part to the next."
        }
    }
}


extension StoryFlowKind {
    /// False for the flows whose opposition is the land, a failing system or the community itself by design, so they do not
    /// get the "main opponent is alive" rule: Against the Wild, The Expedition, Out of the Ashes and Crisis Aboard.
    var hasLivingAntagonist: Bool {
        switch self {
        case .adventureAgainstTheWild, .adventureExpedition, .sciFiOutOfTheAshes, .sciFiCrisisAboard: return false
        default: return true
        }
    }
}
