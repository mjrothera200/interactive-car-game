import Foundation
import MLX
import MLXLMCommon
import MLXLLM
import MLXHuggingFace
// `HuggingFace` and `Tokenizers` are never referenced directly anywhere in
// this file — but `#huggingFaceLoadModelContainer` is a freestanding
// macro, so it expands INLINE into this file's own text at compile time
// (into nested expansions of `#hubDownloader`/`#huggingFaceTokenizerLoader`,
// per the "Cannot find HubClient/HuggingFace/Tokenizers in scope" errors
// a first pass at this file produced without these two imports), and that
// expanded code references `HubClient` (from `HuggingFace`) and
// tokenizer types (from `Tokenizers`) directly. Confirmed against a real
// Xcode build — MLXSwiftLM's own README example includes exactly these
// two imports alongside `MLXHuggingFace` for the same reason, which this
// file's first pass missed.
import HuggingFace
import Tokenizers

/// Loads and runs the on-device text model shared by every MLX-backed
/// service in this folder (`MLXStoryTextGenerationService`,
/// `MLXTitleGenerationService`, `MLXConclusionSuggestionService`) — see
/// `AIProviderPreference`/`AIServiceFactory` for how this provider gets
/// chosen over the OpenAI-backed ones. One model, loaded once for the
/// whole app process, not once per service or per call: loading is
/// genuinely expensive even with no network involved (see `configuration`
/// below — the weights are bundled with the app, not downloaded) — it
/// still means reading ~773MB off disk and onto the GPU. This is the same
/// real "warmup" cost `SopranoNarrationEngine` documents for its own MLX
/// model, for the same underlying reason.
///
/// Apple-Silicon-GPU-only, same MLX limitation `SopranoNarrationEngine`
/// documents at its own type level: this cannot run in the iOS Simulator
/// at all (ml-explore/mlx#2605) — every method here can only be exercised
/// on a real iPhone.
///
/// `@MainActor`, and deliberately keeping the actual `ModelContainer` and
/// `ChatSession` values entirely inside this class rather than ever
/// handing them out to callers — the same shape `SopranoNarrationEngine`
/// uses for its own non-Sendable `SpeechGenerationModel`, and for the same
/// reason (see its own header comment on `loadTask`): only plain values —
/// `respond(to:instructions:history:generateParameters:)`'s parameters and
/// `String` return — need to cross the actor boundary this way, so it
/// doesn't matter whether `ModelContainer`/`ChatSession` themselves turn
/// out to be `Sendable` or not.
///
/// !!! VERIFY ON DEVICE — this whole file was written against this exact
/// package version's own source (`MLXSwiftLM`, pinned in project.yml at
/// 3.31.3), not a real Xcode build — MLX doesn't run in the Simulator at
/// all, so there is no way to verify any of this without a real iPhone.
/// One thing an actual build already corrected: the `import HuggingFace`/
/// `import Tokenizers` lines above look unused (nothing in this file
/// names a type from either module directly) but are load-bearing —
/// `#huggingFaceLoadModelContainer` is a freestanding macro, so it expands
/// INLINE into this file's own text at compile time, and that expanded
/// code references `HubClient`/tokenizer types from those two modules
/// directly. Leaving them out fails with "Cannot find HubClient/
/// HuggingFace/Tokenizers in scope" — a file that only imports
/// `MLXHuggingFace` doesn't compile.
///
/// Specifically still unconfirmed end-to-end beyond that, in order of how
/// likely each is to need a follow-up fix:
///   - `makeConfiguration()` below — `LLMRegistry.gemma3_1B_qat_4bit`
///     resolves by default to the Hugging Face repo
///     `mlx-community/gemma-3-1b-it-qat-4bit`; any other `LLMRegistry`
///     entry (e.g. the even smaller `.qwen3_0_6b_4bit`, for a lower-end
///     device, or `.llama3_2_1B_4bit` as a same-size alternative) is a
///     one-line swap of which registry entry gets copied there if this
///     one performs poorly — just make sure
///     ../../other/mlx_model_setup.md's download URLs and the bundled
///     folder name get updated to match.
///   - The `#huggingFaceLoadModelContainer` macro's exact expansion and
///     the `ChatSession` initializer/`respond(to:)` signatures below —
///     read straight from source, not from a guessed README example (the
///     mistake `SopranoNarrationEngine`'s own header warns about making
///     once already), but still never compiled.
///   - Whether `[Chat.Message]`/`GenerateParameters` crossing into this
///     actor as plain parameters needs anything more than what's here —
///     if Xcode reports a Sendable conformance error on either, the fix
///     is likely building the history/parameters from primitives (plain
///     strings/doubles) passed in, rather than the structs themselves.
///   - `ModelConfiguration.Identifier.directory(_:)` and the claim that
///     `resolve()` skips the downloader entirely for it — read from
///     MLXSwiftLM's own source and upgrade guide, not from a build, same
///     caveat as everything else on this list.
@MainActor
final class MLXModelProvider {
    static let shared = MLXModelProvider()

    /// The bundled model's folder name — must match BOTH the `type:
    /// folder` source path in project.yml
    /// (`FamilyRoadShow/Resources/MLXModel/gemma-3-1b-it-qat-4bit`) and
    /// whatever ../../other/mlx_model_setup.md's download step names the
    /// folder it downloads into, since this is how the three are kept in
    /// sync when swapping to a different `LLMRegistry` model later.
    /// Internal rather than private — `MLXStoryTextGenerationService`
    /// reads this directly for its own `modelName` (see
    /// `StoryTextGenerationService.modelName`'s doc comment), the same
    /// single-source-of-truth reasoning `OpenAIResponsesStoryTextGenerationService
    /// .modelName` uses for its own `model` property.
    ///
    /// `nonisolated` deliberately overrides this type's own `@MainActor`:
    /// a plain `String` literal constant has no actor-isolated state to
    /// protect in the first place (it's `Sendable` and never mutates), so
    /// there's nothing unsafe about reading it from off the main actor —
    /// and `MLXStoryTextGenerationService.modelName` needs to do exactly
    /// that, since `StoryTextGenerationService` (and therefore its
    /// `modelName` requirement) isn't itself `@MainActor`-isolated.
    /// Without this, Swift 6's strict concurrency checking flags that read
    /// as a "main actor-isolated static property... referenced from a
    /// nonisolated context" error.
    nonisolated static let bundledModelFolderName = "gemma-3-1b-it-qat-4bit"

    private let configuration = MLXModelProvider.makeConfiguration()

    private var container: ModelContainer?
    /// Coalesces concurrent `loadedContainer()` calls that arrive before
    /// the first load has finished — same reasoning and shape as
    /// `SopranoNarrationEngine.loadTask`: a second caller just awaits this
    /// instead of kicking off a redundant second download/load.
    private var loadTask: Task<Void, Error>?

    private init() {}

    /// Builds this model's `ModelConfiguration` from `LLMRegistry`'s stock
    /// entry for it (which is where the tuned default-prompt/stop-token/
    /// chat-template metadata for `gemma-3-1b-it-qat-4bit` actually lives —
    /// worth keeping, not reimplementing), but overrides `id` to point at
    /// the copy of the model bundled directly into the app instead of
    /// `LLMRegistry`'s own Hugging Face Hub repo id.
    ///
    /// This is the one change that makes the whole provider genuinely
    /// network-independent, not just "network-independent after the first
    /// download": `MLXLMCommon`'s model resolution only ever consults a
    /// `Downloader` (the thing that would talk to Hugging Face) for an
    /// `.id(...)`-identified configuration — for a `.directory(...)` one
    /// like this, it reads straight from the given local folder and the
    /// `#huggingFaceLoadModelContainer` macro's `Downloader` in
    /// `loadedContainer()` below is never actually invoked. The tokenizer
    /// resolves the same way, from the same folder, since
    /// `configuration.tokenizerSource` is left nil (its documented
    /// fallback: "defaults to the model directory").
    ///
    /// `fatalError`s if the bundled folder is missing — deliberately, not
    /// a thrown error the UI could surface as "AI Server Unavailable" —
    /// because that can only happen from an incomplete build setup (the
    /// download step in ../../other/mlx_model_setup.md was skipped), never
    /// from anything an end user does. Anything other than a loud, obvious
    /// crash here risks silently falling back to a network download the
    /// whole point of this provider is to avoid.
    private static func makeConfiguration() -> ModelConfiguration {
        guard let modelDirectory = Bundle.main.url(forResource: bundledModelFolderName, withExtension: nil) else {
            fatalError("""
                The bundled on-device MLX model ("\(bundledModelFolderName)") is missing from the app bundle. \
                Run the setup steps in other/mlx_model_setup.md (at the repo root, alongside cover_art_prompts.md), \
                then `xcodegen generate`, before building with the on-device AI provider selected.
                """)
        }
        var configuration = LLMRegistry.gemma3_1B_qat_4bit
        configuration.id = .directory(modelDirectory)
        // A real on-device Gemma 3 1B run (Sept 2026) showed this model
        // doesn't reliably stop where `MLXStoryTextGenerationService
        // .storySystemPrompt(for:)`/`suggestionsSystemPrompt(for:)` ask it
        // to -- it kept going and wrote a whole second, unrequested story
        // beat. Both prompts ask the model to write a literal "<<<END>>>"
        // line immediately after finishing its one reply and stop
        // completely there; this is this SDK's matching enforcement of
        // that same boundary -- `stopStrings` halts generation outright
        // the moment the decoded text contains one of these strings,
        // rather than relying on the model choosing to comply. Unioned
        // with `effectiveStopStrings` (this registry entry's own default
        // -- `extraEOSTokens`, when `stopStrings` itself is left nil, per
        // that property's own doc comment) instead of replacing it
        // outright, so this doesn't accidentally discard whatever native
        // stop behavior `LLMRegistry.gemma3_1B_qat_4bit` already tunes for
        // this exact model.
        //
        // !!! UNVERIFIED, same as everything else in this file: whether
        // `stopStrings` truncates the matched text OUT of what's
        // ultimately returned, or leaves it in for the caller to trim, is
        // not confirmed against a real build. Either way is safe here --
        // `MLXStoryTextGenerationService.stripEndSentinel(_:)` has its own
        // defensive strip of everything from the first end-of-reply
        // sentinel onward regardless of what this SDK does with it.
        configuration.stopStrings = configuration.effectiveStopStrings.union(["<<<END>>>"])
        return configuration
    }

    /// Runs one generation: builds a fresh `ChatSession` primed with
    /// `instructions` (the system prompt) and `history` (everything said
    /// so far), then asks it to respond to `instruction`. A fresh session
    /// every call, rather than one kept warm per story, is a deliberate
    /// simplification for this first pass at the provider — it means MLX's
    /// own per-session KV-cache reuse between turns isn't exploited yet,
    /// at the cost of reprocessing the whole conversation every call. See
    /// `MLXStoryTextGenerationService`'s type-level doc comment for the
    /// full reasoning; a live, story-keyed `ChatSession` kept warm across
    /// calls would be the natural follow-up if this provider graduates
    /// past "try it and see."
    func respond(
        to instruction: String,
        instructions: String,
        history: [Chat.Message],
        generateParameters: GenerateParameters
    ) async throws -> String {
        let container = try await loadedContainer()
        let session = ChatSession(
            container,
            instructions: instructions,
            history: history,
            generateParameters: generateParameters
        )
        // `session` is discarded on every path out of this function (a
        // fresh one is built next call -- see the doc comment above), but
        // MLX's allocator caches the GPU buffers that session's forward
        // passes used rather than returning them to the system, so they
        // otherwise pile up call over call for as long as the app runs.
        // Confirmed on-device (Instruments' Allocations, real iPhone):
        // resident memory climbed by roughly 0.5-0.75GB on every one of
        // these calls, uncollected, until iOS jetsam-killed the app a few
        // fragments into a story. `defer` so this runs whether generation
        // succeeds or throws.
        defer { MLX.Memory.clearCache() }
        return try await session.respond(to: instruction)
    }

    /// Prefill: runs the model with `prefill` already written as the start of
    /// the model's OWN reply (the reply is left open), and returns only what
    /// the model writes after it. The prompt is built by hand: the chat
    /// template gives the system + user turns and the opening of the model's
    /// turn (exactly what `ChatSession` would send), then the prefill text's
    /// tokens are appended. `ChatSession` has no way to do this, since it
    /// always starts a fresh reply. Like `respond(...)` above, a fresh run
    /// every call; the MLX cache is cleared afterwards.
    func respond(
        continuing prefill: String,
        to instruction: String,
        instructions: String,
        generateParameters: GenerateParameters,
        minNewTokens: Int = 0,
        stopAfterSentences: Int? = nil,
        stopAtBlankLine: Bool = false
    ) async throws -> String {
        let container = try await loadedContainer()
        defer { MLX.Memory.clearCache() }
        let templated = try await container.prepare(input: UserInput(chat: [.system(instructions), .user(instruction)]))
        let templateTokens = templated.text.tokens.asArray(Int.self)
        let tokenizer = await container.tokenizer
        let prefillTokens = tokenizer.encode(text: prefill, addSpecialTokens: false)
        let input = LMInput(tokens: MLXArray(templateTokens + prefillTokens))
        if minNewTokens <= 0, stopAfterSentences == nil {
            let stream = try await container.generate(input: input, parameters: generateParameters)
            var output = ""
            for await generation in stream {
                if case .chunk(let text) = generation { output += text }
            }
            return output
        }
        // Same generation, but the model is not allowed to end its turn (or
        // start a new one) until `minNewTokens` tokens have been written.
        // `ModelContainer.generate` has no hook for that, so the token
        // iterator is built here with an extra logit processor that wraps the
        // normal repetition-penalty one.
        return try await container.perform(nonSendable: input) { context, input in
            var blocked = Set<Int>(context.configuration.eosTokenIds)
            if let id = context.tokenizer.eosTokenId { blocked.insert(id) }
            for name in ["<end_of_turn>", "<eos>", "<start_of_turn>"] {
                if let id = context.tokenizer.convertTokenToId(name) { blocked.insert(id) }
            }
            let processor = HoldBackEndProcessor(
                base: generateParameters.processor(),
                blockedTokens: Array(blocked),
                minTokens: minNewTokens
            )
            let iterator = try TokenIterator(
                input: input,
                model: context.model,
                processor: processor,
                sampler: generateParameters.sampler(),
                prefillStepSize: generateParameters.prefillStepSize,
                maxTokens: generateParameters.maxTokens
            )
            let (stream, task) = generateTask(
                promptTokenCount: input.text.tokens.size,
                modelConfiguration: context.configuration,
                tokenizer: context.tokenizer,
                iterator: iterator
            )
            var output = ""
            for await generation in stream {
                guard case .chunk(let text) = generation else { continue }
                output += text
                // A blank line after some text is a new paragraph: the small model uses it to start a
                // stray scenery sentence, so the reply ends there.
                if stopAtBlankLine, let blank = output.range(of: "\n\n"),
                   !output[..<blank.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    output = String(output[..<blank.lowerBound])
                    task.cancel()
                    break
                }
                // Stop writing once the requested number of sentences is
                // complete (a full stop followed by a space or line break, so
                // a closing quote is not cut off).
                if let sentences = stopAfterSentences, let end = endOfSentence(number: sentences, in: output) {
                    output = String(output[..<end])
                    task.cancel()
                    break
                }
            }
            // Let the generation task finish with the model before the
            // caller clears the MLX cache.
            await task.value
            return output
        }
    }

    private func loadedContainer() async throws -> ModelContainer {
        if let container { return container }
        if let loadTask {
            try await loadTask.value
        } else {
            let task = Task {
                // Still going through the Hugging-Face-backed macro (kept
                // for its tokenizer-loading half, and because it's the
                // only entry point `MLXHuggingFace` exposes) — but since
                // `self.configuration.id` is `.directory(...)`, not
                // `.id(...)`, its `Downloader` half is built but never
                // actually called. Nothing here reaches the network. See
                // `makeConfiguration()`'s doc comment above.
                self.container = try await #huggingFaceLoadModelContainer(configuration: self.configuration)
            }
            loadTask = task
            try await task.value
        }
        // `try await ... .value` above rethrows on failure without ever
        // reaching here, so `container` is always set by this point on
        // the success path — this guard is just how that gets said to the
        // type checker, same as `SopranoNarrationEngine.loadModelIfNeeded()`.
        guard let container else {
            throw NSError(domain: "MLXModelProvider", code: 1, userInfo: [NSLocalizedDescriptionKey: "The on-device model failed to load."])
        }
        return container
    }
}

/// The index just after the `number`th complete sentence of `text`: a full
/// stop, question mark or exclamation mark (plus any closing quotes or
/// brackets) that is followed by whitespace. Ellipses ("..." and "\u{2026}") do not end a
/// sentence. Nil while fewer than `number` sentences are complete.
private func endOfSentence(number: Int, in text: String) -> String.Index? {
    let closers: Set<Character> = ["\"", "\u{201D}", "\u{2019}", "'", ")", "]"]
    var found = 0
    var index = text.startIndex
    while index < text.endIndex {
        let character = text[index]
        if character == "." || character == "!" || character == "?" {
            let previousIsDot = index > text.startIndex && text[text.index(before: index)] == "."
            if !previousIsDot {
                var next = text.index(after: index)
                while next < text.endIndex, closers.contains(text[next]) { next = text.index(after: next) }
                if next < text.endIndex, text[next].isWhitespace {
                    found += 1
                    if found == number { return next }
                }
            }
        }
        index = text.index(after: index)
    }
    return nil
}

/// Wraps the normal logit processor (repetition penalty) and, until
/// `minTokens` tokens have been sampled, makes the end-of-turn style tokens
/// impossible so the model has to keep writing. Used only by the prefill call.
private struct HoldBackEndProcessor: LogitProcessor {
    private var base: LogitProcessor?
    private let blockedTokens: [Int]
    private let minTokens: Int
    private var generated = 0

    init(base: LogitProcessor?, blockedTokens: [Int], minTokens: Int) {
        self.base = base
        self.blockedTokens = blockedTokens
        self.minTokens = minTokens
    }

    mutating func prompt(_ prompt: MLXArray) {
        base?.prompt(prompt)
    }

    func process(logits: MLXArray) -> MLXArray {
        let adjusted = base?.process(logits: logits) ?? logits
        guard generated < minTokens, !blockedTokens.isEmpty else { return adjusted }
        let indices = MLXArray(blockedTokens.map { UInt32($0) })[.newAxis, 0...]
        let current = takeAlong(adjusted, indices, axis: -1)
        return putAlong(adjusted, indices, values: current * 0 - 1e9, axis: -1)
    }

    mutating func didSample(token: MLXArray) {
        base?.didSample(token: token)
        generated += 1
    }
}
