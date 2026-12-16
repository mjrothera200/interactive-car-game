import Foundation

/// Who the reader is, as far as a story is concerned: a stable, opaque id for the person using this iPhone.
///
/// The id is the CloudKit user id of the reader's iCloud account (see `CloudSyncManager.resolveAuthorIdentity()`).
/// It is not an email address or a name; Apple never gives an app those. It is the same on every device signed in to
/// that Apple ID, and it is the id CloudKit later reports for each person who shares a story, which is why it is the one
/// kept on a story (`Story.authorID`: who started it) and on each part (`Fragment.authorID`: who wrote it).
///
/// Until it is known (no iCloud account yet, or the first launch has not heard back), new work is saved with no author
/// id, and the id is filled in everywhere as soon as it is known (`AppState.fillMissingAuthors(_:)`). A missing id
/// therefore always means "the reader of this iPhone". It is never sent to Three Coves, and it is not put into a
/// `.wander` file (see `StoryPortableFile.encoded()`); an imported story is stamped with the importing reader's own id.
enum AuthorIdentity {
    private static let key = "roadshow.authorID"

    /// The reader's id, or nil until iCloud has reported it. Remembered between launches.
    static var current: String? {
        guard let value = UserDefaults.standard.string(forKey: key), !value.isEmpty else { return nil }
        return value
    }

    /// Remembers the id iCloud reported (the reader's account may have changed since the last launch).
    static func remember(_ id: String) {
        guard !id.isEmpty else { return }
        UserDefaults.standard.set(id, forKey: key)
    }
}
