import Foundation
import UIKit

/// The reader's own profile for "use yourself as the hero" (design: `design/hero-myself-selfie-v1.md`): a first name and
/// a selfie taken with the camera. Both are optional, and both stay on THIS phone:
/// - The first name is kept in `UserDefaults`.
/// - The selfie is one small PNG file in Application Support, protected while the phone is locked and left out of
///   backups. It is never put in iCloud Sync, in an exported `.wander` file, in a PDF or in a shared story.
/// - The selfie leaves the phone only when the reader made cover art for a story whose hero is Myself, only after they
///   allowed it (`selfieSharingAllowed`: On by default when they take a selfie on My Profile, with a Turn Off button
///   beside the disclosure; Off again if the selfie is deleted), and only to OpenAI, on that one cover-art request (see
///   `AppState.generateCoverArtPreview`).
///
/// One shared instance (`UserProfile.shared`) so `AppState` can read it without being handed the view tree's copy; the
/// views get the same instance from the environment.
@MainActor
final class UserProfile: ObservableObject {
    static let shared = UserProfile()

    enum DefaultsKey {
        static let firstName = "userProfile.firstName"
        static let selfieSharingAllowed = "userProfile.selfieSharingAllowed"
    }

    /// A first name is short; this also keeps the Hero box and the story title reasonable.
    static let maxNameLength = 30
    /// The saved selfie is scaled down to fit inside this many points on its longest side. The cover-art request does
    /// not need more, and a smaller picture is a smaller upload.
    static let selfieMaxDimension: CGFloat = 1024

    /// The saved first name, or "" when none is saved.
    @Published private(set) var firstName: String
    /// The saved selfie (PNG bytes), or nil when none is saved.
    @Published private(set) var selfieData: Data?
    /// True once the reader has tapped Allow on the My Profile screen: the selfie may be sent to OpenAI to paint the
    /// hero's likeness on the cover of a story whose hero is Myself. Off until then, and switched off again when the
    /// selfie is deleted, so a new selfie asks again.
    @Published private(set) var selfieSharingAllowed: Bool

    private let defaults: UserDefaults
    private let selfieURL: URL
    private var unlockObservers: [NSObjectProtocol] = []

    /// `directory` is where the selfie file lives; tests pass a temporary folder.
    init(defaults: UserDefaults = .standard, directory: URL? = nil) {
        self.defaults = defaults
        let folder = directory ?? Self.defaultDirectory()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        selfieURL = folder.appendingPathComponent("selfie.png")
        firstName = defaults.string(forKey: DefaultsKey.firstName) ?? ""
        selfieSharingAllowed = defaults.bool(forKey: DefaultsKey.selfieSharingAllowed)
        selfieData = try? Data(contentsOf: selfieURL)
        // The file is readable only while the phone is unlocked. An app that is started with the phone locked (from CarPlay,
        // for example) cannot read it here, so it is read again as soon as the phone unlocks or the app comes forward.
        for name in [UIApplication.protectedDataDidBecomeAvailableNotification, UIApplication.didBecomeActiveNotification] {
            unlockObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadSelfieIfMissing() }
            })
        }
    }

    deinit {
        for observer in unlockObservers { NotificationCenter.default.removeObserver(observer) }
    }

    /// Reads the saved selfie again when the profile has none in memory but the file exists (it could not be read at start
    /// because the phone was locked). Does nothing when a selfie is already loaded, or when there is no file.
    func reloadSelfieIfMissing() {
        guard selfieData == nil else { return }
        let onDisk = FileManager.default.fileExists(atPath: selfieURL.path)
        guard onDisk, let data = try? Data(contentsOf: selfieURL) else {
            if onDisk {
                CoverArtLog.log("selfie_reload_failed", essential: true, "the selfie file exists but could not be read (the phone is probably locked); \(traceSummary)")
            }
            return
        }
        selfieData = data
        CoverArtLog.log("selfie_reloaded", "the selfie was missing in memory and has been read from disk again: \(CoverArtLog.size(data.count))")
    }

    private static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Profile", isDirectory: true)
    }

    /// For the cover-art trace (`AppConfig.logCoverArt`): the state of the profile in facts only (no name, no picture):
    /// whether a name and permission are set, the selfie file's size on disk and whether it is loaded in memory, and
    /// whether the phone's protected files are readable right now.
    var traceSummary: String {
        let manager = FileManager.default
        let onDisk = manager.fileExists(atPath: selfieURL.path)
        let diskBytes = (try? manager.attributesOfItem(atPath: selfieURL.path))?[.size] as? Int
        return "name set=\(hasName); selfie file on disk=\(onDisk)\(diskBytes.map { " (" + CoverArtLog.size($0) + ")" } ?? ""); selfie loaded in memory=\(selfieData.map { CoverArtLog.size($0.count) } ?? "NO"); allow selfie in cover art=\(selfieSharingAllowed); ready to be hero=\(isReadyToBeHero); protected files readable=\(UIApplication.shared.isProtectedDataAvailable)"
    }

    var hasName: Bool { !firstName.isEmpty }
    var hasSelfie: Bool { selfieData != nil }

    /// "Myself" can be the hero only with all three: a first name, a selfie, and the "Allow Selfie in Cover Art" permission
    /// turned on (it is on by default when a selfie is taken; "Turn Off" on My Profile withdraws it).
    var isReadyToBeHero: Bool { hasName && hasSelfie && selfieSharingAllowed }

    /// Shown when Myself is chosen (the default) but the profile is not complete.
    static let myselfNeedsProfileMessage = "Myself needs three things: a first name, a selfie, and Allow Selfie in Cover Art turned on. Tap Edit your profile to set them, or choose Someone else."

    /// The selfie to send with a cover-art request: only when there is one AND the reader has allowed sharing it.
    var selfieForCoverArt: Data? { selfieSharingAllowed ? selfieData : nil }

    /// The selfie to paint on THIS story's cover, or nil: only when the feature is on, the story's hero is Myself
    /// (`Story.heroIsSelf`), a selfie is saved and the reader has allowed sharing it. Every cover-art request asks this,
    /// so nothing else decides whether a selfie leaves the phone.
    func selfie(forCoverOf story: RoadGame) -> Data? {
        guard AppConfig.heroSelfEnabled, story.heroIsSelf == true else { return nil }
        return selfieForCoverArt
    }

    // MARK: Name

    /// The message to show for a first name that cannot be saved, or nil when it is fine (an empty name is fine: it
    /// means "no name saved"). Same rule as the Hero box: a first name only, no comma, no surname.
    static func problem(forName raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return nil }
        if name.contains(",") || name.contains("\u{FF0C}") { return "Type just your first name, with no comma." }
        if name.count > maxNameLength { return "Keep your name to \(maxNameLength) characters or fewer." }
        return NameCheck.problem(forName: name)
    }

    /// Saves the first name and returns nil, or returns the message and saves nothing. An empty name clears it.
    @discardableResult
    func saveFirstName(_ raw: String) -> String? {
        if let message = Self.problem(forName: raw) { return message }
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        firstName = name
        if name.isEmpty { defaults.removeObject(forKey: DefaultsKey.firstName) } else { defaults.set(name, forKey: DefaultsKey.firstName) }
        return nil
    }

    // MARK: Selfie

    /// Scales the picture down, saves it as the selfie and returns true; false when it could not be saved.
    @discardableResult
    func saveSelfie(_ image: UIImage) -> Bool {
        guard let png = Self.normalizedPNG(from: image, maxDimension: Self.selfieMaxDimension) else { return false }
        do {
            try png.write(to: selfieURL, options: [.atomic, .completeFileProtection])
            var url = selfieURL
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        } catch {
            return false
        }
        selfieData = png
        return true
    }

    /// Removes the selfie from the phone, and takes back the permission to share it.
    func deleteSelfie() {
        try? FileManager.default.removeItem(at: selfieURL)
        selfieData = nil
        setSelfieSharingAllowed(false)
    }

    func setSelfieSharingAllowed(_ allowed: Bool) {
        selfieSharingAllowed = allowed
        defaults.set(allowed, forKey: DefaultsKey.selfieSharingAllowed)
    }

    /// Removes the name, the selfie and the permission. Used by tests.
    func deleteEverything() {
        deleteSelfie()
        saveFirstName("")
    }

    // MARK: Picture handling

    /// Redraws the picture as plain sRGB PNG bytes no larger than `maxDimension` on the longest side. Redrawing also
    /// applies the camera's rotation and drops everything stored with the photo (its location and date).
    nonisolated static func normalizedPNG(from image: UIImage, maxDimension: CGFloat) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard target.width >= 1, target.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        let redrawn = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        return redrawn.pngData()
    }
}
