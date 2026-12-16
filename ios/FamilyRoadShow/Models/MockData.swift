import Foundation

/// Static sample content reused from the design mockups, so the prototype
/// feels populated instead of empty. Nothing here is AI-generated — swap
/// `AppState`'s story-generation methods for real API calls later.
enum MockData {

    /// Staggered, deliberately-not-array-order timestamps so the library's
    /// sort options each produce a visibly different ordering — Newest
    /// First, Oldest First, and Recently Updated all disagree with each
    /// other and with the order these are declared below, which is the
    /// point: it's how you can tell sorting is actually doing something.
    private static func daysAgo(_ n: Double) -> Date { Date().addingTimeInterval(-n * 86_400) }
    private static func hoursAgo(_ n: Double) -> Date { Date().addingTimeInterval(-n * 3_600) }

    static let wanderersCompass: Story = Story(
        title: "The Wanderer's Compass",
        theme: .fantasy,
        tone: .heartwarming,
        heroName: "Elior the Wanderer",
        setting: "a floating city above the clouds",
        chapters: [
            Chapter(title: "The Departure", fragments: [
                Fragment(text: "Elior packed the last of the maps into a satchel too small for them all, and left the gate before the city could talk her out of it."),
                Fragment(text: "The compass her grandmother left behind spun once, settled, and pointed somewhere no map agreed with.")
            ]),
            Chapter(title: "A Stranger's Warning", fragments: [
                Fragment(text: "A traveler at the crossroads warned her the low road flooded every spring — and that this was not spring."),
                Fragment(text: "He pressed a coin into her palm anyway, for luck, and told her to mind the weather."),
                Fragment(text: "Elior thanked him, pocketed the coin, and took the low road regardless.")
            ]),
            Chapter(title: "The Storm Rolls In", fragments: [
                Fragment(text: "Clouds gathered swiftly over the ridge, deepening to bruise-violet as the afternoon light gave out early."),
                Fragment(text: "Elior quickened her pace as the first drops began to fall, the compass needle trembling in her palm."),
                Fragment(text: "By the time thunder cracked, the road had turned to mud, and every landmark she knew had vanished into gray."),
                Fragment(text: """
                Rain found the road before Elior did. It came sideways, needling through her cloak, and the compass in her hand spun in slow, uncertain circles as if it, too, had lost its nerve.

                She found an overhang at last — barely more than a lip of rock jutting from the hillside — and pressed herself into what shelter it offered, knees to her chest, listening to the storm rearrange the world outside. The satchel of maps sat useless in her lap; none of them, she was fairly sure, had ever shown this hillside at all.

                It was in a lull between thunderclaps that she saw it: a single point of amber light, low and steady, somewhere off through the curtain of rain where the traveler's warning had said the low road would flood. A window, maybe. Or a lantern someone had hung out for exactly this kind of night.

                Elior weighed the coin still in her pocket, the compass still spinning in her palm, and the very good reason she had for not trusting a light that appeared exactly when she needed one — and got up anyway, because the alternative was the overhang, the cold, and morning.
                """)
            ])
        ],
        coverPalette: .duskBlue,
        coverImageName: StoryTheme.fantasy.coverArtAssetName,
        createdAt: daysAgo(12),
        updatedAt: daysAgo(2)
    )

    static let emberMarket: Story = Story(
        title: "The Ember Market",
        theme: .adventure,
        tone: .epic,
        heroName: "Cassian Vale",
        setting: "a trade city built into an active volcano",
        chapters: [
            Chapter(title: "Smoke and Coin", fragments: [
                Fragment(text: "The market never closed — it just changed hands with the hour, stall by stall, as the heat rose and fell."),
                Fragment(text: "Cassian had one coin left and a debt three times its worth.")
            ])
        ],
        coverPalette: .emberOrange,
        coverImageName: StoryTheme.adventure.coverArtAssetName,
        isComplete: true,
        createdAt: daysAgo(30),
        updatedAt: daysAgo(25)
    )

    static let hollowOrchard: Story = Story(
        title: "The Hollow Orchard",
        theme: .mystery,
        tone: .dark,
        heroName: "Nadia Frost",
        setting: "an orchard that only bears fruit at midnight",
        chapters: [
            Chapter(title: "What Grew There", fragments: [
                Fragment(text: """
                Every tree bore fruit only once a year, and only for the family that planted it — until this year, when a stranger's basket turned up full.

                Nadia had grown up being told the orchard's rule like a nursery rhyme: one harvest, once a year, and only for blood. Grandmother's grandmother had planted the first trees, and every fruit since had known its own family the way water knows a slope — it simply went where it belonged, and nowhere else. No one alive remembered it being tested. No one alive had needed to.

                The stranger's basket sat on the porch step when Nadia came down that morning, heavy with plums that had no business ripening for another six weeks, let alone for a name that wasn't hers. She counted them twice. Twelve. The same number, she would later realize with a chill she couldn't quite place, as the years since her mother had stopped speaking about the orchard at all.

                She carried the basket inside before the neighbors could see it, telling herself it was nothing — a graft gone strange, a tree confused by a warm winter — even as some older, quieter part of her catalogued the coincidence and filed it under things to be afraid of later.
                """),
            ])
        ],
        coverPalette: .mossGreen,
        coverImageName: StoryTheme.mystery.coverArtAssetName,
        createdAt: daysAgo(1),
        updatedAt: daysAgo(1)
    )

    static let driftersLog: Story = Story(
        title: "Drifter's Log",
        theme: .sciFi,
        tone: .heartwarming,
        heroName: "Officer Reyes",
        setting: "a research outpost adrift between two moons",
        chapters: [
            Chapter(title: "Signal Loss", fragments: [
                Fragment(text: """
                The outpost lost contact with home eleven days ago. Reyes kept the log anyway, on the theory that someone, eventually, would read it.

                Days ran on outpost time now, which meant nothing — no sunrise between two moons, no calendar but the hum of the recycling plant cycling on and off. Reyes had taken to marking the log by meals instead: breakfast, breakfast, breakfast, in a string that told her more about her own stubbornness than about time passing.

                The instruments still worked. That was the strange part. Every dial and readout insisted the relay array was healthy, transmitting, drawing the exact power it should — and yet home said nothing back, not a byte, not a ping, not even the automated static that usually filled the silence between real messages. Reyes had checked the wiring three times. She was fairly sure by now that the problem wasn't hers to fix.
                """),
            ])
        ],
        isMultiUser: true,
        collaborators: [Collaborator(name: "Priya K."), Collaborator(name: "Sam O.")],
        coverPalette: .plumViolet,
        coverImageName: StoryTheme.sciFi.coverArtAssetName,
        createdAt: daysAgo(6),
        updatedAt: hoursAgo(1)
    )

    static let lanternRoad: Story = Story(
        title: "The Lantern Road",
        theme: .romance,
        tone: .humorous,
        heroName: "Wren",
        setting: "a coastal town lit entirely by paper lanterns",
        chapters: [
            Chapter(title: "First Light", fragments: [
                Fragment(text: "Every lantern in town was lit by hand, every evening, by whoever got there first — which was, more often than not, an argument."),
            ])
        ],
        isMultiUser: true,
        collaborators: [Collaborator(name: "Jonah P.")],
        coverPalette: .duskBlue,
        coverImageName: StoryTheme.romance.coverArtAssetName,
        createdAt: daysAgo(3),
        updatedAt: daysAgo(3)
    )

    static let soloStories: [Story] = [wanderersCompass, emberMarket, hollowOrchard]
    static let togetherStories: [Story] = [driftersLog, lanternRoad]

    static let suggestionChips: [String] = [
        "A stranger appears",
        "A storm rolls in",
        "A hidden door"
    ]
}
