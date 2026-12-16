import Foundation

/// Whose turn it is to write the next part of a shared story, and since when.
///
/// **One record per story** (`turn`, record type WSTurn, in the story's iCloud zone). Unlike the story's other records,
/// which resolve a conflict as "the newest edit wins", this one moves forward only: the higher `turnNumber` is always
/// right, and a player takes a turn by saving their new part and moving this record on in the same step, which CloudKit
/// refuses if somebody else has already moved it. The 24-hour skip is worked out from the data (the next player in
/// `StoryPlayer.turnOrder`, with `assignedAt` set to the old `dueAt` instead of the clock), so two phones that skip the
/// same turn write the very same record and agree. Nothing happens at exactly 24 hours: the skip takes effect when a
/// player's phone next opens the story.
///
/// **Today.** Nothing is shared yet, so every story just has its start (`start(of:)`): the author, turn 0, no deadline.
/// It never moves. It exists so the record type is in the iCloud schema before shared stories arrive.
struct TurnAssignment: Codable, Equatable, Hashable {
    // Why the turn moved to this player. Plain strings so a newer version can add one (for example "ended").
    static let reasonStart = "start"
    static let reasonCompleted = "completed"
    static let reasonSkipped = "skipped"

    /// Counts up by one each time the turn moves; 0 is the start of the story.
    var turnNumber: Int
    /// The `StoryPlayer.id` whose turn it is.
    var playerID: UUID
    /// When the turn was handed to that player.
    var assignedAt: Date
    /// When the turn can be skipped (assignedAt plus 24 hours in a shared story); nil when there is no deadline.
    var dueAt: Date?
    /// Who had the turn before; nil at the start.
    var previousPlayerID: UUID?
    /// One of the `reason...` values, or a reason from a newer version.
    var reason: String

    /// The start of a story: its author holds the turn, with no deadline.
    static func start(of story: Story) -> TurnAssignment {
        TurnAssignment(
            turnNumber: 0,
            playerID: StoryPlayer.owner(of: story).id,
            assignedAt: story.createdAt,
            dueAt: nil,
            previousPlayerID: nil,
            reason: reasonStart
        )
    }
}
