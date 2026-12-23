import Foundation
import UIKit

/// One character in a game's custom cover: the name and part, and the player who plays it (nil for a stand-in).
struct CoverCastMember {
    var name: String
    var part: String
    var player: Player?
}

/// Custom Cover Art (paid): when a game ends, OpenAI draws that game its own cover, in the app's 70s game-show cartoon
/// style, from the finished game's text, with the players in it. A player whose "Allow photo in generated cover art"
/// is on and who has a picture is drawn from that photo (as a cartoon, not pasted in); everyone else, and every
/// stand-in, is a made-up cartoon character. Any game can use it: it takes the game's output as text and its cast.
///
/// It runs right after the game is saved, and the game's end waits for it ("Stand by, customizing your cover art"), so
/// the story is read with its own cover; a failed or offline attempt just leaves the default cover. Every photo is
/// shrunk and sent as a JPEG first (`ReferencePhotoCompressor`), which matters on cellular data. Each cover spends one
/// cover from a Custom Cover Art and Keepsakes plan (`SubscriptionManager`), charged only once the cover is saved; a
/// failed attempt costs nothing.
@MainActor
final class CustomCoverArtMaker: ObservableObject {
    static let shared = CustomCoverArtMaker()

    /// Games whose cover is being drawn right now (My Games shows a small "Drawing cover" badge).
    @Published private(set) var drawing: Set<RoadGame.ID> = []

    var model = "gpt-image-2.6-sunburst"
    var size = "1024x1536"
    var quality = "high"
    /// The most game text sent with the picture request.
    static let maxOutputCharacters = 4_000

    /// A custom cover can be drawn: a plan cover is left this year (or the development switch is on).
    static var isEntitled: Bool {
        SharedApp.subscriptionManager.canGenerateCoverArt || AppConfig.customCoverArtAssumeEntitled
    }

    /// Starts drawing the cover for a saved game, if the family is entitled. Returns at once. What happened (skipped,
    /// who was drawn from a photo and why others weren't, the prompt, the result or error and the time) goes into the
    /// game's Markup Mode export as "CUSTOM COVER ART", and to the console.
    ///
    /// Returns once the cover is saved (true) or has failed (false). `CustomCoverFlow` waits for it ("Stand by…") and
    /// then opens Share.
    @discardableResult
    /// `older`: the game is from a 13+ shelf, so the cover uses the older house style (Matt, Dec 23), like its default cover.
    func draw(gameID: RoadGame.ID, gameName: String, output: String, cast: [CoverCastMember], older: Bool = false,
              appState: AppState) async -> Bool {
        guard Self.isEntitled else {
            record(gameID, ["skipped: no custom covers left in the plans (and AppConfig.customCoverArtAssumeEntitled is off)"], appState)
            return false
        }
        // One custom cover per game (Matt, Dec 22). The only exception, shared with the cover editor: a cover was counted
        // but the game has no picture it can show, so one more is allowed (see `AppState.coverArtGenerationsRemaining`).
        guard appState.coverArtGenerationsRemaining(for: gameID) > 0 else {
            record(gameID, ["skipped: this game already has its custom cover (one per game)"], appState)
            return false
        }
        guard !drawing.contains(gameID) else { return false }
        drawing.insert(gameID)
        let withPhotos = Self.photoPlayers(in: cast)
        let prompt = Self.prompt(gameName: gameName, output: output, cast: cast, photoPlayers: withPhotos, older: older)
        let credits = SharedApp.subscriptionManager.coverArtRemaining
        var lines = ["style: \(older ? "older (13+ shelf)" : "kids")",
                     "entitled: yes (\(credits > 0 ? "\(credits) plan cover(s) left before this cover" : "development switch, no credit spent"))",
                     "model: \(model) \(size) quality \(quality); \(withPhotos.isEmpty ? "images/generations (no photos)" : "images/edits with \(withPhotos.count) photo(s)")"]
        lines += cast.map { member in
            guard let player = member.player else { return "  \(member.name): stand-in, drawn as described" }
            if withPhotos.contains(where: { $0.id == player.id }) { return "  \(member.name): drawn from their photo" }
            if !player.allowPhotoInCovers { return "  \(member.name): photo not allowed (toggle off), made-up character" }
            return "  \(member.name): no picture saved, made-up character"
        }
        lines.append("prompt:")
        lines.append(prompt)
        let started = Date()
        let setup = lines
        print("[FamilyRoadShow/CustomCover] game \(gameID.uuidString.prefix(8)): drawing started (\(withPhotos.count) photo(s)); this takes about a minute")
        defer { drawing.remove(gameID) }
        let seconds = { Int(Date().timeIntervalSince(started).rounded()) }
        do {
            let (picture, usage) = try await draw(prompt: prompt, photoPlayers: withPhotos)
            appState.commitCoverArtEdits(gameID, title: nil, coverImageData: picture)
            appState.countCustomCover(gameID)
            // One credit per saved cover; nothing for a failed attempt.
            let charged = SharedApp.subscriptionManager.canGenerateCoverArt
            if charged { SharedApp.subscriptionManager.recordCoverArtGenerated(storyID: gameID, detail: "custom cover") }
            OpenAIDiagnostics.logUsageCSV(storyName: gameName, usage: usage, isImageGeneration: true,
                                          callSite: "customCover \(model) \(size) \(quality) \(withPhotos.count) photo(s) \(seconds()) s")
            record(gameID, setup + ["result: done in \(seconds()) s, \(CoverArtLog.size(picture.count)) saved as the game's cover",
                                    charged ? "credit: 1 spent, \(SharedApp.subscriptionManager.coverArtRemaining) left" : "credit: none spent (development switch)",
                                    self.usageLine(usage, photos: withPhotos.count, seconds: seconds())], appState)
            return true
        } catch {
            record(gameID, setup + ["result: FAILED after \(seconds()) s; the game keeps its default cover. \(String(describing: error))"], appState)
            return false
        }
    }

    /// Draws the cover for a saved game from its text and cast: "Add Custom Cover Art" at the game end, a purchase from
    /// the plans carousel (`CustomCoverFlow`), and the Share screen's Draw button. Same rules, charge and Markup log as
    /// `draw`.
    @discardableResult
    func drawLater(for game: RoadGame, appState: AppState) async -> Bool {
        let text = game.chapters.flatMap(\.fragments).map(\.text).joined(separator: "\n\n")
        let older = game.templateID.flatMap { SillyStoryTemplateLibrary.shared.template(id: $0) }?.category.isOlderShelf ?? false
        return await draw(gameID: game.id, gameName: game.gameType.displayName.lowercased(), output: text,
                          cast: Self.cast(of: game), older: older, appState: appState)
    }

    /// A saved game's cast for its cover: each part with its player (matched by name among the game's players), or its
    /// stand-in.
    static func cast(of game: RoadGame) -> [CoverCastMember] {
        let players = game.playerIDs.compactMap { PlayerStore.shared.player(id: $0) }
        return (game.cast ?? []).map { member in
            let player = member.isPlayer ? players.first { $0.displayName == member.name } : nil
            return CoverCastMember(name: member.name, part: member.part, player: player)
        }
    }

    private func record(_ gameID: RoadGame.ID, _ lines: [String], _ appState: AppState) {
        print("[FamilyRoadShow/CustomCover] game \(gameID.uuidString.prefix(8))\n" + lines.filter { !$0.contains("\n") }.joined(separator: "\n"))
        appState.appendToMarkup(gameID, title: "CUSTOM COVER ART", lines: lines)
    }

    /// The photos that may be used, one per player in the cast who allows it and has a picture, in cast order.
    static func photoPlayers(in cast: [CoverCastMember]) -> [Player] {
        var seen: Set<Player.ID> = []
        return cast.compactMap(\.player).filter { player in
            player.allowPhotoInCovers && PlayerStore.shared.hasSelfie(player.id) && seen.insert(player.id).inserted
        }
    }

    /// The call's tokens and estimated cost for the Markup export (`AppConfig.logAIUsageCSV` also prints a
    /// `USAGE_CSV:` row to the Xcode console). The cost uses `TokenCostEstimator`'s image rates: check them against
    /// OpenAI's price page for this model before using the figure for pricing.
    func usageLine(_ usage: OpenAIClient.TokenUsageDetail?, photos: Int, seconds: Int) -> String {
        guard let usage else { return "usage: not reported by OpenAI" }
        let textIn = usage.input_tokens_details?.text_tokens ?? 0
        let imageIn = usage.input_tokens_details?.image_tokens ?? 0
        let cost = TokenCostEstimator.estimatedImageGenerationCostUSD(usage: usage, imageToolUsage: nil)
        return String(format: "usage: %@ %@ %@, %d photo(s), %d s; input %d tokens (text %d, image %d), output %d, total %d; estimated cost $%.4f",
                      model, size, quality, photos, seconds, usage.input_tokens ?? 0, textIn, imageIn,
                      usage.output_tokens ?? 0, usage.total_tokens, cost)
    }

    private func draw(prompt: String, photoPlayers withPhotos: [Player]) async throws -> (Data, OpenAIClient.TokenUsageDetail?) {
        let client = OpenAIClient(apiKey: OpenAIAPIKeyProvider.decode())
        let uploads: [OpenAIClient.ImageUpload] = withPhotos.compactMap { player in
            guard let data = PlayerStore.shared.selfieData(for: player.id) else { return nil }
            let prepared = ReferencePhotoCompressor.forUpload(data)
            return OpenAIClient.ImageUpload(data: prepared.data, mimeType: prepared.mimeType,
                                            fileName: "\(player.id.uuidString.prefix(8)).\(prepared.mimeType == "image/jpeg" ? "jpg" : "png")")
        }
        let image = uploads.isEmpty
            ? try await client.generateImage(prompt: prompt, model: model, size: size, quality: quality)
            : try await client.editImage(prompt: prompt, model: model, size: size, quality: quality, referenceImages: uploads)
        // Kept as a JPEG: a fraction of the PNG's size, for the library and iCloud.
        guard let picture = UIImage(data: image.imageData)?.jpegData(compressionQuality: 0.85) ?? Optional(image.imageData),
              !picture.isEmpty else {
            throw NSError(domain: "CustomCoverArt", code: 1, userInfo: [NSLocalizedDescriptionKey: "No picture came back."])
        }
        return (picture, image.usage)
    }

    /// The house style (same as the default covers, `other/cover-art/cover-prompts.json`), the cast with who is drawn
    /// from which photo, then the game itself to illustrate.
    /// Looks for players who didn't allow their photo, so the model invents someone new instead of reusing a photo's
    /// face (it did that when only told "made-up"). Each one is unlike the others.
    static let madeUpLooks = [
        "with curly red hair and big round glasses",
        "with a tall black afro and a bright smile",
        "with long silver braids and rosy cheeks",
        "with a spiky blond flat-top and freckles",
    ]

    /// 1970s palettes, one picked at random for each custom cover (Matt, Dec 23), so a shelf of covers in My Games
    /// isn't all tangerine. Prime Time (the app's own) is one of them.
    struct ArtPalette: Sendable {
        let name: String
        let colors: String
    }

    nonisolated static let palettes: [ArtPalette] = [
        ArtPalette(name: "Prime Time", colors: "tangerine orange, deep studio teal, spotlight gold, cream and warm dark brown, with small touches of cherry red"),
        ArtPalette(name: "Avocado Kitchen", colors: "avocado green, harvest gold, mustard yellow, cream and walnut brown, with small touches of burnt orange"),
        ArtPalette(name: "Disco Night", colors: "deep plum purple, hot magenta, electric turquoise, silver and midnight navy, with small touches of gold"),
        ArtPalette(name: "Beach Motel", colors: "sea-foam green, coral pink, sky blue, sandy cream and sunshine yellow, with small touches of teal"),
        ArtPalette(name: "Denim and Sunflowers", colors: "faded denim blue, sunflower yellow, rust red, cream and chocolate brown"),
        ArtPalette(name: "Cherry Cola", colors: "cherry red, cream soda, chocolate brown, powder blue and soft pink"),
        ArtPalette(name: "Sunset Strip", colors: "dusty rose, lavender, peach, mauve and deep indigo, with small touches of gold"),
        ArtPalette(name: "Polaroid Pastel", colors: "pale mint, butter yellow, baby blue, blush pink and warm grey")
    ]

    nonisolated private static let lastPaletteKey = "roadshow.lastCoverPalette"

    /// A random palette, never the same as the last cover's.
    nonisolated static func nextPalette() -> ArtPalette {
        let last = UserDefaults.standard.string(forKey: lastPaletteKey)
        let palette = palettes.filter { $0.name != last }.randomElement() ?? palettes[0]
        UserDefaults.standard.set(palette.name, forKey: lastPaletteKey)
        return palette
    }

    /// The kids' house style (every shelf but the 13+ ones).
    static func kidsStyle(_ palette: ArtPalette) -> String {
        "A bright, cheerful illustration in the style of a 1970s television game show: bold simple shapes, thick clean outlines, flat colors with a little halftone texture, warm stage lighting and sparkly spotlight beams. Use the 1970s \"\(palette.name)\" palette: \(palette.colors). These colors lead the whole picture, backgrounds and clothes included; use no other strong color. Playful, friendly and safe for young children, with nothing about smoking or alcohol. Never photo-realistic. Portrait composition with the main subject in the middle and calm space near the top for a title that will be added later."
    }

    /// The 13+ house style, matching `houseStyleOlder` in other/cover-art/cover-prompts.json (the default covers), with
    /// this cover's palette in muted form.
    static func olderStyle(_ palette: ArtPalette) -> String {
        "A stylish illustration in the style of a 1970s prime-time TV title card, drawn for teens and adults: confident graphic shapes, clean ink lines, subtle screen-print grain and soft studio lighting. Use a muted, faded take on the 1970s \"\(palette.name)\" palette: \(palette.colors). These colors lead the whole picture, backgrounds and clothes included; use no other strong color. Witty and a little dry, like a magazine cover or a sitcom poster, never cute or babyish. No sparkles or cheering crowds. Characters have expressive but grown-up faces and realistic proportions. Keep it clean: casual clothes, no romance, nothing gross, nothing about smoking, alcohol or weapons. Portrait composition that fills the whole frame with the scene; keep only the top fifth simple, such as plain wall or sky, for a title added later."
    }

    static func prompt(gameName: String, output: String, cast: [CoverCastMember], photoPlayers: [Player],
                       older: Bool = false, palette: ArtPalette = nextPalette()) -> String {
        let drawnAs = older ? "illustrated" : "cartoon"
        var madeUpCount = 0
        let castLines = cast.enumerated().map { index, member -> String in
            let who: String
            if let player = member.player, let photo = photoPlayers.firstIndex(where: { $0.id == player.id }) {
                who = "drawn from reference photo \(photo + 1) (\(player.age.map { "a kid, age \($0)" } ?? "a grown-up"))"
            } else if let player = member.player {
                let look = madeUpLooks[madeUpCount % madeUpLooks.count]
                madeUpCount += 1
                who = "NO photo. A made-up \(drawnAs) \(player.age.map { "kid, age \($0)" } ?? "grown-up") \(look), "
                    + "who must look clearly different from everyone in the reference photos"
            } else {
                who = "a made-up \(drawnAs) character, exactly as the name describes"
            }
            return "\(index + 1). \(member.name), \(member.part): \(who)."
        }.joined(separator: "\n")
        let photoParagraph = photoPlayers.isEmpty ? "" : """


        Reference photos are attached, numbered in the order they are sent; each character above says which photo is theirs. Every photo is used for exactly one character: never draw the same person twice, and never give a character marked NO photo a face from any photo. Use each face only as the basis for how that character looks, and keep the likeness recognizable: face shape, hair color and style, skin tone, eye color, glasses. Draw them in exactly the same \(drawnAs) style as everything else, never pasted in, photo-edited or collaged. Ignore each photo's background, clothing and props.
        """
        return """
        \(older ? olderStyle(palette) : kidsStyle(palette))

        It shows one funny moment from the \(gameName) below, with its whole cast of \(cast.count) clearly visible. One may take center stage; the others must still be clearly seen:
        \(castLines)\(photoParagraph)

        ABSOLUTELY NO text, letters, numbers, words, signs with writing, logos or watermarks anywhere in the picture.

        The \(gameName) to illustrate:
        \(String(output.prefix(maxOutputCharacters)))
        """
    }
}
