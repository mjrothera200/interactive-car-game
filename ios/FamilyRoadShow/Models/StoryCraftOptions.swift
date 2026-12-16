import Foundation

// MARK: - Craft dials for the Open AI setup flow
//
// Tone and Style — the richer flow's "how it should read" fields,
// alongside Genre (`StoryGenre.swift`) and the free-text Setting/Theme
// statement. Curated pick-lists rather than free text, per Matt's own
// choice. These vocabularies are this app's own proposal, not a fixed
// external taxonomy like the genre list — feel free to add to any of them;
// nothing about `OpenAIStorySetupFlow` assumes a fixed count.

/// A single mood/atmosphere descriptor. Multi-select in the UI (e.g. "Dark"
/// + "Atmospheric" together) — real stories usually read as a *combination*
/// of tones, not just one word. Includes the 4 cases `StoryTone` (the
/// simpler, Local-flow enum) already has, so switching between the two
/// flows doesn't feel like a completely different vocabulary.
enum StoryToneDescriptor: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case whimsical = "Whimsical"
    case dark = "Dark"
    case humorous = "Humorous"
    case epic = "Epic"
    case atmospheric = "Atmospheric"
    case melancholic = "Melancholic"
    case hopeful = "Hopeful"
    case tense = "Tense"
    case foreboding = "Foreboding"
    case satirical = "Satirical"
    case bleak = "Bleak"
    case wry = "Wry"
    case eerie = "Eerie"
    case gritty = "Gritty"
    case tender = "Tender"
    case wistful = "Wistful"
    // Added with the genre-aware defaults (see `GenreCraftDefaults.swift`).
    case cozy = "Cozy"
    case lighthearted = "Lighthearted"
    case romantic = "Romantic"
    case thrilling = "Thrilling"
    case mysterious = "Mysterious"
    case sinister = "Sinister"
    case dreamlike = "Dreamlike"

    var id: String { rawValue }

    /// One plain sentence saying what this tone means. Shown to the reader in the tone and style picker AND sent to the AI
    /// with the tone, so the AI never has to guess what a label like "Wry" or "Foreboding" is meant to be.
    var definition: String {
        switch self {
        case .whimsical: return "Playful, imaginative and light, with charming oddities and gentle humor; wonder matters more than menace."
        case .dark: return "Serious and sinister, with real danger and moral shadows; do not soften what the consequences are."
        case .humorous: return "Openly funny, with jokes, comic situations and amusing character voices."
        case .epic: return "Grand and sweeping, with high stakes, heroic effort and a sense that large events are in motion."
        case .atmospheric: return "Rich in place and mood: let the setting, weather, light and sound create the feeling of each scene."
        case .melancholic: return "Quietly sad, with a sense of loss and of things passing, but without despair."
        case .hopeful: return "Warm and encouraging, with the feeling that effort and kindness matter and that things can turn out well."
        case .tense: return "Keep suspense high, with rising pressure, deadlines and the sense that something could go wrong at any moment."
        case .foreboding: return "A creeping sense that something bad is coming, built from small warnings and unease."
        case .satirical: return "Mock people, institutions or habits through exaggeration and irony, so that what is being mocked is clear."
        case .bleak: return "Hard, unsparing and short on comfort, where things cost something and relief is rare."
        case .wry: return "Dry, knowing and lightly amused: the narration notices irony and understated humor without telling jokes for their own sake."
        case .eerie: return "Strange and uncanny, where ordinary things feel slightly wrong; unease rather than gore."
        case .gritty: return "Rough, realistic and unglamorous, with physical hardship, flawed people and hard choices."
        case .tender: return "Gentle, warm and emotionally close, caring about feelings and small kindnesses."
        case .wistful: return "Bittersweet and longing, with a fond look back at what is gone or out of reach."
        case .cozy: return "Comfortable, safe and homely, with gentle stakes where warmth, food, friends and familiar places comfort the reader."
        case .lighthearted: return "Easy, bright and fun, with a brisk, cheerful feel and little dread, even when there is a problem."
        case .romantic: return "Centered on attraction and feeling between people, with longing, charged moments and emotional closeness."
        case .thrilling: return "Fast, exciting and high-energy, with action, danger and narrow escapes."
        case .mysterious: return "Curious and questioning, with secrets and unanswered questions that make the reader want answers; the facts the reader needs are still stated plainly."
        case .sinister: return "Menacing, with the sense that someone or something intends harm and is hiding it."
        case .dreamlike: return "Soft and strange, with a flowing, dream-like logic and drifting images; the plain facts of the plot are still stated clearly."
        }
    }

    /// The nearest of the 4 `StoryTone` cases — used only to fill in the
    /// legacy `Story.tone` field (kept around for anything that still
    /// reads it) when an Open AI story only has richer tone descriptors to
    /// go on. Same "a judgment call, not the real thing" caveat as
    /// `StoryGenreSelection.nearestStoryTheme` — `StoryRichSetupDetails
    /// .toneDescriptors` (the full multi-select list) is what the system
    /// prompt actually uses.
    var nearestStoryTone: StoryTone {
        switch self {
        case .hopeful, .tender: return .epic
        case .dark, .bleak, .foreboding, .gritty, .eerie: return .dark
        case .humorous, .wry, .satirical, .whimsical: return .humorous
        case .epic: return .epic
        case .tense: return .suspenseful
        case .melancholic, .wistful: return .dark
        case .atmospheric: return .suspenseful
        case .cozy: return .cozy
        case .lighthearted, .romantic: return .heartwarming
        case .thrilling, .mysterious: return .suspenseful
        case .sinister: return .dark
        case .dreamlike: return .dreamlike
        }
    }
}

/// The prose register a story is written in — single-select; unlike Tone
/// (mood) this is more about the voice/craft itself.
enum StoryStyle: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case literary = "Literary"
    case commercial = "Commercial"
    case pulpy = "Pulpy"
    case poetic = "Poetic / Lyrical"
    case minimalist = "Minimalist"
    case ornate = "Ornate"
    case cinematic = "Cinematic"
    case fastAndPunchy = "Fast & Punchy"
    case conversational = "Conversational"
    case classic = "Classic / Formal"
    // Added with the genre-aware defaults (see `GenreCraftDefaults.swift`).
    case storyteller = "Storyteller"
    case plainAndClear = "Plain & Clear"
    case noir = "Noir"
    case gothic = "Gothic"
    case mythic = "Mythic / Fable"
    case witty = "Witty"

    var id: String { rawValue }

    /// One plain sentence saying what this style sounds like. Shown to the reader in the tone and style picker AND sent to
    /// the AI with the style, so a label like "Literary" or "Ornate" is never left to interpretation.
    var definition: String {
        switch self {
        case .literary: return "Careful, polished prose with precise word choice and attention to what characters think and feel; sentences are controlled and the events stay clear."
        case .commercial: return "Smooth, clear, page-turning prose in everyday words, with strong momentum and little ornament."
        case .pulpy: return "Bold, fast and colorful, with vivid action, big gestures and cliffhanger energy."
        case .poetic: return "Musical, image-rich prose with rhythm and metaphor, used with care so that what happens stays clear."
        case .minimalist: return "Spare, plain, short sentences that say little and leave out extras."
        case .ornate: return "Rich, elaborate prose with flowing sentences, decorative vocabulary and layered description, while still making plain what happens."
        case .cinematic: return "Visual and scene by scene, as if shown on a screen: describe what can be seen and heard, and move between moments with strong entrances and cuts."
        case .fastAndPunchy: return "Short sentences and short paragraphs, quick pacing and strong verbs."
        case .conversational: return "Friendly and natural, as if a person is telling the story aloud, with everyday phrasing."
        case .classic: return "Traditional, polished narration in full, well-formed sentences with slightly formal vocabulary, as in a classic novel."
        case .storyteller: return "A warm read-aloud voice, like a storyteller by a fire: simple words, a pleasing rhythm for the ear, and always clear about who, what and where."
        case .plainAndClear: return "Simple everyday words and direct sentences that state exactly what happens; no flourishes, and easy to follow by ear."
        case .noir: return "A hard-boiled voice: terse, cynical and atmospheric, with sharp comparisons, shadowy detail and a weary, observant narrator."
        case .gothic: return "Shadowy and brooding, rich in dread and decay (old houses, storms, secrets), with formal, atmospheric sentences."
        case .mythic: return "Timeless, simple and elevated, like a legend or fable: archetypal characters, a formal rhythm and a sense of fate."
        case .witty: return "Clever and sparkling, with wordplay, sharp observations and comic timing, always kept clear."
        }
    }
}

/// How much invented world detail (history, culture, geography,
/// institutions, rules of magic/technology, and so on) the story should
/// surface — single-select, defaults to `.light` in the setup flow (see
/// `OpenAIStorySetupFlow`'s `worldBuildingDepth`). Unlike Tone/Style on the
/// Voice step, this one IS meant to start pre-selected — Matt's own ask was
/// a pick list "that defaults to light," not one the reader must
/// affirmatively choose.
enum StoryWorldBuildingDepth: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case light = "Light"
    case moderate = "Moderate"
    case extensive = "Extensive"

    var id: String { rawValue }

    /// The actual instruction handed to the AI's system prompt for this
    /// level — distinct from `rawValue`, which is just the UI's short
    /// picker label.
    var promptGuidance: String {
        switch self {
        case .light:
            return "World-building depth — Light: keep invented world detail minimal, just enough to ground each scene; let the hero and plot carry the story."
        case .moderate:
            return "World-building depth — Moderate: bring in specific, textured world details (places, customs, institutions) where they naturally serve a scene, without long standalone world-building passages."
        case .extensive:
            return "World-building depth — Extensive: develop the world richly and specifically — invented history, culture, geography, institutions, and rules should feel deep and woven throughout the prose."
        }
    }
}

/// The hero's narrative role — an optional extra dial on the Character
/// screen (`OpenAIStorySetupFlow`'s hero step), alongside the free-text
/// Motivation and Flaw fields, per Matt's ask for "a follow-up screen for
/// more questions about the character that can guide the story."
enum StoryHeroArchetype: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case reluctantHero = "Reluctant Hero"
    case chosenOne = "Chosen One"
    case antiHero = "Anti-Hero"
    case outsider = "Outsider"
    case scholar = "Scholar"
    case rogue = "Rogue"
    case knight = "Knight"
    case healer = "Healer"
    case investigator = "Investigator"
    case mentorTurnedProtagonist = "Mentor-Turned-Protagonist"
    case survivor = "Survivor"
    case seeker = "Seeker"

    var id: String { rawValue }
}
