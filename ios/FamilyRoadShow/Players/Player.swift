import Foundation

/// One person who plays: set up once, then picked for each game. Kept on this phone only for now (iCloud sync for
/// players comes in phase 2). The selfie, if any, is a separate PNG file managed by `PlayerStore`.
struct Player: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    /// First name or nickname, said by the host ("Ava, come on down!").
    var name: String
    /// Age in years for kids, so the host sizes each ask ("an animal" for a 4-year-old, "an adverb" for a 10-year-old);
    /// nil for a grown-up.
    var age: Int?
    /// True for the phone's owner (the person in My Profile). There is always exactly one; it can't be deleted.
    var isMe: Bool = false
    /// "Allow photo in generated cover art": this player's picture may be sent to OpenAI to draw them, cartoon style,
    /// in a game's custom cover art or keepsake (paid). On by default; each player can turn it off.
    var allowPhotoInCovers: Bool = true
    var createdAt: Date = Date()

    static let maxNameLength = 30
    /// Ages offered in the picker; anyone older is a grown-up.
    static let kidAges = Array(3...17)

    init(id: UUID = UUID(), name: String, age: Int? = nil, isMe: Bool = false, allowPhotoInCovers: Bool = true,
         createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.age = age
        self.isMe = isMe
        self.allowPhotoInCovers = allowPhotoInCovers
        self.createdAt = createdAt
    }

    /// "Age 6" or "Grown-up", for lists; "You · Grown-up" for the phone's owner.
    var ageLabel: String {
        let age = self.age.map { "Age \($0)" } ?? "Grown-up"
        return isMe ? "You · \(age)" : age
    }

    /// The name shown in lists; the owner's player reads "Me" until a name is added.
    var displayName: String { name.trimmedText.isEmpty ? "Me" : name }

    /// The first letter of the name, for a placeholder picture.
    var initial: String { String(displayName.trimmedText.prefix(1)).uppercased() }
}
