import Foundation
import UIKit

/// Live cover-art generation via OpenAI, in TWO steps:
///
/// 1. **Brief** (`writeBrief`): for a Mini Story the on-device model has already written it (`MLXCoverBriefService`,
///    passed in as `context.prewrittenBrief`) and this step is skipped. Otherwise the text model reads the story and writes (a) a short, spoiler-free teaser
///    synopsis of it and (b) a scene description for the picture. For an Open AI story this is a "side call" sent
///    exactly like a story-writing call (same instructions, reply schema, effort and verbosity —
///    `OpenAIResponsesStoryTextGenerationService.askAboutStory`), so OpenAI reads the whole story from the prompt
///    cache the story's own calls built instead of charging for it again. Any other story (Local, or an Open AI
///    story whose response id expired) sends the story text in an unchained call.
/// 2. **Picture** (`generateImage` / `editImage`): the image model is sent only `illustrationRules(for:)` plus the
///    brief's scene — no text model and no story. With a reference photo the plain Images API's `editImage`
///    (`/v1/images/edits`) is used so the image model sees the photo itself; otherwise `generateImage`.
///
/// This replaces the old single call through the Responses API's `image_generation` tool, where a text model read
/// the whole story every time with no cache hit (the tool changes the start of the prompt). The picture rules and
/// image model/size/quality are unchanged. The synopsis and scene go back to `AppState`, which saves them on the
/// story (`Story.storySynopsis`, `Story.coverScenePrompt`).
///
/// `gpt-image-2.5-sunburst` (`model` below) backs both picture calls.
struct OpenAICoverArtGenerationService: CoverArtGenerationService {
    let client: OpenAIClient
    var model = "gpt-image-2.5-sunburst"
    /// Portrait, matching every cover frame in the app (see
    /// other/cover_art_prompts.md's spec for the same ~3:4 shape).
    var size = "1024x1536"
    var quality = "high"

    /// The text model that writes the brief on the unchained path (same model as the story's own text generation).
    /// The chained path uses the story service's own model and settings, which is what lets it reuse the story's
    /// cache — do not give it different ones.
    var briefModel = "gpt-6.2-sol"
    var briefReasoningEffort = "medium"

    /// Deliberately does NOT call this a "book cover" anywhere — that
    /// framing alone (even with an explicit "no text" instruction attached)
    /// reliably gets the image model to invent and letter in its own
    /// title-looking text, synthesized from the hero/setting/story context
    /// even when no literal title string is given, since cover art in its
    /// training data is overwhelmingly typography-laden. Describing this as
    /// plain concept-art / a matte painting — never a "cover," "poster," or
    /// anything book-shaped — avoids cueing that composition in the first
    /// place, which in practice matters far more than the negative
    /// instruction alone. The negative instruction stays too, as a second
    /// layer, repeated for emphasis.
    ///
    /// The same two-layer approach also covers style: a grounded, true-to-
    /// life genre (Western, war, historical drama) otherwise reliably pulls
    /// the model toward a photo-realistic result even when "painted"
    /// appears once in the prompt — so this now leads with "hand-painted...
    /// visible painterly brushwork" up front AND repeats an explicit
    /// "never photo-realistic" negative instruction as its own CRITICAL
    /// paragraph below, the same repetition pattern already proven out for
    /// the brightness requirement.
    ///
    /// This is the illustration-specific ruleset ALONE — genre, lighting,
    /// hero/setting, and the "no text anywhere" rules — with no story text in
    /// it. `imagePrompt(for:scene:)` puts it in front of the scene the
    /// story-aware "brief" step wrote, and that is what the image model is sent.
    ///
    /// `genreDisplayName(for:)` (e.g. "Mystery", "Crime", "Young Adult /
    /// Coming-of-Age") is what actually drives the genre here, led with
    /// FIRST in the very first sentence so it dominates the composition —
    /// every case flows through automatically this way, with nothing here
    /// naming a specific genre, so a genre added later needs no change on
    /// this end.
    private func illustrationRules(for context: StoryArtContext) -> String {
        """
        A single \(genreDisplayName(for: context)) illustration, hand-painted in a concept-art / matte-painting style — visible painterly brushwork and stylized color, like a storybook or graphic-novel illustration. NOT a book cover, NOT a poster, NOT a movie poster, NOT any kind of graphic-design composition with a title, logo, or credits. Just one illustrated scene, full-bleed, portrait orientation, nothing but the scene itself.

        \(lightingGuidance(for: context.theme))

        The hero is \(context.heroName); the setting is \(context.setting).

        CRITICAL: this must be a PAINTED ILLUSTRATION, never photo-realistic. Do not render this as a photograph, a photo-realistic image, a film still, a cinematic render, or anything with photographic lighting, lens effects, film grain, or camera-like depth of field — regardless of how grounded, historical, or true-to-life the genre or setting is (a Western, a war story, a slice-of-life drama, and so on should all still read as a painted illustration, not a photo of the real thing). Every surface, texture, and edge should look painted or drawn, not photographed.

        CRITICAL: the image must contain zero text of any kind — no title, no letters, no words, no numbers, no runes, no made-up script, no signage, no book spine, no logo, no watermark, no caption, nothing anywhere in the scene that reads as typography, on any surface. Do not invent a title for this story and do not letter one into the image. If you're tempted to add any title or lettering anywhere, don't — render plain scenery there instead.

        CRITICAL, regardless of theme or mood: this image must be BRIGHT and CLEARLY LIT overall, not dark. Imagine someone viewing it on a small phone screen — if they'd need to squint or turn up their screen brightness to make out what's happening, it is too dark and must be lit brighter. The mood of a tense or eerie scene should come from what's depicted (the setting, the creatures, the composition) and not from underexposure, heavy shadow, or a predominantly black or near-black image. Avoid large areas of pure black or near-black anywhere in the frame. When in doubt, make it brighter, not darker.
        """
    }

    /// The genre name actually shown to the image model, in the prompt's
    /// very first sentence — the full top-level Open AI genre category
    /// (`StoryGenreCategory.rawValue`, e.g. "Crime", "Comedy", "Young
    /// Adult / Coming-of-Age") when this story went through the richer
    /// setup flow, so a Comedy or Crime story doesn't get illustrated as
    /// if it were Fantasy or Mystery just because those are the nearest of
    /// the 6 legacy `StoryTheme` cases (see `context.theme`'s own doc
    /// comment on `StoryArtContext`). Falls back to the plain
    /// `StoryTheme` name for a Local story, or an Open AI story that
    /// predates the richer flow. Deliberately just the TOP-LEVEL category,
    /// never the subgenre — a subgenre-level distinction ("Grimdark" vs.
    /// "Cozy Fantasy") is too fine-grained to usefully steer one
    /// illustration prompt, where the top-level category alone already
    /// gives the model a much more accurate genre to work from than the
    /// 6-bucket fallback ever could.
    private func genreDisplayName(for context: StoryArtContext) -> String {
        context.richDetails?.primaryGenre.category.rawValue ?? context.theme.rawValue
    }

    /// Left entirely to its own judgment, the model reliably over-darkens
    /// the moodier genres — Horror especially, but also Mystery and
    /// Fantasy — to the point of coming back nearly unviewable. A first,
    /// gentler pass at lighting direction here wasn't strong enough on its
    /// own, so this now pairs a specific, concrete per-theme description
    /// with the much more forceful, repeated brightness requirement above
    /// (belt-and-suspenders — image models respond better to an insistent,
    /// specific instruction repeated more than once than to a single
    /// polite mention). The moodier themes still read as moodier than
    /// something like Romance — that comes through in the description of
    /// the scene and light sources, not in how dark the overall image is
    /// allowed to get.
    ///
    /// Deliberately still keyed on the coarser 6-case `StoryTheme` —
    /// unlike `genreDisplayName(for:)` above, brightness/mood direction is
    /// a much blunter creative-direction knob than "what's actually in the
    /// scene," so reusing this already-tuned mapping (rather than writing
    /// and re-tuning bespoke lighting guidance for all 16 richer
    /// categories) is a deliberate simplification, not an oversight.
    private func lightingGuidance(for theme: StoryTheme) -> String {
        switch theme {
        case .horror:
            return "Lighting: this is a tense, eerie scene, but it must NOT be a dark, dim, or predominantly black image. Light it clearly — an overcast sky, a bright full moon, strong light from the setting itself (moonlight on fog, several lit windows, porch lights, car headlights, a glowing lake or sky) illuminating most of the frame, not just one small glowing spot surrounded by blackness. The unsettling mood should come entirely from the subject matter — a foreboding house, fog, an eerie creature, a graveyard — never from a lack of light."
        case .mystery:
            return "Lighting: atmospheric and shadowed, evoking intrigue, but genuinely well-lit overall — strong, clear light sources (a bright streetlamp, several lit windows, an overcast or dusk sky) illuminating most of the scene, not an overall dim or near-black wash. The mood comes from the setting and composition, not from darkness."
        case .fantasy:
            return "Lighting: rich and atmospheric with a sense of wonder — even in a nighttime or magical scene, keep the light sources clear and bright (a large glowing moon, magical glow, torchlight) and the whole image easy to read at a glance, never an overall dim or murky look."
        case .sciFi:
            return "Lighting: clear and vivid, whether the scene is bright or moodier — readable at a glance, not dim or murky."
        case .adventure:
            return "Lighting: bright, clear, sunlit or vividly lit — an inviting, easy-to-read scene."
        case .romance:
            return "Lighting: warm, soft, and inviting — golden-hour or gently lit, bright and easy to read."
        }
    }

    // MARK: - Step 1: the brief (synopsis + scene)

    private struct CoverBrief {
        var synopsis: String?
        var scene: String
        var tokens: Int
        var costUSD: Double
    }

    /// The ask for the brief. Chained (inside the story's conversation) it answers in the story's own JSON shape,
    /// with the two strings in "suggestions"; unchained it answers in its own two-field JSON. Both parts must carry
    /// the story's essentials (`CoverFacts`): genre, who the hero is, place and time period.
    private func briefTask(for context: StoryArtContext, chained: Bool) -> String {
        let facts = context.coverFacts
        let reply = chained
            ? "Reply in the usual JSON, but with \"story\" set to an empty string, \"chapterTitle\", \"recap\" and \"partLine\" set to empty strings, and \"suggestions\" set to exactly two strings: first A, then B."
            : "Reply in the JSON format requested: A in \"synopsis\" and B in \"scene\"."
        let timeLine = facts.timeframe.isEmpty ? "" : " Time period: \(facts.timeframe)."
        let roleClause = facts.heroRole.isEmpty ? "" : ", recognizable as \(facts.heroRole) through clothing and props"
        return """
        Do not write any story now. Instead, prepare two things about this story as it stands so far.

        The story's essentials, which must come through clearly in both: Genre: \(facts.genre). Hero: \(facts.heroFull). Setting: \(facts.place).\(timeLine)

        A. A teaser synopsis: 2 to 3 sentences, under 60 words, written so the reader could post it to introduce the story to friends. It must make clear that this is a \(facts.genre.lowercased()) story, say who the hero is (\(facts.heroFull)), and say where\(facts.timeframe.isEmpty ? "" : " and when") it is set. Set up the situation and what is at stake, and make it sound inviting. Do not give away how the story ends or reveal its twists. Plain text only: no headings, no hashtags, no quotation marks around it.

        B. A picture scene: describe ONE concrete, vivid moment from the story for an illustrator to paint as its picture. The hero (\(facts.heroName)) must be IN the picture as its clear focal point, a person in the foreground\(roleClause), with a specific look: age, clothing, expression, and what they are doing. Show the place\(facts.timeframe.isEmpty ? "" : " and the time period") and the \(facts.genre.lowercased()) mood through specific things that can be SEEN around them, plus the time of day and the main colors. 70 to 130 words of plain descriptive prose. Light the scene from its surroundings, and do not make a hand-held lantern, lamp, torch or other small prop the centerpiece of the picture: the focus is the hero in the place. Nothing in the scene may carry text of any kind: no signs, lettering, writing, titles or symbols that read as words. Do not mention a book, a cover or a poster.

        \(reply)
        """
    }

    private func briefFormat() -> OpenAIClient.ResponsesTextFormat {
        OpenAIClient.ResponsesTextFormat(
            name: "cover_brief",
            schema: OpenAIClient.ResponsesJSONSchema(
                properties: [
                    "synopsis": OpenAIClient.ResponsesJSONSchema.Property(type: "string"),
                    "scene": OpenAIClient.ResponsesJSONSchema.Property(type: "string")
                ],
                required: ["synopsis", "scene"]
            )
        )
    }

    private func writeBrief(context: StoryArtContext) async throws -> CoverBrief {
        // Already written on the device (Mini Story): no OpenAI text call at all.
        if let prewritten = context.prewrittenBrief {
            return CoverBrief(synopsis: prewritten.synopsis, scene: prewritten.scene, tokens: 0, costUSD: 0)
        }
        // Chained: sent like a story call so the story's cache is reused.
        if case .previousResponse(let responseID) = context.source, let setup = context.setup {
            do {
                let result = try await OpenAIResponsesStoryTextGenerationService(client: client)
                    .askAboutStory(setup: setup, previousResponseID: responseID, task: briefTask(for: context, chained: true))
                OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: result.usage, callSite: "coverArtBrief")
                OpenAIDiagnostics.logCacheDiagnostics(storyName: context.storyName, callSite: "coverArtBrief", diagnostics: result.promptCacheDiagnostics)
                let parts = OpenAIResponsesStoryTextGenerationService.suggestionsFromJSONReply(result.text) ?? []
                return try makeBrief(
                    synopsis: parts.count >= 2 ? parts[0] : nil,
                    scene: parts.count >= 2 ? parts[1] : parts.first,
                    result: result
                )
            } catch let error as OpenAIClient.ClientError where Self.looksLikeInvalidPreviousResponse(error) {
                print("\(OpenAIDiagnostics.logTag) coverArtBrief: previous_response_id was rejected as invalid/expired — writing the brief from the story text instead. (\(error.diagnosticMessage))")
            }
        }
        // Unchained: the story text travels in the request.
        let storyText: String
        switch context.source {
        case .fullSynopsis(let text): storyText = text
        case .previousResponse: storyText = context.fullText ?? ""
        }
        guard !storyText.isEmpty else {
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "Cover art: there is no story text to write the cover brief from.")
        }
        let result = try await client.responsesCompletion(
            input: .text(briefTask(for: context, chained: false) + "\n\nThe story so far:\n" + storyText),
            instructions: "You prepare a short teaser synopsis and a picture scene description for an interactive fiction story, following the reply format asked for exactly.",
            previousResponseID: nil,
            model: briefModel,
            jsonSchema: briefFormat(),
            reasoningEffort: briefReasoningEffort,
            metadata: requestMetadata(for: context)
        )
        OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: result.usage, callSite: "coverArtBrief")
        struct Reply: Decodable { var synopsis: String; var scene: String }
        let reply = result.text.data(using: .utf8).flatMap { try? JSONDecoder().decode(Reply.self, from: $0) }
        return try makeBrief(synopsis: reply?.synopsis, scene: reply?.scene, result: result)
    }

    private func makeBrief(synopsis: String?, scene: String?, result: OpenAIClient.ResponsesResult) throws -> CoverBrief {
        let cleanScene = scene?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !cleanScene.isEmpty else {
            print("\(OpenAIDiagnostics.logTag) coverArtBrief: reply had no usable scene. Raw reply: \(result.text)")
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "OpenAI returned no cover scene.")
        }
        let cleanSynopsis = synopsis?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cost = result.usage.map {
            TokenCostEstimator.estimatedTextCostUSD(
                inputTokens: $0.input_tokens ?? 0,
                cachedTokens: $0.input_tokens_details?.cached_tokens ?? 0,
                cacheWriteTokens: $0.input_tokens_details?.cache_write_tokens ?? 0,
                outputTokens: $0.output_tokens ?? 0
            )
        } ?? 0
        return CoverBrief(
            synopsis: (cleanSynopsis?.isEmpty ?? true) ? nil : cleanSynopsis,
            scene: cleanScene,
            tokens: result.totalTokens,
            costUSD: cost
        )
    }

    /// Same check the other Responses services use for a rejected/expired `previous_response_id`.
    private static func looksLikeInvalidPreviousResponse(_ error: OpenAIClient.ClientError) -> Bool {
        if error.code == "previous_response_not_found" { return true }
        return error.diagnosticMessage.lowercased().contains("previous response")
    }

    /// Sent as `metadata` on the unchained brief call — same three fields as
    /// `OpenAIResponsesStoryTextGenerationService.requestMetadata(for:)`. (The chained brief call and the plain
    /// Images API calls carry their own or none.)
    private func requestMetadata(for context: StoryArtContext) -> [String: String] {
        var metadata = [
            "device_id": DeviceIdentity.identifier,
            "app_version": AppEnvironmentInfo.appVersion
        ]
        if let storyType = context.storyType {
            metadata["story_type"] = storyType.rawValue
        }
        return metadata
    }

    // MARK: - Step 2: the picture

    /// The standing picture rules, then who and when (the story's essentials, stated again so the picture carries
    /// them whatever the scene says), then the scene the brief wrote.
    private func imagePrompt(for context: StoryArtContext, scene: String) -> String {
        let facts = context.coverFacts
        let roleClause = facts.heroRole.isEmpty ? "" : ", recognizable as \(facts.heroRole) through clothing and props"
        let timeClause = facts.timeframe.isEmpty ? "" : " and time"
        return illustrationRules(for: context) + """


        Who and where: the hero, \(facts.heroFull), must appear in the picture as its clear focal point, a person in the foreground and not just scenery\(roleClause), placed naturally in the scene below. The picture must read unmistakably as a \(facts.genre.lowercased()) story set in \(facts.placeAndTime): the architecture, clothing, vehicles and objects must fit that place\(timeClause).

        The scene to paint, grounded in this story:
        \(scene)
        """
    }

    private static func referencePhotoParagraph(heroName: String, genre: String) -> String {
        """


        A reference photo of the hero is attached. Use the face in it as the visual basis for how the hero, \(heroName), looks in this scene, and keep that likeness recognizable: the face shape, hair color and style, skin tone, eye color, and any glasses or facial hair. Paint it in the same illustration style as the rest of the image, not pasted in, photo-edited, or collaged. Everything above still applies in full and unchanged: the \(genre) genre, the setting, the scene, and especially the zero-text requirement. Do not include the photo's own background, clothing or props. The photo only changes how the hero's face looks — nothing else about the scene, its theme, or its specificity.
        """
    }

    func generateCoverArt(context: StoryArtContext) async throws -> GeneratedCoverArt {
        let briefStartedAt = Date()
        CoverArtLog.log("brief_start", "writing the cover brief; source=\(context.prewrittenBrief != nil ? "already written on the device" : "OpenAI text call")")
        var brief: CoverBrief
        do { brief = try await writeBrief(context: context) } catch {
            CoverArtLog.log("brief_failed", essential: true, "after \(String(format: "%.1f", Date().timeIntervalSince(briefStartedAt))) s; \(CoverArtLog.errorText(error))")
            throw error
        }
        CoverArtLog.log("brief_done", "after \(String(format: "%.1f", Date().timeIntervalSince(briefStartedAt))) s; brief tokens=\(brief.tokens)")
        // Whatever wrote the brief, make sure it carries the story's essentials (see `CoverFacts`).
        let facts = context.coverFacts
        brief.scene = facts.completing(scene: brief.scene)
        brief.synopsis = brief.synopsis.map { facts.completing(synopsis: $0) }
        let image = try await client.generateImage(prompt: imagePrompt(for: context, scene: brief.scene), model: model, size: size, quality: quality)
        OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: image.usage, isImageGeneration: true, callSite: "coverArt")
        return GeneratedCoverArt(
            imageData: image.imageData,
            tokensUsed: brief.tokens + image.tokensUsed,
            costUSD: brief.costUSD + TokenCostEstimator.estimatedImageGenerationCostUSD(usage: image.usage, imageToolUsage: nil),
            synopsis: brief.synopsis,
            scenePrompt: brief.scene
        )
    }

    /// Same two steps as above; the picture step uses `editImage` with the reader's photo, which travels fresh on
    /// this one call. Used for a story whose hero is Myself (the reader's selfie, see `AppState.generateCoverArtPreview`).
    func generateCoverArt(context: StoryArtContext, referencePhoto: Data) async throws -> GeneratedCoverArt {
        let briefStartedAt = Date()
        CoverArtLog.log("brief_start", "writing the cover brief; source=\(context.prewrittenBrief != nil ? "already written on the device" : "OpenAI text call")")
        var brief: CoverBrief
        do { brief = try await writeBrief(context: context) } catch {
            CoverArtLog.log("brief_failed", essential: true, "after \(String(format: "%.1f", Date().timeIntervalSince(briefStartedAt))) s; \(CoverArtLog.errorText(error))")
            throw error
        }
        CoverArtLog.log("brief_done", "after \(String(format: "%.1f", Date().timeIntervalSince(briefStartedAt))) s; brief tokens=\(brief.tokens)")
        // Whatever wrote the brief, make sure it carries the story's essentials (see `CoverFacts`).
        let facts = context.coverFacts
        brief.scene = facts.completing(scene: brief.scene)
        brief.synopsis = brief.synopsis.map { facts.completing(synopsis: $0) }
        let prompt = imagePrompt(for: context, scene: brief.scene)
            + Self.referencePhotoParagraph(heroName: context.heroName, genre: genreDisplayName(for: context))
        // The photo is shrunk and sent as a JPEG: a selfie PNG is 1 to 2.5 MB, the same face as a JPEG is a small fraction of
        // that, and the request is a multipart upload that has to survive a moving phone on cellular data.
        let upload = ReferencePhotoCompressor.forUpload(referencePhoto)
        CoverArtLog.log("reference_photo_prepared", essential: true, "photo for the request: \(CoverArtLog.describePicture(referencePhoto)) -> sent as \(upload.mimeType): \(CoverArtLog.describePicture(upload.data))")
        let image = try await client.editImage(prompt: prompt, model: model, size: size, quality: quality,
                                               referenceImage: upload.data, mimeType: upload.mimeType, fileName: upload.fileName)
        OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: image.usage, isImageGeneration: true, callSite: "coverArt (photo edit)")
        return GeneratedCoverArt(
            imageData: image.imageData,
            tokensUsed: brief.tokens + image.tokensUsed,
            costUSD: brief.costUSD + TokenCostEstimator.estimatedImageGenerationCostUSD(usage: image.usage, imageToolUsage: nil),
            synopsis: brief.synopsis,
            scenePrompt: brief.scene
        )
    }
}



/// Prepares the reader's photo (their selfie, or a photo they picked) for the cover request: redrawn no larger than
/// `maxDimension` on the longest side, on white (a JPEG has no transparency), and saved as a JPEG. The selfie stays on the
/// phone as the PNG `UserProfile` saved; only the copy that is uploaded is shrunk. If the photo cannot be read, or the JPEG
/// would not be smaller, the original goes as it is, so this can only make the upload smaller, never fail it.
enum ReferencePhotoCompressor {
    /// The longest side, in pixels. The cover is painted from the face and the look of the photo; more pixels than this
    /// only make the upload slower.
    static let maxDimension: CGFloat = 1024
    /// JPEG quality, 0 to 1. At 0.82 faces keep their detail and a photo is typically a fifth or less of its PNG size.
    static let jpegQuality: CGFloat = 0.82

    struct Prepared {
        let data: Data
        let mimeType: String
        let fileName: String
    }

    static func forUpload(_ original: Data) -> Prepared {
        let asIs = Prepared(data: original, mimeType: "image/png", fileName: "reference.png")
        guard let image = UIImage(data: original), image.size.width > 0, image.size.height > 0 else { return asIs }
        let scale = min(1, maxDimension / max(image.size.width, image.size.height))
        let target = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let redrawn = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let jpeg = redrawn.jpegData(compressionQuality: jpegQuality), !jpeg.isEmpty, jpeg.count < original.count else { return asIs }
        return Prepared(data: jpeg, mimeType: "image/jpeg", fileName: "reference.jpg")
    }
}
