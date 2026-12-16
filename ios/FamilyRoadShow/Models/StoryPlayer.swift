import Foundation

/// One person in a story, and where they stand: the foundation for stories shared with friends.
///
/// **Who writes it.** Each player's entry is its own record in the story's iCloud zone (`player-<id>`, record type
/// WSPlayer), so two people never overwrite each other's entry the way they would if the whole list were one block.
/// The person it describes writes it (their name, their answer); the author writes the first version of an invited
/// friend's entry. CloudKit's own share record is the authority on who is allowed into the story; this entry holds
/// what CloudKit cannot give us reliably: a display name, the role, and the answer to the invitation.
///
/// **Open-ended.** `role` and `status` are plain strings, not enums, so a newer version can add a value and an older
/// one keeps it untouched. `details` is short JSON text for anything particular to one player (for example whether
/// their plan qualifies, once that is decided).
///
/// **Today.** Nothing is shared yet, so a story has exactly one player: its author (`owner(of:)`), created with the
/// story. The name is empty until sharing asks for one. The other roles and statuses are in place for later.
struct StoryPlayer: Identifiable, Codable, Equatable, Hashable {
    // Roles. "owner" is whoever started the story. Whether a friend is an "editor" (can write parts) or a "viewer"
    // (can read and listen) is decided later.
    static let roleOwner = "owner"
    static let roleEditor = "editor"
    static let roleViewer = "viewer"

    // Where the person stands. An invitation goes invited -> accepted or declined. A player who was in can later leave
    // (their own choice) or be removed (the author's). "accepted" is also the status of the owner.
    static let statusInvited = "invited"
    static let statusAccepted = "accepted"
    static let statusDeclined = "declined"
    static let statusLeft = "left"
    static let statusRemoved = "removed"

    let id: UUID
    /// The person's CloudKit user id (the same value as `Story.authorID` and each part's `authorID`). Nil until it is
    /// known, or for an invited friend who has not answered yet. Never in `.wander` files.
    var userID: String?
    /// The name shown to the other players, chosen by the player. Nil until one is asked for.
    var displayName: String?
    var initials: String?
    /// One of the `role...` values, or a role from a newer version.
    var role: String
    /// One of the `status...` values, or a status from a newer version.
    var status: String
    /// The CloudKit id of whoever sent the invitation (nil for the owner).
    var invitedByID: String?
    var invitedAt: Date?
    /// When the person said yes or no.
    var respondedAt: Date?
    /// When the person became part of the story (for the owner, when the story was created).
    var joinedAt: Date?
    /// When this entry last changed; decides who wins if two devices changed it at once.
    var updatedAt: Date
    /// Anything particular to this player, as short JSON text.
    var details: String?
    /// Their place in the order the turn passes round (0 is first; the owner is 0). Set when a friend accepts. Nil
    /// for entries made before turns existed.
    var turnOrder: Int?

    init(
        id: UUID = UUID(),
        userID: String? = nil,
        displayName: String? = nil,
        initials: String? = nil,
        role: String,
        status: String,
        invitedByID: String? = nil,
        invitedAt: Date? = nil,
        respondedAt: Date? = nil,
        joinedAt: Date? = nil,
        updatedAt: Date = Date(),
        details: String? = nil,
        turnOrder: Int? = nil
    ) {
        self.id = id
        self.userID = userID
        self.displayName = displayName
        self.initials = initials
        self.role = role
        self.status = status
        self.invitedByID = invitedByID
        self.invitedAt = invitedAt
        self.respondedAt = respondedAt
        self.joinedAt = joinedAt
        self.updatedAt = updatedAt
        self.details = details
        self.turnOrder = turnOrder
    }

    var isOwner: Bool { role == Self.roleOwner }

    /// The player every story starts with: its author. The id comes from the story's id, so every device makes the
    /// same entry, and `userID` is the author's CloudKit id once it is known (`Story.fillMissingAuthors` fills it in).
    static func owner(of story: Story) -> StoryPlayer {
        StoryPlayer(
            id: SyncHash.derivedUUID("player", story.id.uuidString, "owner"),
            userID: story.authorID,
            role: roleOwner,
            status: statusAccepted,
            joinedAt: story.createdAt,
            updatedAt: story.createdAt,
            turnOrder: 0
        )
    }
}
