import MediaPlayer
import SwiftUI
import UIKit

/// Builds the cover image shown on the lock screen / Control Center / CarPlay
/// Now Playing card, following the same precedence the app's own
/// `CoverArtView` uses: the story's custom (AI-generated or uploaded) cover
/// if it has one, otherwise its theme's default illustration from
/// Assets.xcassets, otherwise the procedural gradient scene (rendered to an
/// image, since the system can't draw a SwiftUI view).
///
/// The result is cached per story + cover, since Now Playing info is
/// republished on every play/pause/fragment change and rendering or
/// decoding a cover each time would be wasted work.
@MainActor
enum NowPlayingArtwork {
    private static var cached: (key: String, artwork: MPMediaItemArtwork)?

    /// Side length (points, at scale 1) of the rendered procedural fallback.
    private static let fallbackSize: CGFloat = 600

    static func artwork(for story: RoadGame) -> MPMediaItemArtwork? {
        let key = [
            story.id.uuidString,
            story.coverImageName ?? "",
            String(story.coverImageData?.count ?? 0),
            story.coverPalette.rawValue,
        ].joined(separator: "|")
        if let cached, cached.key == key {
            if AppConfig.logCoverArt, story.coverImageData != nil, lastTracedKey != key {
                lastTracedKey = key
                CoverArtLog.log("now_playing_artwork", story: story.id, type: story.storyType, "reusing the cached Now Playing picture; story cover \(CoverArtLog.describePicture(story.coverImageData))")
            }
            return cached.artwork
        }

        guard let image = image(for: story, surface: "now-playing") else {
            CoverArtLog.log("now_playing_artwork_missing", story: story.id, type: story.storyType, essential: true, "no image could be made for the Now Playing card")
            return nil
        }
        let artwork = makeArtwork(from: image)
        cached = (key, artwork)
        lastTracedKey = key
        CoverArtLog.log("now_playing_artwork", story: story.id, type: story.storyType,
                        "built a new Now Playing picture (car screen, lock screen, Control Center); \(Int(image.size.width))x\(Int(image.size.height)) pt; story cover \(CoverArtLog.describePicture(story.coverImageData))")
        return artwork
    }

    /// For the cover-art trace: the last Now Playing picture key that was logged, so an unchanged cover is logged once.
    private static var lastTracedKey = ""

    /// The stock cover shown while a new story is still being made (there is no story, so no cover, yet). `coverName` is
    /// the asset of the story's theme when it is known, else the Fantasy cover.
    static func placeholder(coverName: String?) -> MPMediaItemArtwork? {
        let name = coverName ?? StoryTheme.fantasy.coverArtAssetName
        let key = "placeholder|\(name)"
        if let cached, cached.key == key { return cached.artwork }
        guard let image = UIImage(named: name) else { return nil }
        let artwork = makeArtwork(from: image)
        cached = (key, artwork)
        return artwork
    }

    static func image(for story: RoadGame, surface: String = "unknown") -> UIImage? {
        if let data = story.coverImageData {
            if let image = UIImage(data: data) { return image }
            CoverArtLog.log("cover_decode_failed_for_display", story: story.id, type: story.storyType, essential: true,
                            "UIImage could not read the saved cover for \(surface); falling back to the stock cover; \(CoverArtLog.describePicture(data))")
        }
        if let name = story.coverImageName, let image = UIImage(named: name) {
            return image
        }
        let renderer = ImageRenderer(
            content: CoverArtView(palette: story.coverPalette, title: story.title, cornerRadius: 0)
                .frame(width: fallbackSize, height: fallbackSize)
        )
        renderer.scale = 1
        return renderer.uiImage
    }

    /// `nonisolated` on purpose: MediaPlayer calls the request handler on an
    /// arbitrary queue, and a closure created inside a main-actor context
    /// inherits main-actor isolation, which traps at runtime when called
    /// off the main thread.
    nonisolated private static func makeArtwork(from image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
