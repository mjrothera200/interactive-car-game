import Foundation

// The recommended Tone and Style for each genre, so a reader can accept the recommendation on the Voice step and move on.
//
// Two levels: every genre category has a default, and a sub-genre may override it (a Cozy Mystery reads differently from
// a Hard-Boiled one, and Grimdark differently from Fairy Tale Fantasy). The primary genre alone decides; secondary genres
// are ignored. A sub-genre not listed here uses its category's default.
//
// These are the app's own recommendations, in one place so they can be tuned without touching the setup screen. Tones are
// listed strongest first. The reader can always override them; a reader's own choice is never replaced by a later change
// of genre (see `OpenAIStorySetupFlow`).

struct GenreCraftDefaults: Equatable {
    var tones: [StoryToneDescriptor]
    var style: StoryStyle

    /// The recommendation for a primary genre. With no genre chosen yet, the setup flow's original starting values.
    static func recommended(for genre: StoryGenreSelection?) -> GenreCraftDefaults {
        guard let genre else { return GenreCraftDefaults(tones: [.whimsical], style: .literary) }
        if let subgenre = genre.subgenre, let match = subgenreOverrides[genre.category]?[subgenre] {
            return match
        }
        return categoryDefaults[genre.category] ?? GenreCraftDefaults(tones: [.whimsical], style: .literary)
    }

    /// Tones in the order they appear in the pick list, so what is shown and what is sent to the AI never depends on set order.
    static func ordered<C: Collection>(_ tones: C) -> [StoryToneDescriptor] where C.Element == StoryToneDescriptor {
        StoryToneDescriptor.allCases.filter { tones.contains($0) }
    }

    private static func d(_ tones: [StoryToneDescriptor], _ style: StoryStyle) -> GenreCraftDefaults {
        GenreCraftDefaults(tones: tones, style: style)
    }

    // MARK: Category defaults

    private static let categoryDefaults: [StoryGenreCategory: GenreCraftDefaults] = [
        .fantasy: d([.epic, .atmospheric], .commercial),
        .scienceFiction: d([.tense, .hopeful], .commercial),
        .mystery: d([.tense, .wry], .commercial),
        .thriller: d([.tense, .foreboding], .fastAndPunchy),
        .horror: d([.eerie, .foreboding], .gothic),
        .romance: d([.romantic, .tender], .conversational),
        .crime: d([.tense, .wry], .noir),
        .historicalFiction: d([.atmospheric, .wistful], .classic),
        .adventure: d([.thrilling, .hopeful], .cinematic),
        .literaryFiction: d([.melancholic, .wistful], .literary),
        .drama: d([.tender, .tense], .commercial),
        .comedy: d([.humorous, .wry], .witty),
        .western: d([.wistful, .tense], .minimalist),
        .warAndMilitary: d([.tense, .epic], .commercial),
        .youngAdult: d([.hopeful, .wry], .conversational),
        .childrens: d([.whimsical, .cozy], .storyteller)
    ]

    // MARK: Sub-genre overrides

    private static let subgenreOverrides: [StoryGenreCategory: [String: GenreCraftDefaults]] = [
        .fantasy: [
            "High/Epic Fantasy": d([.epic, .hopeful], .mythic),
            "Low Fantasy": d([.atmospheric, .tense], .commercial),
            "Urban Fantasy": d([.wry, .tense], .commercial),
            "Dark Fantasy": d([.atmospheric, .eerie], .commercial),
            "Grimdark": d([.epic, .tense], .commercial),
            "Sword & Sorcery": d([.thrilling, .wry], .pulpy),
            "Fairy Tale Fantasy": d([.whimsical, .cozy], .storyteller),
            "Mythological Fantasy": d([.epic, .atmospheric], .mythic),
            "Portal Fantasy": d([.whimsical, .hopeful], .storyteller),
            "LitRPG / Game Fantasy": d([.lighthearted, .thrilling], .fastAndPunchy),
            "Cozy Fantasy": d([.cozy, .whimsical], .storyteller),
            "Romantic Fantasy": d([.romantic, .tense], .commercial),
            "Weird Fantasy": d([.eerie, .dreamlike], .poetic),
            "Magical Realism": d([.dreamlike, .wistful], .literary),
            "Progression Fantasy": d([.thrilling, .hopeful], .fastAndPunchy)
        ],
        .scienceFiction: [
            "Space Opera": d([.epic, .hopeful], .cinematic),
            "Military SF": d([.thrilling, .tense], .commercial),
            "Cyberpunk": d([.atmospheric, .thrilling], .fastAndPunchy),
            "Post-Cyberpunk": d([.atmospheric, .hopeful], .fastAndPunchy),
            "Biopunk": d([.eerie, .tense], .commercial),
            "Steampunk": d([.thrilling, .whimsical], .pulpy),
            "Dieselpunk": d([.atmospheric, .thrilling], .pulpy),
            "Solarpunk": d([.hopeful, .tender], .conversational),
            "Climate Fiction (Cli-Fi)": d([.tense, .melancholic], .commercial),
            "Dystopian": d([.tense, .hopeful], .commercial),
            "Utopian": d([.hopeful, .wry], .literary),
            "Post-Apocalyptic": d([.tense, .hopeful], .minimalist),
            "Time Travel": d([.tense, .wry], .commercial),
            "Alternate History": d([.atmospheric, .tense], .classic),
            "First Contact": d([.atmospheric, .hopeful], .commercial),
            "Alien Invasion": d([.tense, .thrilling], .cinematic),
            "Generation Ship": d([.atmospheric, .melancholic], .commercial),
            "AI / Machine Intelligence": d([.atmospheric, .tense], .commercial),
            "Space Western": d([.thrilling, .wry], .minimalist),
            "Science Fantasy": d([.epic, .whimsical], .cinematic),
            "Techno-thriller": d([.tense, .thrilling], .fastAndPunchy)
        ],
        .mystery: [
            "Detective": d([.tense, .atmospheric], .commercial),
            "Whodunit": d([.wry, .tense], .conversational),
            "Cozy Mystery": d([.cozy, .wry], .conversational),
            "Hard-Boiled": d([.wry, .atmospheric], .noir),
            "Police Procedural": d([.tense, .mysterious], .commercial),
            "Amateur Detective": d([.wry, .tense], .conversational),
            "Locked-Room Mystery": d([.tense, .wry], .classic),
            "Historical Mystery": d([.atmospheric, .tense], .classic),
            "Legal Mystery": d([.tense, .wry], .commercial),
            "Medical Mystery": d([.tense, .atmospheric], .commercial),
            "Supernatural Mystery": d([.eerie, .tense], .commercial),
            "Occult Mystery": d([.eerie, .foreboding], .gothic),
            "Conspiracy Mystery": d([.tense, .foreboding], .fastAndPunchy),
            "Spy Mystery": d([.tense, .wry], .commercial),
            "Psychological Mystery": d([.tense, .foreboding], .commercial)
        ],
        .thriller: [
            "Psychological Thriller": d([.tense, .eerie], .commercial),
            "Legal Thriller": d([.tense, .wry], .commercial),
            "Medical Thriller": d([.tense, .foreboding], .commercial),
            "Political Thriller": d([.tense, .foreboding], .commercial),
            "Espionage / Spy Thriller": d([.tense, .wry], .commercial),
            "Techno-Thriller": d([.thrilling, .tense], .fastAndPunchy),
            "Survival Thriller": d([.tense, .thrilling], .minimalist),
            "Action Thriller": d([.thrilling, .tense], .cinematic),
            "Domestic Thriller": d([.tense, .foreboding], .commercial),
            "Military Thriller": d([.thrilling, .tense], .commercial),
            "Historical Thriller": d([.tense, .atmospheric], .classic),
            "Environmental Thriller": d([.tense, .foreboding], .commercial)
        ],
        .horror: [
            "Psychological Horror": d([.eerie, .tense], .commercial),
            "Cosmic Horror": d([.foreboding, .eerie], .ornate),
            "Body Horror": d([.eerie, .tense], .minimalist),
            "Folk Horror": d([.eerie, .foreboding], .classic),
            "Survival Horror": d([.tense, .thrilling], .minimalist),
            "Occult Horror": d([.eerie, .foreboding], .gothic),
            "Monster Horror": d([.thrilling, .tense], .cinematic),
            "Vampire": d([.mysterious, .atmospheric], .gothic),
            "Werewolf": d([.tense, .thrilling], .commercial),
            "Zombie": d([.thrilling, .tense], .fastAndPunchy),
            "Lovecraftian": d([.foreboding, .eerie], .ornate),
            "Analog Horror": d([.eerie, .mysterious], .minimalist),
            "Existential Horror": d([.eerie, .foreboding], .literary),
            "Weird Horror": d([.eerie, .dreamlike], .literary),
            "Folk-Curse Horror": d([.foreboding, .eerie], .classic)
        ],
        .romance: [
            "Contemporary Romance": d([.romantic, .lighthearted], .conversational),
            "Historical Romance": d([.romantic, .wistful], .classic),
            "Romantic Comedy": d([.lighthearted, .wry], .conversational),
            "Romantic Drama": d([.romantic, .melancholic], .commercial),
            "Paranormal Romance": d([.romantic, .mysterious], .commercial),
            "Fantasy Romance": d([.romantic, .tense], .commercial),
            "Science-Fiction Romance": d([.romantic, .hopeful], .commercial),
            "Dark Romance": d([.romantic, .mysterious], .commercial),
            "Romantic Suspense": d([.romantic, .tense], .commercial),
            "Second-Chance Romance": d([.romantic, .wistful], .conversational),
            "Enemies-to-Lovers": d([.romantic, .wry], .conversational),
            "Friends-to-Lovers": d([.tender, .lighthearted], .conversational),
            "Forbidden Romance": d([.romantic, .tense], .commercial),
            "Slow-Burn Romance": d([.tender, .wistful], .commercial),
            "Tragic Romance": d([.melancholic, .tender], .poetic)
        ],
        .crime: [
            "Gangster": d([.wry, .tense], .noir),
            "Mafia": d([.tense, .wry], .commercial),
            "Heist": d([.wry, .thrilling], .fastAndPunchy),
            "Caper": d([.lighthearted, .wry], .witty),
            "Noir": d([.wry, .atmospheric], .noir),
            "Neo-Noir": d([.atmospheric, .tense], .noir),
            "Detective Crime": d([.tense, .mysterious], .noir),
            "Police Crime": d([.tense, .mysterious], .commercial),
            "Organized Crime": d([.tense, .wry], .commercial),
            "True-Crime-Inspired Fiction": d([.tense, .mysterious], .plainAndClear),
            "Criminal Underworld": d([.wry, .tense], .noir),
            "Prison": d([.tense, .hopeful], .minimalist),
            "Courtroom / Legal": d([.tense, .wry], .commercial),
            "Con Artist": d([.wry, .thrilling], .witty),
            "Revenge Crime": d([.tense, .wry], .commercial)
        ],
        .historicalFiction: [
            "Ancient World": d([.epic, .atmospheric], .classic),
            "Classical": d([.epic, .atmospheric], .classic),
            "Georgian": d([.wry, .romantic], .classic),
            "Victorian": d([.atmospheric, .foreboding], .classic),
            "Edwardian": d([.wistful, .wry], .classic),
            "World War I": d([.melancholic, .hopeful], .commercial),
            "World War II": d([.tense, .hopeful], .commercial),
            "Cold War": d([.tense, .foreboding], .commercial),
            "American Frontier / Western": d([.wistful, .hopeful], .minimalist),
            "Regency": d([.wry, .romantic], .witty),
            "Historical Romance": d([.romantic, .wistful], .classic),
            "Historical Mystery": d([.atmospheric, .tense], .classic),
            "Historical Thriller": d([.tense, .atmospheric], .commercial),
            "Alternate History": d([.atmospheric, .tense], .commercial)
        ],
        .adventure: [
            "Treasure Hunt": d([.thrilling, .whimsical], .pulpy),
            "Lost Civilization": d([.thrilling, .mysterious], .pulpy),
            "Survival": d([.tense, .thrilling], .minimalist),
            "Swashbuckling": d([.thrilling, .lighthearted], .pulpy),
            "Pirate": d([.thrilling, .wry], .pulpy),
            "Western": d([.thrilling, .wistful], .minimalist),
            "Jungle Adventure": d([.thrilling, .tense], .cinematic),
            "Arctic/Antarctic": d([.tense, .thrilling], .minimalist),
            "Maritime": d([.atmospheric, .thrilling], .classic),
            "Archaeological": d([.thrilling, .mysterious], .pulpy),
            "Exploration": d([.hopeful, .atmospheric], .commercial),
            "Road Adventure": d([.lighthearted, .wistful], .conversational),
            "Quest": d([.epic, .hopeful], .mythic),
            "Coming-of-Age Adventure": d([.hopeful, .lighthearted], .conversational)
        ],
        .literaryFiction: [
            "Character Study": d([.tender, .wistful], .literary),
            "Psychological": d([.tense, .melancholic], .literary),
            "Domestic": d([.tender, .wry], .literary),
            "Philosophical": d([.wistful, .atmospheric], .literary),
            "Social Commentary": d([.wry, .satirical], .literary),
            "Experimental": d([.dreamlike, .atmospheric], .poetic),
            "Stream-of-Consciousness": d([.dreamlike, .wistful], .poetic),
            "Existential": d([.wistful, .hopeful], .literary),
            "Magical Realism": d([.dreamlike, .wistful], .literary),
            "Family Saga": d([.tender, .wistful], .classic),
            "Campus Fiction": d([.wry, .wistful], .conversational),
            "Autofiction-inspired": d([.wry, .tender], .conversational)
        ],
        .drama: [
            "Family Drama": d([.tender, .melancholic], .commercial),
            "Psychological Drama": d([.tense, .melancholic], .literary),
            "Political Drama": d([.tense, .wry], .commercial),
            "Legal Drama": d([.tense, .wry], .commercial),
            "Historical Drama": d([.atmospheric, .tender], .classic),
            "Workplace Drama": d([.wry, .tense], .conversational),
            "Tragedy": d([.melancholic, .hopeful], .classic)
        ],
        .comedy: [
            "Romantic Comedy": d([.lighthearted, .wry], .conversational),
            "Satire": d([.satirical, .wry], .witty),
            "Dark Comedy": d([.wry, .humorous], .witty),
            "Black Comedy": d([.wry, .humorous], .witty),
            "Farce": d([.humorous, .lighthearted], .fastAndPunchy),
            "Absurdist": d([.humorous, .dreamlike], .witty),
            "Parody": d([.humorous, .satirical], .witty),
            "Social Comedy": d([.wry, .lighthearted], .conversational),
            "Workplace Comedy": d([.wry, .humorous], .conversational),
            "Situational Comedy": d([.humorous, .lighthearted], .conversational),
            "Screwball Comedy": d([.humorous, .lighthearted], .fastAndPunchy),
            "Fish-out-of-Water": d([.humorous, .hopeful], .conversational),
            "Comedy of Errors": d([.humorous, .lighthearted], .fastAndPunchy)
        ],
        .western: [
            "Revisionist Western": d([.wistful, .hopeful], .literary),
            "Spaghetti Western": d([.thrilling, .wry], .cinematic),
            "Contemporary Western": d([.wry, .wistful], .conversational),
            "Weird Western": d([.eerie, .wry], .pulpy),
            "Space Western": d([.thrilling, .wry], .minimalist),
            "Western Noir": d([.mysterious, .wry], .noir),
            "Western Romance": d([.romantic, .hopeful], .conversational),
            "Western Horror": d([.eerie, .tense], .minimalist),
            "Frontier Survival": d([.tense, .hopeful], .minimalist)
        ],
        .warAndMilitary: [
            "Military Thriller": d([.tense, .thrilling], .fastAndPunchy),
            "Military Fantasy": d([.epic, .thrilling], .commercial),
            "Soldier Drama": d([.tender, .tense], .commercial),
            "Anti-War": d([.melancholic, .hopeful], .literary),
            "Resistance": d([.tense, .hopeful], .commercial),
            "Espionage": d([.tense, .wry], .commercial),
            "Battlefield Survival": d([.tense, .hopeful], .minimalist),
            "Home-Front Drama": d([.tender, .wistful], .classic),
            "Alternate-History War": d([.tense, .atmospheric], .commercial)
        ],
        .youngAdult: [
            "Teen Romance": d([.romantic, .lighthearted], .conversational),
            "School/Boarding School": d([.lighthearted, .mysterious], .conversational),
            "New Adult": d([.wry, .tender], .conversational)
        ],
        .childrens: [
            "Middle Grade Adventure": d([.thrilling, .lighthearted], .conversational),
            "Children's Fantasy": d([.whimsical, .hopeful], .storyteller),
            "Children's Mystery": d([.mysterious, .lighthearted], .storyteller),
            "Children's Comedy": d([.humorous, .lighthearted], .storyteller),
            "Animal Fiction": d([.whimsical, .tender], .storyteller),
            "School Stories": d([.lighthearted, .tender], .conversational),
            "Coming-of-Age": d([.hopeful, .tender], .conversational)
        ]
    ]
}

// MARK: - How tone and style are worded to the AI

enum CraftPromptText {
    /// "- Tone: Tense (definition); Wry (definition)". Each tone carries its meaning so none is left to interpretation.
    static func toneLine(_ tones: [StoryToneDescriptor]) -> String? {
        guard !tones.isEmpty else { return nil }
        let ordered = GenreCraftDefaults.ordered(tones)
        let parts = ordered.map { "\($0.rawValue) (\($0.definition))" }.joined(separator: "; ")
        return "- Tone (blend these moods): \(parts)"
    }

    /// "- Prose style: Commercial (definition)".
    static func styleLine(_ style: StoryStyle) -> String {
        "- Prose style: \(style.rawValue) (\(style.definition))"
    }
}
