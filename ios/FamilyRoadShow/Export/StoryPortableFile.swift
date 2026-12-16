import Foundation
import CryptoKit

/// The on-disk/shareable format behind "Export Story File" in
/// `ShareExportSheet` and "Import" on `StoryLibraryView` — a single
/// ".wander" file the reader can Save to Files, AirDrop, email, or text to
/// themselves or someone else, and later bring back in with everything the
/// app needs to keep writing that story from exactly where it left off.
///
/// Deliberately just a thin envelope around `Story` itself rather than a
/// bespoke export schema — `Story` is already fully `Codable`, including:
/// - Its cover art (`coverImageData: Data?`), which `JSONEncoder` already
///   writes out as a base64 string with no configuration at all. That's
///   the same "base64 inside JSON" approach Matt asked about, and the
///   right call here: the whole export is one self-contained document —
///   nothing to keep track of alongside it, and nothing further to build,
///   since this is exactly what `Story`'s existing `Codable` conformance
///   already does for `StoryPersistence`'s own on-disk library file.
/// - For an Open AI story, `Story.lastResponseID` (the OpenAI Responses
///   API conversation id `OpenAIResponsesStoryTextGenerationService`
///   chains future continuations onto — see that property's own doc
///   comment) and `Story.aiProviderKind`/`aiModelName`, so a restored
///   story keeps chaining onto its existing server-side conversation
///   instead of losing it and falling back to a full manual replay. If
///   OpenAI ever reports that id as expired, unrecognized, or belonging to
///   a different account (importing onto a different device signed in
///   under a different API key, for instance) the existing fallback in
///   `OpenAIResponsesStoryTextGenerationService` already rebuilds the
///   chain from scratch using the story's own full text — this format
///   doesn't need to do anything extra for that case to degrade
///   gracefully.
/// - Every fragment of story text ever generated (`Story.chapters`), which
///   is what `AppState.session(for:)` already backfills into a fresh
///   `StoryGenerationSession` as a single assistant turn whenever a story
///   has no in-memory session yet — exactly the situation an imported
///   story is in the moment it lands in the library, the same situation
///   every story from a previous app launch is already in today. No
///   import-time session reconstruction is needed at all; the reader just
///   taps "Continue" and the existing lazy path picks it up.
struct StoryPortableFile: Codable {
    /// This wrapper's OWN format version — distinct from `Story
    /// .schemaVersion`, which already independently tracks the `Story`
    /// payload's own shape as it evolves. Bump this only if the ENVELOPE
    /// itself (this type's own fields) ever changes shape; `Story`
    /// evolving is already handled by its own optional, defaulted fields
    /// decoding forward/backward-compatibly, the same reliance
    /// `StoryPersistence` already has on that today.
    static let currentFormatVersion = 1

    var formatVersion: Int = StoryPortableFile.currentFormatVersion
    /// When this file was exported — shown back to the reader on import as
    /// a small provenance nicety ("Exported March 3"), not read by
    /// anything else.
    var exportedAt: Date = Date()
    /// The exporting device's stable identifier (`DeviceIdentity
    /// .identifier` — the same id already sent to OpenAI as
    /// `safety_identifier`/in `metadata` on every AI call, see
    /// `OpenAIClient`/`OpenAIResponsesStoryTextGenerationService
    /// .requestMetadata(for:)`) — included purely for supportability: if
    /// a reader shares an exported file while troubleshooting a problem,
    /// this narrows it down to one physical device rather than "somewhere
    /// among everyone who's ever installed this app." Optional, defaulting
    /// to nil on DECODE, so a `.wander` file exported before this field
    /// existed still decodes without error — the same backward-compatible
    /// pattern `StoryRichSetupDetails.storyFlow` and friends already use.
    /// The default of `DeviceIdentity.identifier` only actually fires on
    /// ENCODE, at the memberwise initializer call site in `ShareExportSheet`
    /// (`StoryPortableFile(story:)`) — nothing reads this back in-app
    /// today; it exists for whoever opens the file's plain-text JSON.
    var exportedFromDeviceID: String? = DeviceIdentity.identifier
    /// The story's AI usage numbers (tokens, image cost, cover-art count: see `PortableUsage`), sealed so they are
    /// not readable in the file. Written by `encoded()` (which blanks those fields in `story` first) and opened
    /// again by `decode(from:)`, so an imported story keeps its usage. Nil in a file with no usage to keep and in
    /// files exported before this existed (those carry the numbers in the clear inside `story`, which still imports).
    var usageSealed: String? = nil
    /// The story. Besides the text and cover this includes the optional `extras` (such as a podcast transcript; text
    /// only, never audio). A file from before extras existed simply has none, and a file with extras this version
    /// does not know the kind of keeps them untouched. `history` and `deletedAt` are removed by `encoded()`.
    var story: Story

    /// Every exported file uses this extension, and it's what the Import
    /// picker filters for — deliberately its own extension rather than
    /// plain `.json`, so it reads in Files/Mail/Messages as a Family Road Show
    /// rather than a generic data file, even though the bytes underneath
    /// are ordinary JSON.
    static let fileExtension = "wander"

    /// This app's own exported Uniform Type Identifier for `.wander`
    /// files, declared in `project.yml`
    /// (`UTExportedTypeDeclarations`/`CFBundleDocumentTypes`) — kept here
    /// so `StoryLibraryView`'s `.fileImporter` filters by the actual
    /// system-registered type Files/Mail/Messages already show `.wander`
    /// attachments as, rather than a second, throwaway `UTType` built
    /// on the fly from the bare extension with no knowledge that this app
    /// declared anything at all. This string and project.yml's own
    /// `UTTypeIdentifier` must match exactly — there's no way to share a
    /// literal between a YAML file and Swift source, so keep both in sync
    /// by hand if either ever changes.
    static let utTypeIdentifier = "com.three-coves.familyroadshow.itemfile"

    /// Encodes this file to `.wander` bytes. Pretty-printed with sorted
    /// keys purely so a curious reader who opens the file in a text editor
    /// gets something legible — `decode(from:)` doesn't care about key
    /// order or whitespace either way, so this costs nothing on the read
    /// side. `.iso8601` dates for the same reason (human-legible), and
    /// because it only has to round-trip against `decode(from:)` below,
    /// never against `StoryPersistence`'s own separate encoder/decoder
    /// pair (which uses `Codable`'s plain numeric-`Date` default) — the
    /// two never read each other's files, so nothing requires them to
    /// agree on a date format.
    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        // The AI usage numbers leave the readable story and travel sealed (see `PortableUsage`).
        var outgoing = self
        outgoing.usageSealed = PortableUsage(taking: &outgoing.story).sealed()
        // The history (audit log) and the deleted date belong to the copy on the reader's own devices and are not
        // shared. `extras` (a podcast transcript, and anything added later) DO travel: they are part of the story.
        // Each part's OpenAI reply id travels with it, like `lastResponseID`, with the same graceful fallback.
        outgoing.story.history = nil
        outgoing.story.players = nil
        outgoing.story.turn = nil
        outgoing.story.deletedAt = nil
        // Author ids (the CloudKit ids of whoever wrote the story and each part) never leave the reader's iCloud: a
        // file is a copy, and whoever imports it becomes the author of their copy (see `Story.makeMine(_:)`).
        outgoing.story.authorID = nil
        // "Myself as the hero" belongs to the phone that holds the selfie; a file never carries it.
        outgoing.story.heroIsSelf = nil
        for c in outgoing.story.chapters.indices {
            for f in outgoing.story.chapters[c].fragments.indices { outgoing.story.chapters[c].fragments[f].authorID = nil }
        }
        if var list = outgoing.story.extras {
            for i in list.indices { list[i].creatorID = nil }
            outgoing.story.extras = list
        }
        return try encoder.encode(outgoing)
    }

    static func decode(from data: Data) throws -> StoryPortableFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var file = try decoder.decode(StoryPortableFile.self, from: data)
        // Put the sealed usage numbers back. A file that cannot be opened (altered, or not made by this app) just
        // imports without them; the story itself is unaffected.
        if let sealed = file.usageSealed, let usage = PortableUsage(sealed: sealed) {
            usage.apply(to: &file.story)
        }
        file.usageSealed = nil
        return file
    }

    /// A filesystem-safe `<title>.wander` filename for this file — the
    /// same sanitizing rule `ShareExportSheet`'s own `pdfFilename(for:)`
    /// uses for PDF export, kept as its own small copy here rather than a
    /// shared helper so this type has no dependency on that file (that
    /// one's `private`, and this needs to stay usable from anywhere a
    /// `.wander` file might someday be produced from, not just that one
    /// sheet).
    static func filename(for title: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let cleaned = String(String.UnicodeScalarView(title.unicodeScalars.filter { allowed.contains($0) }))
            .trimmingCharacters(in: .whitespaces)
        return (cleaned.isEmpty ? "Story" : cleaned) + "." + fileExtension
    }
}


// MARK: - Sealed AI usage

/// The AI usage numbers of a story, kept out of the readable `.wander` JSON. `sealed()` encrypts them (AES-GCM) with a
/// key built into the app and returns a base64 string; `init?(sealed:)` reverses it. This is obfuscation, not secrecy:
/// anyone with this app's code could open it. It keeps the numbers unreadable to someone opening the file in a text
/// editor, and lets the app restore them on import. The cover-art count is included so an import cannot be used to
/// get another free cover.
struct PortableUsage: Codable {
    var totalTokensUsed: Int?
    var totalImageTokensUsed: Int?
    var totalImageCostUSD: Double?
    var totalInputTokens: Int?
    var totalCachedTokens: Int?
    var totalCacheWriteTokens: Int?
    var coverArtGenerationCount: Int?

    /// Takes the usage fields out of `story` (they are set to nil there) and returns them.
    init(taking story: inout Story) {
        totalTokensUsed = story.totalTokensUsed
        totalImageTokensUsed = story.totalImageTokensUsed
        totalImageCostUSD = story.totalImageCostUSD
        totalInputTokens = story.totalInputTokens
        totalCachedTokens = story.totalCachedTokens
        totalCacheWriteTokens = story.totalCacheWriteTokens
        coverArtGenerationCount = story.coverArtGenerationCount
        story.totalTokensUsed = nil
        story.totalImageTokensUsed = nil
        story.totalImageCostUSD = nil
        story.totalInputTokens = nil
        story.totalCachedTokens = nil
        story.totalCacheWriteTokens = nil
        story.coverArtGenerationCount = nil
    }

    func apply(to story: inout Story) {
        story.totalTokensUsed = totalTokensUsed
        story.totalImageTokensUsed = totalImageTokensUsed
        story.totalImageCostUSD = totalImageCostUSD
        story.totalInputTokens = totalInputTokens
        story.totalCachedTokens = totalCachedTokens
        story.totalCacheWriteTokens = totalCacheWriteTokens
        story.coverArtGenerationCount = coverArtGenerationCount
    }

    private var isEmpty: Bool {
        totalTokensUsed == nil && totalImageTokensUsed == nil && totalImageCostUSD == nil && totalInputTokens == nil
            && totalCachedTokens == nil && totalCacheWriteTokens == nil && coverArtGenerationCount == nil
    }

    private static var key: SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data("com.three-coves.familyroadshow.itemfile.usage.v1".utf8)))
    }

    /// Nil when there is nothing to keep.
    func sealed() -> String? {
        guard !isEmpty, let json = try? JSONEncoder().encode(self),
              let box = try? AES.GCM.seal(json, using: Self.key), let combined = box.combined else { return nil }
        return combined.base64EncodedString()
    }

    init?(sealed: String) {
        guard let combined = Data(base64Encoded: sealed),
              let box = try? AES.GCM.SealedBox(combined: combined),
              let json = try? AES.GCM.open(box, using: Self.key),
              let usage = try? JSONDecoder().decode(PortableUsage.self, from: json) else { return nil }
        self = usage
    }
}
