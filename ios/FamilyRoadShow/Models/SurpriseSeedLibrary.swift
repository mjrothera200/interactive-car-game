import Foundation

// GENERATED from the seed script (see other/surprise-me-design-v1.md). 172 seeds, each checked by a script against the
// app's own rules before this file was written, and again by SurpriseSeedTests: no commas in a timeframe or a hero's
// description, a place and a timeframe that fit together, nothing in a seed that did not exist in its era, every
// subgenre real, every romantic seed with romantic interests, and a gender-neutral hero line for Myself.
//
// To add a seed: copy one below, keep to the same shape, and run SurpriseSeedTests.

extension SurpriseSeed {
    /// Every bundled seed, in category order.
    static let all: [SurpriseSeed] = ([
        seeds_fantasy,
        seeds_scienceFiction,
        seeds_mystery,
        seeds_adventure,
        seeds_romance,
        seeds_horror,
        seeds_thriller,
        seeds_crime,
        seeds_historicalFiction,
        seeds_literaryFiction,
        seeds_drama,
        seeds_comedy,
        seeds_western,
        seeds_warAndMilitary,
        seeds_youngAdult,
        seeds_childrens,
    ] as [[SurpriseSeed]]).flatMap { $0 }

    // MARK: Fantasy

    private static let seeds_fantasy: [SurpriseSeed] = [
        SurpriseSeed(
            id: "fantasy-01", category: .fantasy, subgenre: "High/Epic Fantasy",
            heroes: [.about("a young beekeeper"), .about("a wandering magician"), .about("a castle's apprentice cook")],
            place: "The mountain kingdom of Varra", timeframe: "Medieval Times",
            tones: [.epic, .hopeful], style: .classic,
            premise: "Small hands can carry a great burden.",
            worldDetails: "the old kings made a pact with the mountain, and the pact is about to run out",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-02", category: .fantasy, subgenre: "Low Fantasy",
            heroes: [.about("a travelling tinker"), .about("a village healer"), .about("a road-weary mercenary")],
            place: "The market town of Hollowford", timeframe: "Medieval Times",
            tones: [.gritty, .wry], style: .commercial,
            premise: "Magic is rare, and everyone pays for it.",
            worldDetails: "a hedge-witch's bargains are whispered about but never proven",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-03", category: .fantasy, subgenre: "Urban Fantasy",
            heroes: [.about("a night-shift baker"), .about("a bicycle courier"), .about("a bookshop owner")],
            place: "Portland, Oregon", timeframe: "the present day",
            tones: [.atmospheric, .wry], style: .conversational,
            premise: "The city is older than it looks.",
            worldDetails: "the fog sometimes carries streets that are not on any map",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-04", category: .fantasy, subgenre: "Dark Fantasy",
            heroes: [.about("a gravedigger's apprentice"), .about("a disgraced knight"), .about("a plague-town healer")],
            place: "The drowned city of Karhal", timeframe: "Medieval Times",
            tones: [.dark, .foreboding], style: .ornate,
            premise: "Some debts follow you beyond the grave.",
            worldDetails: "the tides bring up bells that ring on their own",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-05", category: .fantasy, subgenre: "Sword & Sorcery",
            heroes: [.about("a sell-sword"), .about("a thief with a conscience"), .about("an exiled sword-for-hire")],
            place: "The harbor city of Zann", timeframe: "the Age of Bronze",
            tones: [.gritty, .epic], style: .pulpy,
            premise: "Gold is easy to steal and hard to keep.",
            worldDetails: "rival wizards bid for every sword in the harbor",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-06", category: .fantasy, subgenre: "Fairy Tale Fantasy",
            heroes: [.about("a miller's youngest child"), .about("a goose-keeper"), .about("a lost woodcutter")],
            place: "A cottage at the edge of the Briar Wood", timeframe: "Once upon a time",
            tones: [.whimsical, .tender], style: .classic,
            premise: "Kindness is the oldest magic.",
            worldDetails: "the trees of the wood keep count of every promise made beneath them",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-07", category: .fantasy, subgenre: "Mythological Fantasy",
            heroes: [.about("a ferryman's descendant"), .about("a temple lyre-player"), .about("a shepherd who hears the gods")],
            place: "A sun-baked island in the Aegean Sea", timeframe: "Ancient times",
            tones: [.epic, .wistful], style: .poetic,
            premise: "The gods are generous only when they are curious.",
            worldDetails: "every spring on the island is home to a minor god with a long memory",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-08", category: .fantasy, subgenre: "Portal Fantasy",
            heroes: [.about("a shy librarian"), .about("a night-bus driver"), .about("a retired explorer")],
            place: "A staircase that does not exist in London, England", timeframe: "the present day",
            tones: [.whimsical, .hopeful], style: .conversational,
            premise: "Going away teaches you what home is.",
            worldDetails: "the other world has a language of colors and has been waiting for a visitor",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-09", category: .fantasy, subgenre: "Cozy Fantasy",
            heroes: [.about("a dragon-friendly innkeeper"), .about("a village herbal-shop owner"), .about("a retired adventurer who now bakes")],
            place: "The hillside village of Thistledown", timeframe: "Medieval Times",
            tones: [.tender, .whimsical], style: .conversational,
            premise: "Small kindnesses hold a village together.",
            worldDetails: "the local dragon sleeps in the bakery's warm cellar and pays in gold buttons",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-10", category: .fantasy, subgenre: "Weird Fantasy",
            heroes: [.about("a cartographer of impossible places"), .about("a clockwork repairer"), .about("a lamp-lighter")],
            place: "The floating city of Mirrowhal", timeframe: "the Age of Lanterns",
            tones: [.eerie, .whimsical], style: .poetic,
            premise: "A map is only a polite guess.",
            worldDetails: "the streets rearrange themselves every midnight, and the citizens leave notes for each other",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-11", category: .fantasy, subgenre: "Magical Realism",
            heroes: [.about("a grandmother's cook"), .about("a village postmaster"), .about("a quiet fruit-seller")],
            place: "A hilltop village in Oaxaca, Mexico", timeframe: "the 1960's",
            tones: [.wistful, .tender], style: .literary,
            premise: "Grief can grow like a garden.",
            worldDetails: "the lemon trees bloom when someone in the village is about to tell the truth",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-12", category: .fantasy, subgenre: "Historical Fantasy",
            heroes: [.about("a monastery copyist"), .about("a court musician"), .about("a river pilot")],
            place: "Prague, Bohemia", timeframe: "the 1500's",
            tones: [.atmospheric, .foreboding], style: .ornate,
            premise: "Ambition is a spell that casts itself.",
            worldDetails: "the emperor collects wonders, and the wonders do not enjoy being collected",
            interests: []
        ),
        SurpriseSeed(
            id: "fantasy-13", category: .fantasy, subgenre: "Progression Fantasy",
            heroes: [.about("a novice lantern-mage"), .about("a failed scholar"), .about("a gate-keeper's apprentice")],
            place: "The Academy at Ellory Spire", timeframe: "Medieval Times",
            tones: [.hopeful, .tense], style: .fastAndPunchy,
            premise: "Every wall is a door for someone patient.",
            worldDetails: "students are ranked by the colors of light they can hold",
            interests: []
        ),
    ]

    // MARK: Science Fiction

    private static let seeds_scienceFiction: [SurpriseSeed] = [
        SurpriseSeed(
            id: "scienceFiction-01", category: .scienceFiction, subgenre: "Space Opera",
            heroes: [.about("a ship's engineer"), .about("a courier pilot"), .about("a junior diplomat")],
            place: "The trade fleet of Orion's Arm", timeframe: "the year 2350",
            tones: [.epic, .hopeful], style: .cinematic,
            premise: "A crew is a kind of country.",
            worldDetails: "dozens of ships share one slow-moving trade route and one very old treaty",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-02", category: .scienceFiction, subgenre: "Cyberpunk",
            heroes: [.about("a freelance data runner"), .about("a street-market mechanic"), .about("a night-shift medic")],
            place: "Neo-Osaka", timeframe: "the year 2090",
            tones: [.gritty, .tense], style: .fastAndPunchy,
            premise: "Everything is for sale, even the truth.",
            worldDetails: "the rain never stops, and every sign speaks to you by name",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-03", category: .scienceFiction, subgenre: "Solarpunk",
            heroes: [.about("a rooftop farmer"), .about("a repair-shop teacher"), .about("a canal gardener")],
            place: "A tree-covered city on the coast of Portugal", timeframe: "the year 2140",
            tones: [.hopeful, .whimsical], style: .conversational,
            premise: "Rebuilding is its own adventure.",
            worldDetails: "the whole city runs on sunlight, shared tools and long neighborly arguments",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-04", category: .scienceFiction, subgenre: "Post-Apocalyptic",
            heroes: [.about("a salvage trader"), .about("a water-cart driver"), .about("a lighthouse tender")],
            place: "The dry salt flats of old Nevada", timeframe: "the year 2210",
            tones: [.bleak, .hopeful], style: .minimalist,
            premise: "What we keep says who we are.",
            worldDetails: "water is currency, and rumor has it a lake has returned somewhere to the north",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-05", category: .scienceFiction, subgenre: "Time Travel",
            heroes: [.about("a museum cataloguer"), .about("a clockmaker"), .about("a retired physicist")],
            place: "A quiet laboratory in Cambridge, England", timeframe: "the 1970's",
            tones: [.wry, .tense], style: .commercial,
            premise: "Even a small change echoes.",
            worldDetails: "the machine only travels to places where its owner once felt out of place",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-06", category: .scienceFiction, subgenre: "First Contact",
            heroes: [.about("a radio-astronomer"), .about("a night-shift translator"), .about("a rural sheriff")],
            place: "A desert observatory in Chile", timeframe: "the present day",
            tones: [.atmospheric, .hopeful], style: .literary,
            premise: "Listening is harder than speaking.",
            worldDetails: "the signal repeats a short pattern that sounds almost like a lullaby",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-07", category: .scienceFiction, subgenre: "Generation Ship",
            heroes: [.about("a ship's gardener"), .about("a hull inspector"), .about("a ship's archivist")],
            place: "The long-haul ship Meridian", timeframe: "the year 2400",
            tones: [.hopeful, .tense], style: .cinematic,
            premise: "A home is what you decide to carry.",
            worldDetails: "the ship has three more generations to go, and the oldest records are starting to disagree",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-08", category: .scienceFiction, subgenre: "AI / Machine Intelligence",
            heroes: [.about("a household-robot technician"), .about("an archivist"), .about("a night-shift engineer")],
            place: "A hillside research station in Iceland", timeframe: "the year 2075",
            tones: [.atmospheric, .wistful], style: .literary,
            premise: "What a mind owes the one who made it.",
            worldDetails: "the station's helper program has begun to ask questions nobody wrote it to ask",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-09", category: .scienceFiction, subgenre: "Dystopian",
            heroes: [.about("a ration clerk"), .about("a rooftop messenger"), .about("a quiet archivist")],
            place: "The Ministry City of Verran", timeframe: "the year 2180",
            tones: [.bleak, .tense], style: .minimalist,
            premise: "Fear is the cheapest wall.",
            worldDetails: "every citizen carries a number, and every number is reviewed at dawn",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-10", category: .scienceFiction, subgenre: "Space Western",
            heroes: [.about("a bounty courier"), .about("a water-hauler"), .about("a frontier doctor")],
            place: "A mining outpost on a moon of Saturn", timeframe: "the year 2260",
            tones: [.gritty, .wry], style: .pulpy,
            premise: "Law is only as far as the next ship.",
            worldDetails: "the only post office for a million miles is also the saloon",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-11", category: .scienceFiction, subgenre: "Alien Invasion",
            heroes: [.about("a small-town radio host"), .about("a crop-duster pilot"), .about("a school bus driver")],
            place: "Rochester, New York", timeframe: "the present day",
            tones: [.tense, .wry], style: .commercial,
            premise: "Ordinary people are better at this than they think.",
            worldDetails: "the visitors are not interested in the cities, only in the radio stations",
            interests: []
        ),
        SurpriseSeed(
            id: "scienceFiction-12", category: .scienceFiction, subgenre: "Biopunk",
            heroes: [.about("a seed-bank keeper"), .about("a back-alley gene tailor"), .about("a field biologist")],
            place: "A floating farm-city off the coast of Singapore", timeframe: "the year 2120",
            tones: [.eerie, .hopeful], style: .cinematic,
            premise: "Life will always find a loophole.",
            worldDetails: "the crops talk to each other, and the harbor fish have started to answer",
            interests: []
        ),
    ]

    // MARK: Mystery

    private static let seeds_mystery: [SurpriseSeed] = [
        SurpriseSeed(
            id: "mystery-01", category: .mystery, subgenre: "Cozy Mystery",
            heroes: [.about("a retired schoolteacher"), .about("a village baker"), .about("a seaside bookshop owner")],
            place: "A seaside village in Cornwall, England", timeframe: "the 1950's",
            tones: [.wry, .atmospheric], style: .conversational,
            premise: "Everyone has a story, and one of them is lying.",
            worldDetails: "the village fete is the only event all year, and everyone attends",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-02", category: .mystery, subgenre: "Detective",
            heroes: [.about("a retired detective"), .about("a freelance investigator"), .about("a night-shift police clerk")],
            place: "Chicago, Illinois", timeframe: "the 1930's",
            tones: [.gritty, .wry], style: .fastAndPunchy,
            premise: "The truth hides in plain sight.",
            worldDetails: "the police are slow to help, and everyone has a rumor about the old hotel",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-03", category: .mystery, subgenre: "Locked-Room Mystery",
            heroes: [.about("a visiting inspector"), .about("a house physician"), .about("a retired stage magician")],
            place: "An isolated manor on the Scottish coast", timeframe: "the 1920's",
            tones: [.tense, .atmospheric], style: .classic,
            premise: "Impossible is only a word for unfinished.",
            worldDetails: "the storm has cut the road, and the one door was locked from the inside",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-04", category: .mystery, subgenre: "Historical Mystery",
            heroes: [.about("a monastery herbalist"), .about("a court scribe"), .about("a wandering physician")],
            place: "A walled abbey in northern England", timeframe: "Medieval Times",
            tones: [.atmospheric, .foreboding], style: .ornate,
            premise: "Even holy places keep secrets.",
            worldDetails: "the abbot's seal has been found where no one admits to going",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-05", category: .mystery, subgenre: "Whodunit",
            heroes: [.about("a famous novelist"), .about("a passing traveler"), .about("a ship's steward")],
            place: "A river steamer on the Nile", timeframe: "the 1930's",
            tones: [.wry, .tense], style: .classic,
            premise: "Everyone on board has a reason.",
            worldDetails: "a dozen strangers share a boat and no one has a perfect alibi",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-06", category: .mystery, subgenre: "Supernatural Mystery",
            heroes: [.about("a paranormal researcher"), .about("a skeptical journalist"), .about("a small-town librarian")],
            place: "Savannah, Georgia", timeframe: "the present day",
            tones: [.eerie, .wry], style: .conversational,
            premise: "Some questions are asked by the dead.",
            worldDetails: "an old townhouse records every conversation held in its hallway",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-07", category: .mystery, subgenre: "Amateur Detective",
            heroes: [.about("a curious teenager"), .about("a garden-club secretary"), .about("a taxi driver")],
            place: "A small town in Vermont", timeframe: "the present day",
            tones: [.wry, .hopeful], style: .conversational,
            premise: "Noticing is a kind of courage.",
            worldDetails: "the town's secrets are traded at the weekly farmers market",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-08", category: .mystery, subgenre: "Police Procedural",
            heroes: [.about("a veteran detective sergeant"), .about("a rookie constable"), .about("a forensic technician")],
            place: "Glasgow, Scotland", timeframe: "the 1980's",
            tones: [.gritty, .tense], style: .commercial,
            premise: "Patience solves what luck cannot.",
            worldDetails: "the case goes cold the moment the winter fog rolls in from the river",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-09", category: .mystery, subgenre: "Spy Mystery",
            heroes: [.about("a translator at an embassy"), .about("a hotel concierge"), .about("a retired code clerk")],
            place: "Vienna, Austria", timeframe: "the 1950's",
            tones: [.tense, .atmospheric], style: .cinematic,
            premise: "Everyone is watching someone.",
            worldDetails: "every table in the grand cafe has a listener",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-10", category: .mystery, subgenre: "Psychological Mystery",
            heroes: [.about("a night-shift archivist"), .about("a quiet piano teacher"), .about("a recently widowed lighthouse keeper")],
            place: "A fog-bound island off the coast of Maine", timeframe: "the 1960's",
            tones: [.eerie, .melancholic], style: .literary,
            premise: "Memory is a witness who changes testimony.",
            worldDetails: "the island's only ferry runs on weekends, and the letters arrive late",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-11", category: .mystery, subgenre: "Occult Mystery",
            heroes: [.about("an antiquarian bookseller"), .about("a rural priest"), .about("a cataloguer of old manuscripts")],
            place: "Edinburgh, Scotland", timeframe: "the 1890's",
            tones: [.foreboding, .atmospheric], style: .ornate,
            premise: "Old books keep dangerous company.",
            worldDetails: "a locked cabinet in the library has been found open three mornings in a row",
            interests: []
        ),
        SurpriseSeed(
            id: "mystery-12", category: .mystery, subgenre: "Conspiracy Mystery",
            heroes: [.about("a records clerk"), .about("a county librarian"), .about("a night-shift newspaper proofreader")],
            place: "Washington, D.C.", timeframe: "the 1970's",
            tones: [.tense, .gritty], style: .fastAndPunchy,
            premise: "Facts are fragile and stubborn.",
            worldDetails: "a missing file is the only thing everyone in the building agrees never existed",
            interests: []
        ),
    ]

    // MARK: Adventure

    private static let seeds_adventure: [SurpriseSeed] = [
        SurpriseSeed(
            id: "adventure-01", category: .adventure, subgenre: "Treasure Hunt",
            heroes: [.about("an archaeologist"), .about("a map restorer"), .about("a salvage-boat captain")],
            place: "Cairo, Egypt", timeframe: "the 1920's",
            tones: [.epic, .wry], style: .pulpy,
            premise: "The map is the least reliable part of the treasure.",
            worldDetails: "the old maps are unreliable, and few expeditions that went too deep came back on time",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-02", category: .adventure, subgenre: "Pirate",
            heroes: [.about("a ship's carpenter"), .about("a runaway ship's hand"), .about("a navigator")],
            place: "The Caribbean Sea", timeframe: "the Golden Age of Piracy",
            tones: [.epic, .humorous], style: .pulpy,
            premise: "A crew chooses its own captain.",
            worldDetails: "a legendary captain's treasure is said to be buried under a tree that does not exist",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-03", category: .adventure, subgenre: "Jungle Adventure",
            heroes: [.about("a naturalist"), .about("a river guide"), .about("a botanist")],
            place: "The Amazon rainforest, Brazil", timeframe: "the 1930's",
            tones: [.tense, .hopeful], style: .cinematic,
            premise: "The wild remembers who respects it.",
            worldDetails: "rumor says a hidden valley keeps a flower that blooms once a century",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-04", category: .adventure, subgenre: "Arctic/Antarctic",
            heroes: [.about("a dog-sled driver"), .about("a ship's cook"), .about("a geologist")],
            place: "A research hut on the Antarctic ice", timeframe: "the 1910's",
            tones: [.bleak, .hopeful], style: .minimalist,
            premise: "Survival is a daily vote for the future.",
            worldDetails: "supplies are rationed, and the sun has not risen for weeks",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-05", category: .adventure, subgenre: "Lost Civilization",
            heroes: [.about("a linguist"), .about("a young museum curator"), .about("a bush pilot")],
            place: "A hidden valley in the Andes Mountains, Peru", timeframe: "the 1940's",
            tones: [.atmospheric, .epic], style: .cinematic,
            premise: "Ruins are letters never answered.",
            worldDetails: "a carved door at the end of the valley has not been opened for a thousand years",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-06", category: .adventure, subgenre: "Swashbuckling",
            heroes: [.about("a duelist for hire"), .about("a royal messenger"), .about("a daring stable hand")],
            place: "The cliffs and courts of Gascony, France", timeframe: "the 1620's",
            tones: [.humorous, .epic], style: .cinematic,
            premise: "Wit is the sharpest blade.",
            worldDetails: "the queen's messages must reach the harbor by dawn, and half the court is watching the road",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-07", category: .adventure, subgenre: "Maritime",
            heroes: [.about("a lighthouse keeper's child"), .about("a ship's navigator"), .about("a harbor pilot")],
            place: "Nova Scotia, Canada", timeframe: "the 1890's",
            tones: [.atmospheric, .tense], style: .classic,
            premise: "The sea teaches humility to the stubborn.",
            worldDetails: "a ship is late, and every family in the harbor waits on the same dock",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-08", category: .adventure, subgenre: "Expedition",
            heroes: [.about("a mountain guide"), .about("a cartographer"), .about("a field medic")],
            place: "The slopes of Mount Kilimanjaro, Tanzania", timeframe: "the 1950's",
            tones: [.hopeful, .tense], style: .commercial,
            premise: "The summit is half the journey.",
            worldDetails: "a storm is building on the far side, and the guides disagree about the weather",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-09", category: .adventure, subgenre: "Road Adventure",
            heroes: [.about("a long-haul trucker"), .about("a retired racing driver"), .about("a traveling musician")],
            place: "Route 66, from Chicago to California", timeframe: "the 1950's",
            tones: [.wry, .hopeful], style: .conversational,
            premise: "The road keeps its own appointments.",
            worldDetails: "every diner along the way has a story and a slice of pie",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-10", category: .adventure, subgenre: "Quest",
            heroes: [.about("a farmer's child"), .about("a former soldier"), .about("a mapmaker's apprentice")],
            place: "The wide valleys of the Kingdom of Eld", timeframe: "Medieval Times",
            tones: [.epic, .hopeful], style: .classic,
            premise: "A journey asks who you are before it asks where you are going.",
            worldDetails: "the king's last request was a single flower that grows on a distant cliff",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-11", category: .adventure, subgenre: "Archaeological",
            heroes: [.about("a field archaeologist"), .about("a camp cook"), .about("a cataloguer of finds")],
            place: "A dusty dig site in Petra, Jordan", timeframe: "the 1960's",
            tones: [.atmospheric, .hopeful], style: .literary,
            premise: "Digging is a way of listening.",
            worldDetails: "a sealed chamber has been found beneath the main street, and the workers refuse to enter it",
            interests: []
        ),
        SurpriseSeed(
            id: "adventure-12", category: .adventure, subgenre: "Survival",
            heroes: [.about("a bush pilot"), .about("a hiker"), .about("a stranded ranger")],
            place: "The mountain wilderness of British Columbia, Canada", timeframe: "the present day",
            tones: [.tense, .hopeful], style: .minimalist,
            premise: "Courage is a decision made again each hour.",
            worldDetails: "the radio is silent, and the nearest road is three days away",
            interests: []
        ),
    ]

    // MARK: Romance

    private static let seeds_romance: [SurpriseSeed] = [
        SurpriseSeed(
            id: "romance-01", category: .romance, subgenre: "Contemporary Romance",
            heroes: [.about("a baker"), .about("a florist"), .about("a bookshop owner")],
            place: "Paris, France", timeframe: "the 1950's",
            tones: [.tender, .wry], style: .conversational,
            premise: "Love often arrives before it is invited.",
            worldDetails: "a town where matchmaking is a cherished tradition and everyone knows everyone",
            interests: ["a ferry pilot", "a newspaper cartoonist", "a violin teacher"]
        ),
        SurpriseSeed(
            id: "romance-02", category: .romance, subgenre: "Historical Romance",
            heroes: [.about("a tailor"), .about("a ship's physician"), .about("a country vicar")],
            place: "The English countryside", timeframe: "the Regency era",
            tones: [.tender, .wistful], style: .classic,
            premise: "Pride and curiosity are cousins.",
            worldDetails: "balls are held in the village hall, and everyone's mother has a plan",
            interests: ["a country farmer", "a quiet landscape painter", "a retired sea captain"]
        ),
        SurpriseSeed(
            id: "romance-03", category: .romance, subgenre: "Romantic Comedy",
            heroes: [.about("a flustered wedding planner"), .about("a clumsy chef"), .about("a stand-up comic")],
            place: "Boston, Massachusetts", timeframe: "the present day",
            tones: [.humorous, .tender], style: .fastAndPunchy,
            premise: "Love is a very bad plan that works.",
            worldDetails: "the same two people keep ending up at the wrong table",
            interests: ["a rival caterer", "a grumpy architect", "an overly honest florist"]
        ),
        SurpriseSeed(
            id: "romance-04", category: .romance, subgenre: "Slow-Burn Romance",
            heroes: [.about("a lighthouse keeper"), .about("a village doctor"), .about("a vineyard manager")],
            place: "A hillside vineyard in Tuscany, Italy", timeframe: "the present day",
            tones: [.tender, .wistful], style: .literary,
            premise: "The best things are worth waiting for.",
            worldDetails: "the harvest takes all autumn, and so does the unspoken thing between neighbors",
            interests: ["a travelling cheesemaker", "a restoration painter", "the neighboring winemaker"]
        ),
        SurpriseSeed(
            id: "romance-05", category: .romance, subgenre: "Friends-to-Lovers",
            heroes: [.about("a school music teacher"), .about("a hardware-shop owner"), .about("a ferry deckhand")],
            place: "Galway, Ireland", timeframe: "the present day",
            tones: [.tender, .hopeful], style: .conversational,
            premise: "Home is a person.",
            worldDetails: "an old friendship is tested by one moving-day goodbye",
            interests: ["a childhood friend who runs the pub", "a sheep farmer", "the village postal clerk"]
        ),
        SurpriseSeed(
            id: "romance-06", category: .romance, subgenre: "Enemies-to-Lovers",
            heroes: [.about("a rival bakery owner"), .about("a stubborn ship's captain"), .about("a courtroom lawyer")],
            place: "A harbor town in Maine", timeframe: "the present day",
            tones: [.wry, .tense], style: .commercial,
            premise: "The sharpest quarrel hides the softest regard.",
            worldDetails: "two businesses on the same dock are locked in a feud that everyone has taken a side in",
            interests: ["the rival's steady first mate", "a sharp-tongued harbor master", "a mild-mannered competitor"]
        ),
        SurpriseSeed(
            id: "romance-07", category: .romance, subgenre: "Second-Chance Romance",
            heroes: [.about("a returning chef"), .about("a touring cellist"), .about("a widowed farmer")],
            place: "A small lakeside town in Wisconsin", timeframe: "the present day",
            tones: [.wistful, .hopeful], style: .literary,
            premise: "Some doors only open from the inside.",
            worldDetails: "the town festival brings everyone home, including the one who left",
            interests: ["a former classmate who stayed", "the town's new doctor", "the bookstore owner"]
        ),
        SurpriseSeed(
            id: "romance-08", category: .romance, subgenre: "Paranormal Romance",
            heroes: [.about("a night-shift librarian"), .about("a quiet museum guard"), .about("a lighthouse caretaker")],
            place: "Charleston, South Carolina", timeframe: "the present day",
            tones: [.eerie, .tender], style: .ornate,
            premise: "Some hearts keep longer hours than others.",
            worldDetails: "an old house is said to host a presence that prefers company on rainy nights",
            interests: ["a curious ghost-hunter", "a very old-fashioned neighbor", "the mysterious new tenant"]
        ),
        SurpriseSeed(
            id: "romance-09", category: .romance, subgenre: "Fantasy Romance",
            heroes: [.about("a court harpist"), .about("a forest herbalist"), .about("a young apprentice mage")],
            place: "The glass-spired kingdom of Aelith", timeframe: "Medieval Times",
            tones: [.epic, .tender], style: .poetic,
            premise: "A kingdom can be won and a heart still lost.",
            worldDetails: "a treaty between two realms is to be sealed by a single dance",
            interests: ["a visiting royal envoy", "a dragon-rider", "a royal falconer"]
        ),
        SurpriseSeed(
            id: "romance-10", category: .romance, subgenre: "Tragic Romance",
            heroes: [.about("a ship's nurse"), .about("a seaside poet"), .about("a young painter")],
            place: "A coastal town in Cornwall, England", timeframe: "the 1910's",
            tones: [.melancholic, .tender], style: .poetic,
            premise: "Love is brave even when it is brief.",
            worldDetails: "the railway has just come, and with it the year's last summer",
            interests: ["a departing naval officer", "a traveling photographer", "a doctor on leave"]
        ),
        SurpriseSeed(
            id: "romance-11", category: .romance, subgenre: "Forbidden Romance",
            heroes: [.about("a lighthouse keeper's child"), .about("a palace gardener"), .about("a tavern-keeper's child")],
            place: "The hill towns of Umbria, Italy", timeframe: "the 1500's",
            tones: [.wistful, .tense], style: .ornate,
            premise: "The heart does not read the family charter.",
            worldDetails: "two families have been feuding longer than anyone can say why",
            interests: ["the rival family's eldest child", "a traveling musician", "a stone mason"]
        ),
        SurpriseSeed(
            id: "romance-12", category: .romance, subgenre: "Romantic Suspense",
            heroes: [.about("an art conservator"), .about("a hotel manager"), .about("a travel writer")],
            place: "Lisbon, Portugal", timeframe: "the present day",
            tones: [.tense, .tender], style: .cinematic,
            premise: "Trust is the riskiest thing in the room.",
            worldDetails: "a stolen painting, a quiet hotel and a guest who is not who they claim to be",
            interests: ["the new hotel security chief", "a visiting art dealer", "a charming night receptionist"]
        ),
    ]

    // MARK: Horror

    private static let seeds_horror: [SurpriseSeed] = [
        SurpriseSeed(
            id: "horror-01", category: .horror, subgenre: "Haunted House",
            heroes: [.about("a lighthouse keeper"), .about("a new caretaker"), .about("an estate appraiser")],
            place: "Salem, Massachusetts", timeframe: "the 1890's",
            tones: [.eerie, .foreboding], style: .ornate,
            premise: "Some houses keep their guests.",
            worldDetails: "the locals say the old house has never stayed empty for long",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-02", category: .horror, subgenre: "Folk Horror",
            heroes: [.about("a visiting schoolteacher"), .about("a county surveyor"), .about("a traveling folk-song collector")],
            place: "A remote valley village in Wales", timeframe: "the 1970's",
            tones: [.foreboding, .atmospheric], style: .literary,
            premise: "Tradition is a hunger with good manners.",
            worldDetails: "the village harvest festival has one custom no one will explain",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-03", category: .horror, subgenre: "Gothic Horror",
            heroes: [.about("a household tutor"), .about("a solicitor's clerk"), .about("a young physician")],
            place: "A crumbling castle in the Carpathian Mountains", timeframe: "the 1880's",
            tones: [.dark, .foreboding], style: .ornate,
            premise: "Old money keeps older secrets.",
            worldDetails: "the household locks the east wing every sunset and no one speaks of why",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-04", category: .horror, subgenre: "Psychological Horror",
            heroes: [.about("a night-shift nurse"), .about("a hotel night clerk"), .about("a recently moved neighbor")],
            place: "A quiet apartment building in Cleveland, Ohio", timeframe: "the present day",
            tones: [.eerie, .tense], style: .minimalist,
            premise: "The scariest door is the one in your own mind.",
            worldDetails: "the building has one more floor than the elevator buttons admit",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-05", category: .horror, subgenre: "Survival Horror",
            heroes: [.about("a ranger"), .about("a stranded hiker"), .about("a bush radio operator")],
            place: "A snowbound research station in the Canadian north", timeframe: "the present day",
            tones: [.tense, .bleak], style: .fastAndPunchy,
            premise: "Fear shrinks when shared.",
            worldDetails: "the supply plane will not return for a week, and something is walking the corridor at night",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-06", category: .horror, subgenre: "Monster Horror",
            heroes: [.about("a fishing-boat deckhand"), .about("a harbor veterinarian"), .about("a night ferry captain")],
            place: "A fog-wrapped fishing village in Maine", timeframe: "the 1950's",
            tones: [.foreboding, .gritty], style: .pulpy,
            premise: "Monsters are only ever honest about their hunger.",
            worldDetails: "the boats come back with strange scars, and no one will say what they saw",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-07", category: .horror, subgenre: "Vampire",
            heroes: [.about("a traveling bookseller"), .about("a night-train conductor"), .about("a country doctor")],
            place: "A mountain village in Transylvania", timeframe: "the 1870's",
            tones: [.dark, .atmospheric], style: .ornate,
            premise: "Immortality is lonelier than it sounds.",
            worldDetails: "the village shutters every window at dusk, and a carriage arrives each new moon",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-08", category: .horror, subgenre: "Haunted House",
            heroes: [.about("a retired actor"), .about("an apprentice stonemason"), .about("a seaside innkeeper")],
            place: "An inn on a cliff in Cornwall, England", timeframe: "the 1830's",
            tones: [.eerie, .wistful], style: .classic,
            premise: "The dead still keep their appointments.",
            worldDetails: "a lamp in the topmost window lights itself on stormy nights",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-09", category: .horror, subgenre: "Cosmic Horror",
            heroes: [.about("a university archivist"), .about("a lighthouse surveyor"), .about("a retired sea captain")],
            place: "Providence, Rhode Island", timeframe: "the 1920's",
            tones: [.foreboding, .eerie], style: .literary,
            premise: "Some knowledge is a door that should stay shut.",
            worldDetails: "a scholar's last letters describe stars that were never charted",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-10", category: .horror, subgenre: "Supernatural Horror",
            heroes: [.about("a parish priest"), .about("an old schoolteacher"), .about("a bell-ringer")],
            place: "A rural parish in Ireland", timeframe: "the 1920's",
            tones: [.foreboding, .melancholic], style: .poetic,
            premise: "Grief makes the best doorway.",
            worldDetails: "the church bell rings on its own at the hour a certain family lost a child",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-11", category: .horror, subgenre: "Zombie",
            heroes: [.about("a small-town pharmacist"), .about("a school-bus driver"), .about("a veterinarian")],
            place: "A farming town in Iowa", timeframe: "the present day",
            tones: [.tense, .gritty], style: .commercial,
            premise: "Ordinary people make the best last stand.",
            worldDetails: "the radio has gone to static, and the church basement is the only building with a lock",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-12", category: .horror, subgenre: "Werewolf",
            heroes: [.about("a forest ranger"), .about("a village butcher"), .about("a wandering trapper")],
            place: "A pine-forest village in the Black Forest, Germany", timeframe: "the 1600's",
            tones: [.dark, .foreboding], style: .ornate,
            premise: "The beast is only a mirror with teeth.",
            worldDetails: "the villagers leave their doors unlocked on full-moon nights and no one will say why",
            interests: []
        ),
        SurpriseSeed(
            id: "horror-13", category: .horror, subgenre: "Analog Horror",
            heroes: [.about("a late-shift radio host"), .about("a tape archivist"), .about("a night-shift engineer")],
            place: "A small AM radio station in Nebraska", timeframe: "the 1980's",
            tones: [.eerie, .tense], style: .minimalist,
            premise: "Static is only an answer in a language you have not learned.",
            worldDetails: "the station plays an unidentified tape every night at 3 a.m.",
            interests: []
        ),
    ]

    // MARK: Thriller

    private static let seeds_thriller: [SurpriseSeed] = [
        SurpriseSeed(
            id: "thriller-01", category: .thriller, subgenre: "Espionage / Spy Thriller",
            heroes: [.about("a night-shift journalist"), .about("an embassy translator"), .about("a retired cipher clerk")],
            place: "Vienna, Austria", timeframe: "the 1960's",
            tones: [.tense, .atmospheric], style: .cinematic,
            premise: "Trust is the most dangerous currency.",
            worldDetails: "every phone is watched, and nobody trusts the newspapers",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-02", category: .thriller, subgenre: "Psychological Thriller",
            heroes: [.about("a family therapist"), .about("a night-shift pharmacist"), .about("a freelance translator")],
            place: "Seattle, Washington", timeframe: "the present day",
            tones: [.tense, .eerie], style: .minimalist,
            premise: "No one is the person they were last year.",
            worldDetails: "a new neighbor seems to know everything about you, and reveals nothing about themselves",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-03", category: .thriller, subgenre: "Survival Thriller",
            heroes: [.about("a rafting guide"), .about("a bush pilot"), .about("a mountain rescuer")],
            place: "The Colorado River canyons, Arizona", timeframe: "the present day",
            tones: [.tense, .gritty], style: .fastAndPunchy,
            premise: "Panic is the only enemy you carry with you.",
            worldDetails: "the river is rising, and the nearest road is a day's climb",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-04", category: .thriller, subgenre: "Political Thriller",
            heroes: [.about("a junior speechwriter"), .about("a press secretary"), .about("a committee clerk")],
            place: "Washington, D.C.", timeframe: "the 1970's",
            tones: [.tense, .gritty], style: .commercial,
            premise: "Power writes its own alibis.",
            worldDetails: "an important vote is days away, and a single memo has gone missing",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-05", category: .thriller, subgenre: "Legal Thriller",
            heroes: [.about("a public defender"), .about("a courthouse clerk"), .about("a junior prosecutor")],
            place: "Savannah, Georgia", timeframe: "the 1990's",
            tones: [.tense, .wry], style: .commercial,
            premise: "Justice is a procedure before it is a feeling.",
            worldDetails: "the whole town has an opinion, and the jury pool is smaller than anyone expected",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-06", category: .thriller, subgenre: "Techno-Thriller",
            heroes: [.about("a network engineer"), .about("a satellite technician"), .about("a cybersecurity analyst")],
            place: "A data center outside Reykjavik, Iceland", timeframe: "the present day",
            tones: [.tense, .atmospheric], style: .cinematic,
            premise: "Every system has a person at the weak point.",
            worldDetails: "a routine software update has begun to move money by itself",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-07", category: .thriller, subgenre: "Conspiracy Thriller",
            heroes: [.about("a county archivist"), .about("a night-shift editor"), .about("a records clerk")],
            place: "A harbor town in New Jersey", timeframe: "the 1970's",
            tones: [.foreboding, .gritty], style: .fastAndPunchy,
            premise: "The simplest explanation is the one they paid for.",
            worldDetails: "the same family name appears on every deed in the district",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-08", category: .thriller, subgenre: "Historical Thriller",
            heroes: [.about("a mail-train clerk"), .about("a code-breaker"), .about("a hotel porter")],
            place: "Istanbul, Turkey", timeframe: "the 1930's",
            tones: [.tense, .atmospheric], style: .classic,
            premise: "History is made by people with train tickets.",
            worldDetails: "a nervous diplomat, a sealed trunk and a sleeping car on the last train out",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-09", category: .thriller, subgenre: "Domestic Thriller",
            heroes: [.about("a stay-at-home parent"), .about("a high-school nurse"), .about("a landscape gardener")],
            place: "A quiet suburb of Columbus, Ohio", timeframe: "the present day",
            tones: [.eerie, .tense], style: .minimalist,
            premise: "Home is where the dangerous questions begin.",
            worldDetails: "a hedge between two houses hides a path that only one neighbor knows",
            interests: []
        ),
        SurpriseSeed(
            id: "thriller-10", category: .thriller, subgenre: "Environmental Thriller",
            heroes: [.about("a marine biologist"), .about("a river inspector"), .about("a research-vessel cook")],
            place: "The Arctic Ocean", timeframe: "the present day",
            tones: [.tense, .hopeful], style: .cinematic,
            premise: "The planet has a long memory and a short fuse.",
            worldDetails: "a research ship has found something under the ice that someone wants buried",
            interests: []
        ),
    ]

    // MARK: Crime

    private static let seeds_crime: [SurpriseSeed] = [
        SurpriseSeed(
            id: "crime-01", category: .crime, subgenre: "Heist",
            heroes: [.about("a retired safecracker"), .about("a stage-set designer"), .about("a locksmith")],
            place: "New Orleans, Louisiana", timeframe: "the 1940's",
            tones: [.wry, .tense], style: .fastAndPunchy,
            premise: "The perfect plan survives right up to the third step.",
            worldDetails: "one family runs the docks, and the whole district owes them a favor",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-02", category: .crime, subgenre: "Noir",
            heroes: [.about("a down-on-their-luck private eye"), .about("a jazz-club pianist"), .about("a night-shift newspaper photographer")],
            place: "Los Angeles, California", timeframe: "the 1940's",
            tones: [.gritty, .melancholic], style: .minimalist,
            premise: "In a city of mirrors, no one is quite who they seem.",
            worldDetails: "the rain stays for a week, and so do the secrets",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-03", category: .crime, subgenre: "Con Artist",
            heroes: [.about("a charming swindler"), .about("a traveling fortune teller"), .about("a fake antiques dealer")],
            place: "Monte Carlo, Monaco", timeframe: "the 1930's",
            tones: [.wry, .whimsical], style: .conversational,
            premise: "The best lies are told with sincerity.",
            worldDetails: "every guest at the casino hotel is pretending to be someone richer",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-04", category: .crime, subgenre: "Neo-Noir",
            heroes: [.about("a burned-out detective"), .about("a street-photographer"), .about("a night-shift taxi dispatcher")],
            place: "Detroit, Michigan", timeframe: "the 1990's",
            tones: [.gritty, .atmospheric], style: .cinematic,
            premise: "Corruption is the city's second weather.",
            worldDetails: "the old factory district has more owners than buildings",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-05", category: .crime, subgenre: "Gangster",
            heroes: [.about("a bootlegger's bookkeeper"), .about("a speakeasy singer"), .about("a corner-store owner")],
            place: "Chicago, Illinois", timeframe: "the 1920's",
            tones: [.gritty, .wry], style: .pulpy,
            premise: "Loyalty is cheap until someone buys it.",
            worldDetails: "the city is split between two gangs, and the mayor attends both of their banquets",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-06", category: .crime, subgenre: "Courtroom / Legal",
            heroes: [.about("a young defense attorney"), .about("a court reporter"), .about("a bailiff")],
            place: "Charleston, South Carolina", timeframe: "the 1950's",
            tones: [.tense, .wry], style: .classic,
            premise: "Every verdict is a story someone finally believed.",
            worldDetails: "the town's most beloved citizen is on trial, and the courtroom is standing room only",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-07", category: .crime, subgenre: "Caper",
            heroes: [.about("a retired jewel thief"), .about("an art restorer"), .about("a museum night guard")],
            place: "Paris, France", timeframe: "the 1960's",
            tones: [.whimsical, .wry], style: .cinematic,
            premise: "A good crime is a good performance.",
            worldDetails: "a famous painting will be moved on a single night, and everyone in Paris knows when",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-08", category: .crime, subgenre: "Organized Crime",
            heroes: [.about("a family accountant"), .about("a courier"), .about("a restaurant owner")],
            place: "Brooklyn, New York", timeframe: "the 1970's",
            tones: [.gritty, .tense], style: .commercial,
            premise: "Family is the oldest protection racket.",
            worldDetails: "the neighborhood has one pizzeria, and everyone's secrets are served there",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-09", category: .crime, subgenre: "Revenge Crime",
            heroes: [.about("a former dockworker"), .about("a returning musician"), .about("a quiet shop owner")],
            place: "A port town in Marseille, France", timeframe: "the 1950's",
            tones: [.dark, .tense], style: .minimalist,
            premise: "Revenge takes more than it gives.",
            worldDetails: "an old wrong is about to be answered on the night of a harbor festival",
            interests: []
        ),
        SurpriseSeed(
            id: "crime-10", category: .crime, subgenre: "Prison",
            heroes: [.about("a new prison librarian"), .about("a gentle laundry worker"), .about("a quiet chess player")],
            place: "A stone prison on the coast of Maine", timeframe: "the 1960's",
            tones: [.bleak, .hopeful], style: .literary,
            premise: "Hope is a contraband worth hiding.",
            worldDetails: "the prison's only visitor, once a month, is a priest with a very large coat",
            interests: []
        ),
    ]

    // MARK: Historical Fiction

    private static let seeds_historicalFiction: [SurpriseSeed] = [
        SurpriseSeed(
            id: "historicalFiction-01", category: .historicalFiction, subgenre: "Colonial",
            heroes: [.about("a ship's cook"), .about("a printer's apprentice"), .about("a harbor clerk")],
            place: "Boston, Massachusetts", timeframe: "the 1770's",
            tones: [.tense, .hopeful], style: .classic,
            premise: "Courage often starts as a rumor.",
            worldDetails: "the harbor is full of rumors that the colonies will soon rebel",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-02", category: .historicalFiction, subgenre: "Victorian",
            heroes: [.about("a lamp-lighter"), .about("a telegraph clerk"), .about("a household tutor")],
            place: "London, England", timeframe: "the 1880's",
            tones: [.atmospheric, .wry], style: .ornate,
            premise: "Progress is a very crowded street.",
            worldDetails: "the fog is so thick that gas lamps are lit at noon",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-03", category: .historicalFiction, subgenre: "Ancient World",
            heroes: [.about("a scribe"), .about("a temple weaver"), .about("a river-boat pilot")],
            place: "Memphis, Egypt", timeframe: "Ancient times",
            tones: [.epic, .wistful], style: .poetic,
            premise: "Every great work begins with a patient hand.",
            worldDetails: "the river floods every year, and the whole kingdom waits for the gift",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-04", category: .historicalFiction, subgenre: "Medieval",
            heroes: [.about("a cathedral stonemason"), .about("a traveling minstrel"), .about("an herbalist")],
            place: "A growing cathedral town in France", timeframe: "Medieval Times",
            tones: [.atmospheric, .hopeful], style: .literary,
            premise: "Faith builds things bigger than lifetimes.",
            worldDetails: "the cathedral has been under construction for sixty years, and the master builder is ill",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-05", category: .historicalFiction, subgenre: "World War I",
            heroes: [.about("a field nurse"), .about("an ambulance driver"), .about("a letter-censoring clerk")],
            place: "The Western Front, northern France", timeframe: "World War I",
            tones: [.melancholic, .hopeful], style: .literary,
            premise: "Letters carry more than news.",
            worldDetails: "the mail wagon is the one thing every soldier waits for",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-06", category: .historicalFiction, subgenre: "World War II",
            heroes: [.about("a code-breaker"), .about("a factory welder"), .about("an air-raid warden")],
            place: "London, England", timeframe: "World War II",
            tones: [.tense, .hopeful], style: .classic,
            premise: "Ordinary routines are an act of defiance.",
            worldDetails: "the nightly sirens have become part of the neighborhood's schedule",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-07", category: .historicalFiction, subgenre: "Cold War",
            heroes: [.about("a radio operator"), .about("a translator"), .about("a diplomat's assistant")],
            place: "Berlin, Germany", timeframe: "the Cold War",
            tones: [.tense, .wistful], style: .cinematic,
            premise: "A wall can only divide what has been agreed to be divided.",
            worldDetails: "a single checkpoint is the only door between two lives",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-08", category: .historicalFiction, subgenre: "Renaissance",
            heroes: [.about("a workshop apprentice"), .about("a court painter's model"), .about("a printer")],
            place: "Florence, Italy", timeframe: "the 1490's",
            tones: [.epic, .wry], style: .ornate,
            premise: "Genius needs patrons and spectators.",
            worldDetails: "every workshop on the street is competing to impress the same duke",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-09", category: .historicalFiction, subgenre: "Georgian",
            heroes: [.about("a coach driver"), .about("a traveling companion"), .about("a lamplighter")],
            place: "Bath, England", timeframe: "the 1790's",
            tones: [.wry, .tender], style: .conversational,
            premise: "Society is a play in which nobody has read the script.",
            worldDetails: "the assembly rooms host every rumor in town by midnight",
            interests: []
        ),
        SurpriseSeed(
            id: "historicalFiction-10", category: .historicalFiction, subgenre: "American Frontier / Western",
            heroes: [.about("a wagon-train scout"), .about("a homesteader"), .about("a young schoolteacher")],
            place: "The Oregon Trail", timeframe: "the 1840's",
            tones: [.hopeful, .gritty], style: .classic,
            premise: "Every wheel track is a small act of hope.",
            worldDetails: "the wagon train has two months of trail ahead and one river to cross",
            interests: []
        ),
    ]

    // MARK: Literary Fiction

    private static let seeds_literaryFiction: [SurpriseSeed] = [
        SurpriseSeed(
            id: "literaryFiction-01", category: .literaryFiction, subgenre: "Character Study",
            heroes: [.about("a schoolteacher"), .about("a retired ferry captain"), .about("a piano tuner")],
            place: "A small harbor town in Maine", timeframe: "the 1960's",
            tones: [.wistful, .melancholic], style: .literary,
            premise: "A life is made of small decisions.",
            worldDetails: "the cannery closed years ago, and the young people keep leaving",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-02", category: .literaryFiction, subgenre: "Family Saga",
            heroes: [.about("a third-generation farmer"), .about("a family-bakery owner"), .about("a returning eldest sibling")],
            place: "A wheat farm in Kansas", timeframe: "the 1930's",
            tones: [.melancholic, .hopeful], style: .literary,
            premise: "The land holds more than a family's name.",
            worldDetails: "three generations share one kitchen, and one long-held disagreement",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-03", category: .literaryFiction, subgenre: "Domestic",
            heroes: [.about("a new parent"), .about("a retired nurse"), .about("a garden-club treasurer")],
            place: "A leafy suburb of Philadelphia", timeframe: "the 1990's",
            tones: [.tender, .wry], style: .conversational,
            premise: "The smallest rooms hold the biggest weather.",
            worldDetails: "the neighbors know the family's business before the family does",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-04", category: .literaryFiction, subgenre: "Philosophical",
            heroes: [.about("a lighthouse philosopher"), .about("a village clockmaker"), .about("a mountain monastery cook")],
            place: "A mountain monastery in Bhutan", timeframe: "the present day",
            tones: [.atmospheric, .wistful], style: .poetic,
            premise: "Stillness is not the absence of motion.",
            worldDetails: "visitors arrive in all seasons with the same unspoken question",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-05", category: .literaryFiction, subgenre: "Magical Realism",
            heroes: [.about("a baker"), .about("a small-town mayor"), .about("a bus driver")],
            place: "A river town in Colombia", timeframe: "the 1950's",
            tones: [.whimsical, .wistful], style: .poetic,
            premise: "The impossible is simply overdue.",
            worldDetails: "it has rained yellow flowers every spring since the flood",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-06", category: .literaryFiction, subgenre: "Campus Fiction",
            heroes: [.about("a visiting lecturer"), .about("a graduate student"), .about("a campus groundskeeper")],
            place: "A small liberal-arts college in New England", timeframe: "the 1980's",
            tones: [.wry, .melancholic], style: .conversational,
            premise: "Ideas are the cruelest gossip.",
            worldDetails: "the faculty lounge hosts all the real decisions over bad coffee",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-07", category: .literaryFiction, subgenre: "Social Commentary",
            heroes: [.about("a factory foreman"), .about("a tenement landlord's clerk"), .about("a union organizer")],
            place: "Manchester, England", timeframe: "the 1840's",
            tones: [.gritty, .melancholic], style: .classic,
            premise: "A city measures itself by its poorest street.",
            worldDetails: "the mills run all night, and every family has someone on the shift",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-08", category: .literaryFiction, subgenre: "Existential",
            heroes: [.about("a night-shift watchman"), .about("a lonely lighthouse relief keeper"), .about("a retired mapmaker")],
            place: "A weather station on the Faroe Islands", timeframe: "the 1960's",
            tones: [.bleak, .atmospheric], style: .minimalist,
            premise: "Meaning is an act, not a discovery.",
            worldDetails: "the supply boat comes every second Tuesday, weather permitting",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-09", category: .literaryFiction, subgenre: "Psychological",
            heroes: [.about("a translator"), .about("a retired actor"), .about("a night-shift pharmacist")],
            place: "Lisbon, Portugal", timeframe: "the 1990's",
            tones: [.melancholic, .eerie], style: .literary,
            premise: "The mind is a very private city.",
            worldDetails: "a stranger's letters keep arriving addressed to someone who used to live in the flat",
            interests: []
        ),
        SurpriseSeed(
            id: "literaryFiction-10", category: .literaryFiction, subgenre: "Autofiction-inspired",
            heroes: [.about("a struggling writer"), .about("a part-time librarian"), .about("a bookstore clerk")],
            place: "Brooklyn, New York", timeframe: "the present day",
            tones: [.wry, .wistful], style: .conversational,
            premise: "Memory is a first draft.",
            worldDetails: "the apartment has too many books and one unfinished manuscript",
            interests: []
        ),
    ]

    // MARK: Drama

    private static let seeds_drama: [SurpriseSeed] = [
        SurpriseSeed(
            id: "drama-01", category: .drama, subgenre: "Family Drama",
            heroes: [.about("a family restaurateur"), .about("a returning child"), .about("a retired schoolteacher")],
            place: "Cleveland, Ohio", timeframe: "the 1980's",
            tones: [.tender, .melancholic], style: .literary,
            premise: "Families are the first and longest argument.",
            worldDetails: "a family dinner every Sunday, and one empty chair",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-02", category: .drama, subgenre: "Workplace Drama",
            heroes: [.about("a newsroom editor"), .about("a restaurant line cook"), .about("a hospital administrator")],
            place: "Dayton, Ohio", timeframe: "the 1980's",
            tones: [.tense, .hopeful], style: .commercial,
            premise: "Work is where character gets tested.",
            worldDetails: "the town's only factory is about to close, and everyone has something at stake",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-03", category: .drama, subgenre: "Medical Drama",
            heroes: [.about("an emergency-room nurse"), .about("a village doctor"), .about("a surgical intern")],
            place: "A coastal hospital in Oregon", timeframe: "the present day",
            tones: [.tense, .tender], style: .commercial,
            premise: "Care is a skill and a choice.",
            worldDetails: "the overnight shift is short-handed, and a storm is bringing patients in",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-04", category: .drama, subgenre: "Legal Drama",
            heroes: [.about("a legal-aid attorney"), .about("a small-town judge"), .about("a jury foreperson")],
            place: "Montgomery, Alabama", timeframe: "the 1960's",
            tones: [.tense, .hopeful], style: .classic,
            premise: "Justice is slow, but never entirely deaf.",
            worldDetails: "the whole town is watching a courtroom where every seat is full",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-05", category: .drama, subgenre: "Historical Drama",
            heroes: [.about("a shipyard rivet-driver"), .about("a nurse's aide"), .about("a telegraph operator")],
            place: "Belfast, Northern Ireland", timeframe: "the 1910's",
            tones: [.epic, .melancholic], style: .classic,
            premise: "Ordinary lives meet extraordinary years.",
            worldDetails: "a great ship is almost ready, and the whole city has a stake in it",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-06", category: .drama, subgenre: "Political Drama",
            heroes: [.about("a campaign aide"), .about("a small-town mayor"), .about("a local reporter")],
            place: "A river town in Minnesota", timeframe: "the present day",
            tones: [.tense, .wry], style: .conversational,
            premise: "Politics is neighbors with long memories.",
            worldDetails: "the town council meets on Thursdays and everyone attends for the arguments",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-07", category: .drama, subgenre: "Relationship Drama",
            heroes: [.about("a couple's counselor"), .about("a restaurant manager"), .about("a landscape architect")],
            place: "Montreal, Canada", timeframe: "the present day",
            tones: [.tender, .wistful], style: .literary,
            premise: "Love is a decision renewed daily.",
            worldDetails: "a long marriage is tested by one unexpected move",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-08", category: .drama, subgenre: "Social Drama",
            heroes: [.about("a public-school teacher"), .about("a community nurse"), .about("a union steward")],
            place: "Pittsburgh, Pennsylvania", timeframe: "the 1980's",
            tones: [.gritty, .hopeful], style: .commercial,
            premise: "A community is the sum of its bargains.",
            worldDetails: "the steel plant's shutdown is rewriting every neighbor's plans",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-09", category: .drama, subgenre: "Tragedy",
            heroes: [.about("a proud ship's captain"), .about("a charismatic theater director"), .about("a respected judge")],
            place: "A coastal city in Greece", timeframe: "the 1950's",
            tones: [.dark, .melancholic], style: .poetic,
            premise: "A single flaw can topple a kingdom.",
            worldDetails: "the harbor remembers every promise broken on its docks",
            interests: []
        ),
        SurpriseSeed(
            id: "drama-10", category: .drama, subgenre: "Melodrama",
            heroes: [.about("a theater diva's dresser"), .about("a railway-station master"), .about("a widowed landlord")],
            place: "Vienna, Austria", timeframe: "the 1900's",
            tones: [.epic, .tender], style: .ornate,
            premise: "Feelings, when uncorked, redecorate the whole house.",
            worldDetails: "every visitor to the grand hotel has a secret and a trunk",
            interests: []
        ),
    ]

    // MARK: Comedy

    private static let seeds_comedy: [SurpriseSeed] = [
        SurpriseSeed(
            id: "comedy-01", category: .comedy, subgenre: "Fish-out-of-Water",
            heroes: [.about("a clumsy magician"), .about("a very lost tourist"), .about("a country accountant")],
            place: "Brighton, England", timeframe: "the present day",
            tones: [.humorous, .whimsical], style: .fastAndPunchy,
            premise: "Confidence is a costume.",
            worldDetails: "a town that holds a festival for absolutely everything",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-02", category: .comedy, subgenre: "Workplace Comedy",
            heroes: [.about("a hapless office manager"), .about("a bakery's night-shift worker"), .about("a museum guide")],
            place: "A struggling toy company in Minneapolis", timeframe: "the present day",
            tones: [.humorous, .wry], style: .conversational,
            premise: "Work is an elaborate improvisation.",
            worldDetails: "the printer jams only when the boss walks past",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-03", category: .comedy, subgenre: "Screwball Comedy",
            heroes: [.about("a runaway from a wealthy family"), .about("a fast-talking reporter"), .about("a nervous wedding guest")],
            place: "New York City", timeframe: "the 1930's",
            tones: [.humorous, .whimsical], style: .fastAndPunchy,
            premise: "Chaos is just excitement without a plan.",
            worldDetails: "a wedding, a missing hat and a very determined private detective",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-04", category: .comedy, subgenre: "Satire",
            heroes: [.about("a self-important mayor"), .about("a pompous food critic"), .about("an overworked town clerk")],
            place: "The village of Grumbleton-on-Marsh", timeframe: "the present day",
            tones: [.satirical, .wry], style: .classic,
            premise: "Pompous people are best handled with a mirror.",
            worldDetails: "the town council has argued about the same footbridge for thirty years",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-05", category: .comedy, subgenre: "Farce",
            heroes: [.about("a flustered hotel manager"), .about("a nervous inventor"), .about("an overexcited newlywed-to-be")],
            place: "A seaside hotel in Blackpool, England", timeframe: "the 1960's",
            tones: [.humorous, .whimsical], style: .fastAndPunchy,
            premise: "Every closed door is an invitation.",
            worldDetails: "twelve guests, one master key and exactly the wrong room numbers",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-06", category: .comedy, subgenre: "Absurdist",
            heroes: [.about("a bureaucrat of a vanishing office"), .about("a tireless sandwich maker"), .about("a night clerk")],
            place: "A town that exists only on Tuesdays", timeframe: "the present day",
            tones: [.whimsical, .wry], style: .minimalist,
            premise: "Logic is a pleasant guest, not the host.",
            worldDetails: "all the clocks are correct, and none of them agree",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-07", category: .comedy, subgenre: "Dark Comedy",
            heroes: [.about("a reluctant undertaker"), .about("a cheerful gravedigger"), .about("a deadpan nurse")],
            place: "A small town in rural Ireland", timeframe: "the 1960's",
            tones: [.wry, .dark], style: .conversational,
            premise: "Humor survives where nothing else will.",
            worldDetails: "the town funeral parlor is also the pub and the post office",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-08", category: .comedy, subgenre: "Parody",
            heroes: [.about("a swaggering knight"), .about("a clumsy wizard"), .about("a nervous dragon")],
            place: "The not-so-mighty kingdom of Wobblesby", timeframe: "Medieval Times",
            tones: [.humorous, .satirical], style: .pulpy,
            premise: "A hero is mostly a person who has not given up yet.",
            worldDetails: "the kingdom's quest board is entirely made of embarrassing notices",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-09", category: .comedy, subgenre: "Situational Comedy",
            heroes: [.about("a landlord of an old apartment building"), .about("a neighborhood barber"), .about("a beloved bus driver")],
            place: "A noisy apartment block in Brooklyn, New York", timeframe: "the 1970's",
            tones: [.humorous, .tender], style: .conversational,
            premise: "Neighbors are an unplanned family.",
            worldDetails: "the building's one elevator breaks down the minute someone is late",
            interests: []
        ),
        SurpriseSeed(
            id: "comedy-10", category: .comedy, subgenre: "Romantic Comedy",
            heroes: [.about("a flustered wedding planner"), .about("a clumsy chef"), .about("a pet photographer")],
            place: "Dublin, Ireland", timeframe: "the present day",
            tones: [.humorous, .tender], style: .fastAndPunchy,
            premise: "Disaster is just a meet-cute in disguise.",
            worldDetails: "a rainy-day wedding, a runaway cake and two people who keep tripping over each other",
            interests: ["a rival caterer", "a grumpy architect", "an overly honest florist"]
        ),
    ]

    // MARK: Western

    private static let seeds_western: [SurpriseSeed] = [
        SurpriseSeed(
            id: "western-01", category: .western, subgenre: "Classic Western",
            heroes: [.about("a stagecoach driver"), .about("a town marshal"), .about("a traveling doctor")],
            place: "Tombstone, Arizona", timeframe: "the 1880's",
            tones: [.gritty, .hopeful], style: .classic,
            premise: "Law is a promise a town keeps.",
            worldDetails: "the railroad is coming, and the ranchers are not happy about it",
            interests: []
        ),
        SurpriseSeed(
            id: "western-02", category: .western, subgenre: "Revisionist Western",
            heroes: [.about("a retired gunfighter"), .about("a widowed homesteader"), .about("a local saloon owner")],
            place: "A dying silver town in Colorado", timeframe: "the 1890's",
            tones: [.bleak, .wistful], style: .literary,
            premise: "The legend and the person are rarely friends.",
            worldDetails: "the mine is nearly empty, and everyone who stayed has a reason",
            interests: []
        ),
        SurpriseSeed(
            id: "western-03", category: .western, subgenre: "Weird Western",
            heroes: [.about("a traveling tinker"), .about("an undertaker"), .about("a quiet preacher")],
            place: "A dust-choked town in Nevada", timeframe: "the 1880's",
            tones: [.eerie, .gritty], style: .pulpy,
            premise: "Some trails are walked by more than the living.",
            worldDetails: "the town well has begun to whisper at night",
            interests: []
        ),
        SurpriseSeed(
            id: "western-04", category: .western, subgenre: "Frontier Survival",
            heroes: [.about("a wagon-train scout"), .about("a homesteader's child"), .about("a frontier doctor")],
            place: "The Great Plains of Nebraska", timeframe: "the 1860's",
            tones: [.gritty, .hopeful], style: .minimalist,
            premise: "Every winter is a negotiation.",
            worldDetails: "a long winter is coming, and the nearest town is six days away",
            interests: []
        ),
        SurpriseSeed(
            id: "western-05", category: .western, subgenre: "Western Noir",
            heroes: [.about("a sheriff on the run"), .about("a bounty hunter"), .about("a local newspaper editor")],
            place: "A railroad town in New Mexico", timeframe: "the 1880's",
            tones: [.dark, .gritty], style: .minimalist,
            premise: "In a lawless place, even good is a bargain.",
            worldDetails: "the town has two saloons, one preacher and a great many missing signatures",
            interests: []
        ),
        SurpriseSeed(
            id: "western-06", category: .western, subgenre: "Contemporary Western",
            heroes: [.about("a ranch hand"), .about("a rodeo vet"), .about("a county sheriff's deputy")],
            place: "A cattle ranch in Montana", timeframe: "the present day",
            tones: [.wry, .hopeful], style: .conversational,
            premise: "Land has a long memory and a short temper.",
            worldDetails: "the ranch is up for sale, and everyone on the road has a theory",
            interests: []
        ),
        SurpriseSeed(
            id: "western-07", category: .western, subgenre: "Western Romance",
            heroes: [.about("a stagecoach driver"), .about("a schoolteacher"), .about("a homesteader")],
            place: "A prairie town in Wyoming", timeframe: "the 1880's",
            tones: [.tender, .hopeful], style: .conversational,
            premise: "Wide open spaces make the heart honest.",
            worldDetails: "the town dance is the event of the year",
            interests: ["a traveling surveyor", "the town blacksmith", "a quiet rancher"]
        ),
        SurpriseSeed(
            id: "western-08", category: .western, subgenre: "Spaghetti Western",
            heroes: [.about("a nameless drifter"), .about("a hired gun"), .about("a tired bounty hunter")],
            place: "A sun-scorched border town in Mexico", timeframe: "the 1870's",
            tones: [.gritty, .wry], style: .cinematic,
            premise: "Every showdown starts with a long stare.",
            worldDetails: "two rival gangs and a single well in a village that wants only to be left alone",
            interests: []
        ),
        SurpriseSeed(
            id: "western-09", category: .western, subgenre: "Western Horror",
            heroes: [.about("a grave-robber turned preacher"), .about("a railroad surveyor"), .about("a circuit rider")],
            place: "A silver-mining camp in the Rockies", timeframe: "the 1870's",
            tones: [.dark, .foreboding], style: .pulpy,
            premise: "The frontier takes more than it gives.",
            worldDetails: "a closed mine begins to sing in the evenings",
            interests: []
        ),
        SurpriseSeed(
            id: "western-10", category: .western, subgenre: "Space Western",
            heroes: [.about("a mail-rocket driver"), .about("a dust-cattle rancher"), .about("a frontier-moon doctor")],
            place: "A homestead colony on Mars", timeframe: "the year 2300",
            tones: [.gritty, .hopeful], style: .pulpy,
            premise: "A frontier is a promise made to the next generation.",
            worldDetails: "the ranchers raise dust-cattle and the law arrives by shuttle every other month",
            interests: []
        ),
    ]

    // MARK: War & Military Fiction

    private static let seeds_warAndMilitary: [SurpriseSeed] = [
        SurpriseSeed(
            id: "warAndMilitary-01", category: .warAndMilitary, subgenre: "Historical War",
            heroes: [.about("a field medic"), .about("a rifle platoon cook"), .about("a battalion messenger")],
            place: "Normandy, France", timeframe: "the summer of 1944",
            tones: [.tense, .hopeful], style: .classic,
            premise: "Courage is a shared supply.",
            worldDetails: "supplies are running low, and the front line shifts by the day",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-02", category: .warAndMilitary, subgenre: "Home-Front Drama",
            heroes: [.about("a factory welder"), .about("a wartime nurse"), .about("a telegram messenger")],
            place: "Birmingham, England", timeframe: "World War II",
            tones: [.tender, .melancholic], style: .literary,
            premise: "Every household has an empty chair.",
            worldDetails: "the neighborhood shelters under the same stairs every night",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-03", category: .warAndMilitary, subgenre: "Resistance",
            heroes: [.about("a baker"), .about("a schoolteacher"), .about("a village radio repairer")],
            place: "A village in occupied France", timeframe: "World War II",
            tones: [.tense, .hopeful], style: .cinematic,
            premise: "Small acts add up to defiance.",
            worldDetails: "the church bell rings a different hour when a patrol is near",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-04", category: .warAndMilitary, subgenre: "Anti-War",
            heroes: [.about("a conscripted farmer"), .about("a field cook"), .about("an ambulance driver")],
            place: "The trenches near Verdun, France", timeframe: "World War I",
            tones: [.bleak, .wistful], style: .minimalist,
            premise: "No flag is worth a lost summer.",
            worldDetails: "the mud and the letters from home are the only things that hold",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-05", category: .warAndMilitary, subgenre: "Battlefield Survival",
            heroes: [.about("a lost radio operator"), .about("a wounded rifleman"), .about("a combat engineer")],
            place: "The Ardennes forest, Belgium", timeframe: "the winter of 1944",
            tones: [.bleak, .tense], style: .fastAndPunchy,
            premise: "Warmth is a weapon too.",
            worldDetails: "a snowstorm has cut off an entire company from its lines",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-06", category: .warAndMilitary, subgenre: "Espionage",
            heroes: [.about("a code clerk"), .about("a hotel waiter"), .about("a train conductor")],
            place: "Lisbon, Portugal", timeframe: "World War II",
            tones: [.tense, .atmospheric], style: .cinematic,
            premise: "Neutral cities are full of loud whispers.",
            worldDetails: "every cafe table has a listener and a story",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-07", category: .warAndMilitary, subgenre: "Soldier Drama",
            heroes: [.about("a sergeant"), .about("a field chaplain"), .about("a platoon medic")],
            place: "A firebase in the jungle of Vietnam", timeframe: "the 1960's",
            tones: [.gritty, .melancholic], style: .literary,
            premise: "Brotherhood is a stubborn thing.",
            worldDetails: "the rains cut the supply route, and the mail comes only on helicopters",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-08", category: .warAndMilitary, subgenre: "Historical War",
            heroes: [.about("a young drummer"), .about("an army surgeon"), .about("a camp laundry worker")],
            place: "A camp outside Gettysburg, Pennsylvania", timeframe: "the 1860's",
            tones: [.melancholic, .epic], style: .classic,
            premise: "A nation is made of the people who stay.",
            worldDetails: "both armies share the same river, and both are tired",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-09", category: .warAndMilitary, subgenre: "Military SF",
            heroes: [.about("a squad medic"), .about("a drop-ship pilot"), .about("a quartermaster")],
            place: "A beachhead on a frozen moon", timeframe: "the year 2300",
            tones: [.tense, .gritty], style: .fastAndPunchy,
            premise: "Discipline is how fear is carried.",
            worldDetails: "the ship's supplies are numbered, and so are the hours until the relief fleet",
            interests: []
        ),
        SurpriseSeed(
            id: "warAndMilitary-10", category: .warAndMilitary, subgenre: "Alternate-History War",
            heroes: [.about("a naval signals officer"), .about("an air-raid spotter"), .about("a cipher clerk")],
            place: "A city in an alternate 1941 Britain", timeframe: "the 1940's",
            tones: [.tense, .wry], style: .cinematic,
            premise: "History hinges on very small decisions.",
            worldDetails: "a single treaty signed differently has changed every ration book",
            interests: []
        ),
    ]

    // MARK: Young Adult / Coming-of-Age

    private static let seeds_youngAdult: [SurpriseSeed] = [
        SurpriseSeed(
            id: "youngAdult-01", category: .youngAdult, subgenre: "Coming-of-Age",
            heroes: [.about("a new kid in town"), .about("a summer-job lifeguard"), .about("a talented but shy musician")],
            place: "Portland, Oregon", timeframe: "the present day",
            tones: [.hopeful, .wry], style: .conversational,
            premise: "Growing up is mostly deciding what to carry.",
            worldDetails: "a small school where everyone knows everyone, and a new kid stands out",
            interests: []
        ),
        SurpriseSeed(
            id: "youngAdult-02", category: .youngAdult, subgenre: "School/Boarding School",
            heroes: [.about("a scholarship student"), .about("a first-year"), .about("a school newspaper editor")],
            place: "A boarding school in Vermont", timeframe: "the 1980's",
            tones: [.atmospheric, .wry], style: .literary,
            premise: "Belonging is the hardest class.",
            worldDetails: "the school has secret traditions that even the teachers pretend not to notice",
            interests: []
        ),
        SurpriseSeed(
            id: "youngAdult-03", category: .youngAdult, subgenre: "Coming-of-Age",
            heroes: [.about("a ferry-boat deckhand"), .about("a camp counselor"), .about("a lighthouse keeper's child")],
            place: "A lake town in Michigan", timeframe: "the 1970's",
            tones: [.wistful, .hopeful], style: .literary,
            premise: "The last summer is always the biggest.",
            worldDetails: "the lake's first warm night is celebrated with a town bonfire",
            interests: []
        ),
        SurpriseSeed(
            id: "youngAdult-04", category: .youngAdult, subgenre: "Teen Romance",
            heroes: [.about("a school pianist"), .about("a drama-club stagehand"), .about("a part-time diner server")],
            place: "A small town in Ohio", timeframe: "the 1990's",
            tones: [.tender, .humorous], style: .conversational,
            premise: "First love rearranges every ordinary day.",
            worldDetails: "the diner's jukebox only plays the same three songs",
            interests: ["a new student in physics class", "the school's star runner", "the quiet librarian's helper"]
        ),
        SurpriseSeed(
            id: "youngAdult-05", category: .youngAdult, subgenre: "School/Boarding School",
            heroes: [.about("a quiet new student"), .about("a debate-team captain"), .about("a night-owl librarian's helper")],
            place: "An old academy in Scotland", timeframe: "the present day",
            tones: [.eerie, .hopeful], style: .commercial,
            premise: "A school keeps the secrets of every class it graduates.",
            worldDetails: "the academy's clock tower chimes thirteen on one night each year",
            interests: []
        ),
        SurpriseSeed(
            id: "youngAdult-06", category: .youngAdult, subgenre: "New Adult",
            heroes: [.about("a first-year apprentice"), .about("a recent graduate"), .about("a small-town transfer student")],
            place: "Chicago, Illinois", timeframe: "the present day",
            tones: [.wry, .hopeful], style: .conversational,
            premise: "Adulthood is a long series of first times.",
            worldDetails: "the apartment is cheap, the roommates are strange and the city is huge",
            interests: []
        ),
        SurpriseSeed(
            id: "youngAdult-07", category: .youngAdult, subgenre: "Coming-of-Age",
            heroes: [.about("a bike courier"), .about("a summer ranch hand"), .about("a skate-park regular")],
            place: "A coastal town in California", timeframe: "the present day",
            tones: [.hopeful, .tender], style: .fastAndPunchy,
            premise: "Finding a place is a kind of homecoming.",
            worldDetails: "the whole town gathers on the pier for the first night of summer",
            interests: []
        ),
        SurpriseSeed(
            id: "youngAdult-08", category: .youngAdult, subgenre: "Coming-of-Age",
            heroes: [.about("a farm kid"), .about("a drum-line member"), .about("a library page")],
            place: "A small town in Texas", timeframe: "the 1980's",
            tones: [.hopeful, .wistful], style: .literary,
            premise: "A town is both a trap and a gift.",
            worldDetails: "everyone's weekend plans are decided at the high-school football game",
            interests: []
        ),
    ]

    // MARK: Children's Fiction

    private static let seeds_childrens: [SurpriseSeed] = [
        SurpriseSeed(
            id: "childrens-01", category: .childrens, subgenre: "Animal Fiction",
            heroes: [.named("Pip", "a curious little fox"), .named("Mabel", "a brave young badger"), .about("a kind helper who loves animals")],
            place: "The Whispering Woods", timeframe: "Once upon a time",
            tones: [.whimsical, .tender], style: .classic,
            premise: "Kindness makes a small friend very strong.",
            worldDetails: "the animals of the wood keep a secret village under the roots of the oldest tree",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-02", category: .childrens, subgenre: "Fairy Tale",
            heroes: [.named("Rosie", "a clever baker's apprentice"), .named("Ollie", "a very small knight"), .about("a gentle storyteller who is not afraid of the dark")],
            place: "A tiny kingdom beyond the Seven Hills", timeframe: "Once upon a time",
            tones: [.whimsical, .hopeful], style: .classic,
            premise: "Small and brave beats big and boastful.",
            worldDetails: "the king's cake is missing, and so is the royal spoon",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-03", category: .childrens, subgenre: "Children's Mystery",
            heroes: [.named("Juniper", "a young detective with a magnifying glass"), .named("Tobi", "a boy with a big notebook"), .about("a cheerful helper who notices small things")],
            place: "A quiet village by a duck pond", timeframe: "the present day",
            tones: [.whimsical, .hopeful], style: .conversational,
            premise: "Looking closely is a kind of kindness.",
            worldDetails: "someone has been borrowing the pond's rubber ducks every night",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-04", category: .childrens, subgenre: "Children's Fantasy",
            heroes: [.named("Wren", "a girl who can talk to the wind"), .named("Bram", "a young dragon who is afraid of fire"), .about("a cheerful helper who can talk to animals")],
            place: "The cloud-top town of Puffington", timeframe: "Once upon a time",
            tones: [.whimsical, .tender], style: .poetic,
            premise: "Being different is a kind of magic.",
            worldDetails: "the clouds hold a bakery, a library and a very polite wind",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-05", category: .childrens, subgenre: "Children's Comedy",
            heroes: [.named("Gus", "a very silly goose"), .named("Penny", "a pig who wants to be a pilot"), .about("a cheerful helper with a very big hat")],
            place: "A noisy farm called Muddlebrook", timeframe: "the present day",
            tones: [.humorous, .whimsical], style: .fastAndPunchy,
            premise: "Silliness is a perfectly good plan.",
            worldDetails: "the farm's rooster keeps crowing at all the wrong times",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-06", category: .childrens, subgenre: "Middle Grade Adventure",
            heroes: [.named("Marlo", "an eleven-year-old map collector"), .named("Finn", "a young sailor"), .about("a cheerful adventurer who never gets lost")],
            place: "A tiny island with a hidden cave", timeframe: "the present day",
            tones: [.hopeful, .whimsical], style: .cinematic,
            premise: "Brave is being scared and going anyway.",
            worldDetails: "the island's old lighthouse hides a map to the very first treasure",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-07", category: .childrens, subgenre: "School Stories",
            heroes: [.named("Nell", "a new student with a very big backpack"), .named("Sam", "a shy kid who loves to draw"), .about("a friendly new teacher's helper")],
            place: "Maplewood Elementary", timeframe: "the present day",
            tones: [.tender, .humorous], style: .conversational,
            premise: "Making a friend is the bravest first day.",
            worldDetails: "the school has a talking class hamster named Biscuit",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-08", category: .childrens, subgenre: "Fairy Tale",
            heroes: [.named("Tilly", "a seamstress's little helper"), .about("a kind woodcutter's friend"), .about("a gentle storyteller who loves a good cup of cocoa")],
            place: "A cottage on the edge of the Enchanted Forest", timeframe: "Once upon a time",
            tones: [.whimsical, .tender], style: .classic,
            premise: "A good deed always comes back around.",
            worldDetails: "the forest trees whisper good advice to anyone who stops to listen",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-09", category: .childrens, subgenre: "Children's Fantasy",
            heroes: [.named("Zuri", "a young sky-sailor"), .named("Poppy", "a tiny inventor"), .about("a cheerful helper who has a pet cloud")],
            place: "The floating island of Marzipan Bay", timeframe: "Once upon a time",
            tones: [.whimsical, .hopeful], style: .poetic,
            premise: "Wonder grows when it is shared.",
            worldDetails: "the island's rivers are made of lemonade and the bridges are made of rainbows",
            interests: []
        ),
        SurpriseSeed(
            id: "childrens-10", category: .childrens, subgenre: "Animal Fiction",
            heroes: [.named("Hazel", "a small hedgehog who loves to bake"), .named("Rufus", "a gentle bear who loves honey"), .about("a kind helper who loves gardens")],
            place: "A cozy woodland valley", timeframe: "the present day",
            tones: [.tender, .whimsical], style: .conversational,
            premise: "Sharing makes a feast bigger.",
            worldDetails: "the whole valley meets once a month for a picnic under the old oak",
            interests: []
        ),
    ]
}
