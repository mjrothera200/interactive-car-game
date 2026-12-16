import UIKit

/// Today's mock text generation: the same canned, prompt-echoing text this
/// app always generated, relocated here (and adapted to the new
/// session-based, conversational interface) so nothing about how `AppState`
/// calls it needs to change once a live implementation exists — it always
/// did, and `OpenAIStoryTextGenerationService` is that live implementation
/// now. Still records every turn into `session`, same as a real
/// implementation would, so a story continued under `.mock` and later under
/// `.live` (or vice versa) doesn't lose its own history.
struct MockStoryTextGenerationService: StoryTextGenerationService {
    var modelName: String { "Mock" }

    /// Three canned-but-themed "what happens next" ideas, flavored with the
    /// story's own hero/setting so the mock at least gestures at being
    /// story-relevant rather than returning the exact same three strings
    /// for every story — a real implementation (`OpenAIStoryTextGenerationService`)
    /// asks the model for these instead.
    private func mockSuggestions(session: StoryGenerationSession) -> [String] {
        let hero = session.setup.heroName.isEmpty ? "the hero" : session.setup.heroName
        let place = session.setup.setting.isEmpty ? "the unfamiliar place" : session.setup.setting
        return [
            "A stranger approaches \(hero) with a warning",
            "The weather turns suddenly over \(place)",
            "An old clue resurfaces, changing everything"
        ]
    }

    func generateOpening(session: StoryGenerationSession) async throws -> GeneratedFragment {
        let hero = session.setup.heroName.isEmpty ? "a wanderer" : session.setup.heroName
        let place = session.setup.setting.isEmpty ? "a place not yet named" : session.setup.setting
        let text = "And so it began, in \(place), with \(hero) taking the first step of a story no one had told yet."
        session.record(.assistant, text)
        return GeneratedFragment(text: text, suggestions: mockSuggestions(session: session), chapterTitle: Chapter.randomOpeningTitleFallback())
    }

    func generateContinuation(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        let text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = text.isEmpty
            ? "The path ahead bent somewhere new, and the story followed it without hesitation."
            : "Taking the cue — \(text) — the story turned in that very direction, and nothing was quite the same after."
        session.record(.user, text.isEmpty ? "(continue, no specific idea given)" : text)
        session.record(.assistant, result)
        return GeneratedFragment(text: result, suggestions: mockSuggestions(session: session))
    }

    func generateChangedFragment(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        let text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = text.isEmpty
            ? "This part of the story reshaped itself, taking on a new and unexpected turn."
            : "Rewritten with your idea — \(text) — this part of the story now reads differently than before."
        session.record(.user, text.isEmpty ? "(change, no specific idea given)" : text)
        session.record(.assistant, result)
        return GeneratedFragment(text: result, suggestions: mockSuggestions(session: session))
    }

    func generateNewChapterOpening(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        let text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = text.isEmpty
            ? "The new chapter opened onto something entirely different, and it was clear nothing here would go quite as expected."
            : "Taking the cue — \(text) — the new chapter opened in that very direction, and it was clear nothing here would go quite as expected."
        session.record(.user, text.isEmpty ? "(new chapter, no specific idea given)" : text)
        session.record(.assistant, result)
        return GeneratedFragment(text: result, suggestions: mockSuggestions(session: session), chapterTitle: Chapter.randomOpeningTitleFallback())
    }

    func generateEnding(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        let text = idea.trimmingCharacters(in: .whitespacesAndNewlines)
        let result = text.isEmpty
            ? "And so, at last, the story came to its close — every thread drawn together, nothing left unresolved."
            : "Bringing it all to a close — \(text) — the story reached its ending at last, every thread drawn together."
        session.record(.user, text.isEmpty ? "(end the story, no specific idea given)" : text)
        session.record(.assistant, result)
        // No "what happens next" once the story's over — see the protocol's
        // own doc comment on why this is empty rather than `mockSuggestions`.
        return GeneratedFragment(text: result, suggestions: [])
    }

    func suggestAdjustments(session: StoryGenerationSession) async throws -> AdjustmentsResult? {
        try await Task.sleep(nanoseconds: 600_000_000)
        return AdjustmentsResult(options: [
            "Change the stranger's name to Matt.",
            "Make the weather a heavy snowstorm instead of a warm afternoon.",
            "Make the mood funnier and lighter."
        ])
    }
}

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

/// Today's mock conclusion suggestions: three straightforward, theme-flavored
/// endings built from the story's own hero/setting rather than an actual
/// language model — good enough to exercise the "End the Story" UI without a
/// network call, the same reasoning `MockTitleGenerationService` uses above.
struct MockConclusionSuggestionService: ConclusionSuggestionService {
    func generateConclusionSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult {
        let hero = context.heroName.isEmpty ? "the hero" : context.heroName
        let place = context.setting.isEmpty ? "the unfamiliar place" : context.setting
        return SuggestionsResult(suggestions: [
            "\(hero) finally returns home, changed by the journey",
            "\(hero) makes a great sacrifice to set things right in \(place)",
            "An old mystery resolves, revealing what \(hero) was really searching for"
        ])
    }
}

private extension String {
    var capitalizedFirstLetter: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
