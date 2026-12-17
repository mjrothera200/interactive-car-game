import UIKit

/// Today's mock cover art: rather than inventing a second placeholder image
/// system, this just hands back the story theme's existing bundled
/// illustration (see `other/generate_cover_art.py`) as if it were freshly
/// generated. That keeps `.mock` mode exercising the exact same downstream
/// path `.live` mode uses — `Story.coverImageData` gets real image bytes
/// either way — without needing network access or an API key to test the
/// rest of the pipeline (the UI, the loading state, storing the result).
struct MockCoverArtGenerationService: CoverArtGenerationService {
    private enum MockCoverArtError: LocalizedError {
        case missingAsset(String)
        var errorDescription: String? {
            switch self {
            case .missingAsset(let name): return "Mock cover art asset \"\(name)\" is missing."
            }
        }
    }

    private func bundledArt(for theme: StoryTheme) throws -> Data {
        // The stock genre covers are gone (step 7b), so the mock draws a plain tinted square.
        let image = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512)).image { ctx in
            UIColor.systemTeal.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
        }
        guard let data = image.pngData() else {
            throw MockCoverArtError.missingAsset("mock cover")
        }
        return data
    }

    func generateCoverArt(context: StoryArtContext) async throws -> GeneratedCoverArt {
        GeneratedCoverArt(imageData: try bundledArt(for: context.theme))
    }

    func generateCoverArt(context: StoryArtContext, referencePhoto: Data) async throws -> GeneratedCoverArt {
        // The mock has no real way to work a reference photo into an
        // image — it just returns the same themed stand-in as the
        // no-photo variant, so the "Upload a Photo" flow is exercisable
        // end to end under `.mock` too.
        GeneratedCoverArt(imageData: try bundledArt(for: context.theme))
    }
}

/// Today's mock title suggestions: three straightforward, theme-flavored
/// options built from the story's own hero/setting rather than an actual
/// language model — good enough to exercise the "Suggest Titles" UI without
/// a network call.
struct MockTitleGenerationService: TitleGenerationService {
    func generateTitleSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult {
        let hero = context.heroName.isEmpty ? "The Wanderer" : context.heroName
        let place = context.setting.isEmpty ? "an Unnamed Place" : context.setting.capitalizedFirstLetter
        // Same defensive trim a live implementation applies — an
        // unconstrained hero/setting could otherwise push one of these
        // past the 40-character limit every title in the app is held to.
        let titles = [
            "\(hero)'s Story",
            "The \(context.theme.rawValue) of \(place)",
            "Journey to \(place)"
        ].map { $0.truncatedTitle() }
        return SuggestionsResult(suggestions: titles)
    }
}

private extension String {
    var capitalizedFirstLetter: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
