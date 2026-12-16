import Foundation

/// The saved trips, kept as one JSON file in Application Support (`FamilyRoadShow/trips.json`) on this phone.
/// One shared instance (`TripStore.shared`), observed by the setup and Settings screens.
@MainActor
final class TripStore: ObservableObject {
    static let shared = TripStore()

    /// Every saved trip, most recently played (or created) first.
    @Published private(set) var trips: [Trip] = []

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? TripStore.defaultFileURL
        load()
    }

    private static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("FamilyRoadShow", isDirectory: true).appendingPathComponent("trips.json")
    }

    /// The trip played most recently, if any.
    var lastPlayed: Trip? { trips.first(where: { $0.lastPlayedAt != nil }) }

    func trip(id: Trip.ID) -> Trip? { trips.first(where: { $0.id == id }) }

    /// Adds a new trip, or replaces the saved one with the same id.
    func save(_ trip: Trip) {
        if let index = trips.firstIndex(where: { $0.id == trip.id }) {
            trips[index] = trip
        } else {
            trips.append(trip)
        }
        sortAndPersist()
    }

    func delete(_ id: Trip.ID) {
        trips.removeAll { $0.id == id }
        SillyStoryFlavorStore.shared.forget(id)
        sortAndPersist()
    }

    /// Records that a game is starting on this trip, so it is offered first next time.
    func markPlayed(_ id: Trip.ID, at date: Date = Date()) {
        guard let index = trips.firstIndex(where: { $0.id == id }) else { return }
        trips[index].lastPlayedAt = date
        sortAndPersist()
    }

    private func sortAndPersist() {
        trips.sort { ($0.lastPlayedAt ?? $0.createdAt) > ($1.lastPlayedAt ?? $1.createdAt) }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        do {
            trips = try JSONDecoder().decode([Trip].self, from: data)
            trips.sort { ($0.lastPlayedAt ?? $0.createdAt) > ($1.lastPlayedAt ?? $1.createdAt) }
        } catch {
            // A damaged file is kept aside rather than overwritten, so nothing is lost silently.
            let aside = fileURL.deletingPathExtension().appendingPathExtension("damaged.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            trips = []
        }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(trips).write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // Saving trips is best effort; the in-memory list stays correct for this session.
        }
    }
}
