import Foundation

// The central-trouble seeds for the genre flows: one sentence per seed, drawn once when a Short or Long Story is created
// (see `GenreSeedPlanner` in GenreSeedPlanner.swift) and placed in the story's premise as "Central trouble: ...". A seed says
// what kind of trouble, who or what is on the other side and what is at stake, with no names; the flow still decides the
// phases and the turn. Each seed lists the flows it fits, so a story is only ever given a seed that suits its flow.
// Mystery has its own seeds (MysteryFlows.swift). The wording lives in `other/genre-seeds-pack-v1.md`; edit it here to tune it.
//
// GENERATED from the reviewed pack (5 Dec 2026). To change a seed, edit the text below and keep `flows` correct:
//   - Living-opponent genres (Fantasy, Science Fiction, Adventure, Thriller, Horror, Crime, Western, War & Military,
//     Historical Fiction): every seed names an opposing party, except the "no opponent" seeds of the four flows that have
//     none by design (Against the Wild, The Expedition, Out of the Ashes, Crisis Aboard), which only those flows draw.
//   - `isGentle` seeds are the only ones drawn for a Children's story in another genre (a Children's secondary genre).
//   - GenreSeedTests fails the build if any flow has fewer than six seeds.

/// One central trouble for a genre flow story.
struct GenreSeed: Equatable {
    let id: String
    let text: String
    /// The flows this seed may be drawn for.
    let flows: [StoryFlowKind]
    /// Fit for a Children's story whose primary genre is not Children's Fiction.
    let isGentle: Bool
}

enum GenreSeedLibrary {
    /// Every seed written for this genre (empty for Mystery, which has its own, and for any genre without flows).
    static func seeds(for category: StoryGenreCategory) -> [GenreSeed] {
        switch category {
        case .fantasy: return fantasySeeds
        case .scienceFiction: return scienceFictionSeeds
        case .thriller: return thrillerSeeds
        case .horror: return horrorSeeds
        case .romance: return romanceSeeds
        case .crime: return crimeSeeds
        case .historicalFiction: return historicalFictionSeeds
        case .adventure: return adventureSeeds
        case .literaryFiction: return literaryFictionSeeds
        case .drama: return dramaSeeds
        case .comedy: return comedySeeds
        case .western: return westernSeeds
        case .warAndMilitary: return warAndMilitarySeeds
        case .youngAdult: return youngAdultSeeds
        case .childrens: return childrensSeeds
        default: return []
        }
    }

    /// The seeds that may be drawn for this flow (every seed of its genre that lists it).
    static func seeds(for flow: StoryFlowKind) -> [GenreSeed] {
        guard let category = GenreFlowLibrary.definition(for: flow)?.category else { return [] }
        return seeds(for: category).filter { $0.flows.contains(flow) }
    }

    // MARK: Fantasy

    private static let fantasySeeds: [GenreSeed] = [
        GenreSeed(id: "fantasy-seed-1", text: "A being out of the old stories arrives to collect a debt the hero's family made generations ago, and will take the family's home if it is not paid by the next full moon.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-2", text: "The one word that keeps an old door shut has been forgotten, and a stranger is offering to remember it for a price no one should pay.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-3", text: "Two claimants have an equal right to a vacant seat of power, and the hero holds the one fact that decides between them.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril], isGentle: true),
        GenreSeed(id: "fantasy-seed-4", text: "An old law names the hero as the one who must answer for a wrong no one living committed, and the judge will rule in three days.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril], isGentle: false),
        GenreSeed(id: "fantasy-seed-5", text: "A rival enters the hero in a contest agreed to long ago, and the prize is the hero's home and livelihood.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-6", text: "A creature the hero's people have kept caged for years is breaking free, and what it wants is not what anyone believes.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-7", text: "Someone has taken the hero's name, and the world is beginning to treat the thief as the real one.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-8", text: "A mapmaker's maps have begun to change the land they show, and a rival is redrawing the borders to suit themselves.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-9", text: "A wedding meant to seal a truce is three days off, and one of the two sides has quietly decided to break it.", flows: [.fantasyQuest, .fantasyRealmInPeril], isGentle: false),
        GenreSeed(id: "fantasy-seed-10", text: "A healer's gift is draining a little more each day, and the one drawing it off is a friend who does not know.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyWonderTale], isGentle: false),
        GenreSeed(id: "fantasy-seed-11", text: "A travelling fair arrives with a bargain for everyone in town, and everyone who accepts one comes away a little changed.", flows: [.fantasyQuest, .fantasyAwakening, .fantasyRealmInPeril, .fantasyWonderTale], isGentle: true),
        GenreSeed(id: "fantasy-seed-12", text: "A relic that has kept a border quiet for centuries is carried off by someone who believes it was always theirs by right.", flows: [.fantasyQuest, .fantasyRealmInPeril], isGentle: true),
    ]

    // MARK: Science Fiction

    private static let scienceFictionSeeds: [GenreSeed] = [
        GenreSeed(id: "scienceFiction-seed-1", text: "A signal that repeats every few hours is answered from somewhere it should not be, and someone is working to keep the reply secret.", flows: [.sciFiAnomaly, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-2", text: "A new device that makes one daily task effortless is spreading fast, and its maker is quietly collecting something from every user.", flows: [.sciFiAnomaly, .sciFiInventionsPrice], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-3", text: "An intelligence that runs the hero's home has begun to make small choices no one gave it, and it will not say why.", flows: [.sciFiAnomaly, .sciFiInventionsPrice, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-4", text: "A visitor arrives with a request the hero alone can grant, and a faction wants the visitor sent away before it is heard.", flows: [.sciFiAnomaly, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-5", text: "Two colonies share one transport line, and one of them has quietly begun to give itself the best schedule.", flows: [.sciFiAnomaly, .sciFiInventionsPrice, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-6", text: "A discovery the hero made is about to be announced by someone else, with a conclusion the hero knows is wrong.", flows: [.sciFiAnomaly, .sciFiInventionsPrice], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-7", text: "A recorded warning from the hero's own future says a small, odd act today will prevent something later, and someone is trying to stop it being done.", flows: [.sciFiAnomaly, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-8", text: "A copy of the hero turns up and claims the hero's place, with all the right memories.", flows: [.sciFiAnomaly, .sciFiInventionsPrice, .sciFiFirstEncounter], isGentle: false),
        GenreSeed(id: "scienceFiction-seed-9", text: "A treaty between two crews is about to be signed, and one side has changed a single clause.", flows: [.sciFiAnomaly, .sciFiInventionsPrice, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-10", text: "A translator device begins to say more than was said, and someone is steering it.", flows: [.sciFiAnomaly, .sciFiInventionsPrice, .sciFiFirstEncounter], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-11", text: "The air on the far decks is clean but fading, and the cause is a slow fault in something no one has checked in years.", flows: [.sciFiCrisisAboard], isGentle: false),
        GenreSeed(id: "scienceFiction-seed-12", text: "The power on the station will not last through the cold shift, and the crew must decide who stays warm.", flows: [.sciFiCrisisAboard], isGentle: false),
        GenreSeed(id: "scienceFiction-seed-13", text: "The colony's last working generator is failing, and the only replacement part is on the far side of the settlement.", flows: [.sciFiCrisisAboard, .sciFiOutOfTheAshes], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-14", text: "After the collapse, a handful of strangers find the one working machine in the region, and none of them agree who it belongs to.", flows: [.sciFiOutOfTheAshes], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-15", text: "The survivors' greenhouse is failing in a pattern, and the cause lies in the way they have all been living.", flows: [.sciFiOutOfTheAshes], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-16", text: "Two groups of survivors discover they have each been living off the same dwindling store, each thinking the other gone.", flows: [.sciFiOutOfTheAshes], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-17", text: "The dish on the station is the only way to call for help, and it cannot be aimed unless a risky repair is made within a day.", flows: [.sciFiCrisisAboard], isGentle: true),
        GenreSeed(id: "scienceFiction-seed-18", text: "A storm of dust is crossing the region faster than predicted, and the shelters will not hold everyone.", flows: [.sciFiCrisisAboard, .sciFiOutOfTheAshes], isGentle: false),
        GenreSeed(id: "scienceFiction-seed-19", text: "The crew is told the supplies will last a week, and a quiet count shows it will be three days.", flows: [.sciFiCrisisAboard, .sciFiOutOfTheAshes], isGentle: true),
    ]

    // MARK: Thriller

    private static let thrillerSeeds: [GenreSeed] = [
        GenreSeed(id: "thriller-seed-1", text: "The hero receives a package meant for someone else, and the sender knows it has been opened.", flows: [.thrillerChase, .thrillerConspiracy], isGentle: false),
        GenreSeed(id: "thriller-seed-2", text: "A witness who could clear the hero has been moved to a place no one will name.", flows: [.thrillerChase, .thrillerConspiracy], isGentle: false),
        GenreSeed(id: "thriller-seed-3", text: "A routine delivery takes the hero past something they were not meant to see, and the people involved already have the hero's route.", flows: [.thrillerChase], isGentle: false),
        GenreSeed(id: "thriller-seed-4", text: "The hero is mistaken for a courier carrying something whose owner will do anything to get it back.", flows: [.thrillerChase], isGentle: false),
        GenreSeed(id: "thriller-seed-5", text: "The hero is ordered to stay quiet about something the whole department already seems to know.", flows: [.thrillerConspiracy], isGentle: false),
        GenreSeed(id: "thriller-seed-6", text: "A device is set to trigger at a fixed hour, and only the hero knows which of three buildings it is in.", flows: [.thrillerCountdown], isGentle: false),
        GenreSeed(id: "thriller-seed-7", text: "A repair to the city's trains has a flaw, and the person who signed it off has gone missing hours before the evening rush.", flows: [.thrillerCountdown], isGentle: false),
        GenreSeed(id: "thriller-seed-8", text: "A call gives the hero ninety minutes to do one thing for a stranger, or a second person will lose something they can never get back.", flows: [.thrillerCountdown], isGentle: false),
        GenreSeed(id: "thriller-seed-9", text: "The hero's neighbour has behaved differently since a trip, and the details of their story do not hold together.", flows: [.thrillerClosingIn], isGentle: false),
        GenreSeed(id: "thriller-seed-10", text: "Small things in the hero's home are moved each night, and the only other person with a key swears it is not them.", flows: [.thrillerClosingIn], isGentle: false),
        GenreSeed(id: "thriller-seed-11", text: "A new friend knows things about the hero's past that the hero has never told anyone.", flows: [.thrillerClosingIn], isGentle: false),
        GenreSeed(id: "thriller-seed-12", text: "The hero hears footsteps from the flat above every night, and a stranger says the tenant has not been seen in weeks.", flows: [.thrillerClosingIn], isGentle: false),
        GenreSeed(id: "thriller-seed-13", text: "A booking appears in the hero's name for a trip the hero never planned, and the other guests are expecting them.", flows: [.thrillerChase, .thrillerConspiracy, .thrillerClosingIn], isGentle: false),
        GenreSeed(id: "thriller-seed-14", text: "A phone left on a train holds a message for the hero by name, and a stranger on the platform has just seen the hero pick it up.", flows: [.thrillerChase, .thrillerConspiracy], isGentle: false),
        GenreSeed(id: "thriller-seed-15", text: "The hero's firm wins a large contract, and the person who won it has just resigned and left a warning.", flows: [.thrillerConspiracy], isGentle: false),
        GenreSeed(id: "thriller-seed-16", text: "A festival's main stage will be used at noon, and a note in the lighting rig says it will not hold.", flows: [.thrillerCountdown], isGentle: false),
        GenreSeed(id: "thriller-seed-17", text: "A decision the hero must file by the end of the day would harm the people it is meant to help, and the only person who could stop it is out of reach.", flows: [.thrillerConspiracy, .thrillerCountdown], isGentle: false),
        GenreSeed(id: "thriller-seed-18", text: "A hospital's supply order has been rerouted, and the person who rerouted it believes they are saving lives and will not be talked out of it.", flows: [.thrillerCountdown], isGentle: false),
        GenreSeed(id: "thriller-seed-19", text: "The hero's business partner begins to talk about a decision the hero does not remember making.", flows: [.thrillerClosingIn], isGentle: false),
    ]

    // MARK: Horror

    private static let horrorSeeds: [GenreSeed] = [
        GenreSeed(id: "horror-seed-1", text: "A house the hero has just inherited makes the same small mistake each night, like a habit it cannot break.", flows: [.horrorHaunting], isGentle: true),
        GenreSeed(id: "horror-seed-2", text: "A theatre's last performance is repeated by someone each night after closing, and the cast list keeps adding a name.", flows: [.horrorHaunting], isGentle: true),
        GenreSeed(id: "horror-seed-3", text: "One guest room at an inn is always empty, and everyone who sleeps there wakes with the same word on their lips.", flows: [.horrorHaunting], isGentle: false),
        GenreSeed(id: "horror-seed-4", text: "A lighthouse keeper's log, found by the hero, describes tonight in the keeper's handwriting.", flows: [.horrorHaunting], isGentle: true),
        GenreSeed(id: "horror-seed-5", text: "A snowed-in group notices there are more footprints leading to the lodge than there are people inside.", flows: [.horrorSiege], isGentle: true),
        GenreSeed(id: "horror-seed-6", text: "At a town festival the hero notices that, one by one, the people who should be there are replaced by people who look right.", flows: [.horrorSiege], isGentle: false),
        GenreSeed(id: "horror-seed-7", text: "The last ferry is stopped by a fog that carries a voice, and something is calling each passenger by name.", flows: [.horrorSiege], isGentle: true),
        GenreSeed(id: "horror-seed-8", text: "A night shift in a closed building starts with eight people, and the count keeps coming out wrong.", flows: [.horrorSiege], isGentle: true),
        GenreSeed(id: "horror-seed-9", text: "The hero has made a bargain to keep something they love, and the other side has come early to collect.", flows: [.horrorDescent], isGentle: false),
        GenreSeed(id: "horror-seed-10", text: "The hero has begun to copy a stranger's habits, and the stranger is copying the hero's.", flows: [.horrorDescent], isGentle: true),
        GenreSeed(id: "horror-seed-11", text: "A collector's obsession leads the hero to a room that gains one door each time they enter it.", flows: [.horrorDescent], isGentle: true),
        GenreSeed(id: "horror-seed-12", text: "A music box bought at a market has been given away three times, and has come back every night.", flows: [.horrorCursedObject], isGentle: true),
        GenreSeed(id: "horror-seed-13", text: "A dying stranger presses a ring into the hero's hand and says, 'It is yours now,' and cannot say why.", flows: [.horrorCursedObject], isGentle: false),
        GenreSeed(id: "horror-seed-14", text: "A family portrait, handed down, changes slightly with each person who owns it, and the hero is next.", flows: [.horrorHaunting, .horrorCursedObject], isGentle: true),
        GenreSeed(id: "horror-seed-15", text: "A rhyme every child in the class has learned is followed by one child going missing for a night each time it is sung.", flows: [.horrorSiege, .horrorCursedObject], isGentle: false),
        GenreSeed(id: "horror-seed-16", text: "A hotel child's room is made up each morning for a guest no one has booked.", flows: [.horrorHaunting], isGentle: true),
        GenreSeed(id: "horror-seed-17", text: "A bus breaks down on a lonely road, and the person who offers help knows everyone's name.", flows: [.horrorSiege], isGentle: true),
        GenreSeed(id: "horror-seed-18", text: "The hero has taken a job that pays too well, and each task asked of them is a little stranger than the last.", flows: [.horrorDescent], isGentle: true),
        GenreSeed(id: "horror-seed-19", text: "A mirror in the hero's new flat shows the room as it was a day ago, and each morning it shows a day further back.", flows: [.horrorHaunting, .horrorDescent], isGentle: true),
        GenreSeed(id: "horror-seed-20", text: "The hero has stopped sleeping and says they are fine, while the people close to them say it is not the hero speaking.", flows: [.horrorDescent], isGentle: false),
        GenreSeed(id: "horror-seed-21", text: "A second-hand coat has a note sewn into it naming its last owner, and each owner has had the same bad luck.", flows: [.horrorCursedObject], isGentle: true),
        GenreSeed(id: "horror-seed-22", text: "A gift arrives from a friend who swears they did not send it.", flows: [.horrorHaunting, .horrorCursedObject], isGentle: true),
    ]

    // MARK: Romance

    private static let romanceSeeds: [GenreSeed] = [
        GenreSeed(id: "romance-seed-1", text: "Two people share a long-running professional rivalry, and a single open position has just sharpened it.", flows: [.romanceSlowBurn, .romanceEnemiesToLovers], isGentle: false),
        GenreSeed(id: "romance-seed-2", text: "Two people are made co-managers of one place, and each privately intends to buy the other out.", flows: [.romanceEnemiesToLovers], isGentle: false),
        GenreSeed(id: "romance-seed-3", text: "A move abroad is offered to one of them the same week the other finally decides to say something.", flows: [.romanceSlowBurn, .romanceSecondChance], isGentle: false),
        GenreSeed(id: "romance-seed-4", text: "Two people meet again at the wedding of someone close to both, and the seating plan puts them side by side.", flows: [.romanceSecondChance], isGentle: false),
        GenreSeed(id: "romance-seed-5", text: "A message that was never opened finally reaches one of them years late.", flows: [.romanceSecondChance], isGentle: false),
        GenreSeed(id: "romance-seed-6", text: "A neighbour's gossip has convinced each of them that the other is already attached.", flows: [.romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-7", text: "A message meant for one person goes to another, and the replies start a correspondence neither wants to end.", flows: [.romanceSlowBurn, .romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-8", text: "One person is pretending to be someone else for an evening to help a friend, and the other has fallen for the pretender.", flows: [.romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-9", text: "Two people work together on a task neither can finish alone, and each has told the other it is a one-time thing.", flows: [.romanceSlowBurn, .romanceEnemiesToLovers], isGentle: false),
        GenreSeed(id: "romance-seed-10", text: "One has built a life around never asking for help, and the other offers it in a way that is hard to refuse.", flows: [.romanceSlowBurn], isGentle: false),
        GenreSeed(id: "romance-seed-11", text: "They broke up over something neither would apologise for, and it has just come up again for both.", flows: [.romanceSecondChance], isGentle: false),
        GenreSeed(id: "romance-seed-12", text: "Both are competing for the same award, and the winner is announced in a week.", flows: [.romanceEnemiesToLovers, .romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-13", text: "The families of the two have long disliked each other, and the two must work together for an event.", flows: [.romanceSlowBurn, .romanceEnemiesToLovers, .romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-14", text: "A place they both love is about to change hands, and each believes the other is the buyer.", flows: [.romanceSecondChance, .romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-15", text: "Each has been told an unflattering story about the other by someone they trust, and they are about to be stuck together for a week.", flows: [.romanceEnemiesToLovers, .romanceCrossedWires], isGentle: false),
        GenreSeed(id: "romance-seed-16", text: "They share one friend who has just announced a milestone and wants both of them there, without telling either.", flows: [.romanceSecondChance, .romanceCrossedWires], isGentle: false),
    ]

    // MARK: Crime

    private static let crimeSeeds: [GenreSeed] = [
        GenreSeed(id: "crime-seed-1", text: "A prized item vanishes from a locked room during a party, and the only guests who could have taken it are the hero's friends.", flows: [.crimeTheCase], isGentle: false),
        GenreSeed(id: "crime-seed-2", text: "A shop's till is short every Friday, and the person blamed is the one person who never touches it.", flows: [.crimeTheCase], isGentle: false),
        GenreSeed(id: "crime-seed-3", text: "A run of break-ins along one street each leave something behind instead of taking anything.", flows: [.crimeTheCase], isGentle: false),
        GenreSeed(id: "crime-seed-4", text: "A retired officer asks the hero to look again at a case closed years ago.", flows: [.crimeTheCase], isGentle: false),
        GenreSeed(id: "crime-seed-5", text: "The hero is hired to carry a bag across the city for a fee that is too good.", flows: [.crimeRiseAndFall, .crimeDoubleCross], isGentle: false),
        GenreSeed(id: "crime-seed-6", text: "The hero takes a first job with a crew, and the first rule is that nobody asks who the boss is.", flows: [.crimeRiseAndFall, .crimeHeist], isGentle: false),
        GenreSeed(id: "crime-seed-7", text: "The hero's talent for fixing locks is noticed by someone who wants a door opened quietly.", flows: [.crimeRiseAndFall, .crimeHeist], isGentle: false),
        GenreSeed(id: "crime-seed-8", text: "A client wants the hero to find a missing person, and the details do not match what the hero turns up.", flows: [.crimeTheCase, .crimeDoubleCross], isGentle: false),
        GenreSeed(id: "crime-seed-9", text: "An old friend asks the hero for one favour that will settle a long debt.", flows: [.crimeRiseAndFall, .crimeDoubleCross], isGentle: false),
        GenreSeed(id: "crime-seed-10", text: "The target of a planned job turns out to be hiding something worse than what the crew came for.", flows: [.crimeHeist], isGentle: false),
        GenreSeed(id: "crime-seed-11", text: "A gifted forger is asked to copy something for a charity auction, and the copy is meant to replace the original.", flows: [.crimeDoubleCross, .crimeHeist], isGentle: false),
        GenreSeed(id: "crime-seed-12", text: "The hero is offered a seat at a table of powerful people, and the price is a small, unlawful signature.", flows: [.crimeRiseAndFall], isGentle: false),
        GenreSeed(id: "crime-seed-13", text: "A gallery's night guard lets the hero in for a 'test of security', and the test is not what it seems.", flows: [.crimeDoubleCross, .crimeHeist], isGentle: false),
        GenreSeed(id: "crime-seed-14", text: "A string of anonymous tips all lead to the same address.", flows: [.crimeTheCase, .crimeDoubleCross], isGentle: false),
        GenreSeed(id: "crime-seed-15", text: "A boss takes a liking to the hero and starts to trust them with larger things.", flows: [.crimeRiseAndFall, .crimeHeist], isGentle: false),
    ]

    // MARK: Historical Fiction

    private static let historicalFictionSeeds: [GenreSeed] = [
        GenreSeed(id: "historicalFiction-seed-1", text: "News arrives that the town will be occupied by morning, and the hero is the one person who knows where the town's treasures are hidden.", flows: [.historyCaughtInHistory], isGentle: false),
        GenreSeed(id: "historicalFiction-seed-2", text: "A new order is announced, and the hero's trade is the first thing it forbids.", flows: [.historyCaughtInHistory, .historyLifeInItsTime], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-3", text: "The hero is asked to teach a neighbour's child to read, in a place where it is not allowed.", flows: [.historyLifeInItsTime], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-4", text: "The hero has a chance to sit an examination no one of their kind has taken, and the senior examiner has promised to see that they fail.", flows: [.historyLifeInItsTime], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-5", text: "A guild has voted to close its doors to the hero, and the hero knows exactly why.", flows: [.historyLifeInItsTime], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-6", text: "A traveller hands the hero a sealed bundle for someone the hero must find before the roads close.", flows: [.historySecretMission], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-7", text: "A person in hiding must be moved across a border in a handful of days, and the hero is the only one who knows the way.", flows: [.historySecretMission], isGentle: false),
        GenreSeed(id: "historicalFiction-seed-8", text: "A forged seal is found on a trade shipment, and the hero is sent to learn who made it before the fair opens.", flows: [.historySecretMission, .historyMysteryOfThePast], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-9", text: "An old building torn down reveals a room that should not exist, and a local family will pay well to have it sealed again.", flows: [.historyMysteryOfThePast], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-10", text: "A family's story of how they came by their house is contradicted by a record in a museum cupboard.", flows: [.historyLifeInItsTime, .historyMysteryOfThePast], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-11", text: "A war ends, and the hero must carry the news to a town that has been ordered to hold out.", flows: [.historyCaughtInHistory, .historySecretMission], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-12", text: "A harsh winter has closed the passes, and a merchant who controls the stores will release none of them unless a rule is broken.", flows: [.historyCaughtInHistory, .historyLifeInItsTime], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-13", text: "The hero is asked to testify about something they saw as a child, and someone with a stake in the answer wants them silent.", flows: [.historyCaughtInHistory, .historyMysteryOfThePast], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-14", text: "A rival workshop has copied the hero's best design, and the one who sold it to them is a friend.", flows: [.historyLifeInItsTime], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-15", text: "An ordinary celebration is broken up by soldiers who have mistaken the hero for someone else.", flows: [.historyCaughtInHistory], isGentle: false),
        GenreSeed(id: "historicalFiction-seed-16", text: "A messenger falls ill on the road, and the hero is the only one who can carry the message the rest of the way before a rival's rider does.", flows: [.historySecretMission], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-17", text: "A ship's captain asks the hero to carry a passenger who is not on the passenger list.", flows: [.historySecretMission], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-18", text: "A portrait in a family home is turned to the wall every year on the same date, and no one will say why.", flows: [.historyMysteryOfThePast], isGentle: true),
        GenreSeed(id: "historicalFiction-seed-19", text: "A burial record shows a person who is known to have lived long afterwards, and a descendant is determined to keep it that way.", flows: [.historyMysteryOfThePast], isGentle: true),
    ]

    // MARK: Adventure

    private static let adventureSeeds: [GenreSeed] = [
        GenreSeed(id: "adventure-seed-1", text: "A rival crew has left port a day ahead with a copy of the hero's route.", flows: [.adventureTreasureRace], isGentle: true),
        GenreSeed(id: "adventure-seed-2", text: "The one person who can read the old marks has agreed to guide the hero, and has been paid by the rival too.", flows: [.adventureTreasureRace], isGentle: true),
        GenreSeed(id: "adventure-seed-3", text: "A legend names three keys, and the hero has found the first in a place the rival has already searched.", flows: [.adventureTreasureRace], isGentle: true),
        GenreSeed(id: "adventure-seed-4", text: "The last page of the hero's map is missing, and a trader says he knows who bought it.", flows: [.adventureTreasureRace], isGentle: true),
        GenreSeed(id: "adventure-seed-5", text: "A ruin both teams have claimed is to be opened on the same morning.", flows: [.adventureTreasureRace], isGentle: true),
        GenreSeed(id: "adventure-seed-6", text: "A collector who funds both teams wants the finds, not the glory, and has told neither.", flows: [.adventureTreasureRace], isGentle: true),
        GenreSeed(id: "adventure-seed-7", text: "The hero is locked in a place built to keep people out, by someone who believes they are protecting it.", flows: [.adventureGreatEscape], isGentle: true),
        GenreSeed(id: "adventure-seed-8", text: "The hero's group is seized by traders who plan to sell them at the next port, and the guard who keeps the keys is wavering.", flows: [.adventureGreatEscape], isGentle: false),
        GenreSeed(id: "adventure-seed-9", text: "The hero is held in a walled house whose master believes the hero knows a secret the hero does not.", flows: [.adventureGreatEscape], isGentle: false),
        GenreSeed(id: "adventure-seed-10", text: "A smuggler's boat is the hero's only way out of a closed city, and the smuggler has her own reasons.", flows: [.adventureGreatEscape], isGentle: true),
        GenreSeed(id: "adventure-seed-11", text: "A wall is all that stands between the hero's team and the border, and a guard on it has just changed shift and recognised them.", flows: [.adventureGreatEscape], isGentle: true),
        GenreSeed(id: "adventure-seed-12", text: "A castle's inner court is the only place the hero's friend is held, and the hero has one night of a feast to get in and out.", flows: [.adventureGreatEscape], isGentle: true),
        GenreSeed(id: "adventure-seed-13", text: "A team sets out for a plateau no one has crossed, and the last scout reported a pass that should not be there.", flows: [.adventureExpedition], isGentle: true),
        GenreSeed(id: "adventure-seed-14", text: "The hero is stranded after a crash with enough supplies for four days and a walk of six.", flows: [.adventureAgainstTheWild], isGentle: false),
        GenreSeed(id: "adventure-seed-15", text: "A guide falls ill the day before a crossing, and the team must decide whether to wait or go on.", flows: [.adventureExpedition], isGentle: true),
        GenreSeed(id: "adventure-seed-16", text: "A winter storm seals the only way back before the team has found what it came for.", flows: [.adventureExpedition], isGentle: false),
        GenreSeed(id: "adventure-seed-17", text: "A boat is wrecked on an empty coast with no one expected for a week.", flows: [.adventureAgainstTheWild], isGentle: false),
        GenreSeed(id: "adventure-seed-18", text: "The group has a compass, a broken radio and a map that is wrong in three places.", flows: [.adventureExpedition, .adventureAgainstTheWild], isGentle: true),
        GenreSeed(id: "adventure-seed-19", text: "The team's goal is a summit no one has reached, and one member knows why the last attempt failed and has not said.", flows: [.adventureExpedition], isGentle: true),
        GenreSeed(id: "adventure-seed-20", text: "A flight is cut short and the hero must cross a country on foot with only what was in a coat pocket.", flows: [.adventureAgainstTheWild], isGentle: true),
        GenreSeed(id: "adventure-seed-21", text: "A thaw has opened something in the ice that makes the old route impossible, and the only alternative is longer than the supplies.", flows: [.adventureExpedition, .adventureAgainstTheWild], isGentle: true),
        GenreSeed(id: "adventure-seed-22", text: "The hero has been alone for three days, and tonight a light appears on the far ridge.", flows: [.adventureAgainstTheWild], isGentle: false),
    ]

    // MARK: Literary Fiction

    private static let literaryFictionSeeds: [GenreSeed] = [
        GenreSeed(id: "literaryFiction-seed-1", text: "A letter arrives from someone the hero has not spoken to in years, asking only for a visit.", flows: [.literaryReckoning], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-2", text: "The hero is asked to clear a family home that holds one room they have not entered in twenty years.", flows: [.literaryReckoning, .literaryGathering], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-3", text: "An old friend's funeral brings the hero back to a place they left on bad terms.", flows: [.literaryReckoning, .literaryGathering], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-4", text: "The hero is offered a promotion that would mean giving up the one thing that makes their days bearable.", flows: [.literaryTurningPoint], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-5", text: "A teacher the hero once let down now asks for a small favour.", flows: [.literaryReckoning, .literaryTurningPoint], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-6", text: "The hero has just reached an age their parent never did.", flows: [.literaryReckoning, .literaryTurningPoint], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-7", text: "A family party is held for a milestone nobody wants to mention.", flows: [.literaryGathering], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-8", text: "A new neighbour moves in and leaves a note about a shared fence.", flows: [.literaryUnexpectedFriend], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-9", text: "A child at the bus stop asks the hero a question about their own work.", flows: [.literaryUnexpectedFriend], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-10", text: "An animal that belongs to no one keeps returning to the hero's step.", flows: [.literaryUnexpectedFriend], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-11", text: "A house is to be sold, and the family has one weekend to decide who keeps what.", flows: [.literaryGathering], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-12", text: "The hero is asked to give a speech at a ceremony for someone they once envied.", flows: [.literaryReckoning, .literaryTurningPoint, .literaryGathering], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-13", text: "A job ends and leaves the hero with time they do not know how to fill.", flows: [.literaryTurningPoint, .literaryUnexpectedFriend], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-14", text: "A neighbour's quiet habit of leaving small things on the hero's step becomes a puzzle.", flows: [.literaryUnexpectedFriend], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-15", text: "The hero is offered a place far away and has a month to decide, and every person they tell has a different opinion.", flows: [.literaryTurningPoint], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-16", text: "A guest announces they are bringing someone nobody has met, and the host must decide what to say.", flows: [.literaryGathering], isGentle: true),
        GenreSeed(id: "literaryFiction-seed-17", text: "A visitor stays longer than planned at the hero's invitation, and neither of them can explain why.", flows: [.literaryUnexpectedFriend], isGentle: true),
    ]

    // MARK: Drama

    private static let dramaSeeds: [GenreSeed] = [
        GenreSeed(id: "drama-seed-1", text: "Two siblings disagree about what to do with a shared business, and each has a good reason.", flows: [.dramaConflict], isGentle: true),
        GenreSeed(id: "drama-seed-2", text: "A dispute over a boundary has grown into a fight between two families.", flows: [.dramaConflict], isGentle: true),
        GenreSeed(id: "drama-seed-3", text: "A committee must choose between two proposals, and the hero wrote one and loves the person who wrote the other.", flows: [.dramaConflict, .dramaHardChoice], isGentle: true),
        GenreSeed(id: "drama-seed-4", text: "A parent's decision about a child's future is announced at dinner without anyone being asked.", flows: [.dramaConflict], isGentle: true),
        GenreSeed(id: "drama-seed-5", text: "The hero overhears something that changes what they believe about a person they trust.", flows: [.dramaSecret], isGentle: true),
        GenreSeed(id: "drama-seed-6", text: "A long-kept family arrangement is about to be revealed by an outsider.", flows: [.dramaSecret], isGentle: true),
        GenreSeed(id: "drama-seed-7", text: "A photograph found while clearing a room shows two people who were never supposed to have met.", flows: [.dramaSecret], isGentle: true),
        GenreSeed(id: "drama-seed-8", text: "The hero must choose between two people who need them on the same day.", flows: [.dramaHardChoice], isGentle: true),
        GenreSeed(id: "drama-seed-9", text: "A career chance requires the hero to leave a person who depends on them.", flows: [.dramaHardChoice], isGentle: true),
        GenreSeed(id: "drama-seed-10", text: "A promise made in grief collides with a promise made in love.", flows: [.dramaHardChoice], isGentle: true),
        GenreSeed(id: "drama-seed-11", text: "The hero has lost a job, a home or a title, and is offered a second chance from an unlikely source.", flows: [.dramaComeback], isGentle: true),
        GenreSeed(id: "drama-seed-12", text: "A team the hero once led is losing, and the hero is asked back for one season.", flows: [.dramaComeback], isGentle: true),
        GenreSeed(id: "drama-seed-13", text: "A skill the hero stopped using after a failure is suddenly needed.", flows: [.dramaComeback], isGentle: true),
        GenreSeed(id: "drama-seed-14", text: "A competitor offers the hero a way back that would cost them their principles.", flows: [.dramaHardChoice, .dramaComeback], isGentle: true),
        GenreSeed(id: "drama-seed-15", text: "A town votes on whether to keep or sell something it all loves, and the hero is close to both sides.", flows: [.dramaConflict], isGentle: true),
        GenreSeed(id: "drama-seed-16", text: "Two colleagues each believe the other took credit for work they did.", flows: [.dramaConflict, .dramaSecret], isGentle: true),
        GenreSeed(id: "drama-seed-17", text: "A will is read aloud, and it leaves something to a person no one has heard of.", flows: [.dramaSecret], isGentle: true),
        GenreSeed(id: "drama-seed-18", text: "A debt the hero's family has been quietly paying for years is about to come to light.", flows: [.dramaSecret], isGentle: true),
        GenreSeed(id: "drama-seed-19", text: "The hero is told a truth that will hurt one person if kept and another if told.", flows: [.dramaHardChoice], isGentle: true),
        GenreSeed(id: "drama-seed-20", text: "A mentor the hero has not spoken to since the fall offers help on one hard condition.", flows: [.dramaComeback], isGentle: true),
        GenreSeed(id: "drama-seed-21", text: "A place the hero used to work reopens short of staff, and no one else wants the first shift.", flows: [.dramaComeback], isGentle: true),
    ]

    // MARK: Comedy

    private static let comedySeeds: [GenreSeed] = [
        GenreSeed(id: "comedy-seed-1", text: "The hero tells a small lie to get out of one evening, and the evening becomes a larger event with the hero as guest of honour.", flows: [.comedyErrors], isGentle: true),
        GenreSeed(id: "comedy-seed-2", text: "Two people each think the other has agreed to something that was never said.", flows: [.comedyErrors, .comedyOddCouple], isGentle: true),
        GenreSeed(id: "comedy-seed-3", text: "A parcel delivered to the wrong flat leads to three more mix-ups before breakfast.", flows: [.comedyErrors], isGentle: true),
        GenreSeed(id: "comedy-seed-4", text: "The hero is taken for a famous inspector at a small restaurant.", flows: [.comedyErrors, .comedyFishOutOfWater], isGentle: true),
        GenreSeed(id: "comedy-seed-5", text: "The hero starts a job in a world with entirely different rules, on the one day everyone is too busy to explain them.", flows: [.comedyFishOutOfWater], isGentle: true),
        GenreSeed(id: "comedy-seed-6", text: "The hero is asked to stand in for a friend at an event where everyone expects the friend's skills.", flows: [.comedyErrors, .comedyFishOutOfWater], isGentle: true),
        GenreSeed(id: "comedy-seed-7", text: "A visitor from the countryside arrives to take over the hero's job for a week.", flows: [.comedyFishOutOfWater, .comedyOddCouple], isGentle: true),
        GenreSeed(id: "comedy-seed-8", text: "The hero decides to win a bet using the most roundabout method available.", flows: [.comedyGrandScheme], isGentle: true),
        GenreSeed(id: "comedy-seed-9", text: "A group plans a surprise for someone, and the surprise grows in secret.", flows: [.comedyErrors, .comedyGrandScheme], isGentle: true),
        GenreSeed(id: "comedy-seed-10", text: "The hero has promised a town a spectacular event and has three days and no budget.", flows: [.comedyGrandScheme], isGentle: true),
        GenreSeed(id: "comedy-seed-11", text: "Two people with opposite habits are given one room for a week.", flows: [.comedyOddCouple], isGentle: true),
        GenreSeed(id: "comedy-seed-12", text: "The hero is partnered for a task with the one person who disagrees about everything.", flows: [.comedyOddCouple], isGentle: true),
        GenreSeed(id: "comedy-seed-13", text: "A grand idea proposed at a meeting is accepted before the hero can say it was a joke.", flows: [.comedyErrors, .comedyGrandScheme], isGentle: true),
        GenreSeed(id: "comedy-seed-14", text: "A neighbour's parrot is left in the hero's care with a very long list of instructions.", flows: [.comedyErrors, .comedyOddCouple], isGentle: true),
        GenreSeed(id: "comedy-seed-15", text: "The hero is sent as their town's only representative to a conference where everyone speaks in a code they do not know.", flows: [.comedyFishOutOfWater], isGentle: true),
        GenreSeed(id: "comedy-seed-16", text: "The hero is taken in by a family whose customs seem strange and turn out to have good reasons.", flows: [.comedyFishOutOfWater], isGentle: true),
        GenreSeed(id: "comedy-seed-17", text: "The hero promises to bring an impossible guest to the town fair.", flows: [.comedyGrandScheme], isGentle: true),
        GenreSeed(id: "comedy-seed-18", text: "A club holds a competition, and each member secretly plans to cheat in a different way.", flows: [.comedyGrandScheme], isGentle: true),
        GenreSeed(id: "comedy-seed-19", text: "Two neighbours who have never spoken must share a ride, a house key and a deadline for one weekend.", flows: [.comedyOddCouple], isGentle: true),
    ]

    // MARK: Western

    private static let westernSeeds: [GenreSeed] = [
        GenreSeed(id: "western-seed-1", text: "A newcomer arrives in a town where everyone has agreed not to talk about one thing, and the first person to ask is told to leave.", flows: [.westernStranger], isGentle: false),
        GenreSeed(id: "western-seed-2", text: "A rancher's hired hands are quietly leaving, and the one who stays gives no reason.", flows: [.westernStranger, .westernMakingAStand], isGentle: false),
        GenreSeed(id: "western-seed-3", text: "A railroad surveyor offers a good price for land, and the price is offered only once.", flows: [.westernStranger, .westernMakingAStand], isGentle: false),
        GenreSeed(id: "western-seed-4", text: "The hero is asked to carry a message across the territory that its sender does not want the recipient to read.", flows: [.westernLongRide], isGentle: false),
        GenreSeed(id: "western-seed-5", text: "A herd must reach the railhead by a date set in a contract, and someone has bought up the grazing along the trail.", flows: [.westernLongRide], isGentle: false),
        GenreSeed(id: "western-seed-6", text: "The hero's journey home crosses a country where an old rival is waiting to settle something.", flows: [.westernLongRide], isGentle: false),
        GenreSeed(id: "western-seed-7", text: "A town has been without a lawman since the last one left in the night, and the council cannot agree on a replacement.", flows: [.westernTheBadge], isGentle: false),
        GenreSeed(id: "western-seed-8", text: "The hero is given a badge on the same day a long-running feud boils over.", flows: [.westernTheBadge], isGentle: false),
        GenreSeed(id: "western-seed-9", text: "A stranger's horse is found riderless at the edge of town, and the saddlebag names someone local.", flows: [.westernStranger, .westernTheBadge], isGentle: false),
        GenreSeed(id: "western-seed-10", text: "A settler's cabin and fences are in perfect order, and a rider arrives each week with a new offer to buy.", flows: [.westernMakingAStand], isGentle: false),
        GenreSeed(id: "western-seed-11", text: "A band of drovers rides into a town that has been told to expect trouble, and the town's mistake is about to cost both sides.", flows: [.westernStranger, .westernTheBadge], isGentle: false),
        GenreSeed(id: "western-seed-12", text: "An auction decides who will own the only road, and the hero holds the deciding bid.", flows: [.westernMakingAStand, .westernTheBadge], isGentle: false),
        GenreSeed(id: "western-seed-13", text: "A travelling doctor is carried north by a stranger who will not say where the stranger is going.", flows: [.westernLongRide], isGentle: false),
        GenreSeed(id: "western-seed-14", text: "A child riding alone says they are looking for their father, and a posse is looking for the child.", flows: [.westernStranger, .westernLongRide], isGentle: false),
        GenreSeed(id: "western-seed-15", text: "A guide agrees to lead the hero across the desert, and his price changes each night.", flows: [.westernLongRide], isGentle: false),
        GenreSeed(id: "western-seed-16", text: "A small settlement is told its claim was recorded wrongly, and the man who says so holds the only copy.", flows: [.westernMakingAStand], isGentle: false),
        GenreSeed(id: "western-seed-17", text: "A neighbouring ranch has begun to fence its range, and the fence is a mile further out each week.", flows: [.westernMakingAStand], isGentle: false),
        GenreSeed(id: "western-seed-18", text: "A prisoner in the new jail asks for the hero by name and will speak to no one else.", flows: [.westernTheBadge], isGentle: false),
    ]

    // MARK: War & Military Fiction

    private static let warAndMilitarySeeds: [GenreSeed] = [
        GenreSeed(id: "warAndMilitary-seed-1", text: "A small unit is given a plan that depends on a bridge being quiet at a time the other side has just changed.", flows: [.warMission], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-2", text: "A team must carry a medic and supplies to a position cut off for two days.", flows: [.warMission], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-3", text: "An order arrives that the unit's commander believes rests on a mistake.", flows: [.warMission, .warSoldiersWar], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-4", text: "A new recruit is placed with the oldest, most irritable sergeant.", flows: [.warSoldiersWar], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-5", text: "A unit's first posting is a quiet one, and the quiet is not what it seems.", flows: [.warSoldiersWar], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-6", text: "A recruit's best friend is put in the opposing side of a training exercise, and both want to win.", flows: [.warSoldiersWar], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-7", text: "A baker is ordered to host officers in their home.", flows: [.warBehindTheLines], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-8", text: "A hidden radio is discovered by a neighbour who does not yet know what it is.", flows: [.warBehindTheLines], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-9", text: "A child is found carrying a message whose meaning the hero must decide whether to pass on or destroy.", flows: [.warBehindTheLines], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-10", text: "A pilot lands far from the lines with a map written in a script the pilot cannot read.", flows: [.warLongWayBack], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-11", text: "A small group is told a convoy will collect them from a hill in six days, and the hill has just been taken.", flows: [.warLongWayBack], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-12", text: "A bridge is mined, and the order to blow it conflicts with what the hero knows about who is still crossing.", flows: [.warMission, .warSoldiersWar, .warLongWayBack], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-13", text: "A local guide offers to lead the hero's group home, and the guide's story does not add up.", flows: [.warBehindTheLines, .warLongWayBack], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-14", text: "A festival day is held under occupation, and the hero must decide whether to join the crowd.", flows: [.warBehindTheLines], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-15", text: "A decoy plan must be made to look real, and the person assigned to sell it has never lied well.", flows: [.warMission], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-16", text: "A commander must be taken to a meeting both sides have promised not to disturb.", flows: [.warMission], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-17", text: "The hero's unit is given a mascot, a broken truck and a new officer on the same morning.", flows: [.warSoldiersWar], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-18", text: "A neighbour who has always been friendly begins to ask about the hero's visitors.", flows: [.warBehindTheLines], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-19", text: "A group walks home through a country where every sign has been changed.", flows: [.warLongWayBack], isGentle: false),
        GenreSeed(id: "warAndMilitary-seed-20", text: "A wounded companion slows the group, and the only help is a stranger who will not say whose side they are on.", flows: [.warLongWayBack], isGentle: false),
    ]

    // MARK: Young Adult / Coming-of-Age

    private static let youngAdultSeeds: [GenreSeed] = [
        GenreSeed(id: "youngAdult-seed-1", text: "The hero joins a new school mid-year and is placed at the table nobody wants.", flows: [.youngAdultFindingPlace], isGentle: true),
        GenreSeed(id: "youngAdult-seed-2", text: "A group chat has been renamed with the hero's name, and the hero does not know why.", flows: [.youngAdultFindingPlace, .youngAdultSpeakingUp], isGentle: true),
        GenreSeed(id: "youngAdult-seed-3", text: "The hero is given a locker beside the person everyone avoids.", flows: [.youngAdultFindingPlace], isGentle: true),
        GenreSeed(id: "youngAdult-seed-4", text: "A rumour about the hero has spread before the hero has met anyone.", flows: [.youngAdultFindingPlace], isGentle: true),
        GenreSeed(id: "youngAdult-seed-5", text: "A dare turns into something the hero would not have done alone, and the hero is the only one who can undo it.", flows: [.youngAdultLineCrossed], isGentle: true),
        GenreSeed(id: "youngAdult-seed-6", text: "The hero takes the blame for something a friend did, and the friend does not stop them.", flows: [.youngAdultLineCrossed], isGentle: true),
        GenreSeed(id: "youngAdult-seed-7", text: "The hero is found in a place they were told not to go, holding something that is not theirs.", flows: [.youngAdultLineCrossed], isGentle: true),
        GenreSeed(id: "youngAdult-seed-8", text: "A friend asks the hero to cover for them for one afternoon, and the afternoon becomes a week.", flows: [.youngAdultLineCrossed], isGentle: true),
        GenreSeed(id: "youngAdult-seed-9", text: "The hero keeps running into the same person in the library, and each time something is different.", flows: [.youngAdultFirstLove], isGentle: true),
        GenreSeed(id: "youngAdult-seed-10", text: "A shared project forces two people to spend every evening together for a month.", flows: [.youngAdultFirstLove], isGentle: true),
        GenreSeed(id: "youngAdult-seed-11", text: "The hero has been writing anonymous notes to someone, and the person writes back.", flows: [.youngAdultFirstLove], isGentle: true),
        GenreSeed(id: "youngAdult-seed-12", text: "A school rule is applied only to some students.", flows: [.youngAdultSpeakingUp], isGentle: true),
        GenreSeed(id: "youngAdult-seed-13", text: "A teacher the hero admires makes a decision that hurts a classmate.", flows: [.youngAdultSpeakingUp], isGentle: true),
        GenreSeed(id: "youngAdult-seed-14", text: "The hero sees a group mock another student online and has to choose whether to say something.", flows: [.youngAdultSpeakingUp], isGentle: true),
        GenreSeed(id: "youngAdult-seed-15", text: "The hero is asked to speak at an assembly and has to decide what to say.", flows: [.youngAdultSpeakingUp], isGentle: true),
        GenreSeed(id: "youngAdult-seed-16", text: "The hero joins a club by accident and discovers it has one rule nobody explains.", flows: [.youngAdultFindingPlace], isGentle: true),
        GenreSeed(id: "youngAdult-seed-17", text: "The hero must choose between two groups that each want them on the same afternoon.", flows: [.youngAdultFindingPlace], isGentle: true),
        GenreSeed(id: "youngAdult-seed-18", text: "A prank the hero planned goes wrong in a way that hurts someone they do not know.", flows: [.youngAdultLineCrossed], isGentle: true),
        GenreSeed(id: "youngAdult-seed-19", text: "A friend trusts the hero with something valuable, and the hero loses it.", flows: [.youngAdultLineCrossed], isGentle: true),
        GenreSeed(id: "youngAdult-seed-20", text: "The hero's best friend asks them to pass a note to someone the hero has begun to like.", flows: [.youngAdultFirstLove], isGentle: true),
        GenreSeed(id: "youngAdult-seed-21", text: "The hero is paired with the one person who said something hurtful last year, and both pretend to have forgotten.", flows: [.youngAdultFirstLove], isGentle: true),
        GenreSeed(id: "youngAdult-seed-22", text: "A concert or game puts the hero and someone they like on the same side of a very public moment.", flows: [.youngAdultFirstLove], isGentle: true),
        GenreSeed(id: "youngAdult-seed-23", text: "A new rule is announced as a good thing and quietly hurts one group.", flows: [.youngAdultSpeakingUp], isGentle: true),
    ]

    // MARK: Children's Fiction

    private static let childrensSeeds: [GenreSeed] = [
        GenreSeed(id: "childrens-seed-1", text: "The hero's pet has gone quiet and will only perk up for one particular song.", flows: [.childrensLittleQuest], isGentle: true),
        GenreSeed(id: "childrens-seed-2", text: "A friend's birthday is tomorrow, and the present the hero made has gone missing.", flows: [.childrensLittleQuest, .childrensGentleMystery], isGentle: true),
        GenreSeed(id: "childrens-seed-3", text: "A kite is carried off by the wind, and the hero follows it past three neighbours.", flows: [.childrensLittleQuest], isGentle: true),
        GenreSeed(id: "childrens-seed-4", text: "A baby bird has fallen from its nest and must be returned before dark.", flows: [.childrensLittleQuest, .childrensBraveHero], isGentle: true),
        GenreSeed(id: "childrens-seed-5", text: "The hero is asked to carry something precious to a neighbour, and a goose is blocking the way.", flows: [.childrensLittleQuest, .childrensBraveHero], isGentle: true),
        GenreSeed(id: "childrens-seed-6", text: "The hero tells a friend something small, and by the school gate it has become a story about a dragon.", flows: [.childrensBigMixUp], isGentle: true),
        GenreSeed(id: "childrens-seed-7", text: "Two friends each think the other has hidden the shared treasure, and each has hidden it somewhere different.", flows: [.childrensBigMixUp], isGentle: true),
        GenreSeed(id: "childrens-seed-8", text: "A note meant for one person is read aloud to everyone, and they all hear something different.", flows: [.childrensBigMixUp], isGentle: true),
        GenreSeed(id: "childrens-seed-9", text: "A new family moves in next door, and the hero decides, wrongly, that they are spies.", flows: [.childrensBigMixUp], isGentle: true),
        GenreSeed(id: "childrens-seed-10", text: "The hero is afraid of one thing, such as the dark cupboard, the tall slide or the neighbour's dog, and has to face it today.", flows: [.childrensBraveHero], isGentle: true),
        GenreSeed(id: "childrens-seed-11", text: "The hero is asked to give a first recital in front of the class.", flows: [.childrensBraveHero], isGentle: true),
        GenreSeed(id: "childrens-seed-12", text: "A sleepover is planned at the hero's house for the first time, and the hero is not sure about it.", flows: [.childrensBraveHero], isGentle: true),
        GenreSeed(id: "childrens-seed-13", text: "Something small goes missing from the garden every morning, and tiny footprints lead away.", flows: [.childrensGentleMystery], isGentle: true),
        GenreSeed(id: "childrens-seed-14", text: "A cake vanishes from the table and turns up in a very unlikely place.", flows: [.childrensGentleMystery], isGentle: true),
        GenreSeed(id: "childrens-seed-15", text: "A strange sound comes from the attic each evening at the same time.", flows: [.childrensGentleMystery], isGentle: true),
        GenreSeed(id: "childrens-seed-16", text: "A gift with no name on it is left on the hero's doorstep.", flows: [.childrensLittleQuest, .childrensGentleMystery], isGentle: true),
        GenreSeed(id: "childrens-seed-17", text: "At a party, 'bring a plate' is passed along by whispers and turns into 'bring a goat'.", flows: [.childrensBigMixUp], isGentle: true),
        GenreSeed(id: "childrens-seed-18", text: "A teacher gives instructions that two groups understand in opposite ways.", flows: [.childrensBigMixUp], isGentle: true),
        GenreSeed(id: "childrens-seed-19", text: "The hero is chosen to lead the class through the museum, and one corridor is dark.", flows: [.childrensBraveHero], isGentle: true),
        GenreSeed(id: "childrens-seed-20", text: "Every shoe in the hall is found on the wrong foot one morning.", flows: [.childrensGentleMystery], isGentle: true),
    ]

}
