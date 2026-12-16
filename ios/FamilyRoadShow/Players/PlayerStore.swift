import Foundation
import UIKit

/// The players, kept as `FamilyRoadShow/players.json` in Application Support on this phone, with each selfie as
/// `FamilyRoadShow/Players/<id>.png` (protected while the phone is locked, left out of backups). One shared instance.
///
/// There is always one player for the phone's owner (`isMe`), listed first. It can be edited but not deleted, so the
/// owner never has to add themselves. Its name and picture ARE My Profile's (`UserProfile`): reading or saving them
/// for that player goes straight to My Profile, so the two can never disagree.
@MainActor
final class PlayerStore: ObservableObject {
    static let shared = PlayerStore()

    /// Every player: the owner first, then the rest in the order they were added.
    @Published private(set) var players: [Player] = []
    /// Bumped whenever a selfie is saved or deleted, so views showing pictures redraw.
    @Published private(set) var selfieRevision = 0

    private static let lastSelectionKey = "players.lastSelection"
    static let selfieMaxDimension: CGFloat = 1024

    private let folder: URL
    private var fileURL: URL { folder.appendingPathComponent("players.json") }
    private var selfieFolder: URL { folder.appendingPathComponent("Players", isDirectory: true) }
    private let defaults: UserDefaults

    init(folder: URL? = nil, defaults: UserDefaults = .standard) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.folder = folder ?? base.appendingPathComponent("FamilyRoadShow", isDirectory: true)
        self.defaults = defaults
        load()
        ensureOwner()
    }

    func player(id: Player.ID) -> Player? { players.first(where: { $0.id == id }) }

    /// Adds a new player, or replaces the saved one with the same id.
    func save(_ player: Player) {
        if let index = players.firstIndex(where: { $0.id == player.id }) {
            players[index] = player
        } else {
            players.append(player)
        }
        persist()
    }

    /// The owner's player (always present).
    var me: Player? { players.first(where: { $0.isMe }) }

    func delete(_ id: Player.ID) {
        guard player(id: id)?.isMe != true else { return }
        players.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: selfieURL(for: id))
        lastSelection = lastSelection.filter { $0 != id }
        selfieRevision += 1
        persist()
    }

    // MARK: Selfies

    private func selfieURL(for id: Player.ID) -> URL { selfieFolder.appendingPathComponent("\(id.uuidString).png") }

    private func isOwner(_ id: Player.ID) -> Bool { player(id: id)?.isMe == true }

    func selfieData(for id: Player.ID) -> Data? {
        if isOwner(id) { return UserProfile.shared.selfieData }
        return try? Data(contentsOf: selfieURL(for: id))
    }

    func hasSelfie(_ id: Player.ID) -> Bool {
        if isOwner(id) { return UserProfile.shared.hasSelfie }
        return FileManager.default.fileExists(atPath: selfieURL(for: id).path)
    }

    /// Scales the picture down and saves it as this player's picture (My Profile's selfie for the owner); false if it
    /// could not be saved.
    @discardableResult
    func saveSelfie(_ image: UIImage, for id: Player.ID) -> Bool {
        if isOwner(id) {
            let saved = UserProfile.shared.saveSelfie(image)
            selfieRevision += 1
            return saved
        }
        guard let png = UserProfile.normalizedPNG(from: image, maxDimension: Self.selfieMaxDimension) else { return false }
        return writeSelfie(png, for: id)
    }

    func deleteSelfie(for id: Player.ID) {
        if isOwner(id) {
            UserProfile.shared.deleteSelfie()
        } else {
            try? FileManager.default.removeItem(at: selfieURL(for: id))
        }
        selfieRevision += 1
    }

    private func writeSelfie(_ png: Data, for id: Player.ID) -> Bool {
        do {
            try FileManager.default.createDirectory(at: selfieFolder, withIntermediateDirectories: true)
            var url = selfieURL(for: id)
            try png.write(to: url, options: [.atomic, .completeFileProtection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        } catch {
            return false
        }
        selfieRevision += 1
        return true
    }

    // MARK: Last selection

    /// Who was picked for the last game, offered again next time. Empty until a game has been set up.
    var lastSelection: [Player.ID] {
        get { (defaults.stringArray(forKey: Self.lastSelectionKey) ?? []).compactMap(UUID.init(uuidString:)) }
        set { defaults.set(newValue.map(\.uuidString), forKey: Self.lastSelectionKey) }
    }

    // MARK: Loading and saving

    /// Makes sure the owner's player exists, comes first and carries My Profile's current name. Call again when My
    /// Profile may have changed.
    func ensureOwner() {
        let profile = UserProfile.shared
        if !players.contains(where: { $0.isMe }) {
            players.insert(Player(name: profile.firstName, isMe: true), at: 0)
        }
        if let index = players.firstIndex(where: { $0.isMe }) {
            if players[index].name != profile.firstName { players[index].name = profile.firstName }
            if index != 0 { players.insert(players.remove(at: index), at: 0) }
        }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        if let decoded = try? JSONDecoder().decode([Player].self, from: data) {
            players = decoded
        } else {
            // A damaged file is kept aside rather than overwritten.
            let aside = fileURL.deletingPathExtension().appendingPathExtension("damaged.json")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: fileURL, to: aside)
        }
    }

    private func persist() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(players).write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            // Best effort; the in-memory list stays correct for this session.
        }
    }
}
