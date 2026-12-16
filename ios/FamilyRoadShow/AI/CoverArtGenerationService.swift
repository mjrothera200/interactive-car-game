import Foundation

/// The result of a cover-art generation call: the finished image's raw
/// bytes (PNG or JPEG) — `AppState` stores this on the story
/// (`Story.coverImageData`) for `CoverArtView` to render — plus this call's
/// own token usage. Defaulted to 0 so Mock/MLX (which have no real usage to
/// report) need no change at all; `AppState` adds `tokensUsed` into
/// `Story.totalImageTokensUsed` after every call. Tracked and priced
/// separately from `GeneratedFragment`/`SuggestionsResult`'s text tokens —
/// see `TokenCostEstimator.imageBlendedPricePerMillionTokensUSD` — since
/// the image model's per-token rate is nothing like a text model's.
struct GeneratedCoverArt {
    var imageData: Data
    var tokensUsed: Int = 0
    /// Estimated cost of this request (text model plus image model) at
    /// standard rates; nil when unknown (mock art).
    var costUSD: Double? = nil
    /// A short, spoiler-free teaser of the story so far, written during cover-art generation (OpenAI stories).
    /// `AppState` saves it on the story (`Story.storySynopsis`). Nil for mock art.
    var synopsis: String? = nil
    /// The scene description the picture was painted from (`Story.coverScenePrompt`). Nil for mock art.
    var scenePrompt: String? = nil
}

/// The cover-art generation use case, as two interfaces: one that generates
/// purely from the story's own context (theme, premise, and what's actually
/// happened so far), and one that additionally takes a reader-uploaded
/// photo to help customize the result.
protocol CoverArtGenerationService {
    /// Generates a cover purely from the story's context — theme, title,
    /// hero, setting, and the story so far.
    func generateCoverArt(context: StoryArtContext) async throws -> GeneratedCoverArt

    /// Generates a cover the same way, but using `referencePhoto` (raw
    /// image bytes the reader uploaded) to help customize it — a likeness,
    /// a color palette, a setting — worked into the generated illustration
    /// rather than used as-is.
    func generateCoverArt(context: StoryArtContext, referencePhoto: Data) async throws -> GeneratedCoverArt
}
