import Foundation

/// Thin HTTP wrapper around the specific OpenAI REST endpoints this app
/// uses (the Responses API for text, images/generations and images/edits
/// for cover art). Kept deliberately small and un-clever: build a request,
/// send it, decode JSON or surface a readable error. The
/// `OpenAIResponses*GenerationService` types (plus `OpenAICoverArtGenerationService`)
/// are the ones with actual prompt/message logic — this file only knows
/// about HTTP and JSON, not about story generation.
///
/// Used to also wrap `/v1/chat/completions` (the "Chat Completions"
/// provider, `AIProviderKind.openAIChatCompletions`) — removed along with
/// that whole provider once the Responses API proved out, since keeping two
/// working OpenAI providers around stopped earning its complexity. If a
/// second OpenAI-backed provider is ever needed again, `git log` on this
/// file has the old `chatCompletion(...)`/`ChatCompletionRequest`/
/// `ChatMessage`/`ResponseFormat` implementation to start from.
final class OpenAIClient {
    /// Every error this client throws collapses into one of exactly two
    /// reader-facing messages — never the raw OpenAI error text, an HTTP
    /// status code, or a system framework's own error description. The
    /// specifics (what actually went wrong, down to the raw response body
    /// and status code) always go to the Xcode console instead, tagged
    /// `OpenAIDiagnostics.logTag` — see `send(_:)`, which is the one place
    /// that both logs the detail and decides which of these two categories
    /// applies.
    struct ClientError: LocalizedError {
        enum Category {
            /// The request never reached OpenAI at all — no connectivity,
            /// a timeout, DNS failure, and so on. Reader sees: "Check your
            /// Network. This application needs a network to communicate to
            /// the AI Server."
            case network
            /// OpenAI was reached, but something about the exchange itself
            /// failed — a non-2xx status, a reply that didn't parse, an
            /// empty result. Reader sees: "AI Server Unavailable. Try Again
            /// Later."
            case server
            /// The reader has not allowed (or has turned off) sending their writing to OpenAI — see
            /// `CloudAIConsent`. Nothing was sent.
            case consent
        }

        let category: Category
        /// The full technical detail — already printed to the console by
        /// whoever constructed this error; kept here too so a caller that
        /// wants to log it again (or inspect it in a debugger) doesn't
        /// have to go find the original print statement.
        let diagnosticMessage: String
        /// OpenAI's own machine-readable error code (e.g. "invalid_api_key",
        /// "previous_response_not_found"), when this failure came from a
        /// decoded OpenAI error envelope — nil for connectivity failures,
        /// unparseable responses, or anything else with no such envelope.
        /// Exists so a caller that needs to react to one *specific* failure
        /// — see `OpenAIResponsesStoryTextGenerationService`'s
        /// `previous_response_id` fallback — can branch on this rather than
        /// fuzzy-matching `diagnosticMessage`'s human-readable text.
        var code: String? = nil

        var errorDescription: String? {
            switch category {
            case .network:
                return "Check your Network. This application needs a network to communicate to the AI Server."
            case .server:
                return "AI Server Unavailable. Try Again Later."
            case .consent:
                return "Short Stories, Long Stories, titles and cover art need your permission to share what you write with OpenAI. You can allow it in Settings, under Privacy & Data."
            }
        }
    }

    private let apiKey: String
    /// Sent as `safety_identifier` on every Responses API request (both
    /// `responsesCompletion` and `responsesImageGeneration`) — OpenAI's
    /// mechanism for attributing a pattern of requests to one real
    /// end-user/device for abuse and safety monitoring, without this app
    /// handing over anything else about who that is. Defaults to
    /// `DeviceIdentity.identifier` (a stable per-device id, persisted on
    /// first read — see that type) rather than requiring every call site
    /// to pass one; Matt's own plan is to switch this to the reader's
    /// email address once the app actually collects one, at which point
    /// only the default here (or the value passed at this one call site
    /// in `AIServiceFactory.make()`) needs to change.
    private let safetyIdentifier: String
    /// Sent as the `OpenAI-Organization` header on every request (see
    /// `authorizedRequest(path:)`) — defaults to
    /// `OpenAIOrganizationID.value`, Matt's org id, rather than requiring
    /// every call site to pass one.
    private let organizationID: String?
    /// Sent as the `OpenAI-Project` header on every request (see
    /// `authorizedRequest(path:)`) — defaults to `OpenAIProjectID.value`,
    /// Matt's project id, rather than requiring every call site to pass
    /// one.
    private let projectID: String?
    /// Sent as `max_output_tokens` on every Responses API request (both
    /// `responsesCompletion` and `responsesImageGeneration`) — see
    /// `AppConfig.maxOutputTokensPerOpenAICall`'s doc comment for the real
    /// test data behind this default and why it's there.
    private let maxOutputTokens: Int?
    /// Sent as `service_tier` on every Responses API request (both
    /// `responsesCompletion` and `responsesImageGeneration`) — `"auto"`
    /// lets OpenAI route each call to whichever tier (their own
    /// Priority/Standard/Flex processing) fits current load rather than
    /// pinning every request to one fixed tier, which is also OpenAI's own
    /// documented default if this were left unset. Sent explicitly for
    /// the same reason every other "documented default, but say so
    /// anyway" field here is (`reasoningEffort`, `verbosity`): so the
    /// choice is visible in the request rather than resting on whatever
    /// OpenAI's default happens to be.
    private let serviceTier: String?
    private let session: URLSession
    private let baseURL = URL(string: "https://api.openai.com/v1")!
    private let decoder = JSONDecoder()
    /// `.sortedKeys` output formatting is not just tidiness — it's what
    /// makes this client's JSON request bodies byte-for-byte reproducible
    /// across separate app launches. Several request-body fields (notably
    /// `ResponsesJSONSchema.properties`, a `[String: Property]`
    /// dictionary — see its own doc comment) are backed by a Swift
    /// `Dictionary`, whose default JSON key order is NOT stable:
    /// `Dictionary` hashing uses a random seed chosen once per process
    /// launch (to resist hash-flooding), so the same keys can serialize
    /// in a different order the next time the app launches even though
    /// nothing about the schema itself changed. OpenAI's prompt-caching
    /// prefix match requires the *entire rendered request* to match
    /// byte-for-byte — `text_format_changed` is a documented cache-miss
    /// reason (see `PromptCacheDiagnostics`) precisely because the
    /// format/schema object is part of that comparison — so an unstable
    /// key order here would silently break caching on every app
    /// relaunch, exactly the kind of per-call variation that's easy to
    /// miss because the JSON still *looks* identical to a human reading
    /// two log lines side by side. `.sortedKeys` makes the order
    /// deterministic (alphabetical) regardless of hash seed, for this
    /// field and any other dictionary-backed field a future request body
    /// adds.
    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return encoder
    }()

    /// Every request this client sends waits at most this long before
    /// `URLSession` gives up and throws a timeout error (which `send(_:)`
    /// then surfaces as a `.network`-category `ClientError` — "Check your
    /// Network..."). `URLRequest`'s own built-in default here is 60
    /// seconds — fine for a text completion, but genuinely too tight for
    /// image generation: `gpt-image-2.5-sunburst` at `quality: "high"`
    /// (`OpenAICoverArtGenerationService`), and especially the
    /// Responses-API chained cover-art path (a reasoning model
    /// orchestrating the image tool on top of that), can legitimately run
    /// past 60 seconds under normal conditions, not just when something's
    /// actually wrong — which is exactly what was showing up as sporadic
    /// "network timeout" reports for cover art specifically, not story
    /// text. Doubled to 120 seconds, applied uniformly to every request
    /// through `authorizedRequest(path:)` below rather than only the
    /// image endpoints, since a longer timeout costs nothing for the
    /// faster text calls and keeps this one number the single place to
    /// tune if it ever needs adjusting again. Raised again to 150
    /// seconds after a cover-art request timed out at 120 while its
    /// retry finished in about 51: image generation time varies a lot.
    private let requestTimeoutInterval: TimeInterval = 150

    init(
        apiKey: String,
        safetyIdentifier: String = DeviceIdentity.identifier,
        organizationID: String? = OpenAIOrganizationID.value,
        projectID: String? = OpenAIProjectID.value,
        maxOutputTokens: Int? = AppConfig.maxOutputTokensPerOpenAICall,
        serviceTier: String? = "auto",
        session: URLSession = .shared
    ) {
        self.apiKey = apiKey
        self.safetyIdentifier = safetyIdentifier
        self.organizationID = organizationID
        self.projectID = projectID
        self.maxOutputTokens = maxOutputTokens
        self.serviceTier = serviceTier
        self.session = session
    }

    // MARK: - Wire types

    private struct ImageGenerationRequest: Encodable {
        var model: String
        var prompt: String
        var size: String
        var n: Int
        /// "low" / "medium" / "high"; nil omits it (the model's own default).
        var quality: String?
        /// The same stable, hashed per-device code sent on every Responses API call (see `safetyIdentifier`), so
        /// OpenAI's abuse monitoring can tie image requests to one device. The Images API documents this field on both
        /// the generate and the edit endpoints.
        var safety_identifier: String?
    }

    private struct ImageResponse: Decodable {
        struct ImageEntry: Decodable { let b64_json: String? }
        /// This image model's usage object is shaped differently from the text
        /// endpoints' — `input_tokens`/`output_tokens` cover a mix of text
        /// (the prompt) and image tokens (the generated picture, and for
        /// `editImage`, the reference photo too) — but it reports the same
        /// `total_tokens` field name, which is all this app reads. Optional
        /// for the same reason as the text endpoints' `usage`: a missing
        /// figure shouldn't fail the whole image call.
        let data: [ImageEntry]
        var usage: TokenUsageDetail?
    }

    /// The result of `generateImage`/`editImage` this app actually cares
    /// about: the decoded image bytes, plus this call's `total_tokens` from
    /// the image model's own usage accounting. Priced completely separately
    /// from text tokens — see `TokenCostEstimator.imageBlendedPricePerMillionTokensUSD`
    /// — since the image model's per-token rate is roughly two orders of
    /// magnitude higher than a text model's.
    struct GeneratedCoverArtData {
        var imageData: Data
        var tokensUsed: Int
        var usage: TokenUsageDetail?
    }

    /// OpenAI's standard error body — `type`/`code`/`param` are all
    /// optional since not every error includes all of them, but `code` in
    /// particular (a short machine-readable slug like `rate_limit_exceeded`
    /// or `invalid_api_key`) is worth logging alongside the human-readable
    /// `message`, since it's the most direct way to tell which of several
    /// causes behind one HTTP status actually applied (see
    /// `OpenAIDiagnostics.statusExplanation(_:)`).
    private struct ErrorEnvelope: Decodable {
        struct ErrorBody: Decodable {
            let message: String
            let type: String?
            let code: String?
            let param: String?
        }
        let error: ErrorBody
    }

    // MARK: - Responses API wire types (story text + title/conclusion suggestions)
    //
    // OpenAI's `/v1/responses` endpoint — see
    // `OpenAIResponsesStoryTextGenerationService`,
    // `OpenAIResponsesTitleGenerationService`, and
    // `OpenAIResponsesConclusionSuggestionService`, the only OpenAI-backed
    // providers left in this app (the earlier Chat Completions family —
    // `/v1/chat/completions`, `messages`/`response_format` — was removed
    // once this one proved out; see this file's own header comment).

    /// One item of manually-replayed conversation history for `input` when
    /// there's no `previous_response_id` to chain from yet.
    struct ResponsesInputItem: Encodable {
        var role: String
        var content: String
    }

    /// One part of a mixed text+image `input` message — see
    /// `ResponsesInput.multipart`. `type` is `"input_text"` (with `text`
    /// set) or `"input_image"` (with `image_url` set to a data URL,
    /// `"data:image/png;base64,..."`, for a reference photo the reader
    /// uploaded rather than one hosted anywhere).
    struct ResponsesInputContentPart: Encodable {
        var type: String
        var text: String?
        var image_url: String?
    }

    /// One multipart (text + image) message for `ResponsesInput.multipart`.
    struct ResponsesMultipartInputItem: Encodable {
        var role: String
        var content: [ResponsesInputContentPart]
    }

    /// `/v1/responses` accepts `input` as a plain string, an array of
    /// role-tagged plain-text items, OR an array of role-tagged
    /// MIXED-content items (text alongside an image) — `.text` for a single
    /// new plain-text instruction chained onto `previous_response_id`,
    /// `.items` for replaying a whole plain-text conversation from scratch
    /// when there's no id to chain from (or it turned out to be invalid),
    /// and `.multipart` for a message that also attaches an image — used by
    /// `OpenAICoverArtGenerationService` for a reference-photo cover art
    /// request, where the photo has to be attached fresh on this call
    /// regardless of `previous_response_id` (nothing about a reference
    /// photo carries forward through server-side chaining the way earlier
    /// story text does). See `OpenAIResponsesStoryTextGenerationService`
    /// for which of the first two paths each of ITS calls takes.
    enum ResponsesInput: Encodable {
        case text(String)
        case items([ResponsesInputItem])
        case multipart([ResponsesMultipartInputItem])

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .text(let text):
                try container.encode(text)
            case .items(let items):
                try container.encode(items)
            case .multipart(let items):
                try container.encode(items)
            }
        }
    }

    /// A Structured Outputs JSON schema for `text.format` — the Responses
    /// API's replacement for Chat Completions' `response_format`. Every
    /// caller here wants the same flat shape (named string / string-array
    /// fields), so this is a small hand-fitted schema builder rather than a
    /// general-purpose one. Paired with `strict: true` on
    /// `ResponsesTextFormat`, this is a genuine reliability upgrade over
    /// Chat Completions' best-effort "JSON mode": OpenAI *guarantees* the
    /// reply matches this schema exactly, rather than merely being valid
    /// JSON of some shape.
    struct ResponsesJSONSchema: Encodable {
        struct Property: Encodable {
            var type: String
            var items: Items?
            struct Items: Encodable { var type: String }
        }
        var type = "object"
        var properties: [String: Property]
        var required: [String]
        var additionalProperties = false
    }

    struct ResponsesTextFormat: Encodable {
        var type = "json_schema"
        var name: String
        var schema: ResponsesJSONSchema
        var strict = true
    }

    private struct ResponsesTextConfig: Encodable {
        var format: ResponsesTextFormat?
        /// GPT-6.2 Sol's reply-length/detail knob (`low`/`medium`/`high`)
        /// — a sibling of `format` under the same `text` object, not a
        /// top-level request field. Nil (the default) omits it from the
        /// request entirely, same convention as every other optional
        /// field here; `responsesCompletion(...verbosity:)` is what a
        /// caller actually sets it through.
        var verbosity: String?
    }

    /// Sets a reasoning model's effort level for this call — GPT-6.2 Sol
    /// (the model the Responses-API services now run; see
    /// `OpenAIResponsesStoryTextGenerationService.model`) reads this the
    /// same way OpenAI's other reasoning models do: `none`, `low`,
    /// `medium` (OpenAI's own documented default if this whole field is
    /// omitted), `high`, `xhigh`, or `max`. Passed explicitly by every
    /// Responses-API service via `responsesCompletion`'s `reasoningEffort`
    /// parameter rather than relying on the implicit default, so this
    /// app's choice is visible in the request itself. `gpt-4o-mini` (the
    /// Chat-Completions provider's model) predates reasoning-effort
    /// controls entirely, which is why this is its own optional field
    /// here rather than always-sent — omitted (nil), it's simply left out
    /// of the request body.
    struct ResponsesReasoningConfig: Encodable {
        var effort: String
    }

    private struct ResponsesRequest: Encodable {
        var model: String
        var input: ResponsesInput
        var instructions: String?
        var previous_response_id: String?
        /// Optional, unlike `ChatCompletionRequest.temperature` — reasoning
        /// models reject this parameter outright rather than silently
        /// ignoring it. GPT-6.2 Sol (what every Responses-API service now
        /// runs) is one: passing ANY value here, even the old default of
        /// 0.95/1.0, fails the whole call with `HTTP 400 invalid_request_error
        /// — "Unsupported parameter: 'temperature' is not supported with
        /// this model."` — confirmed against a real request, not guessed.
        /// `encodeIfPresent` (synthesized `Encodable` behavior for an
        /// `Optional` property) omits the key from the JSON body entirely
        /// when nil, rather than sending `"temperature": null`, which
        /// OpenAI would likely reject just the same as sending a number.
        var temperature: Double?
        var text: ResponsesTextConfig?
        var reasoning: ResponsesReasoningConfig?
        var store = true
        var prompt_cache_options: PromptCacheOptions?
        var safety_identifier: String?
        var max_output_tokens: Int?
        var service_tier: String?
        /// Arbitrary key-value pairs OpenAI stores alongside the response
        /// and shows back in the dashboard/logs — Matt's own ask, to help
        /// narrow down a reported problem to one device, story length, and
        /// app build without this app shipping its own separate telemetry
        /// pipeline. Nil (the default) omits the field entirely rather
        /// than sending `"metadata": {}` — only `responsesCompletion(...)`
        /// callers that actually pass one populate it. Per OpenAI's docs,
        /// at most 16 keys, each key up to 64 characters and each value up
        /// to 512 — every caller here is well under both (a UUID, a short
        /// enum raw value, a short version string), so nothing here
        /// enforces those limits itself.
        var metadata: [String: String]?
    }

    /// Requests OpenAI's prompt-cache diagnostics for this call by naming
    /// a prior response to compare against — see
    /// `responsesCompletion(...comparisonResponseID:)`'s doc comment for
    /// how callers pick that response, and `PromptCacheDiagnostics` for
    /// what comes back. Per OpenAI's docs this has no additional cost and
    /// doesn't count separately toward rate limits, and setting it only
    /// requests the comparison — it doesn't change caching behavior or
    /// retrieve the earlier response's content.
    struct PromptCacheOptions: Encodable {
        var comparison_response_id: String
    }

    /// The shared shape of every OpenAI usage object this app decodes —
    /// the Responses API's text endpoint, its `image_generation` tool, and
    /// the plain `images/generations`/`images/edits` endpoints all report
    /// this same input/output/total shape. The `*_details` sub-objects are
    /// optional because not every endpoint populates them (an image call
    /// has no `reasoning_tokens`, for instance) — a missing one decodes as
    /// `nil` rather than failing the whole response.
    ///
    /// Kept separate from `totalTokens`/`tokensUsed` (what every EXISTING
    /// call site reads — see `TokenCostEstimator`) — this is exposed
    /// alongside those, as `usage`, purely for `AppConfig.logAIUsageCSV`'s
    /// CSV logging (`OpenAIDiagnostics.logUsageCSV(storyName:usage:)`), so
    /// adding it doesn't touch any pre-existing cost-tracking code.
    struct TokenUsageDetail: Decodable {
        struct InputTokensDetails: Decodable {
            var cached_tokens: Int?
            /// Tokens spent WRITING this call's rendered prefix into
            /// OpenAI's prompt cache for the first time — distinct from
            /// `cached_tokens` (tokens REUSED from a cache written on an
            /// earlier call). Per OpenAI's prompt-caching pricing, a
            /// cache write is billed at 1.25× the model's ordinary input
            /// rate (a small premium, not a discount) — see
            /// `TokenCostEstimator.cacheWriteRatePerMillionUSD`'s doc
            /// comment. Both this and `cached_tokens` are a SUBSET of
            /// `input_tokens`, not additional to it: `input_tokens -
            /// cached_tokens - cache_write_tokens` is what's left over,
            /// billed at the full ordinary input rate.
            var cache_write_tokens: Int?
            /// Only reported by the image endpoints: how much of the input was
            /// the text prompt vs. an attached image.
            var image_tokens: Int?
            var text_tokens: Int?
        }
        struct OutputTokensDetails: Decodable {
            var reasoning_tokens: Int?
        }
        var input_tokens: Int?
        var input_tokens_details: InputTokensDetails?
        var output_tokens: Int?
        var output_tokens_details: OutputTokensDetails?
        var total_tokens: Int
    }

    /// The image model's own usage for a Responses-API `image_generation`
    /// call, reported under `tool_usage.image_gen`, SEPARATELY from the
    /// response's top-level `usage` (which covers only the text model that
    /// orchestrated the call). Image tokens are priced differently from text
    /// tokens (see `TokenCostEstimator.estimatedImageToolCostUSD`), so the two
    /// are kept apart. All fields optional so an unexpected shape never fails
    /// the call.
    struct ImageToolUsage: Decodable {
        struct InputDetails: Decodable {
            var image_tokens: Int?
            var text_tokens: Int?
        }
        var input_tokens: Int?
        var input_tokens_details: InputDetails?
        var output_tokens: Int?
        var total_tokens: Int?

        var imageInputTokens: Int { input_tokens_details?.image_tokens ?? 0 }
        var textInputTokens: Int { input_tokens_details?.text_tokens ?? max(0, (input_tokens ?? 0) - imageInputTokens) }
        var outputTokens: Int { output_tokens ?? 0 }
        var combinedTotalTokens: Int { total_tokens ?? ((input_tokens ?? 0) + (output_tokens ?? 0)) }
    }

    /// `tool_usage` decoded leniently: a missing or oddly shaped block yields
    /// nil instead of failing the whole (already paid for) image response.
    private struct ResponsesToolUsage: Decodable {
        var imageGen: ImageToolUsage?
        private enum CodingKeys: String, CodingKey { case image_gen }
        init(from decoder: Decoder) throws {
            let container = try? decoder.container(keyedBy: CodingKeys.self)
            imageGen = try? container?.decodeIfPresent(ImageToolUsage.self, forKey: .image_gen)
        }
    }

    /// What OpenAI actually returns when a request set
    /// `prompt_cache_options.comparison_response_id` — see
    /// `PromptCacheOptions`. `type` is always present (`"cache_hit"`,
    /// `"cache_miss"`, `"comparison_response_not_found"` — the comparison
    /// response's diagnostic record expired — or `"unavailable"`); the
    /// rest are only populated on an actual `"cache_miss"`. `reason` is
    /// the one Matt's after: one of `model_changed`, `tools_changed`,
    /// `input_changed`, `service_tier_changed`, `text_format_changed`,
    /// `reasoning_effort_changed`, `verbosity_changed`, or
    /// `context_compacted`, per OpenAI's prompt-cache-diagnostics docs
    /// (https://developers.openai.com/api/docs/guides/prompt-caching/diagnostics).
    struct PromptCacheDiagnostics: Decodable {
        var type: String
        var reason: String?
        var comparison_reusable_tokens: Int?
        var cache_missed_tokens: Int?
    }

    private struct ResponsesResponseBody: Decodable {
        struct OutputItem: Decodable {
            struct ContentItem: Decodable {
                var type: String
                var text: String?
            }
            var type: String
            var content: [ContentItem]?
        }
        /// Only `total_tokens` is read — see `ResponsesResult.totalTokens`'s
        /// own doc comment for why this app doesn't track the input/output
        /// split the Responses API's usage object also provides
        /// (`input_tokens`, `output_tokens`, plus their own `_details`
        /// breakdowns).
        var id: String
        var output: [OutputItem]
        /// Optional because a failed/incomplete response may omit it —
        /// treated as 0 tokens rather than a decoding failure either way,
        /// since a missing usage figure shouldn't be the reason a whole
        /// generation call fails.
        var usage: TokenUsageDetail?
        /// Present only when the request set
        /// `prompt_cache_options.comparison_response_id` — nil on every
        /// call that didn't ask for a diagnostic comparison.
        var prompt_cache_diagnostics: PromptCacheDiagnostics?
    }

    /// The result of a `/v1/responses` call this app actually cares about:
    /// the plain text the model wrote, the response's own `id` (which
    /// becomes the *next* call's `previous_response_id` for anyone
    /// chaining state this way — see `Story.lastResponseID`,
    /// `StoryGenerationSession.lastResponseID`), and this one call's
    /// `total_tokens` from OpenAI's usage accounting.
    ///
    /// `totalTokens` is deliberately the ONE figure pulled out of the
    /// usage object, not a separate input/output breakdown — this app
    /// tracks a single running total per story (`Story.totalTokensUsed`)
    /// and converts THAT to an estimated cost with one blended rate (see
    /// `TokenCostEstimator`), rather than accounting each call at its
    /// exact input/output price. That's a deliberate simplification, not
    /// an oversight: it means the estimated cost is an approximation, not
    /// an exact bill.
    struct ResponsesResult {
        var responseID: String
        var text: String
        var totalTokens: Int
        var usage: TokenUsageDetail?
        /// Nil unless this call passed `comparisonResponseID` — see
        /// `responsesCompletion(...)`.
        var promptCacheDiagnostics: PromptCacheDiagnostics?
    }

    // MARK: - Responses API (story text + title/conclusion suggestions)

    /// Sends one call to OpenAI's Responses API (`/v1/responses`) — the
    /// provider this app is migrating to (see
    /// `OpenAIResponsesStoryTextGenerationService` and its two
    /// suggestion-service counterparts). `instructions` is the top-level
    /// instructions field; pass nil to omit it (the story calls do, and carry
    /// their system prompt as a first `developer` input item instead: GPT-6.2
    /// bills top-level instructions at the uncached rate on every call, while a
    /// leading `developer` item is cached and stays in the chain). If a caller
    /// does pass `instructions` with `previousResponseID`, OpenAI's migration
    /// guide is explicit that they are not carried forward, so resend them
    /// every call. `jsonSchema`, when
    /// given, requests Structured Outputs in strict mode. `temperature`
    /// defaults to nil (omitted from the request) rather than some
    /// fallback number, since GPT-6.2 Sol — the one model every caller
    /// passes today — rejects this parameter outright rather than
    /// clamping or ignoring it; see `ResponsesRequest.temperature`'s own
    /// doc comment. Only pass a value here for a future non-reasoning
    /// Responses-API model that actually accepts one.
    func responsesCompletion(
        input: ResponsesInput,
        instructions: String?,
        previousResponseID: String?,
        model: String,
        temperature: Double? = nil,
        jsonSchema: ResponsesTextFormat? = nil,
        reasoningEffort: String? = nil,
        /// GPT-6.2 Sol's `text.verbosity` (`low`/`medium`/`high`) — nil
        /// (the default) omits it from the request, the same "don't send
        /// a field just to restate the provider's own default" approach
        /// `temperature` takes above. A caller that wants this explicit
        /// in the request body (rather than resting on whatever OpenAI's
        /// default happens to be) passes it — see
        /// `OpenAIResponsesStoryTextGenerationService.verbosity`.
        verbosity: String? = nil,
        /// The `id` of a prior response to diagnose THIS call's caching
        /// against — typically `previousResponseID` itself, since that's
        /// the immediately preceding call in the same chain, whose huge
        /// shared `instructions`/`text.format.schema` prefix is exactly
        /// what should be getting reused. Nil (the default) skips
        /// diagnostics entirely — most callers (anything not actively
        /// debugging a cache miss) should leave this nil, since it's only
        /// useful while diagnosing, even though OpenAI docs it as free.
        /// See `PromptCacheOptions`/`PromptCacheDiagnostics`.
        comparisonResponseID: String? = nil,
        /// See `ResponsesRequest.metadata`'s own doc comment. Nil (the
        /// default) omits the field — most callers of this shared client
        /// method (title/conclusion suggestions today) don't pass one;
        /// `OpenAIResponsesStoryTextGenerationService` does, on every call.
        metadata: [String: String]? = nil
    ) async throws -> ResponsesResult {
        let body = ResponsesRequest(
            model: model,
            input: input,
            instructions: instructions,
            previous_response_id: previousResponseID,
            temperature: temperature,
            text: (jsonSchema != nil || verbosity != nil) ? ResponsesTextConfig(format: jsonSchema, verbosity: verbosity) : nil,
            reasoning: reasoningEffort.map { ResponsesReasoningConfig(effort: $0) },
            prompt_cache_options: comparisonResponseID.map { PromptCacheOptions(comparison_response_id: $0) },
            safety_identifier: safetyIdentifier,
            max_output_tokens: maxOutputTokens,
            service_tier: serviceTier,
            metadata: metadata
        )
        let response: ResponsesResponseBody = try await postJSON(path: "responses", body: body)
        guard let message = response.output.first(where: { $0.type == "message" }),
              let content = message.content?.first(where: { $0.type == "output_text" }),
              let text = content.text,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            print("\(OpenAIDiagnostics.logTag) responsesCompletion: response decoded fine but had no output_text message content (output item types: \(response.output.map { $0.type })).")
            throw ClientError(category: .server, diagnosticMessage: "OpenAI returned no text.")
        }
        return ResponsesResult(
            responseID: response.id,
            text: text.trimmingCharacters(in: .whitespacesAndNewlines),
            totalTokens: response.usage?.total_tokens ?? 0,
            usage: response.usage,
            promptCacheDiagnostics: response.prompt_cache_diagnostics
        )
    }

    // MARK: - Responses API image generation (cover art via `previous_response_id`)
    //
    // A second way to ask for an image, alongside the plain `generateImage`/
    // `editImage` below — this one asks the Responses API's built-in
    // `image_generation` tool to render, chained via `previous_response_id`
    // onto a story's existing conversation, so it can ground the image in
    // "the story so far" without that text ever being resent. See
    // `OpenAICoverArtGenerationService`, which picks between this and
    // `generateImage`/`editImage` per request, based on `CoverArtSource`.

    /// The `image_generation` tool's own config, nested inside `tools` on
    /// the request — the image model/size/quality it should actually
    /// render with, distinct from `model` at the top level (the
    /// orchestrating text model interpreting the instructions and, for a
    /// reference-photo request, the attached photo).
    struct ResponsesImageToolConfig: Encodable {
        var type = "image_generation"
        var model: String
        var size: String
        var quality: String
    }

    private struct ResponsesImageRequest: Encodable {
        var model: String
        var input: ResponsesInput
        var instructions: String?
        var previous_response_id: String?
        var tools: [ResponsesImageToolConfig]
        var reasoning: ResponsesReasoningConfig?
        var store = true
        var safety_identifier: String?
        /// Deliberately defaulted to nil, unlike `ResponsesRequest`'s own
        /// `max_output_tokens` — see `responsesImageGeneration`'s doc
        /// comment for why this call never sends one.
        var max_output_tokens: Int? = nil
        var service_tier: String?
        /// See `ResponsesRequest.metadata`'s own doc comment — same field,
        /// same purpose, on the image-generation request shape instead of
        /// the text one.
        var metadata: [String: String]?
    }

    private struct ResponsesImageResponseBody: Decodable {
        /// Deliberately not reusing `ResponsesResponseBody.OutputItem` —
        /// that one's shaped for a `"message"` item's nested `content`
        /// array; an `"image_generation_call"` item instead carries its
        /// base64 result directly on `result`, a flat sibling field, not
        /// nested inside anything.
        struct OutputItem: Decodable {
            var type: String
            var status: String?
            var result: String?
        }
        var id: String
        var output: [OutputItem]
        var usage: TokenUsageDetail?
        var tool_usage: ResponsesToolUsage?
    }

    /// The result of a Responses-API image generation call this app
    /// actually cares about — same shape of information as
    /// `GeneratedCoverArtData`, plus the response's own `id` so a caller
    /// COULD chain a further edit onto this specific image generation if
    /// it ever needed to (nothing here does that today — see
    /// `OpenAICoverArtGenerationService`'s own doc comment on why cover
    /// art generation deliberately does NOT feed this back into
    /// `Story.lastResponseID`).
    struct ResponsesImageResult {
        var responseID: String
        var imageData: Data
        /// Text model's total tokens PLUS the image model's own
        /// (`imageToolUsage`), so the figure covers the whole request.
        var totalTokens: Int
        /// The text model's (orchestrator's) usage only.
        var usage: TokenUsageDetail?
        /// The image model's usage (`tool_usage.image_gen`); nil if OpenAI
        /// didn't report it.
        var imageToolUsage: ImageToolUsage?
        /// Whole-request cost estimate: text model plus image model.
        var costUSD: Double
    }

    /// Asks the Responses API's `image_generation` tool to render one
    /// image, optionally chained onto an existing conversation via
    /// `previousResponseID` — `instructions` is resent on every call
    /// regardless, same reasoning as `responsesCompletion` above (chaining
    /// carries conversation *history* forward, never a prior call's
    /// `instructions`). `imageModel`/`size`/`quality` configure the
    /// `image_generation` tool itself; `model` is the orchestrating text
    /// model interpreting `instructions`/`input` — reasoning models are
    /// supported here as documented by OpenAI, but this specific
    /// combination (a reasoning model plus this tool) hasn't been
    /// exercised against a real request yet, so check
    /// `AppConfig.logRawAIResponses`'s console output the first time this
    /// runs for real.
    ///
    /// Deliberately does NOT send `max_output_tokens` — unlike
    /// `responsesCompletion`, where `AppConfig.maxOutputTokensPerOpenAICall`
    /// is sized off real logged TEXT output-token counts (see that
    /// constant's own doc comment), this call's actual image-token usage
    /// was never measured the same way: the one real cover-art call
    /// logged so far used only 615 output tokens, but that's one data
    /// point at one size/quality, and this tool's output-token accounting
    /// may fold the rendered image itself in as tokens — a large, high-
    /// quality 1024×1536 image could plausibly need more than 8,000.
    /// Sending that cap here started producing timeouts on a real device
    /// (this combination — a reasoning model, this tool, AND a token cap
    /// — was untested territory per the paragraph above), consistent with
    /// the model getting stuck trying to reconcile an image it couldn't
    /// finish rendering within the budget rather than erroring cleanly.
    /// If this needs a ceiling again later, it should get its own,
    /// measured value — not `responsesCompletion`'s.
    func responsesImageGeneration(
        input: ResponsesInput,
        instructions: String,
        previousResponseID: String?,
        model: String,
        imageModel: String,
        size: String,
        quality: String,
        reasoningEffort: String? = nil,
        /// See `ResponsesRequest.metadata`'s own doc comment. Nil (the
        /// default) omits the field; `OpenAICoverArtGenerationService`
        /// passes one on every call it makes through this method.
        metadata: [String: String]? = nil
    ) async throws -> ResponsesImageResult {
        let body = ResponsesImageRequest(
            model: model,
            input: input,
            instructions: instructions,
            previous_response_id: previousResponseID,
            tools: [ResponsesImageToolConfig(model: imageModel, size: size, quality: quality)],
            reasoning: reasoningEffort.map { ResponsesReasoningConfig(effort: $0) },
            safety_identifier: safetyIdentifier,
            service_tier: serviceTier,
            metadata: metadata
        )
        let response: ResponsesImageResponseBody = try await postJSON(path: "responses", body: body)
        guard let imageItem = response.output.first(where: { $0.type == "image_generation_call" }),
              let base64 = imageItem.result,
              let data = Data(base64Encoded: base64) else {
            print("\(OpenAIDiagnostics.logTag) responsesImageGeneration: response decoded fine but had no usable image_generation_call result (output item types: \(response.output.map { $0.type })).")
            throw ClientError(category: .server, diagnosticMessage: "OpenAI returned no image data.")
        }
        let imageToolUsage = response.tool_usage?.imageGen
        if imageToolUsage == nil {
            print("\(OpenAIDiagnostics.logTag) responsesImageGeneration: the response had no tool_usage.image_gen block, so the image model's tokens are NOT counted; the cost shown is only an estimate.")
        }
        return ResponsesImageResult(
            responseID: response.id,
            imageData: data,
            totalTokens: (response.usage?.total_tokens ?? 0) + (imageToolUsage?.combinedTotalTokens ?? 0),
            usage: response.usage,
            imageToolUsage: imageToolUsage,
            costUSD: TokenCostEstimator.estimatedImageGenerationCostUSD(usage: response.usage, imageToolUsage: imageToolUsage)
        )
    }

    // MARK: - Moderation

    private struct ModerationRequestBody: Encodable {
        let model: String
        let input: [String]
    }

    private struct ModerationResponseBody: Decodable {
        let results: [ModerationResult]
    }

    /// OpenAI's free moderation endpoint. One result comes back per input string, in order. Used by
    /// `OpenAIInputModerationService` to check what the reader typed before it is used in a story. A short
    /// timeout: this is a quick check, and a story cannot be written without it.
    func moderations(inputs: [String], model: String = "omni-moderation-latest") async throws -> [ModerationResult] {
        var request = authorizedRequest(path: "moderations")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 20
        do {
            request.httpBody = try encoder.encode(ModerationRequestBody(model: model, input: inputs))
        } catch {
            throw ClientError(category: .server, diagnosticMessage: "Failed to encode the moderation request: \(error.localizedDescription)")
        }
        let response: ModerationResponseBody = try await send(request)
        return response.results
    }

    // MARK: - Images (cover art)

    /// Generates a new image from a text prompt alone.
    func generateImage(prompt: String, model: String, size: String, quality: String? = nil) async throws -> GeneratedCoverArtData {
        let body = ImageGenerationRequest(model: model, prompt: prompt, size: size, n: 1, quality: quality, safety_identifier: safetyIdentifier)
        let response: ImageResponse = try await postJSON(path: "images/generations", body: body)
        return try decodedImageData(response)
    }

    /// Generates a new image using an uploaded reference photo alongside the
    /// prompt (the `images/edits` endpoint, which — unlike
    /// `images/generations` — accepts an input image and needs a
    /// multipart/form-data request rather than JSON).
    func editImage(prompt: String, model: String, size: String, quality: String? = nil, referenceImage: Data,
                   mimeType: String = "image/png", fileName: String = "reference.png") async throws -> GeneratedCoverArtData {
        var fields = ["model": model, "prompt": prompt, "size": size, "safety_identifier": safetyIdentifier]
        if let quality { fields["quality"] = quality }
        let response: ImageResponse = try await postMultipart(
            path: "images/edits",
            fields: fields,
            fileField: "image",
            fileName: fileName,
            fileData: referenceImage,
            mimeType: mimeType
        )
        return try decodedImageData(response)
    }

    /// One picture uploaded with an `images/edits` request.
    struct ImageUpload {
        var data: Data
        var mimeType: String
        var fileName: String
    }

    /// `images/edits` with several reference pictures (each player's photo), sent as repeated `image[]` fields.
    func editImage(prompt: String, model: String, size: String, quality: String? = nil, referenceImages: [ImageUpload]) async throws -> GeneratedCoverArtData {
        var fields = ["model": model, "prompt": prompt, "size": size, "safety_identifier": safetyIdentifier]
        if let quality { fields["quality"] = quality }
        let response: ImageResponse = try await postMultipart(path: "images/edits", fields: fields, files: referenceImages.map {
            (field: "image[]", fileName: $0.fileName, data: $0.data, mimeType: $0.mimeType)
        })
        return try decodedImageData(response)
    }

    private func decodedImageData(_ response: ImageResponse) throws -> GeneratedCoverArtData {
        guard let base64 = response.data.first?.b64_json, let data = Data(base64Encoded: base64) else {
            CoverArtLog.log("openai_image_no_data", essential: true, "entries in reply=\(response.data.count); b64 text present=\(response.data.first?.b64_json != nil); b64 length=\(response.data.first?.b64_json?.count ?? 0)")
            print("\(OpenAIDiagnostics.logTag) generateImage/editImage: response decoded fine but had no usable image data (empty data array, or a b64_json field that wasn't valid base64).")
            throw ClientError(category: .server, diagnosticMessage: "OpenAI returned no image data.")
        }
        return GeneratedCoverArtData(imageData: data, tokensUsed: response.usage?.total_tokens ?? 0, usage: response.usage)
    }

    // MARK: - Low-level request plumbing

    private func authorizedRequest(path: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        if let organizationID {
            request.setValue(organizationID, forHTTPHeaderField: "OpenAI-Organization")
        }
        if let projectID {
            request.setValue(projectID, forHTTPHeaderField: "OpenAI-Project")
        }
        request.timeoutInterval = requestTimeoutInterval
        return request
    }

    /// The one choke point every request in this file goes through, and so
    /// the one place all the logging/error-normalization this app wants
    /// lives: when `AppConfig.logRawAIResponses` is on, every response
    /// (success or failure) has its raw body printed; a failure — of any
    /// kind, at any stage below — additionally, and *always* regardless of
    /// that flag, logs the failure's raw response body (when there is one),
    /// the HTTP status code, and a plain-English explanation of that status
    /// code from `OpenAIDiagnostics`, before throwing a `ClientError` whose
    /// `errorDescription` is always one of the two fixed reader-facing
    /// messages — never this diagnostic detail. Separately, when
    /// `AppConfig.logRawAIRequests` is on, the outgoing request body is
    /// printed BEFORE the call is made — see that flag's own doc comment
    /// for why this is a second, independent switch rather than folded
    /// into `logRawAIResponses`.
    private func send<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        // Nothing leaves the phone for OpenAI without the reader's yes (shows the prompt once if it is still needed).
        guard await CloudAIConsent.requestIfNeeded() else {
            throw ClientError(category: .consent, diagnosticMessage: "The reader has not allowed sending to OpenAI; no request was made.")
        }
        if AppConfig.logRawAIRequests {
            let rawRequestBody = request.httpBody.map {
                String(data: $0, encoding: .utf8) ?? "<\($0.count) bytes, not valid UTF-8 — likely a multipart body>"
            } ?? "<no request body>"
            print("\(OpenAIDiagnostics.logTag) OpenAI request — \(request.url?.absoluteString ?? "?")\n  Raw request body: \(rawRequestBody)")
        }
        let data: Data
        let urlResponse: URLResponse
        let startedAt = Date()
        // Cover-art trace (AppConfig.logCoverArt): the image calls only (the brief call has its own lines in the service).
        let tracePath = request.url?.path ?? "?"
        let traceImage = tracePath.contains("/images/")
        if traceImage {
            CoverArtLog.log("openai_image_request", "POST \(tracePath); body \(CoverArtLog.size(request.httpBody?.count ?? 0)); timeout limit \(Int(request.timeoutInterval)) s; session waitsForConnectivity=\(session.configuration.waitsForConnectivity)")
        }
        do {
            (data, urlResponse) = try await session.data(for: request)
        } catch {
            if traceImage {
                let urlError = error as? URLError
                CoverArtLog.log("openai_image_no_reply", essential: true, "after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s; \(CoverArtLog.errorText(error)); failing URL known=\(urlError?.failingURL != nil); the request may still have reached OpenAI and been billed")
            }
            // Never even got a response back — this is a connectivity
            // problem (no network, DNS failure, timeout, etc.), not
            // something OpenAI itself returned, so there's no response
            // body or status code to log here.
            let elapsedSeconds = String(format: "%.1f", Date().timeIntervalSince(startedAt))
            let kind: String
            switch (error as? URLError)?.code {
            case .some(.timedOut): kind = "timed out waiting for a response (limit \(Int(request.timeoutInterval)) s). The request may still have reached OpenAI and been billed, so check the usage dashboard"
            case .some(.notConnectedToInternet), .some(.networkConnectionLost), .some(.dataNotAllowed): kind = "lost the network connection"
            case .some(.cannotFindHost), .some(.cannotConnectToHost), .some(.dnsLookupFailed): kind = "could not connect to the server"
            default: kind = "failed before a response arrived"
            }
            let bodyKB = (request.httpBody?.count ?? 0) / 1024
            print("\(OpenAIDiagnostics.logTag) REQUEST FAILED after \(elapsedSeconds) s -- \(request.url?.path ?? "OpenAI") (\(bodyKB) KB sent) \(kind). Error: \(error)")
            throw ClientError(category: .network, diagnosticMessage: "Couldn't reach OpenAI: \(error.localizedDescription)")
        }

        if traceImage, let http = urlResponse as? HTTPURLResponse {
            CoverArtLog.log("openai_image_reply", essential: !(200..<300).contains(http.statusCode), "HTTP \(http.statusCode) after \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s; reply body \(CoverArtLog.size(data.count)); content-type=\(http.value(forHTTPHeaderField: "Content-Type") ?? "-"); request-id=\(http.value(forHTTPHeaderField: "x-request-id") ?? "-")")
        }
        guard let http = urlResponse as? HTTPURLResponse else {
            print("\(OpenAIDiagnostics.logTag) Request to \(request.url?.absoluteString ?? "OpenAI") returned a non-HTTP response: \(urlResponse)")
            throw ClientError(category: .server, diagnosticMessage: "No response from OpenAI.")
        }

        let rawBody = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes, not valid UTF-8>"

        guard (200..<300).contains(http.statusCode) else {
            let envelope = try? decoder.decode(ErrorEnvelope.self, from: data)
            print("""
            \(OpenAIDiagnostics.logTag) OpenAI request FAILED — \(request.url?.absoluteString ?? "?")
              Status: \(http.statusCode)
              \(OpenAIDiagnostics.statusExplanation(http.statusCode))
              OpenAI error code: \(envelope?.error.code ?? "n/a")   type: \(envelope?.error.type ?? "n/a")
              Raw response body: \(rawBody)
            """)
            let detail = envelope?.error.message ?? "OpenAI request failed (status \(http.statusCode))."
            throw ClientError(category: .server, diagnosticMessage: detail, code: envelope?.error.code)
        }

        if AppConfig.logRawAIResponses {
            print("\(OpenAIDiagnostics.logTag) OpenAI request succeeded — \(request.url?.absoluteString ?? "?")\n  Raw response body: \(rawBody)")
        } else if AppConfig.logOpenAICallSummary {
            print("\(OpenAIDiagnostics.logTag) OpenAI request succeeded — \(request.url?.path ?? "?") (HTTP \(http.statusCode), \(String(format: "%.1f", Date().timeIntervalSince(startedAt))) s, \(data.count / 1024) KB)")
        }

        do {
            let decoded = try decoder.decode(Response.self, from: data)
            if traceImage { CoverArtLog.log("openai_image_decoded", "reply JSON read fine (\(CoverArtLog.size(data.count)) of JSON)") }
            return decoded
        } catch {
            if traceImage { CoverArtLog.log("openai_image_decode_failed", essential: true, "HTTP \(http.statusCode) but the JSON did not match what the app expects: \(CoverArtLog.errorText(error)); reply body \(CoverArtLog.size(data.count))") }
            print("\(OpenAIDiagnostics.logTag) OpenAI responded with HTTP \(http.statusCode) but the body didn't match the shape this app expected (\(error)). Raw response body: \(rawBody)")
            throw ClientError(category: .server, diagnosticMessage: "Couldn't read OpenAI's response: \(error.localizedDescription)")
        }
    }

    private func postJSON<Body: Encodable, Response: Decodable>(path: String, body: Body) async throws -> Response {
        var request = authorizedRequest(path: path)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        do {
            request.httpBody = try encoder.encode(body)
        } catch {
            print("\(OpenAIDiagnostics.logTag) Failed to encode the request body for \(path): \(error)")
            throw ClientError(category: .server, diagnosticMessage: "Failed to encode request body: \(error.localizedDescription)")
        }
        return try await send(request)
    }

    private func postMultipart<Response: Decodable>(
        path: String,
        fields: [String: String],
        fileField: String,
        fileName: String,
        fileData: Data,
        mimeType: String
    ) async throws -> Response {
        try await postMultipart(path: path, fields: fields, files: [(field: fileField, fileName: fileName, data: fileData, mimeType: mimeType)])
    }

    private func postMultipart<Response: Decodable>(
        path: String,
        fields: [String: String],
        files: [(field: String, fileName: String, data: Data, mimeType: String)]
    ) async throws -> Response {
        var request = authorizedRequest(path: path)
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        for (key, value) in fields {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        for file in files {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(file.field)\"; filename=\"\(file.fileName)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(file.mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(file.data)
            body.append("\r\n".data(using: .utf8)!)
        }
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        return try await send(request)
    }
}
