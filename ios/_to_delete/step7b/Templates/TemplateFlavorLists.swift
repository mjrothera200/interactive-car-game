import Foundation
import MLXLMCommon

// MARK: - The flavor lists: what the reader's place, time and hero's job look like (Mode 2, Fantasy first)
//
// The model is not good at finishing a sentence the template started (it repeats the action, adds objects and
// people, and writes similes). It IS good at a short list. So, once per story and before part 1 is written, it is
// asked eight small questions, each answered with five short phrases:
//   clothes      what the hero might wear                         "a patched wool cloak"
//   food         what people there eat and drink                  "a bowl of barley porridge"
//   tasks        small jobs the hero might do in a working day    "mending a torn fishing net"
//   plants       what grows there                                 "gnarled old oaks"
//   animals      what a person might see there                    "a flock of grey geese"
//   goods        what is made, grown or sold at the market        "baskets of river fish"
//   greetings    what people say when they meet                   "good morrow"
//   farewells    what people say when they part                   "safe travels"
// Code checks every phrase (no people, no weather, no numbers, nothing invented later than the story's time,
// no plot words, a noun phrase has no verb in it), keeps the ones that pass, tops up from the built-in lists
// below, and the template writes the sentences around them ("Most mornings began with {food1}, ..."). The model
// never writes a sentence that has to agree with the text around it, so nothing here can change the plot.
//
// Short prompts on purpose: a 44-word system line and an instruction of about 90 words, like the palette lists.
// The values are saved with the story (`MysteryCase.flavor`), so a rewrite of a part reads the same.
//
// Design: design/local-llm-model-role-proposal-v1.md. Switch: `AppConfig.localTemplateFlavorLists`.

/// The phrases chosen for one story. Saved with the story.
struct TemplateFlavor: Codable, Equatable {
    var clothes: [String] = []
    var food: [String] = []
    var tasks: [String] = []
    var plants: [String] = []
    var animals: [String] = []
    var goods: [String] = []
    var greetings: [String] = []
    var farewells: [String] = []
    /// Genre-specific (Fantasy): see `TemplateFlavorLists.Kind.genres`.
    var magicalItems: [String] = []
    var wayside: [String] = []
    var travelers: [String] = []
    var ruins: [String] = []
    var creatures: [String] = []
    /// The other genres' lists, by `Kind.valuePrefix` ("desk", "gift", "gadget" ...).
    var extra: [String: [String]] = [:]
    /// The phrases (lower case) that came from the model, so Markup Mode can show them as model text even when the built-in list has
    /// the same phrase ("a dragon").
    var fromModel: [String] = []

    func list(for kind: TemplateFlavorLists.Kind) -> [String] {
        switch kind {
        case .clothes: return clothes
        case .food: return food
        case .tasks: return tasks
        case .plants: return plants
        case .animals: return animals
        case .goods: return goods
        case .greetings: return greetings
        case .farewells: return farewells
        case .magicalItems: return magicalItems
        case .wayside: return wayside
        case .travelers: return travelers
        case .ruins: return ruins
        case .creatures: return creatures
        default: return extra[kind.valuePrefix] ?? []
        }
    }

    mutating func set(_ items: [String], for kind: TemplateFlavorLists.Kind) {
        switch kind {
        case .clothes: clothes = items
        case .food: food = items
        case .tasks: tasks = items
        case .plants: plants = items
        case .animals: animals = items
        case .goods: goods = items
        case .greetings: greetings = items
        case .farewells: farewells = items
        case .magicalItems: magicalItems = items
        case .wayside: wayside = items
        case .travelers: travelers = items
        case .ruins: ruins = items
        case .creatures: creatures = items
        default: extra[kind.valuePrefix] = items
        }
    }
}

/// A story saved before a list existed has no key for it: read it as empty (the built-in list is used).
extension TemplateFlavor {
    private enum CodingKeys: String, CodingKey {
        case clothes, food, tasks, plants, animals, goods, greetings, farewells, magicalItems, wayside, travelers, ruins, creatures, extra, fromModel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        clothes = try container.decodeIfPresent([String].self, forKey: .clothes) ?? []
        food = try container.decodeIfPresent([String].self, forKey: .food) ?? []
        tasks = try container.decodeIfPresent([String].self, forKey: .tasks) ?? []
        plants = try container.decodeIfPresent([String].self, forKey: .plants) ?? []
        animals = try container.decodeIfPresent([String].self, forKey: .animals) ?? []
        goods = try container.decodeIfPresent([String].self, forKey: .goods) ?? []
        greetings = try container.decodeIfPresent([String].self, forKey: .greetings) ?? []
        farewells = try container.decodeIfPresent([String].self, forKey: .farewells) ?? []
        magicalItems = try container.decodeIfPresent([String].self, forKey: .magicalItems) ?? []
        wayside = try container.decodeIfPresent([String].self, forKey: .wayside) ?? []
        travelers = try container.decodeIfPresent([String].self, forKey: .travelers) ?? []
        ruins = try container.decodeIfPresent([String].self, forKey: .ruins) ?? []
        creatures = try container.decodeIfPresent([String].self, forKey: .creatures) ?? []
        extra = try container.decodeIfPresent([String: [String]].self, forKey: .extra) ?? [:]
        fromModel = try container.decodeIfPresent([String].self, forKey: .fromModel) ?? []
    }
}

enum TemplateFlavorLists {
    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    enum Kind: CaseIterable {
        // The first eight are for (almost) every genre. The ones after them belong to one genre (see `genres`).
        case clothes, food, tasks, plants, animals, goods, greetings, farewells
        case magicalItems, wayside, travelers, ruins, creatures          // Fantasy
        case desk, shop, street, trade                                   // Mystery
        case gift, treat, pastime, remark, gathering                     // Romance
        case gadget, sky, lifeform, vehicle                              // Science Fiction
        case gear, wonder, legend, local                                 // Adventure
        case oldThing, night, tale, keepsake                             // Horror

        /// The genres that ask this question and use its answers; nil = every genre. Genre-specific questions are only
        /// asked when the story is of that genre (`suggest(genre:)`), and only that genre's template uses the values.
        var genres: Set<String>? {
            switch self {
            case .clothes, .food, .tasks, .greetings, .farewells: return nil
            case .plants: return ["fantasy", "mystery", "romance", "adventure", "horror"]
            case .animals: return ["fantasy", "mystery", "romance", "adventure", "horror"]
            case .goods: return ["fantasy", "adventure"]
            case .magicalItems, .wayside, .travelers, .ruins, .creatures: return ["fantasy"]
            case .desk, .shop, .street, .trade: return ["mystery"]
            case .gift, .treat, .pastime, .remark, .gathering: return ["romance"]
            case .gadget, .sky, .lifeform, .vehicle: return ["scifi"]
            case .gear, .wonder, .legend, .local: return ["adventure"]
            case .oldThing, .night, .tale, .keepsake: return ["horror"]
            }
        }

        /// `vessel`: the Science Fiction setting is a spaceship or a space station (no plants or animals there).
        func appliesTo(genre: String, vessel: Bool = false) -> Bool {
            if vessel, self == .plants || self == .animals { return false }
            guard let genres else { return true }
            return genres.contains(genre.lowercased())
        }

        /// The heading in the log and the key under which a genre-specific list is saved.
        var heading: String {
            switch self {
            case .clothes: return "CLOTHES"
            case .food: return "FOOD"
            case .tasks: return "TASKS"
            case .plants: return "PLANTS"
            case .animals: return "ANIMALS"
            case .goods: return "GOODS"
            case .greetings: return "GREETINGS"
            case .farewells: return "FAREWELLS"
            case .magicalItems: return "MAGICAL ITEMS"
            case .wayside: return "WAYSIDE"
            case .travelers: return "TRAVELERS"
            case .ruins: return "RUINS"
            case .creatures: return "CREATURES"
            case .desk: return "DESK ITEMS"
            case .shop: return "SHOPS"
            case .street: return "STREET SIGHTS"
            case .trade: return "TRADES"
            case .gift: return "SMALL GIFTS"
            case .treat: return "SWEET TREATS"
            case .pastime: return "PASTIMES"
            case .remark: return "PLEASANT REMARKS"
            case .gathering: return "GATHERINGS"
            case .gadget: return "GADGETS"
            case .sky: return "SKY SIGHTS"
            case .lifeform: return "LIFEFORMS"
            case .vehicle: return "VEHICLES"
            case .gear: return "GEAR"
            case .wonder: return "NATURAL WONDERS"
            case .legend: return "LEGENDS"
            case .local: return "LOCALS"
            case .oldThing: return "OLD THINGS"
            case .night: return "NIGHT ANIMALS"
            case .tale: return "OLD TALES"
            case .keepsake: return "KEEPSAKES"
            }
        }

        /// The template values are `{clothes1}`, `{food1}`, `{task1}` ... (the prefix plus 1, 2, 3 ...).
        var valuePrefix: String {
            switch self {
            case .clothes: return "clothes"
            case .food: return "food"
            case .tasks: return "task"
            case .plants: return "plant"
            case .animals: return "animal"
            case .goods: return "goods"
            case .greetings: return "greeting"
            case .farewells: return "farewell"
            case .magicalItems: return "magic"
            case .wayside: return "wayside"
            case .travelers: return "traveler"
            case .ruins: return "ruin"
            case .creatures: return "creature"
            case .desk: return "desk"
            case .shop: return "shop"
            case .street: return "street"
            case .trade: return "trade"
            case .gift: return "gift"
            case .treat: return "treat"
            case .pastime: return "pastime"
            case .remark: return "remark"
            case .gathering: return "gathering"
            case .gadget: return "gadget"
            case .sky: return "sky"
            case .lifeform: return "lifeform"
            case .vehicle: return "vehicle"
            case .gear: return "gear"
            case .wonder: return "wonder"
            case .legend: return "legend"
            case .local: return "local"
            case .oldThing: return "oldthing"
            case .night: return "night"
            case .tale: return "tale"
            case .keepsake: return "keepsake"
            }
        }

        /// How many of this kind a story uses (the templates refer to `{prefix1}` up to `{prefixN}`).
        var needed: Int {
            switch self {
            case .clothes: return 3
            case .food: return 5
            case .tasks: return 2
            case .plants: return 7
            case .animals: return 5
            case .goods: return 3
            case .greetings: return 3
            case .farewells: return 3
            case .magicalItems: return 2
            case .wayside: return 3
            case .travelers: return 2
            case .ruins: return 3
            case .creatures: return 4
            case .desk: return 3
            case .shop: return 3
            case .street: return 3
            case .trade: return 2
            case .gift: return 2
            case .treat: return 2
            case .pastime: return 2
            case .remark: return 2
            case .gathering: return 2
            case .gadget: return 7
            case .sky: return 4
            case .lifeform: return 2
            case .vehicle: return 4
            case .gear: return 4
            case .wonder: return 3
            case .legend: return 2
            case .local: return 3
            case .oldThing: return 6
            case .night: return 3
            case .tale: return 2
            case .keepsake: return 3
            }
        }

        /// The thirteen kinds the Fantasy pilot was tuned on.
        var isOriginal: Bool {
            switch self {
            case .clothes, .food, .tasks, .plants, .animals, .goods, .greetings, .farewells, .magicalItems, .wayside, .travelers, .ruins, .creatures: return true
            default: return false
            }
        }
        /// Said out loud (checked leniently: a little poetry is fine, and a sentence is allowed).
        var isSpoken: Bool { self == .greetings || self == .farewells || self == .remark }
        /// A short phrase that starts with a verb ending in -ing ("mending a torn sack").
        var isTaskLike: Bool { self == .tasks || self == .pastime }
        /// Names of kinds of people: the last word must be a trade or a person.
        var isPerson: Bool { self == .travelers || self == .trade || self == .local }
        /// Names of things from tales: poetic, never checked for weather, verbs or sentences.
        var isLenient: Bool { isSpoken || self == .magicalItems || self == .creatures || self == .legend || self == .tale }
        /// Singular noun phrases that get "a" / "an" when the model left it out.
        var takesArticle: Bool {
            switch self {
            case .clothes, .animals, .wayside, .travelers, .ruins, .creatures, .desk, .shop, .street, .trade, .gift, .treat, .gathering,
                 .gadget, .sky, .lifeform, .vehicle, .gear, .wonder, .local, .oldThing, .night, .keepsake: return true
            default: return false
            }
        }
        /// A list of single objects or animals, where two phrases ending in the same word are the same thing ("a dusty mirror" after
        /// "a dust-covered mirror"). Not for shops, trades or plants, where the last word is only a kind ("a barber shop", "a sweet shop").
        var namesOneObject: Bool {
            switch self {
            case .oldThing, .keepsake, .wayside, .ruins, .desk, .gear, .gadget, .animals, .night: return true
            default: return false
            }
        }
        /// Lists of things seen or used in the story (sky sights, alien life, vehicles, wonders, gadgets): a phrase with a verb in it ("a large moon
        /// drifts") breaks the template sentence that puts its own verb after it.
        var namesThingSeen: Bool { self == .sky || self == .lifeform || self == .vehicle || self == .wonder || self == .gadget }
        /// Noun phrases that are cut back to their noun phrase when the model writes a sentence.
        var isNounPhrase: Bool {
            switch self {
            case .tasks, .pastime, .greetings, .farewells, .remark, .magicalItems, .creatures, .legend, .tale: return false
            default: return true
            }
        }
        /// An animal or a plant: the model must not describe what it does.
        var isLivingThing: Bool { self == .plants || self == .animals || self == .night }

        /// Words in an accepted phrase.
        var wordRange: ClosedRange<Int> {
            switch self {
            case .greetings, .farewells: return 1...6
            case .remark: return 2...7
            case .tasks, .pastime: return 3...10
            case .magicalItems: return 2...8
            case .plants: return 1...4
            case .animals: return 1...5
            case .night: return 2...4
            case .wayside, .ruins, .legend, .wonder, .street: return 2...7
            case .tale: return 3...7
            case .travelers, .shop, .local, .oldThing, .gear, .lifeform, .gathering, .keepsake: return 2...5
            case .creatures, .trade: return 2...4
            case .desk, .gadget, .sky, .vehicle: return 2...6
            case .gift, .treat: return 1...5
            default: return 1...5
            }
        }
    }

    // MARK: Built-in lists (used to top up what the model did not give, or for all of it when it is off)

    /// The built-in phrases for a kind. The first eight kinds differ by genre; the others belong to one genre.
    static func stock(_ kind: Kind, genre: String = "fantasy") -> [String] {
        let group = genre.lowercased()
        switch kind {
        case .clothes:
            switch group {
            case "scifi": return ["a gray crew jumpsuit", "soft-soled boots", "a padded work vest", "a hooded flight jacket", "a thin silver wristband", "gloves with grippy palms", "a utility belt with pouches", "a plain blue tunic"]
            case "adventure": return ["a sturdy canvas jacket", "worn leather boots", "a wide-brimmed hat", "a khaki shirt with big pockets", "a red cotton bandana", "thick wool socks", "a waterproof poncho", "a weathered pith helmet"]
            case "mystery", "romance", "horror": return ["a gray wool coat", "polished leather shoes", "a dark felt hat", "a plain white shirt", "a knitted scarf", "a faded blue sweater", "leather gloves", "a long dark coat"]
            default: return ["a patched wool cloak", "sturdy leather boots", "a plain linen shirt", "a hooded brown cloak", "a worn leather belt", "a coarse wool tunic", "a broad-brimmed hat", "an apron with deep pockets", "knitted wool stockings", "a faded green scarf"]
            }
        case .food:
            switch group {
            case "scifi": return ["a tube of fruit paste", "a bowl of steamed grain", "a cup of hot broth", "a packet of dried fruit", "a slab of protein bread", "a mug of sweet tea", "a plate of green salad", "a bowl of noodle soup"]
            case "adventure": return ["a tin of sardines", "a hunk of hard cheese", "a strip of dried meat", "a handful of roasted nuts", "a mug of strong coffee", "a cake of oat bread", "a bowl of rice and beans", "a ripe orange"]
            case "mystery", "romance", "horror": return ["a cup of black coffee", "a buttered roll", "a bowl of vegetable soup", "a slice of apple pie", "a ham sandwich", "a plate of scrambled eggs", "a mug of hot tea", "a bowl of porridge"]
            default: return ["a bowl of barley porridge", "a heel of dark bread", "a wedge of hard cheese", "a mug of weak cider", "a dish of stewed apples", "a bowl of onion soup", "a handful of dried plums", "a cup of warm milk", "a slice of honey cake", "a plate of boiled eggs"]
            }
        case .tasks:
            switch group {
            case "scifi": return ["checking the day's readouts", "recalibrating a handheld scanner", "wiping down a control panel", "logging the supply counts", "polishing a viewport", "tidying a tool locker", "testing a row of status lights", "stacking supply crates"]
            case "adventure": return ["checking the trail map", "coiling a long rope", "sharpening a pocket knife", "mending a torn pack strap", "filling the water bottles", "oiling a pair of boots", "drying wet socks by the fire", "packing the supplies"]
            case "mystery", "romance", "horror": return ["sorting a pile of receipts", "polishing a brass lamp", "sweeping the front steps", "winding a heavy clock", "watering a row of plants", "folding a pile of linen", "sharpening a row of pencils", "wiping down the counter"]
            default: return ["mending a torn sack", "sorting a basket of dried herbs", "sweeping the doorstep", "oiling a creaking hinge", "stacking firewood by the wall", "carrying water from the well", "tying up bundles of kindling", "washing a row of clay cups", "patching a worn glove", "trimming the wick of a lamp"]
            }
        case .plants:
            switch group {
            case "scifi": return ["rows of green ferns", "tall silver-leafed trees", "beds of pale moss", "clumps of blue grass", "climbing vines", "tall white reeds"]
            case "adventure": return ["tall green ferns", "twisting vines", "dense bamboo thickets", "clumps of wild orchids", "towering old pines", "beds of golden grass", "thorny bushes", "mossy old oaks"]
            case "romance", "horror", "mystery": return ["tall green hedges", "beds of red tulips", "old shade trees", "climbing ivy", "pots of herbs", "a row of poplars", "patches of clover", "gnarled apple trees"]
            default: return ["gnarled old oaks", "tall green reeds", "wild thyme", "fields of golden barley", "bramble hedges", "patches of nettles", "white-barked birches", "rows of cabbages", "clumps of purple heather", "mossy old beeches"]
            }
        case .animals:
            switch group {
            case "scifi": return ["a small six-legged scuttler", "a flock of tiny glider birds", "a gray dust lizard", "a pair of hovering insects", "a shy long-eared grazer", "a slow green crawler"]
            case "adventure": return ["a noisy green parrot", "a troop of grey monkeys", "a soaring eagle", "a striped lizard", "a brown mountain goat", "a red-eyed frog", "a black beetle", "a grey heron"]
            case "mystery", "romance", "horror": return ["a gray pigeon", "a sleepy cat", "a brown sparrow", "a stray dog", "a pair of ducks", "a black crow", "a small squirrel", "a white gull"]
            default: return ["a flock of grey geese", "a pair of black crows", "a lazy brown cow", "a spotted dog", "a family of ducks", "a grey heron", "a few white sheep", "a flight of swallows", "a ginger cat", "a nervous rabbit"]
            }
        case .goods:
            switch group {
            case "adventure": return ["coils of rope", "baskets of dried fruit", "sacks of rice", "tin cups", "woven blankets", "jars of honey", "bundles of dried fish", "carved wooden bowls"]
            default: return ["baskets of river fish", "bolts of dyed wool", "clay jugs", "sacks of flour", "strings of dried onions", "wheels of pale cheese", "bundles of candles", "copper pots", "loaves of dark bread", "crates of apples"]
            }
        case .greetings:
            switch group {
            case "scifi": return ["hello", "good shift", "greetings", "welcome aboard", "good to see you", "all is well"]
            case "mystery", "romance", "horror": return ["good morning", "good day", "hello there", "how do you do", "nice to see you", "good evening"]
            default: return ["good morrow", "well met", "good day", "a fair morning", "welcome", "good to see you"]
            }
        case .farewells:
            switch group {
            case "scifi": return ["safe flight", "clear skies", "good luck out there", "until next shift", "take care", "fair winds"]
            case "mystery", "romance", "horror": return ["take care", "so long", "good night", "see you soon", "safe home", "good luck"]
            default: return ["safe travels", "go well", "fare you well", "good luck", "safe road", "until we meet again"]
            }
        case .wayside:
            return ["a mossy stone milestone", "an old stone well", "a crooked wooden signpost", "a small roadside shrine", "a shallow stone ford",
                    "a ruined stone watchtower", "a leaning gatepost", "a wooden footbridge"]
        case .travelers:
            return ["a travelling tinker", "a wool merchant", "a wandering pilgrim", "a cattle drover", "a tired messenger", "a ballad singer"]
        case .ruins:
            return ["a fallen stone pillar", "a carved stone doorway", "a cracked stone floor", "a crumbling stone arch", "a moss-covered statue", "a worn stone stair"]
        case .creatures:
            return ["a dragon", "a griffin", "a unicorn", "a great stag", "a pair of centaurs", "a giant eagle", "a winged horse", "a sea serpent"]
        case .magicalItems:
            return ["the ring of seeing", "the lantern that never goes out", "the cloak of many winters", "the silver harp of sleep", "the stone that sings",
                    "the book of lost words", "the staff of green growing", "the mirror of true faces"]
        case .desk:
            return ["a wooden pencil", "a brass paperweight", "a stub of candle", "a folded handkerchief", "a blotter pad", "a reading lamp", "a cracked teacup", "an inkwell"]
        case .shop:
            return ["a corner bakery", "a tailor's shop", "a small bookshop", "a barber shop", "a flower stall", "a hardware store", "a sweet shop"]
        case .street:
            return ["a newsstand", "a tall lamp post", "a delivery cart", "a row of brick houses", "a stone fountain", "a painted shop sign", "a wooden bench"]
        case .trade:
            return ["a baker", "a lamplighter", "a postman", "a milkman", "a tailor", "a cobbler", "a barber"]
        case .gift:
            return ["a bunch of flowers", "a hand-written note", "a small box of chocolates", "a silk ribbon", "a pressed flower", "a little book of poems"]
        case .treat:
            return ["a slice of cake", "a dish of ice cream", "a plate of pastries", "a box of sweets", "a cup of hot chocolate", "a bowl of strawberries"]
        case .pastime:
            return ["walking along the river", "reading in the park", "watching the boats go by", "feeding the ducks", "sketching the old bridge", "browsing a bookshop"]
        case .remark:
            return ["what a lovely evening", "isn't it a fine day", "the light is perfect", "what a pretty view", "it is good to be outside"]
        case .gathering:
            return ["a village dance", "a garden picnic", "a market fair", "a small concert", "a harvest supper", "an evening stroll"]
        case .gadget:
            return ["a hand scanner", "a repair drone", "a pocket translator", "a glowing wrist console", "a folding data slate", "a magnetic toolkit", "a pocket diagnostic probe"]
        case .sky:
            return ["a ringed planet", "a passing freighter", "a bright blue moon", "a drifting cloud of dust", "a slow white comet", "a distant space station"]
        case .lifeform:
            return ["a glowing moss", "a six-legged grazer", "a floating jelly-bloom", "a pale crystal fern"]
        case .vehicle:
            return ["a cargo shuttle", "a hover cart", "a small supply pod", "a long freight crawler", "a two-seat skiff", "a repair sled"]
        case .gear:
            return ["a coil of rope", "a brass compass", "a steel canteen", "a folding map", "a sturdy walking stick", "a small oil lantern"]
        case .wonder:
            return ["a roaring waterfall", "a natural rock arch", "a deep blue lake", "a field of boulders", "a towering cliff", "a steaming hot spring"]
        case .legend:
            return ["the lost city of gold", "the hidden valley", "the sunken bell", "the singing cave", "the forgotten temple", "the silver river"]
        case .local:
            return ["a goat herder", "a river ferryman", "a basket weaver", "a mountain guide", "a wandering trader", "a fruit seller"]
        case .oldThing:
            return ["a stopped clock", "a dusty mirror", "an empty birdcage", "a creaky rocking chair", "a faded portrait", "a cracked lantern", "a tarnished candlestick", "a moth-eaten curtain"]
        case .night:
            return ["a gray owl", "a small brown bat", "a pale moth", "a lone fox", "a chirping cricket", "a black cat"]
        case .tale:
            return ["the lantern on the marsh", "the bell without a rope", "the empty chair by the fire", "the shadow at the gate", "the clock that struck thirteen"]
        case .keepsake:
            return ["a faded photograph", "a tarnished music box", "a bundle of old letters", "a small silver locket", "a worn teddy bear", "a pressed flower book"]
        }
    }

    // MARK: Asking the model

    /// Asks the eight questions. Never throws: a failure gives empty lists (the built-in lists are used). Logs every raw reply
    /// and every rejected phrase.
    static func suggest(setting: String, mood: String, genre: String, hero: String, job: String, cast: [String], note: String = "", era: StoryEra? = nil, vessel: Bool = false,
                        only: [Kind]? = nil, skipping: Set<Kind> = [], alreadyUsed: [String] = []) async -> TemplateFlavor {
        var result = TemplateFlavor()
        guard AppConfig.localTemplateElaboration != .off, AppConfig.localTemplateFlavorLists else {
            if AppConfig.logTemplateRun { print("\(logTag) FLAVOR LISTS skipped (elaboration off or flavor lists switched off): the built-in lists are used") }
            return result
        }
        var usedBudgetWords = Set<String>()
        // Phrases already chosen for the lists asked earlier (the opening's), so the later lists do not reuse their overused words.
        for phrase in alreadyUsed { for word in phrase.lowercased().split(separator: " ") where budgetWords.contains(String(word)) { usedBudgetWords.insert(String(word)) } }
        for kind in Kind.allCases where kind.appliesTo(genre: genre, vessel: vessel) && !skipping.contains(kind) && (only?.contains(kind) ?? true) {
            let found = await ask(kind: kind, setting: setting, mood: mood, genre: genre, hero: hero, job: job, cast: cast, note: note, era: era, vessel: vessel, avoid: usedBudgetWords)
            result.set(found, for: kind)
            for phrase in found { for word in phrase.lowercased().split(separator: " ") where budgetWords.contains(String(word)) { usedBudgetWords.insert(String(word)) } }
        }
        return result
    }

    /// One chat call per kind (no prefill, nothing about writing a story: the model is only asked a plain question).
    /// `mood`, `genre` and `note` are not used any more; they stay in the signature so the callers did not change.
    private static func ask(kind: Kind, setting: String, mood: String, genre: String, hero: String, job: String, cast: [String], note: String, era: StoryEra?, vessel: Bool = false, avoid: Set<String> = []) async -> [String] {
        var log: [String] = ["\(logTag) ===== FLAVOR \(kind.heading) for \"\(setting)\" ====="]
        defer { if AppConfig.logTemplateRun { print(log.joined(separator: "\n")) } }

        let system = LocalLLMGuard.templateListSystemPrompt
        let user = instruction(kind: kind, setting: setting, hero: hero, job: job, genre: genre, vessel: vessel)

        var best: [String] = []
        var seen = Set<String>()
        for attempt in 1...2 {
            var parameters = GenerateParameters(maxTokens: 75, temperature: 1.0)
            parameters.topK = AppConfig.localStoryTopK
            parameters.topP = AppConfig.localStoryTopP
            parameters.repetitionPenalty = AppConfig.localStoryRepetitionPenalty
            parameters.repetitionContextSize = AppConfig.localStoryRepetitionContextSize
            let startedAt = Date()
            let reply: String
            do {
                reply = try await MLXModelProvider.shared.respond(
                    to: user, instructions: system, history: [], generateParameters: parameters
                )
            } catch {
                log.append("try \(attempt): the model call failed: \(error)")
                TemplateMarkupLog.shared.addRejected(TemplateMarkupLog.title(kind.heading), value: nil, reason: "the model call failed", seconds: Date().timeIntervalSince(startedAt))
                continue
            }
            let seconds = Date().timeIntervalSince(startedAt)
            let flatReply = reply.replacingOccurrences(of: "\n", with: " / ")
            log.append("try \(attempt) (\(String(format: "%.1f", seconds)) s) raw reply: " + flatReply)
            let checked = validate(reply: reply, kind: kind, hero: hero, cast: cast, era: era, genre: genre, avoid: avoid)
            for entry in checked.rejected { log.append("  rejected \"\(entry.line)\": \(entry.reason)") }
            for entry in checked.wouldReject { log.append("  kept, but the strict checks would have rejected \"\(entry.line)\": \(entry.reason)") }
            log.append("  accepted (\(checked.accepted.count)): " + (checked.accepted.isEmpty ? "none" : checked.accepted.joined(separator: "; ")))
            for item in checked.accepted {
                let key = dedupeKey(item, kind: kind)
                if !seen.contains(key), best.count < 5 { seen.insert(key); best.append(item) }
            }
            let purpose = TemplateMarkupLog.title(kind.heading)
            for entry in checked.rejected { TemplateMarkupLog.shared.addRejected(purpose, value: entry.line, reason: entry.reason, seconds: seconds) }
            for entry in checked.wouldReject { TemplateMarkupLog.shared.addRejected(purpose, value: entry.line, reason: "\(entry.reason) (kept anyway)", seconds: seconds) }
            TemplateMarkupLog.shared.addAccepted(purpose, checked.accepted, seconds: seconds)
            if best.count >= kind.needed { break }
        }
        log.append("RESULT: \(best.count) phrase(s) from the model; the built-in list tops up what is missing")
        return best
    }

    /// "Strider, a ranger" (whatever the reader typed after the name), or just "Strider" when there is no description.
    static func heroDescriptor(hero: String, job: String) -> String {
        let cleaned = job.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return hero }
        let lowered = cleaned.lowercased()
        let hasArticle = ["a ", "an ", "the "].contains { lowered.hasPrefix($0) }
        let article = ["a", "e", "i", "o", "u"].contains(lowered.prefix(1)) ? "an " : "a "
        return "\(hero), \(hasArticle ? cleaned : article + cleaned)"
    }

    /// The user message: one focused question about the place and time, built around the hero ("Strider, a ranger"), with no
    /// mention of a story or a genre. About 50 words.
    static func instruction(kind: Kind, setting: String, hero: String, job: String, genre: String = "fantasy", vessel: Bool = false) -> String {
        let descriptor = heroDescriptor(hero: hero, job: job)
        // "Strider, a ranger," in the middle of a sentence needs the closing comma; a bare name does not.
        let who = descriptor == hero ? hero : descriptor + ","
        let group = genre.lowercased()
        let modern = ["mystery", "romance", "horror"].contains(group)
        let nounShape = "Each one is a short noun phrase of one to six words with no verb in it."
        let article = "starts with a or an"
        let ask: String
        switch kind {
        case .clothes:
            ask = "List five different things that \(who) might wear in \(setting), such as a cloak, boots or a hat. Each one is a piece of clothing, a pair of shoes or a hat, not hair and not jewelry. \(nounShape)"
        case .food:
            ask = "List five different ordinary foods or drinks that \(who) might eat and drink every day in \(setting). Each one is a real food or drink that people have at a meal. \(nounShape)"
        case .tasks:
            let taskExamples = group == "scifi" ? "\"wiping a screen\" or \"checking a gauge\"" : (modern ? "\"sweeping the steps\" or \"watering the plants\"" : "\"mending a net\" or \"sweeping the doorstep\"")
            ask = "List five different small tasks that \(who) might do in an ordinary working day in \(setting), such as \(taskExamples). Each one is something being done, written as a short phrase of three to eight words that starts with a verb ending in -ing, not as a command."
        case .plants:
            let examples = group == "adventure" ? "tall ferns, hanging vines or bamboo" : (modern ? "oak trees, tulips or ivy" : "oak trees, bluebells or wild thyme")
            ask = "List five different kinds of real trees, flowers or herbs that \(who) might see growing in \(setting), such as \(examples). Each one is the plural or common name of a kind of plant, with no words like bush, meadow, field or patch. \(nounShape)"
        case .animals:
            let examples = group == "adventure" ? "a parrot or a monkey" : (modern ? "a pigeon or a stray cat" : "a deer or an owl")
            ask = "List five different real animals or birds that \(who) might see in \(setting), such as \(examples). Each one is an ordinary land animal or bird, not a fish, not a plant and not a magical creature. \(nounShape)"
        case .goods:
            let examples = group == "adventure" ? "rope, rice or woven baskets" : "cloth, pots or apples"
            ask = "List five different ordinary things that \(who) might find for sale at the market in \(setting), such as \(examples). \(nounShape)"
        case .greetings:
            let examples = group == "scifi" ? "\"greetings\" or \"good shift\"" : (group == "fantasy" ? "\"well met\" or \"good morrow\"" : (group == "adventure" ? "\"hello there\" or \"good to see you\"" : "\"good morning\" or \"how do you do\""))
            ask = "List five different short things that people say out loud when they greet \(who) in \(setting), such as \(examples). Each one is a greeting of one to four words, with no names."
        case .farewells:
            let examples = group == "scifi" ? "\"clear skies\" or \"safe flight\"" : (group == "fantasy" ? "\"fare you well\" or \"safe travels\"" : (group == "adventure" ? "\"safe trails\" or \"good luck\"" : "\"take care\" or \"good night\""))
            ask = "List five different short things that people say out loud when they say goodbye to \(who) in \(setting), such as \(examples). Each one is a goodbye of one to four words, with no names."
        case .wayside:
            ask = "List five different things that \(who) might pass beside a country road in \(setting), such as a milestone, a stone bridge or an old well. Each one is a single object or structure made by people, written as a short noun phrase of two to six words with no verb in it."
        case .travelers:
            ask = "List five different kinds of travelers or tradespeople that \(who) might meet on a road in \(setting), such as a tinker, a pilgrim or a peddler. Each one is a short noun phrase of two to four words that \(article), with no names and no blanks."
        case .ruins:
            ask = "List five different things that \(who) might see inside an ancient ruin or stone monument in \(setting), such as a fallen pillar, a carved doorway or a cracked stone basin. Each one is a single real object or part of a building, not a detail or a feature, written as a short noun phrase of two to six words with no verb in it."
        case .creatures:
            ask = "List five different mythical creatures from old stories that \(who) might have heard told of in \(setting), such as a dragon, a griffin or a unicorn. Each one is only the name of the creature with a or an in front, of two to four words, with no description and no brackets. Do not say what it does."
        case .magicalItems:
            ask = "List five different magical items from old stories that \(who) might have heard told in \(setting), such as a ring, a lantern or a cloak. Each one is the name of the item, written as a short noun phrase of two to six words that starts with the word the. Do not say what it does."
        // Mystery
        case .desk:
            ask = "List five different small everyday things that \(who) might have on a desk or in a drawer in \(setting), such as a pencil, a notebook or a ring of keys. Each one is a single ordinary object, written as a short noun phrase of two to five words with no verb in it."
        case .shop:
            ask = "List five different kinds of shops that \(who) might walk past in \(setting), such as a bakery, a bookshop or a flower stall. Each one is a short noun phrase of two to four words that \(article), with no names."
        case .street:
            ask = "List five different things that \(who) might notice on a street in \(setting), such as a lamp post, a newsstand or a fountain. Each one is a single object made by people, written as a short noun phrase of two to five words with no verb in it."
        case .trade:
            ask = "List five different kinds of tradespeople that \(who) might see at work in \(setting), such as a baker or a lamplighter. Each one is a short noun phrase of two to three words that \(article), with no names."
        // Romance
        case .gift:
            ask = "List five different small gifts that someone might give \(who) in \(setting), such as flowers, a note or a box of chocolates. \(nounShape)"
        case .treat:
            ask = "List five different sweet treats that \(who) might share with a friend in \(setting), such as a cake, ice cream or pastries. \(nounShape)"
        case .pastime:
            ask = "List five different pleasant things that \(who) might do on a free afternoon in \(setting), such as walking along the river or reading in the park. Each one is a short phrase of three to eight words that starts with a verb ending in -ing."
        case .remark:
            ask = "List five different friendly things that people might say out loud to \(who) when they admire the view in \(setting), such as \"what a lovely evening\" or \"the light is perfect\". Each one is a remark of two to six words, with no names."
        case .gathering:
            ask = "List five different friendly local events that \(who) might go to in \(setting), such as a village dance, a garden picnic or a market fair. Each one is a short noun phrase of two to four words that \(article)."
        // Science Fiction
        case .gadget:
            ask = "List five different small gadgets or tools that \(who) might carry in \(setting), such as a hand scanner or a repair drone. Each one is a single device, written as a short noun phrase of two to five words that \(article), with no verb in it."
        case .sky:
            ask = "List five different things that \(who) might see in the sky or out of a window in \(setting), such as a ringed planet, a bright moon or a passing freighter. Each one is a single sight, written as a short noun phrase of two to five words that \(article), with no verb in it."
        case .lifeform:
            let place = vessel ? "on a planet near \(setting)" : "in \(setting)"
            ask = "List five different harmless alien plants or small alien animals that \(who) might see \(place), such as glowing moss or a six-legged grazer. Each one is a short noun phrase of two to five words that \(article), with no verb in it."
        case .vehicle:
            ask = "List five different small vehicles or machines that \(who) might see in use in \(setting), such as a cargo shuttle or a hover cart. Each one is a short noun phrase of two to five words that \(article), with no verb in it."
        // Adventure
        case .gear:
            ask = "List five different pieces of equipment that \(who) might carry on a long trip in \(setting), such as a rope, a compass or a canteen. Each one is a single object, written as a short noun phrase of two to five words that \(article), with no verb in it."
        case .wonder:
            ask = "List five different natural wonders that \(who) might see in \(setting), such as a waterfall, a rock arch or a deep blue lake. Each one is a single natural feature, written as a short noun phrase of two to six words that \(article), with no verb in it."
        case .legend:
            ask = "List five different legends about lost places or lost things that \(who) might hear told in \(setting), such as the lost city of gold or the singing cave. Each one is only the name of the place or thing, written as a short noun phrase of two to six words that starts with the word the. Do not say what happens."
        case .local:
            ask = "List five different kinds of local people that \(who) might meet in \(setting), such as a goat herder or a river ferryman. Each one is a short noun phrase of two to four words that \(article), with no names."
        // Horror
        case .oldThing:
            ask = "List five different old things that \(who) might find in an old house in \(setting), such as a stopped clock, a dusty mirror or an empty birdcage. Each one is a single object, written as a short noun phrase of two to five words that \(article), with no verb in it."
        case .night:
            ask = "List five different ordinary animals or birds that \(who) might hear or see at night in \(setting), such as an owl, a bat or a moth. Each one is an ordinary living creature, not a magical one, written as a short noun phrase of two to four words that \(article), with no verb in it."
        case .tale:
            ask = "List five different spooky old tales that people in \(setting) might tell, such as the lantern on the marsh or the bell without a rope. Each one is only the title of the tale, written as a short noun phrase of three to seven words that starts with the word the. Do not say what happens."
        case .keepsake:
            ask = "List five different keepsakes that \(who) might find in an old trunk in \(setting), such as a faded photograph, a music box or a bundle of letters. Each one is a single object, written as a short noun phrase of two to five words with no verb in it."
        }
        let tail = (kind.isPerson || kind == .creatures) ? "Do not mention any weather." : "Do not mention any person or any weather."
        return "\(ask) \(tail) Write exactly five lines, numbered 1 to 5."
    }

    // MARK: Checking the model's phrases

    struct Checked {
        var accepted: [String] = []
        var rejected: [(line: String, reason: String)] = []
        /// Phrases that were accepted although a shape check would have rejected them (the checks are off: see
        /// `AppConfig.localTemplateFlavorStrictChecks`).
        var wouldReject: [(line: String, reason: String)] = []
    }

    /// Checks a numbered-list reply, line by line.
    static func validate(reply: String, kind: Kind, hero: String, cast: [String], era: StoryEra? = nil, genre: String = "fantasy", avoid: Set<String> = []) -> Checked {
        var checked = Checked()
        var seen = Set<String>()
        var avoidNow = avoid
        for line in TemplatePlaceSuggester.numberedItems(in: reply) {
            switch phrase(from: line, kind: kind, hero: hero, cast: cast, era: era, genre: genre, avoid: avoidNow) {
            case .failure(let reason):
                checked.rejected.append((line, reason))
            case .success(let text, let notes):
                for note in notes { checked.wouldReject.append((text, note)) }
                let key = dedupeKey(text, kind: kind)
                if seen.contains(key) {
                    checked.rejected.append((line, "a repeat of an earlier phrase"))
                } else {
                    seen.insert(key)
                    checked.accepted.append(text)
                    for word in text.lowercased().split(separator: " ") where budgetWords.contains(String(word)) { avoidNow.insert(String(word)) }
                }
            }
        }
        if checked.accepted.count > 5 { checked.accepted = Array(checked.accepted.prefix(5)) }
        return checked
    }

    private enum Outcome {
        case success(String, notes: [String])
        case failure(String)
    }

    private static func dedupeKey(_ text: String, kind: Kind) -> String {
        let words = text.lowercased().split(separator: " ").map(String.init)
        switch kind {
        case .tasks, .pastime: return words.first ?? text.lowercased()
        case .greetings, .farewells, .remark: return text.lowercased()
        default: return words.last ?? text.lowercased()
        }
    }

    /// Words that end in -ing and are still plain nouns.
    private static let ingNouns: Set<String> = [
        "clothing", "morning", "mornings", "evening", "spring", "string", "strings", "herring", "pudding", "stuffing", "bedding",
        "dumpling", "dumplings", "ceiling", "farming", "wedding", "sapling", "saplings", "darling", "seedling", "seedlings", "stocking", "stockings",
        "winding", "crossing", "clearing", "building", "landing", "carving", "painting", "gathering", "meeting", "railing", "fencing", "paving"
    ]
    /// Words that end in -ed and are still plain adjectives for a plant or an animal.
    private static let edAdjectives: Set<String> = [
        "spotted", "striped", "winged", "crested", "speckled", "feathered", "horned", "bearded", "antlered", "hooded", "flowered", "tailed",
        "barred", "tufted", "masked", "ringed", "banded", "legged", "footed", "necked", "breasted", "billed", "eared", "eyed", "haired", "crooked", "wicked", "naked", "ragged", "rugged", "jagged"
    ]
    private static let pastVerbs: Set<String> = [
        "grew", "sang", "stood", "lay", "ran", "flew", "swam", "hung", "rose", "fell", "blew", "came", "went", "sat", "slept", "hid", "shone", "stretched",
        "grow", "grows", "sing", "sings", "stand", "stands", "lies", "runs", "flies", "swims", "hang", "hangs", "rise", "rises", "fall", "falls"
    ]
    // MARK: Shaping and sorting what the model wrote

    private static let prepositions: Set<String> = [
        "in", "on", "at", "by", "beside", "under", "near", "across", "among", "above", "over", "through", "from", "into", "along",
        "around", "upon", "within", "beneath", "behind", "with", "while", "where", "that", "which", "who", "as", "when"
    ]

    /// Cuts a sentence back to the noun phrase that starts it: at the first preposition ("a stone bridge over a river" -> "a stone
    /// bridge") and, for plants and animals, at the first verb ("a stately deer stood in the meadow" -> "a stately deer").
    private static func trimmedToNounPhrase(_ text: String, kind: Kind) -> String {
        guard kind.isNounPhrase else { return text }
        let words = text.split(separator: " ").map(String.init)
        let articles: Set<String> = ["a", "an", "the"]
        for (index, word) in words.enumerated() where index >= 1 {
            let lowered = word.lowercased()
            let before = words[..<index].filter { !articles.contains($0.lowercased()) }.count
            if prepositions.contains(lowered) { return words[..<index].joined(separator: " ") }
            if kind.isLivingThing, before >= 1,
               (pastVerbs.contains(lowered) && !(lowered == "rose" && kind == .plants)) || (lowered.count >= 5 && lowered.hasSuffix("ed") && !edAdjectives.contains(lowered))
                || (lowered.count >= 5 && lowered.hasSuffix("ing") && !ingNouns.contains(lowered)) {
                return words[..<index].joined(separator: " ")
            }
        }
        return text
    }

    private static let creatureNouns: Set<String> = [
        "dragon", "griffin", "griffon", "gryphon", "unicorn", "phoenix", "centaur", "mermaid", "merman", "serpent", "wyvern", "pegasus",
        "sphinx", "troll", "ogre", "giant", "goblin", "fairy", "sprite", "pixie", "elf", "dwarf", "gnome", "kraken", "selkie", "kelpie",
        "hippogriff", "chimera", "manticore", "minotaur", "satyr", "faun", "nymph", "dryad", "golem", "wyrm", "yeti", "roc", "firebird", "thunderbird"
    ]

    /// "a noble winged griffin" from "A noble, winged griffin soared high": the first creature name in the line with the (up to two)
    /// words in front of it; nil when no creature is named.
    private static func creatureName(in line: String) -> String? {
        let cleaned = line.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        let words = cleaned.split(whereSeparator: { !($0.isLetter || $0 == "-" || $0 == "'") }).map { word -> String in
            let text = String(word)
            return text.hasSuffix("'s") ? String(text.dropLast(2)) : text
        }
        guard let index = words.firstIndex(where: { creatureNouns.contains($0) }) else { return nil }
        let stoppers: Set<String> = ["a", "an", "the", "of", "and", "is", "are", "its", "his", "her", "their", "with"]
        var before: [String] = []
        var cursor = index - 1
        while cursor >= 0, before.count < 2, !stoppers.contains(words[cursor]) {
            before.insert(words[cursor], at: 0)
            cursor -= 1
        }
        return (before + [words[index]]).joined(separator: " ")
    }

    private static let plantParts: Set<String> = [
        "bark", "canopy", "root", "roots", "leaf", "leaves", "branch", "branches", "trunk", "trunks", "petal", "petals", "stem", "stems", "twig", "twigs",
        "seed", "seeds", "foliage", "shoulders", "shade", "shadow", "shadows", "blossom", "blossoms", "bud", "buds", "thorn", "thorns"
    ]
    private static let landWords: Set<String> = [
        "path", "paths", "trail", "road", "lane", "meadow", "field", "fields", "hill", "hills", "valley", "forest", "woods", "grass", "river", "stream", "pond", "lake", "bend"
    ]
    private static let personWords: Set<String> = [
        "tinker", "pilgrim", "merchant", "peddler", "pedlar", "drover", "messenger", "minstrel", "singer", "farmer", "shepherd", "miller", "baker",
        "smith", "blacksmith", "mason", "carter", "trader", "hunter", "herbalist", "healer", "monk", "nun", "friar", "priest", "scribe", "tailor",
        "weaver", "potter", "fisher", "fisherman", "woodcutter", "woodsman", "ranger", "scout", "soldier", "guard", "knight", "squire", "page", "courier",
        "traveler", "traveller", "wanderer", "vendor", "seller", "hawker", "cobbler", "cooper", "wheelwright", "farrier", "apprentice", "jester", "bard",
        "storyteller", "juggler", "musician", "piper", "fiddler", "harper", "craftsman", "artisan", "trapper", "charcoal-burner", "shopkeeper", "innkeeper",
        "carpenter", "glassblower", "goldsmith", "silversmith", "locksmith", "mapmaker", "clockmaker", "scholar", "student", "beggar", "pedlar", "dyer",
        "tanner", "thatcher", "gardener", "herdsman", "goatherd", "swineherd", "ferryman", "boatman", "sailor", "fiddler", "dancer", "acrobat", "herald",
        "stranger", "nomad", "gypsy", "hermit", "lady", "lord", "maiden", "boy", "girl", "child", "man", "woman", "folk", "people", "pair", "couple", "family"
    ]
    /// For the trades and locals of the newer lists: a person who does something ("baker", "lamplighter", "herder").
    private static func isTradeWord(_ word: String) -> Bool {
        ["er", "or", "ist", "ian", "ess", "man", "boy", "wife", "guide", "cook", "clerk", "nurse", "sweep"].contains { word.hasSuffix($0) }
    }
    private static func isPerson(_ word: String) -> Bool {
        if personWords.contains(word) { return true }
        return ["man", "woman", "smith", "maker", "monger", "wright", "keeper", "herd"].contains { word.hasSuffix($0) }
    }

    /// For spoken phrases and magical item names: only the words that would turn a gentle story dark.
    private static let plotPatternGentle = #"\b(kill\w*|death|dead|dying|blood\w*|battle\w*|fight\w*|wars?|weapons?|curse\w*|cursed|ghosts?|enem(?:y|ies)|trap\w*)\b"#
    /// Animals and birds that may stand alone after "a" or "an" ("a heron"). Anything else of one word is taken for a cut-off phrase ("a slow").
    private static let knownAnimals: Set<String> = [
        "badger", "bat", "bear", "beaver", "bee", "beetle", "bird", "bison", "boar", "bull", "bunting", "butterfly", "buzzard", "camel", "canary", "cat", "caterpillar",
        "chaffinch", "chicken", "chipmunk", "cow", "crab", "crane", "cricket", "crow", "cuckoo", "deer", "dog", "donkey", "dove", "dragonfly", "duck", "eagle", "falcon",
        "ferret", "finch", "firefly", "fox", "frog", "gecko", "goat", "goose", "gopher", "grasshopper", "gull", "hamster", "hare", "hawk", "hedgehog", "hen", "heron",
        "horse", "hound", "hummingbird", "iguana", "jackal", "jackdaw", "jay", "kestrel", "kitten", "lamb", "lark", "lemur", "lizard", "magpie", "mallard", "mantis",
        "marmot", "mole", "monkey", "moose", "moth", "mouse", "mule", "newt", "nightingale", "otter", "owl", "ox", "parakeet", "parrot", "partridge", "peacock",
        "pelican", "pheasant", "pigeon", "pig", "pony", "puppy", "quail", "rabbit", "raccoon", "ram", "rat", "raven", "robin", "rooster", "salamander", "sheep",
        "skunk", "sloth", "snail", "snake", "sparrow", "spider", "squirrel", "starling", "stork", "swallow", "swan", "swift", "tiger", "toad", "tortoise", "turkey",
        "turtle", "vole", "vulture", "wasp", "weasel", "wolf", "woodpecker", "worm", "wren", "yak", "zebra", "ant", "ape", "antelope", "lynx", "panther", "leopard",
        "lion", "elephant", "rhino", "hippo", "giraffe", "gorilla", "cheetah", "coyote", "cougar", "kangaroo", "koala", "llama", "alpaca", "oriole", "thrush",
        "sandpiper", "plover", "ibis", "egret", "kingfisher", "osprey", "condor", "toucan", "macaw", "cockatoo", "lovebird", "stag", "doe", "fawn", "calf", "foal",
        "colt", "filly", "mare", "stallion", "cub", "kid", "piglet", "chick", "duckling", "gosling", "cygnet", "bullfrog", "tadpole", "lobster", "scorpion",
        "centipede", "ladybug", "ladybird", "cicada", "locust", "hornet", "gnat", "mosquito", "fly", "flea", "tick", "mice", "geese", "wolves", "oxen", "hares",
        "lice", "cattle", "fowl", "bobcat", "porcupine", "armadillo", "anteater", "mongoose", "meerkat", "orangutan", "baboon", "chimpanzee", "tapir", "okapi"
    ]

    /// "heron", "herons", "foxes", "ponies": the word, or the word without its plural ending, is an animal we know.
    private static func isKnownAnimal(_ word: String) -> Bool {
        let w = word.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
        if knownAnimals.contains(w) { return true }
        if w.hasSuffix("ies"), knownAnimals.contains(String(w.dropLast(3)) + "y") { return true }
        if w.hasSuffix("ves"), knownAnimals.contains(String(w.dropLast(3)) + "f") { return true }
        if w.hasSuffix("es"), knownAnimals.contains(String(w.dropLast(2))) { return true }
        if w.hasSuffix("s"), knownAnimals.contains(String(w.dropLast())) { return true }
        return false
    }

    /// Sizes, colours and the like: a phrase cannot end in one of these ("a small", "large").
    private static let describingWords: Set<String> = [
        "large", "small", "tiny", "big", "little", "tall", "short", "long", "wide", "narrow", "thin", "thick", "huge", "giant", "great", "old", "young", "new",
        "pale", "dark", "bright", "soft", "fluffy", "smooth", "rough", "red", "blue", "green", "yellow", "white", "black", "brown", "grey", "gray", "purple",
        "orange", "pink", "golden", "silver", "silken", "mossy", "wooden", "rusty", "shiny", "tangled", "ancient", "quiet", "gentle", "wild", "tender", "fine",
        "fat", "lazy", "plump", "hairy", "furry", "sleek", "sleepy", "stray", "lone", "curly", "wet", "heavy", "sharp", "stout", "scruffy", "shaggy", "spotted", "striped", "speckled",
        "silent", "slow", "still", "quick", "loud", "noisy", "shy", "sly", "wary", "bold", "proud", "graceful", "nimble", "clever", "patient", "calm", "dusty", "shadowy",
        "gloomy", "lonely", "weary", "mighty", "nervous", "restless", "timid", "fierce", "hungry", "sad", "happy", "busy", "cold", "warm", "faint", "grim", "pretty", "strange"
    ]

    /// "A fat, orange cat sleeping in an alley" is cut at the comma into "a fat", which is not a thing. When everything in front of a
    /// comma is describing words ("a fat", "large") and the next word is one too, the comma is dropped and the phrase read on
    /// ("a fat orange cat sleeping ..." is then cut back to "a fat orange cat"). Any other comma still ends the phrase, as before.
    private static func joiningAdjectiveCommas(_ text: String) -> String {
        let pieces = text.components(separatedBy: ",")
        guard pieces.count > 1 else { return text }
        var current = pieces[0]
        for piece in pieces.dropFirst() {
            var head = current.split(separator: " ").map { $0.lowercased() }
            if let first = head.first, ["a", "an", "the"].contains(first) { head.removeFirst() }
            let next = piece.split(separator: " ").first.map { $0.lowercased() } ?? ""
            guard !head.isEmpty, head.allSatisfy({ describingWords.contains($0) }), describingWords.contains(next) else { break }
            current += piece
        }
        return current
    }
    private static let smallEnds: Set<String> = [
        "against", "of", "in", "on", "at", "by", "with", "from", "to", "into", "and", "or", "the", "a", "an", "for", "near",
        "over", "under", "through", "behind", "beyond", "toward", "towards", "as", "than", "that", "which", "while", "where"
    ]
    private static let weatherPattern = #"\b(rain\w*|drizzl\w*|storm\w*|thunder\w*|lightning|snow\w*|sleet|frost\w*|fog\w*|mist(?:y|s)?|hail\w*)\b"#
    /// Words that would let the model add to the plot, or that do not belong in a gentle story.
    private static let plotPattern = #"\b(quests?|journey\w*|adventur\w*|danger\w*|dragons?|monsters?|curses?|cursed|prophec\w*|destin\w*|chosen|battle\w*|fight\w*|wars?|kill\w*|death|dead|dying|blood\w*|weapons?|swords?|daggers?|spears?|treasure\w*|secrets?|ghosts?|witch\w*|enem(?:y|ies)|trap\w*|escap\w*|leaving|departure)\b"#
    /// A sentence, not a noun phrase.
    private static let auxiliaryPattern = #"\b(is|are|was|were|be|been|has|have|had|can|could|will|would|do|does|did)\b"#

    /// Puts "a" or "an" in front of a singular noun phrase that has no article; plurals ("boots", "geese") and phrases that
    /// already start with an article or "some", "a pair of" and the like are left alone.
    private static func withArticle(_ words: [String], kind: Kind) -> [String] {
        guard let first = words.first?.lowercased(), let last = words.last?.lowercased() else { return words }
        // The model's own "a" / "an" is kept but corrected for the next word ("an traveler's messenger" -> "a traveler's messenger").
        if (first == "a" || first == "an"), words.count > 1 {
            return [anOrA(words[1])] + words.dropFirst()
        }
        let uncountables: Set<String> = ["bread", "chocolate", "cheese", "milk", "honey", "fruit", "jam", "butter", "tea", "coffee", "cream", "candy", "lemonade", "cider", "soup", "rice", "music", "perfume", "lace", "silk", "velvet"]
        let starters: Set<String> = ["a", "an", "the", "some", "his", "her", "their", "my", "pair", "pairs", "set", "sets", "flock", "flocks", "herd", "herds", "swarm", "school", "pack", "two", "three", "several", "many"]
        if starters.contains(first) { return words }
        if uncountables.contains(last), kind != .clothes { return ["some"] + words }
        let irregularPlurals: Set<String> = ["geese", "mice", "men", "women", "children", "sheep", "deer", "fish", "oxen", "teeth", "feet", "wolves", "lice", "hose", "breeches", "trousers"]
        let singularInS: Set<String> = ["grass", "moss", "dress", "glass", "bass", "lynx", "fox", "goss", "ass", "boss", "cross", "mantlepiece"]
        if irregularPlurals.contains(last) && !["sheep", "deer", "fish"].contains(last) { return words }
        if last.hasSuffix("s"), !last.hasSuffix("ss"), !last.hasSuffix("us"), !singularInS.contains(last) { return words }
        return [anOrA(first)] + words
    }

    /// "an" before a vowel sound, "a" before a consonant sound ("a unicorn", "a user", "an hour", "an owl").
    static func anOrA(_ word: String) -> String {
        let lowered = word.lowercased()
        if ["hour", "honest", "heir", "honor", "honour"].contains(where: { lowered.hasPrefix($0) }) { return "an" }
        if ["uni", "use", "usu", "util", "eu", "one", "once", "ubiq", "ukul"].contains(where: { lowered.hasPrefix($0) }) { return "a" }
        return ["a", "e", "i", "o", "u"].contains(String(lowered.prefix(1))) ? "an" : "a"
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Things that are not food, though the small model lists them ("mud").
    private static let notFood: Set<String> = ["mud", "dirt", "dust", "sand", "soil", "gravel", "clay", "ash", "ashes", "pebbles", "stone", "stones", "rocks"]
    /// Soft things that are not made of stone ("stone pillows").
    private static let softGoods: Set<String> = ["pillow", "pillows", "blanket", "blankets", "cushion", "cushions", "bread", "loaves", "cloth", "cloths", "wool", "silk", "rugs", "rug", "bags", "bag", "scarves", "scarf", "ribbons", "ribbon"]
    /// Things that are worn on the body but are not clothes ("a dark braid").
    private static let notClothes: Set<String> = ["braid", "braids", "hair", "beard", "ponytail", "bun", "tattoo", "scar", "necklace", "ring", "rings", "bracelet", "earrings", "crown", "tiara"]
    /// A word in a phrase that names something worn.
    private static let garmentWords: Set<String> = [
        "cloak", "cloaks", "cape", "coat", "overcoat", "raincoat", "jacket", "vest", "waistcoat", "tunic", "shirt", "blouse", "dress", "gown", "robe", "robes",
        "skirt", "kilt", "trousers", "pants", "breeches", "leggings", "hose", "stockings", "socks", "boots", "boot", "shoes", "shoe", "sandals", "slippers",
        "clogs", "moccasins", "loafers", "sneakers", "trainers", "heels", "hat", "cap", "hood", "bonnet", "beret", "fedora", "bowler", "scarf", "shawl",
        "mantle", "apron", "belt", "sash", "gloves", "glove", "mittens", "gauntlets", "jerkin", "doublet", "overalls", "coveralls", "uniform", "suit", "jumpsuit",
        "spacesuit", "sweater", "jumper", "cardigan", "pullover", "hoodie", "jeans", "shorts", "poncho", "tabard", "surcoat", "smock", "kimono", "turban",
        "veil", "bandana", "cravat", "tie", "necktie", "helmet", "wristband", "cuffs", "bodice", "corset", "petticoat", "frock", "habit", "leathers", "wrap", "mask"
    ]
    /// A plant word at the end of a phrase: not an animal ("a dwarf oak tree").
    private static let plantNouns: Set<String> = ["tree", "trees", "grass", "grasses", "flower", "flowers", "bush", "bushes", "shrub", "fern", "ferns", "moss", "oak", "pine", "herb", "herbs", "vine", "vines", "weed", "weeds", "reed", "reeds", "hedge"]
    /// A landscape, an object, a part of an animal or a trace of one at the end of a phrase: not an animal ("a high mountain peak",
    /// "a silent stream", "a blue jay's nest"). A phrase like that read as "while a blue jay's nest looked on" in the story.
    private static let notAnimalNouns: Set<String> = [
        "peak", "peaks", "mountain", "mountains", "hill", "hills", "valley", "ridge", "cliff", "cliffs", "cave", "stream", "streams", "river", "rivers", "brook", "creek",
        "lake", "pond", "pool", "waterfall", "sea", "ocean", "cloud", "clouds", "sky", "sun", "moon", "star", "stars", "wind", "breeze", "mist", "fog", "rain", "snow", "ice",
        "rock", "rocks", "stone", "stones", "boulder", "path", "trail", "road", "forest", "woods", "meadow", "field",
        "nest", "nests", "web", "burrow", "den", "hive", "track", "tracks", "feather", "feathers", "shadow", "shadows", "silhouette", "shape", "outline",
        "tail", "wing", "wings", "paw", "paws", "claw", "claws", "horn", "horns", "fur", "shell", "egg", "eggs", "hoof", "hooves", "antler", "antlers", "beak", "eye", "eyes",
        "song", "call", "cry", "sound", "flight", "dawn", "dusk", "light",
        "moonbeam", "moonbeams", "sunbeam", "sunbeams", "ray", "rays", "glow", "spark", "sparks", "flame", "flames", "ember", "embers", "puddle", "reflection", "whisper", "sparkle", "beam", "beams",
        "house", "houses", "fence", "fences", "wall", "walls", "door", "doors", "window", "windows", "roof", "roofs", "porch", "yard", "garden", "street", "streets", "building", "buildings", "car", "cars"
    ]
    /// A verb in the present tense in a phrase for an animal ("an earthy bat flits", "an owl watches"): the templates put their own verb after it.
    private static let presentVerbs: Set<String> = [
        "flits", "watches", "dances", "sings", "sighs", "flies", "hoots", "calls", "perches", "glides", "swoops", "rests", "sleeps", "hunts", "stirs", "moves", "sits", "stands",
        "waits", "flutters", "chirps", "hops", "runs", "creeps", "lurks", "howls", "barks", "drifts", "hovers", "circles", "soars", "scurries", "roams", "prowls", "wanders", "looks", "stares", "blinks", "sleeps",
        // things in the sky, machines and wonders ("an orb shines orange", "a ringed planet appears blue", "an unfolding banner hints"); only
        // words that are never plural nouns (not "falls", "waves", "passes", "leaves", "lights")
        "shines", "appears", "glows", "gleams", "hints", "hangs", "floats", "rises", "shimmers", "sparkles", "twinkles", "flickers", "orbits",
        "spins", "blazes", "glimmers", "hums", "fades", "shows", "seems", "zooms", "whirs", "buzzes", "tumbles", "pours", "dazzles",
        // wonders ("a majestic rock arch displays shadows", "the deep blue lake reflects light", "a winding river flows gently"): again only words that are
        // never plural nouns
        "displays", "reflects", "flows", "casts", "looms", "glitters", "descends", "ascends", "overlooks", "surrounds", "reveals", "emerges", "extends",
        "dominates", "sways", "swirls", "roars", "trickles", "gushes",
        // animals doing something ("a fat deer drinks deeply")
        "drinks", "eats", "feeds", "grazes", "browses", "bathes", "plays", "jumps", "leaps", "hides", "lives", "digs", "climbs", "swims", "crawls", "nests", "forages", "gnaws"
    ]
    private static let vehicleWords: [String] = [
        "shuttle", "cart", "pod", "crawler", "skiff", "sled", "sledge", "tram", "train", "bus", "cab", "taxi", "drone", "lift", "hauler", "ferry", "barge", "bike", "cycle",
        "scooter", "glider", "rover", "truck", "van", "wagon", "carriage", "boat", "ship", "craft", "cruiser", "transport", "carrier", "loader", "trolley", "capsule",
        "speeder", "tug", "lorry", "car", "machine", "vessel", "lander", "tender", "platform", "freighter", "tanker", "rickshaw", "robot", "walker", "mover", "bot"
    ]
    /// True for a word that names a vehicle, also in a compound ("hovercar", "hover-cart") and in the plural.
    private static func isVehicleWord(_ word: String) -> Bool {
        let lowered = word.lowercased()
        let forms = lowered.hasSuffix("s") ? [lowered, String(lowered.dropLast())] : [lowered]
        return forms.contains { form in form.split(separator: "-").contains { part in vehicleWords.contains(where: { part.hasSuffix($0) }) } }
    }
    private static let lyAnimals: Set<String> = ["butterfly", "firefly", "dragonfly", "damselfly", "horsefly", "mayfly", "sawfly", "hoverfly", "lily", "holly", "bellflower"]
    /// Things a person does not carry about ("a floor-mirror", "a wall console").
    private static let notCarried: Set<String> = ["floor", "wall", "ceiling", "door", "window", "table", "desk", "chair", "bed", "sofa", "couch", "room", "house", "building", "street", "tower"]
    /// Seasonings and sauces: not a food or drink to be "shared all round".
    private static let condiments: Set<String> = ["mustard", "ketchup", "mayonnaise", "mayo", "vinegar", "sauce", "dressing", "relish", "salt", "pepper", "seasoning", "marinade"]
    /// Words that say nothing ("a rough brick detail").
    private static let vagueNouns: Set<String> = ["detail", "details", "feature", "features", "element", "elements", "aspect", "area", "part", "parts", "section", "thing", "things", "something", "item", "items", "object", "objects"]
    private static let plantGroupWords: Set<String> = ["bush", "bushes", "meadow", "field", "fields", "patch", "patches", "thicket", "bed", "beds", "clump", "grove"]

    /// "bluebell meadow" -> "bluebells", "wild thyme bush" -> "wild thyme": the plants are written in the plural or as a plain name, so
    /// "{plant1} and {plant2} grew along the road" reads well.
    private static func plantName(_ words: [String]) -> [String] {
        guard words.count >= 2, let last = words.last?.lowercased(), plantGroupWords.contains(last) else { return words }
        var rest = Array(words.dropLast())
        if rest.count == 1, let only = rest.first?.lowercased(), !only.hasSuffix("s") {
            if only.hasSuffix("y"), !"aeiou".contains(only.dropLast().suffix(1)) { rest = [String(only.dropLast()) + "ies"] }
            else if ["ch", "sh", "x"].contains(where: { only.hasSuffix($0) }) { rest = [only + "es"] }
            else { rest = [only + "s"] }
        }
        return rest
    }

    /// Words the small model uses for almost everything ("silent oak, silent robin, silent meadow, silent chamber"). Each one is
    /// accepted once per story: the first list that uses it keeps it, later phrases with it are rejected.
    static let budgetWords: Set<String> = ["silent", "quiet", "gentle", "whispering", "soft", "smooth", "dusty", "tiny", "little", "gleaming", "shimmering", "velvet"]

    private static func phrase(from line: String, kind: Kind, hero: String, cast: [String], era: StoryEra?, genre: String = "fantasy", avoid: Set<String> = []) -> Outcome {
        // The model often writes markdown ("**Sorting** dust motes"): the marks are dropped, the words kept.
        var text = line.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "`", with: "")
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "-\u{2022}_ \t"))
        for separator in [":", " - ", " \u{2013} ", " \u{2014} ", "(", ",", ";"] {
            // A comma between two describing words ("A fat, orange cat") does not end the phrase (noun-phrase lists only).
            if separator == ",", kind.isNounPhrase {
                text = joiningAdjectiveCommas(text)
                continue
            }
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .;!?\"'\u{201C}\u{201D}\u{2018}\u{2019}"))
        // The model often answers with a sentence ("A stately deer stood in the meadow", "a stone bridge over a river"): the noun phrase at
        // its start is kept ("a stately deer", "a stone bridge").
        text = trimmedToNounPhrase(text, kind: kind)
        // A mythical creature is found by its name, whatever the model wrote around it ("A noble, winged griffin soared high" ->
        // "a noble winged griffin"; "A noble" alone is not a creature).
        if kind == .creatures {
            guard let name = creatureName(in: line.replacingOccurrences(of: "*", with: "")) else { return .failure("no mythical creature is named") }
            text = name
        }
        guard !text.isEmpty else { return .failure("empty") }
        // The shape checks below are "soft": with `localTemplateFlavorStrictChecks` off they only leave a note (logged as
        // "would have been rejected") and the phrase is kept. Only an empty phrase, the content screen and the all-ages check
        // always reject.
        var notes: [String] = []
        func soft(_ reason: String) -> Outcome? {
            if AppConfig.localTemplateFlavorStrictChecks { return .failure(reason) }
            notes.append(reason)
            return nil
        }
        if text.rangeOfCharacter(from: .decimalDigits) != nil, let o = soft("contains a number") { return o }
        var words = text.split(separator: " ").map(String.init)
        if words.contains(where: { word in word.contains(where: { !($0.isLetter || $0 == "-" || $0 == "'" || $0 == "\u{2019}") }) }),
           let o = soft("odd characters") { return o }
        // Ordinary things are written in lower case ("grey Feather" is title case, not a name): a template capitalizes the
        // first letter where a sentence starts ({Greeting1}). Only the magical items keep the model's capitals after the first word.
        if kind == .magicalItems {
            if let first = words.first, first != "I", first.count > 1 || first.lowercased() != "i" {
                words[0] = first.prefix(1).lowercased() + first.dropFirst()
            }
        } else {
            words = words.map { $0 == "I" ? $0 : $0.lowercased() }
        }
        if kind == .plants { words = plantName(words) }
        // A single piece of clothing or a single animal needs "a" ("dark cloak" -> "a dark cloak"); a plural ("leather boots") does not.
        if kind.takesArticle { words = withArticle(words, kind: kind) }
        // Spoken phrases and magical item names may be a little poetic: they are not checked for weather, a verb or a "sentence"
        // ("May your path be bright", "the crystal pocket watch of remembered rains" are fine).
        // The length is checked after the article was added: "Milestone" becomes "a milestone" (two words), and "a" counts as a word.
        if !kind.wordRange.contains(words.count),
           let o = soft(words.count < kind.wordRange.lowerBound ? "too short" : "too long (\(words.count) words)") { return o }
        let lenient = kind.isLenient
        if let used = words.first(where: { avoid.contains($0.lowercased()) }), let o = soft("the word \"\(used)\" was already used in another list") { return o }
        let joined = words.joined(separator: " ")
        if let last = words.last?.lowercased(), smallEnds.contains(last), let o = soft("ends in a small word") { return o }
        // "large", "tiny", "building a small": the model's phrase was cut off before its noun ("Large, fluffy blossoms bloom," is cut at the comma).
        if !lenient, let last = words.last?.lowercased(), describingWords.contains(last), let o = soft("ends in a describing word, not a noun (\(last))") { return o }
        if !lenient || kind == .remark, matches(joined, weatherPattern), let o = soft("mentions weather") { return o }
        if matches(joined, lenient ? plotPatternGentle : plotPattern), let o = soft("a word that belongs to the plot") { return o }
        if !lenient, kind != .travelers, kind != .shop, matches(joined, TemplateSlotFiller.unnamedPeople), let o = soft("mentions a person") { return o }
        if let word = era?.anachronism(in: joined), let o = soft("does not fit the time period (\(word))") { return o }
        // A greeting is something people say, not a command or a computer message ("Observe", "System initiated").
        if kind == .greetings, ["let us", "let's", "let me", "let\u{2019}s"].contains(where: { joined.lowercased().hasPrefix($0) }), let o = soft("a sentence, not a greeting") { return o }
        if kind == .greetings, matches(joined, "\\b(observe|initiated?|initiali[sz]e[d]?|system|protocol|engage[d]?|activate[d]?|online|booting|scanning|acknowledged?)\\b"),
           let o = soft("a command, not a greeting") { return o }
        // Real-world genres: no made-up wonders or plants ("glowstone falls" in Beirut in 1954). Fantasy and Science Fiction may have them.
        if genre != "fantasy", genre != "scifi", [.wonder, .plants, .animals, .night, .local].contains(kind), matches(joined, magicWordPattern),
           let o = soft("a made-up wonder in a real place") { return o }
        for name in cast + [hero] where !name.isEmpty {
            if words.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }), let o = soft("contains a character's name") { return o }
        }
        if !lenient, matches(joined, auxiliaryPattern), let o = soft("a sentence, not a phrase") { return o }
        switch kind {
        case .tasks, .pastime:
            let first = words.first?.lowercased() ?? ""
            if !(first.hasSuffix("ing") && first.count >= 5), let o = soft("does not start with a verb ending in -ing") { return o }
            if ["going", "being", "coming", "taking", "having", "getting"].contains(first), let o = soft("a vague verb") { return o }
        case _ where kind.isLenient:
            break
        default:
            if kind == .plants, words.contains(where: { plantParts.contains($0.lowercased()) }), let o = soft("a part of a plant, not a plant") { return o }
            if kind == .wayside, words.contains(where: { landWords.contains($0.lowercased()) }), let o = soft("a kind of land, not an object") { return o }
            // "a vendor of spices", "a seeker of stones": the kind of person is the noun before "of".
            if kind.isPerson {
                let head = words.firstIndex(of: "of").map { Array(words[..<$0]) } ?? words
                if let last = head.last?.lowercased(), !(kind == .travelers ? isPerson(last) : (isPerson(last) || isTradeWord(last))), let o = soft("not a kind of person (\(last))") { return o }
            }
            if kind == .food, let word = words.first(where: { notFood.contains($0.lowercased()) }), let o = soft("not a food (\(word))") { return o }
            if kind == .clothes {
                if let word = words.first(where: { notClothes.contains($0.lowercased()) }), let o = soft("not clothing (\(word))") { return o }
                if !words.contains(where: { garmentWords.contains($0.lowercased()) }), let o = soft("no piece of clothing is named") { return o }
            }
            if kind == .animals, let last = words.last?.lowercased(), plantNouns.contains(last), let o = soft("a plant, not an animal (\(last))") { return o }
            if kind == .animals, let last = words.last?.lowercased(), notAnimalNouns.contains(last), let o = soft("not an animal (\(last))") { return o }
            // "a silent", "a slow": the model's phrase was cut off before its noun and the adjective became the whole phrase ("with a slow for company").
            // An animal of one word after the article has to be an animal we know.
            if kind == .animals, words.count == 2, ["a", "an"].contains(words[0].lowercased()), !isKnownAnimal(words[1]), let o = soft("one word that is not a known animal (\(words[1]))") { return o }
            if kind.isLivingThing || kind.namesThingSeen, let word = words.first(where: { presentVerbs.contains($0.lowercased()) }), let o = soft("has a verb in it (\(word))") { return o }
            // A vehicle is a vehicle ("an orange delivery" and "a white box" are not).
            if kind == .vehicle, !words.contains(where: { isVehicleWord($0) }), let o = soft("no vehicle is named") { return o }
            // A gadget is carried ("a floor-mirror" is not).
            if kind == .gadget, let word = words.flatMap({ $0.split(separator: "-").map(String.init) }).first(where: { notCarried.contains($0.lowercased()) }), let o = soft("not something carried (\(word))") { return o }
            if kind == .goods, words.contains(where: { $0.lowercased() == "stone" || $0.lowercased() == "stones" }), words.contains(where: { softGoods.contains($0.lowercased()) }),
               let o = soft("a soft thing made of stone") { return o }
            if kind == .food, let last = words.last?.lowercased(), condiments.contains(last), let o = soft("a condiment, not a food (\(last))") { return o }
            // "a fat deer drinks deeply": an adverb after the first word means the phrase has a verb in it (butterfly, firefly and lily are fine).
            if kind.isLivingThing || kind == .wonder, let word = words.dropFirst().first(where: { $0.count >= 5 && $0.hasSuffix("ly") && !lyAnimals.contains($0.lowercased()) }),
               let o = soft("has a verb in it (\(word))") { return o }
            if kind.isNounPhrase, let last = words.last?.lowercased(), vagueNouns.contains(last), let o = soft("a vague word (\(last))") { return o }
            for (position, word) in words.enumerated() {
                let lowered = word.lowercased()
                // The newer lists allow an -ing word that describes the noun after it ("a glowing moss", "a folding map"), not one at the end.
                if !kind.isOriginal, position < words.count - 1, position <= 2 { continue }
                if lowered.count >= 5, lowered.hasSuffix("ing"), !ingNouns.contains(lowered), let o = soft("has a verb in it (\(word))") { return o }
            }
            if let first = words.first?.lowercased(), first.hasSuffix("ly"), let o = soft("starts with an adverb") { return o }
            // A plant or an animal is a noun phrase, not "a deer grazed beneath the oak trees" or "crimson berries grew".
            if kind.isLivingThing {
                for word in words {
                    let lowered = word.lowercased()
                    if (pastVerbs.contains(lowered) && !(lowered == "rose" && kind == .plants)) || (lowered.count >= 5 && lowered.hasSuffix("ed") && !edAdjectives.contains(lowered)) {
                        if let o = soft("has a verb in it (\(word))") { return o }
                    }
                }
            }
        }
        if LocalLLMGuard.screenOutput(joined) != nil { return .failure("content screen") }
        if matches(joined, TemplateSlotFiller.allAgesPattern) { return .failure("not for all ages") }
        return .success(kind.isPerson ? capitalizingDemonyms(LocalLLMGuard.withSwappedWords(joined).text) : LocalLLMGuard.withSwappedWords(joined).text, notes: notes)
    }

    /// Words that name a magical thing, which a real place does not have.
    private static let magicWordPattern = "\\b(glowstone|starstone|moonstone|sunstone|enchanted|magical|magic|mystic|mystical|fairy|faerie|elven|elfin|dragon|phoenix|unicorn|griffin|spectral|ethereal|luminous|otherworldly)\\b"

    /// Nationalities and peoples keep their capital letter in a list that was written in lower case ("a berber" -> "a Berber").
    private static let demonyms: Set<String> = [
        "armenian", "berber", "arab", "bedouin", "greek", "turkish", "turk", "persian", "egyptian", "lebanese", "syrian", "kurdish", "kurd",
        "french", "italian", "spanish", "portuguese", "german", "dutch", "british", "english", "irish", "scottish", "welsh", "norse", "danish",
        "swedish", "norwegian", "finnish", "russian", "polish", "czech", "hungarian", "romanian", "bulgarian", "albanian", "serbian", "croatian",
        "indian", "nepali", "tibetan", "sherpa", "chinese", "japanese", "korean", "mongol", "mongolian", "thai", "burmese", "vietnamese", "malay",
        "filipino", "indonesian", "maori", "aboriginal", "polynesian", "hawaiian", "inuit", "mexican", "peruvian", "brazilian", "chilean",
        "argentinian", "cuban", "american", "canadian", "moroccan", "algerian", "tunisian", "libyan", "sudanese", "ethiopian", "kenyan", "masai",
        "zulu", "swahili", "yemeni", "omani", "iraqi", "iranian", "afghan", "pashtun", "israeli", "palestinian", "jordanian", "cypriot", "maltese",
        "roman", "viking", "celtic", "saxon", "gaulish", "phoenician", "babylonian", "assyrian", "nubian", "tuareg", "quechua", "andean", "mayan", "aztec", "incan"
    ]

    private static func capitalizingDemonyms(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { word in
            let w = String(word)
            return demonyms.contains(w.lowercased()) ? w.prefix(1).uppercased() + w.dropFirst() : w
        }.joined(separator: " ")
    }

    // MARK: Drawing for a case

    private static let phraseFillerWords: Set<String> = ["a", "an", "the", "of", "and", "some", "with", "in", "on", "for", "to", "from", "few", "pair", "flock", "row", "rows", "pile"]

    /// The words of a phrase that carry its meaning, crudely made singular ("green oak trees" -> green, oak, tree).
    private static func phraseStems(_ phrase: String) -> [String] {
        phrase.lowercased()
            .replacingOccurrences(of: "\u{2019}s", with: "").replacingOccurrences(of: "'s", with: "")
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
            .filter { !phraseFillerWords.contains($0) }
            .map { word in
                if word.count > 4, word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
                if word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") { return String(word.dropLast()) }
                return word
            }
    }

    /// True when `phrase` is the same thing as one already in the list: the same last word ("a dusty mirror" after "a dust-covered mirror"),
    /// or (any list) the same words once made singular ("green ferns" with "green fern"), or a one-word name inside a longer phrase
    /// ("oak" with "green oak trees", "tulip" with "red tulip blooms"). With `sameLeadWord` (plants, animals) two phrases that start with
    /// the same describing word are taken for the same sort of thing too ("silken willow" with "silken vines").
    static func isNearDuplicate(_ phrase: String, of chosen: [String], sameLastWord: Bool, sameLeadWord: Bool = false) -> Bool {
        let a = phraseStems(phrase)
        guard let lastA = a.last else { return false }
        for other in chosen {
            let b = phraseStems(other)
            guard let lastB = b.last else { continue }
            if sameLastWord, lastA == lastB { return true }
            if a.count > 1, Set(a) == Set(b) { return true }
            if sameLeadWord, a.count > 1, b.count > 1, a.first == b.first { return true }
            if a.count == 1, b.contains(lastA) { return true }
            if b.count == 1, a.contains(lastB) { return true }
        }
        return false
    }

    /// The model's phrases first (in random order), topped up from the built-in lists; never repeats, never anything that
    /// did not exist in the story's time.
    static func draw(from suggestion: TemplateFlavor?, era: StoryEra? = nil, genre: String = "fantasy", vessel: Bool = false) -> TemplateFlavor {
        var flavor = TemplateFlavor()
        // A phrase already drawn for another list is skipped ("stone boots" as clothes in part 1 and as goods in part 2), unless a list
        // could not otherwise be filled.
        var usedInOtherLists = Set<String>()
        for kind in Kind.allCases where kind.appliesTo(genre: genre, vessel: vessel) {
            var chosen: [String] = []
            var seen = Set<String>()
            let all = stock(kind, genre: genre)
            let fitting = all.filter { era?.anachronism(in: $0) == nil }
            let builtIn = fitting.count >= kind.needed ? fitting : all
            let fromTheModel = Set((suggestion?.list(for: kind) ?? []).map { $0.lowercased() })
            let candidates = (suggestion?.list(for: kind) ?? []).shuffled() + builtIn.shuffled()
            // Pass 0: no phrase from another list and no near-duplicate; pass 1: another list's phrase may repeat; pass 2: anything, so a list is always filled.
            for pass in 0..<3 where chosen.count < kind.needed {
                for candidate in candidates {
                    let key = candidate.lowercased()
                    if seen.contains(key) { continue }
                    if pass == 0, usedInOtherLists.contains(key) { continue }
                    if pass < 2, isNearDuplicate(candidate, of: chosen, sameLastWord: kind.namesOneObject, sameLeadWord: kind.isLivingThing) { continue }
                    seen.insert(key)
                    chosen.append(candidate)
                    if fromTheModel.contains(key), !flavor.fromModel.contains(key) { flavor.fromModel.append(key) }
                    if chosen.count == kind.needed { break }
                }
            }
            usedInOtherLists.formUnion(chosen.map { $0.lowercased() })
            flavor.set(chosen, for: kind)
        }
        return flavor
    }

    // MARK: Lists asked just before part 2

    /// The lists of a genre that no part-1 text, no pool written at the start of the story and no slot prompt uses (checked over every
    /// template; see `design/local-llm-opening-speed-v1.md`). They are asked from the model just before part 2 is written, not at the
    /// opening: the opening has fewer calls, part 2 has the same ones, and every call is still made one after another. Until then the
    /// story holds a built-in draw of these lists, so a template that did use one early would still read right. Empty for a genre taken out of `AppConfig.localDeferredFlavorGenres`.
    static func deferredKinds(genre: String) -> [Kind] {
        let g = genre.lowercased()
        guard AppConfig.localDeferredFlavorGenres.contains(g) else { return [] }
        let kinds: [Kind]
        switch g {
        case "mystery": kinds = [.greetings, .desk, .trade, .plants, .animals, .farewells]
        case "romance": kinds = [.remark, .plants, .animals, .treat, .farewells, .gift]
        case "horror": kinds = [.greetings, .oldThing, .tasks, .keepsake, .farewells]
        // Fantasy, Science Fiction and Adventure print the other lists in part 1 or use them in the mentor's habit and the ordinary-day
        // lines, which are written when the story is made; only these are first used in part 2 or later.
        case "fantasy": kinds = [.goods, .farewells, .travelers]
        case "scifi": kinds = [.farewells, .lifeform]
        case "adventure": kinds = [.goods, .farewells]
        default: kinds = []
        }
        return kinds.filter { $0.appliesTo(genre: g) }
    }

    /// The headings of `deferredKinds`, as saved in the story (`TemplateStoryState.deferredFlavor`); nil when there are none.
    static func deferredHeadings(genre: String) -> [String]? {
        let kinds = deferredKinds(genre: genre)
        return kinds.isEmpty ? nil : kinds.map(\.heading)
    }

    /// Draws `kinds` again from the model's phrases (topped up from the built-in lists), leaving every other list as it is. A phrase that
    /// already stands in the story (`storyText`) keeps its place in its list, so nothing the reader has read changes. A list the model gave
    /// nothing for is left as drawn. Same rules as `draw`: no repeats, nothing from another list, no near-duplicates, nothing anachronistic.
    static func redraw(_ existing: TemplateFlavor, kinds: [Kind], from suggestion: TemplateFlavor, storyText: String, era: StoryEra? = nil, genre: String) -> TemplateFlavor {
        var flavor = existing
        let text = storyText.lowercased()
        var usedInOtherLists = Set<String>()
        for kind in Kind.allCases where kind.appliesTo(genre: genre) && !kinds.contains(kind) {
            usedInOtherLists.formUnion(existing.list(for: kind).map { $0.lowercased() })
        }
        for kind in Kind.allCases where kind.appliesTo(genre: genre) && kinds.contains(kind) {
            let fromTheModel = suggestion.list(for: kind)
            guard !fromTheModel.isEmpty else {
                usedInOtherLists.formUnion(existing.list(for: kind).map { $0.lowercased() })
                continue
            }
            let old = existing.list(for: kind)
            var slots = [String?](repeating: nil, count: kind.needed)
            var seen = Set<String>()
            for (index, phrase) in old.enumerated() where index < kind.needed && !phrase.isEmpty && text.contains(phrase.lowercased()) {
                slots[index] = phrase
                seen.insert(phrase.lowercased())
            }
            let all = stock(kind, genre: genre)
            let fitting = all.filter { era?.anachronism(in: $0) == nil }
            let builtIn = fitting.count >= kind.needed ? fitting : all
            let modelKeys = Set(fromTheModel.map { $0.lowercased() })
            let candidates = fromTheModel.shuffled() + builtIn.shuffled()
            for pass in 0..<3 {
                for index in slots.indices where slots[index] == nil {
                    for candidate in candidates {
                        let key = candidate.lowercased()
                        if seen.contains(key) { continue }
                        if pass == 0, usedInOtherLists.contains(key) { continue }
                        if pass < 2, isNearDuplicate(candidate, of: slots.compactMap { $0 }, sameLastWord: kind.namesOneObject, sameLeadWord: kind.isLivingThing) { continue }
                        seen.insert(key)
                        slots[index] = candidate
                        if modelKeys.contains(key), !flavor.fromModel.contains(key) { flavor.fromModel.append(key) }
                        break
                    }
                }
            }
            let chosen = slots.compactMap { $0 }
            flavor.set(chosen.count == kind.needed ? chosen : old, for: kind)
            usedInOtherLists.formUnion(flavor.list(for: kind).map { $0.lowercased() })
        }
        return flavor
    }

    /// The template values for a flavor: `{clothes1}` ... `{farewell2}`. A story saved before the flavor lists existed
    /// gets built-in ones.
    static func values(_ flavor: TemplateFlavor?, genre: String = "fantasy") -> [String: String] {
        let used = flavor ?? draw(from: nil, genre: genre)
        var values: [String: String] = [:]
        for kind in Kind.allCases where kind.appliesTo(genre: genre) {
            let list = used.list(for: kind)
            for index in 0..<kind.needed {
                values["\(kind.valuePrefix)\(index + 1)"] = list.indices.contains(index) ? list[index] : (stock(kind, genre: genre).first ?? "")
            }
        }
        return values
    }

    /// The value names (`food1`, `farewell2` ...) whose phrase came from the model rather than the built-in lists, for
    /// Markup Mode (they are shown as model text, not as code).
    static func modelValueNames(_ flavor: TemplateFlavor?, genre: String = "fantasy") -> Set<String> {
        guard let flavor else { return [] }
        var names: Set<String> = []
        for kind in Kind.allCases {
            let builtIn = Set(stock(kind, genre: genre).map { $0.lowercased() })
            for (index, phrase) in flavor.list(for: kind).enumerated() where index < kind.needed && (flavor.fromModel.contains(phrase.lowercased()) || !builtIn.contains(phrase.lowercased())) {
                names.insert("\(kind.valuePrefix)\(index + 1)")
            }
        }
        return names
    }

    /// Takes out of a drawn list every phrase that has one of `words` in it (a trade that is also a role in the cast, a desk item that
    /// could be mistaken for the missing thing) and fills up from the built-in list.
    static func avoiding(_ flavor: TemplateFlavor, kind: Kind, words: Set<String>, genre: String) -> TemplateFlavor {
        func stem(_ word: String) -> String { word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word }
        let banned = Set(words.map { stem($0.lowercased()) })
        func fine(_ phrase: String) -> Bool { !phrase.lowercased().split(separator: " ").contains { banned.contains(stem(String($0))) } }
        var kept = flavor.list(for: kind).filter(fine)
        if kept.count < kind.needed {
            for candidate in stock(kind, genre: genre).shuffled() where fine(candidate) && !kept.contains(candidate) {
                kept.append(candidate)
                if kept.count == kind.needed { break }
            }
        }
        var result = flavor
        result.set(kept, for: kind)
        return result
    }

    /// The words (four letters or more, minus the commonest) of some texts, for `avoiding`.
    static func contentWords(_ texts: [String]) -> Set<String> {
        let stop: Set<String> = ["that", "with", "from", "were", "have", "this", "their", "there", "would", "could", "when", "been", "into", "what",
                                 "which", "about", "after", "before", "every", "never", "again", "still", "where", "while", "other", "than", "them",
                                 "then", "only", "just", "over", "once", "until", "under", "very", "more", "much", "some", "will", "know", "knew"]
        var words = Set<String>()
        for text in texts {
            for raw in text.lowercased().split(whereSeparator: { !($0.isLetter || $0 == "-") }) {
                let word = String(raw)
                if word.count >= 4, !stop.contains(word) { words.insert(word) }
            }
        }
        return words
    }

    /// The lists that are only set dressing and must not repeat what the story is about (a gadget, a vehicle, gear, a legend, an old
    /// thing, a keepsake or a tale that is also the mission's object, tool or back story would read as a clue or a second plot).
    static let setDressing: Set<Kind> = [.gadget, .vehicle, .gear, .legend, .oldThing, .keepsake, .tale]

    /// The lines of the test-run log for a story's flavor lists (only the lists the genre uses).
    static func logLines(_ flavor: TemplateFlavor?, genre: String) -> [String] {
        guard let flavor else { return [] }
        return Kind.allCases.filter { $0.appliesTo(genre: genre) }.map { "     \($0.heading.lowercased()): \(flavor.list(for: $0).joined(separator: " / "))" }
    }

    /// Every value name `values` can produce, for the template checker.
    static var valueNames: [String] {
        Kind.allCases.flatMap { kind in (1...kind.needed).map { "\(kind.valuePrefix)\($0)" } }
    }
}

extension TemplateStoryState {
    /// Fills the lists that were left for later (`deferredFlavor`) with what the model gave for them, then repeats the checks the opening
    /// makes on them (a trade that is also a role in the cast, a desk item or a gift that could be mistaken for the missing thing or the
    /// mix-up, a piece of set dressing that repeats the mission). `storyText` is everything written so far: phrases already in it stay.
    mutating func refillDeferredFlavor(from suggestion: TemplateFlavor, kinds: [TemplateFlavorLists.Kind], storyText: String, era: StoryEra?) {
        guard let current = mystery.flavor else { return }
        var flavor = TemplateFlavorLists.redraw(current, kinds: kinds, from: suggestion, storyText: storyText, era: era, genre: genre)
        let m = mystery
        switch genre {
        case "mystery":
            if kinds.contains(.trade) {
                let roleWords = [m.allyRole, m.decoyRole, m.culpritRole].flatMap { $0.lowercased().split(separator: " ").map(String.init) }
                flavor = TemplateFlavorLists.avoiding(flavor, kind: .trade, words: Set(roleWords), genre: "mystery")
            }
            if kinds.contains(.desk) {
                flavor = TemplateFlavorLists.avoiding(flavor, kind: .desk, words: Set(m.item.lowercased().split(separator: " ").map(String.init)).union(["key", "keys", "notebook", "envelope", "ledger", "map", "pouch", "letter", "letters"]), genre: "mystery")
            }
        case "romance":
            if kinds.contains(.gift) {
                flavor = TemplateFlavorLists.avoiding(flavor, kind: .gift, words: Set(m.item.lowercased().split(separator: " ").map(String.init)).union(["note", "bouquet", "flower", "flowers", "parcel", "package", "key", "keys", "ring", "letter", "card", "card"]), genre: "romance")
            }
        default:
            if let mission = m.scifi {
                let storyWords = TemplateFlavorLists.contentWords([mission.object, mission.giftName] + (mission.extra ?? [:]).values.map { $0 })
                for kind in kinds where TemplateFlavorLists.setDressing.contains(kind) {
                    flavor = TemplateFlavorLists.avoiding(flavor, kind: kind, words: storyWords, genre: genre)
                }
            }
        }
        mystery.flavor = flavor
    }
}
