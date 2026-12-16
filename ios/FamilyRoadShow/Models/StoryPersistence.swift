import Foundation

/// Minimal on-disk persistence for the story library.
///
/// This prototype otherwise has no backend at all — `AppState`'s
/// `soloStories`/`togetherStories` were pure in-memory arrays, so every
/// story vanished the moment the app process ended, not just on delete and
/// reinstall. This writes the two lists to flat JSON files in the app's
/// Application Support directory (sandboxed to this app, not visible in
/// Files) on every mutation, and reads them back once at launch.
///
/// Deliberately simple for a prototype: two whole-array files rather than
/// one file per story or a real database — fine at the scale a phone's
/// story library actually reaches, and it means a save is always "replace
/// the whole list" with no partial-write bookkeeping to get wrong.
enum StoryPersistence {
    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        // Deliberately still "FamilyRoadShow", not renamed alongside the app —
        // this is just a subfolder name inside this app's own already-
        // sandboxed Application Support directory, invisible to the user
        // either way. Renaming the literal string here would make a
        // rebuilt app look in a new (empty) "FamilyRoadShow" folder instead of
        // the one every previously-saved story actually lives in, which
        // would read to the user as "my stories disappeared" — exactly the
        // failure this file exists to prevent in the first place.
        return base.appendingPathComponent("FamilyRoadShow", isDirectory: true)
    }

    private static var soloURL: URL { directory.appendingPathComponent("solo_stories.json") }
    private static var togetherURL: URL { directory.appendingPathComponent("together_stories.json") }
    /// Stories the reader deleted, kept for `AppState.recentlyDeletedRetentionDays` days before they are erased.
    private static var deletedURL: URL { directory.appendingPathComponent("deleted_stories.json") }

    static func loadSolo() -> [Story]? { load(soloURL) }
    static func loadTogether() -> [Story]? { load(togetherURL) }
    static func loadDeleted() -> [Story]? { load(deletedURL) }

    static func saveSolo(_ stories: [Story]) { save(stories, to: soloURL) }
    static func saveTogether(_ stories: [Story]) { save(stories, to: togetherURL) }
    static func saveDeleted(_ stories: [Story]) { save(stories, to: deletedURL) }

    /// True when a library file from an earlier launch exists. A reader who has one is an existing reader: iCloud
    /// Sync shows them a notice before anything is uploaded (see `CloudSyncManager`). A fresh install, or a
    /// reinstall, has none.
    static var hasSavedLibrary: Bool {
        FileManager.default.fileExists(atPath: soloURL.path) || FileManager.default.fileExists(atPath: togetherURL.path)
    }

    /// Copies the library files into a dated folder under Application Support before iCloud Sync touches them for the
    /// first time. Best-effort; returns the folder's name, or nil when there was nothing to copy.
    @discardableResult
    static func backUpLibrary() -> String? {
        let fileManager = FileManager.default
        let sources = [soloURL, togetherURL, deletedURL].filter { fileManager.fileExists(atPath: $0.path) }
        guard !sources.isEmpty else { return nil }
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyyMMdd-HHmmss"
        let name = "library-backup-" + stamp.string(from: Date())
        let folder = directory.appendingPathComponent("Backups", isDirectory: true).appendingPathComponent(name, isDirectory: true)
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            for source in sources {
                try fileManager.copyItem(at: source, to: folder.appendingPathComponent(source.lastPathComponent))
            }
            return name
        } catch {
            #if DEBUG
            print("StoryPersistence: library backup failed: \(error)")
            #endif
            return nil
        }
    }

    /// The folder iCloud Sync keeps its own bookkeeping in (what has been uploaded, the sync engine's state).
    static var syncDirectory: URL {
        let folder = directory.appendingPathComponent("Sync", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func load(_ url: URL) -> [Story]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode([Story].self, from: data)
    }

    private static func save(_ stories: [Story], to url: URL) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(stories)
            try data.write(to: url, options: .atomic)
        } catch {
            // Best-effort — losing persistence for this one save isn't
            // worth crashing the app over. The in-memory list (and thus
            // what the reader sees for the rest of this run) is unaffected
            // either way; only the next cold launch would miss it.
            #if DEBUG
            print("StoryPersistence: failed to save \(url.lastPathComponent): \(error)")
            #endif
        }
    }
}
