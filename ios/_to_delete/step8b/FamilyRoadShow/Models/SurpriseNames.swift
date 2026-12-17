import Foundation

/// First names for a Surprise Me hero (and a romantic interest) when the hero is not Myself. One word each and under seven
/// letters, so every one passes `NameCheck`. A romance takes its names from the matching gender's list so a name agrees
/// with the "a woman who is ..." / "a man who is ..." that goes with it.
enum SurpriseNames {
    static let feminine = [
        "Clara", "Amelia", "Nora", "Elsie", "Maren", "Ruth", "Iris", "Hazel", "Lena", "Mara",
        "Edith", "Tessa", "Willa", "Greta", "Nina", "Rosa", "Ada", "Vera", "Joan", "June",
        "Alma", "Daisy", "Marta", "Sofia", "Lucy", "Anya", "Celia", "Dora", "Flora", "Gwen",
    ]
    static let masculine = [
        "Tom", "Elias", "Marco", "Hugo", "Felix", "Oscar", "Silas", "Jonah", "Caleb", "Theo",
        "Arlo", "Ezra", "Leo", "Nico", "Owen", "Ravi", "Sven", "Dmitri", "Mateo", "Jasper",
        "Walt", "Ned", "Otto", "Pablo", "Rafe", "Simon", "Toby", "Victor", "Henry", "Amos",
    ]
    static let neutral = [
        "Alex", "Jordan", "Casey", "Riley", "Morgan", "Quinn", "Avery", "Robin", "Sam", "Taylor",
        "Jamie", "Rowan", "Sage", "Reese", "Kai", "Devon", "Drew", "Blake", "Emery", "Finley",
    ]

    /// Every name, for a hero whose gender does not matter.
    static var all: [String] { feminine + masculine + neutral }

    /// The names that go with a gender (no neutral ones: a romance states the gender, so the name should agree).
    static func names(for gender: SurpriseGender) -> [String] {
        gender == .woman ? feminine : masculine
    }
}
