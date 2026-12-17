import Foundation

/// Turns a running token count (`Story.totalTokensUsed`) into an estimated
/// US-dollar cost — debug-only, shown on the Share/Export sheet behind
/// `AppConfig.showAITokenUsageDebugInfo` (see there for why this exists
/// and why it's meant to come out before a real release).
enum TokenCostEstimator {
    /// A single blended price per token — this app only tracks
    /// `total_tokens` per call (input + output combined; see
    /// `GeneratedFragment.tokensUsed`/`SuggestionsResult.tokensUsed`), not
    /// the input/output split, so there's no way to price each token at
    /// its actual OpenAI rate after the fact. This is the straight average
    /// of `gpt-6.2-sol`'s per-1M-token rates — $2.00 input / $10.00 output,
    /// OpenAI's GPT-6.2 Sol Standard pricing (email of Nov 2026;
    /// the app moved from `gpt-5.6-sol`, whose Standard rates were $5.00 /
    /// $30.00, on Nov 4, 2026; it moved on to `gpt-6.2-sol` on Nov 22, 2026, which OpenAI prices the same as
    /// `gpt-6.1-sol`: its pricing page lists both at $2.00 / $0.10 / $10.00). Matches the "GPT-6.2 Sol" column of the
    /// "GPT-6.2 Astra Margin" tab of `wander-story-pricing-model-plans.xlsx`.
    /// Re-check and update this by hand if OpenAI's published rates change,
    /// alongside `model` in `OpenAIResponsesStoryTextGenerationService`/the
    /// title, conclusion and cover-art-brief services if the model itself
    /// ever changes again.
    ///
    /// Because this app's "manual replay" providers resend the whole
    /// story as input on every call, actual usage is much more
    /// input-weighted than this 50/50 blend assumes — real cost is very
    /// likely somewhat LOWER than what this estimates, not higher.
    ///
    /// This growth isn't limited to the manual-replay providers, either:
    /// `OpenAIResponsesStoryTextGenerationService`'s chained
    /// `previous_response_id` path sends less over the wire, but per
    /// OpenAI's own Conversation State docs, "all previous input tokens
    /// for responses in the chain are billed as input tokens in the API"
    /// regardless — so `total_tokens` grows with story length under
    /// chaining too, just reconstructed server-side instead of resent by
    /// this app. See that file's own top-of-file doc comment for the full
    /// explanation (including the prompt-caching mitigant).
    static let blendedPricePerMillionTokensUSD = 6.0

    /// Picks the rate to use for the CURRENTLY selected AI provider —
    /// `blendedPricePerMillionTokensUSD` above for `.openAI`, or $0 for
    /// `.local` (MLX's `tokensUsed` is always recorded as 0 — see
    /// `AIProviderKind`'s doc comment — since on-device generation has no
    /// per-token API cost; that's correct, not a placeholder). `Story
    /// .totalTokensUsed` is one running total with no per-call provider
    /// tag, so switching providers mid-story (Settings → AI Provider)
    /// makes this a best-effort blend across whichever providers actually
    /// ran — already an approximation even before that, per
    /// `blendedPricePerMillionTokensUSD`'s own doc comment.
    private static var currentBlendedRate: Double {
        switch AIProviderPreference.selected {
        case .openAI: return blendedPricePerMillionTokensUSD
        case .local: return 0
        }
    }

    static func estimatedCostUSD(forTokens tokens: Int) -> Double {
        Double(tokens) / 1_000_000 * currentBlendedRate
    }

    /// Formats an estimated cost as a short currency string, e.g.
    /// "$0.0032" — at this model's price point, a single story's running
    /// total is almost always well under a cent, so this always shows 4
    /// decimal places rather than rounding a real (if tiny) cost down to
    /// a misleading "$0.00".
    static func formattedCostUSD(forTokens tokens: Int) -> String {
        String(format: "$%.4f", estimatedCostUSD(forTokens: tokens))
    }

    // MARK: - Precise per-bucket pricing (cached vs. cache-write vs. ordinary)
    //
    // Everything above this point prices the WHOLE story off one blended
    // rate, because before prompt-cache diagnostics existed, this app only
    // ever knew each call's combined `total_tokens` — see
    // `blendedPricePerMillionTokensUSD`'s own doc comment. Now that
    // `OpenAIResponsesStoryTextGenerationService` actually gets caching to
    // hit (confirmed via `AppConfig.logPromptCacheDiagnostics`), that
    // blended guess is no longer the best this app can do: `Story
    // .totalCachedTokens`/`totalCacheWriteTokens`/`totalInputTokens` (see
    // their own doc comments) track the real breakdown, so cost can be
    // computed from each bucket's own real rate instead. The functions
    // below are what `ShareExportSheet`'s debug panel and
    // `OpenAIDiagnostics`'s CSV logging both actually use now —
    // `estimatedCostUSD(forTokens:)` above is kept only as the fallback
    // for a story saved before this breakdown existed (`Story
    // .totalInputTokens == nil`), where no per-bucket data survives to
    // compute from.

    /// `gpt-6.2-sol`'s ordinary (uncached, non-cache-write) input rate —
    /// the $2.00 figure `blendedPricePerMillionTokensUSD`'s doc comment
    /// already sources. Kept as its own named constant here, rather than reused
    /// from the blended calculation above, since the two now serve
    /// genuinely different call sites for different reasons.
    static let inputRatePerMillionUSD = 2.00

    /// A cached input token — one OpenAI reused from an earlier call's
    /// prompt-cache write rather than reprocessing — costs
    /// $0.10 per 1M on GPT-6.2 Sol — 0.05× the $2.00 ordinary input rate, a
    /// 95% discount (GPT-5.6 Sol's was 0.1×, i.e. 90%) — per OpenAI's
    /// GPT-6.2 Sol pricing (see `blendedPricePerMillionTokensUSD`) and its
    /// prompt-caching guide
    /// (https://developers.openai.com/api/docs/guides/prompt-caching).
    /// Written as 0.05× rather than a multiple of 0.1 so a future change to
    /// the input rate keeps the same ratio; the first USAGE_CSV test run
    /// on 6.1 caught the old 0.1× logging $0.20 instead.
    /// This is the number that actually rewards a well-tuned instructions
    /// block staying above the ~1,024-token cacheable minimum and
    /// byte-identical call to call — see
    /// `OpenAIResponsesStoryTextGenerationService.systemPrompt(for:)`'s
    /// own doc comment for that whole story.
    static let cachedInputRatePerMillionUSD = inputRatePerMillionUSD * 0.05

    /// The FIRST time a call's rendered prefix is long/stable enough to be
    /// written into OpenAI's prompt cache, that write itself costs a small
    /// premium — 1.25× the ordinary input rate on GPT-5.6 and later, per
    /// the same pricing guide as `cachedInputRatePerMillionUSD` above —
    /// rather than being free or discounted. Only ever a handful of
    /// tokens per story (the write happens once, then every later call in
    /// the chain reads from it at the steep discount instead), but
    /// tracked precisely rather than folded into the ordinary rate so the
    /// accounting is exact, not just directionally right.
    static let cacheWriteRatePerMillionUSD = inputRatePerMillionUSD * 1.25

    /// `gpt-6.2-sol`'s output rate — the $10.00 figure
    /// `blendedPricePerMillionTokensUSD`'s doc comment sources. Output tokens are never eligible for the cached
    /// or cache-write discount/premium above — every output token is
    /// always billed at this rate.
    static let outputRatePerMillionUSD = 10.00

    /// The precise dollar cost of one or more OpenAI Responses-API calls,
    /// given the real input/cached/cache-write/output token counts —
    /// whether that's a single call (`OpenAIDiagnostics`'s per-request CSV
    /// column) or a story's running cumulative totals (`ShareExportSheet`,
    /// `OpenAIDiagnostics`'s running-totals CSV line). `cachedTokens` and
    /// `cacheWriteTokens` are both a SUBSET of `inputTokens`, per OpenAI's
    /// own usage accounting (`input_tokens - cached_tokens -
    /// cache_write_tokens = ordinary input tokens`) — see
    /// `OpenAIClient.TokenUsageDetail.InputTokensDetails
    /// .cache_write_tokens`'s doc comment — so this subtracts them out
    /// rather than adding them on top, and `max(0, ...)` guards against a
    /// count going negative from any rounding/accounting quirk in what
    /// OpenAI reports rather than crashing or silently under-billing.
    static func estimatedTextCostUSD(inputTokens: Int, cachedTokens: Int, cacheWriteTokens: Int, outputTokens: Int) -> Double {
        let ordinaryInputTokens = max(0, inputTokens - cachedTokens - cacheWriteTokens)
        return Double(ordinaryInputTokens) / 1_000_000 * inputRatePerMillionUSD
            + Double(cachedTokens) / 1_000_000 * cachedInputRatePerMillionUSD
            + Double(cacheWriteTokens) / 1_000_000 * cacheWriteRatePerMillionUSD
            + Double(outputTokens) / 1_000_000 * outputRatePerMillionUSD
    }

    /// Same as `estimatedTextCostUSD(inputTokens:cachedTokens:cacheWriteTokens:outputTokens:)`,
    /// formatted the same way `formattedCostUSD(forTokens:)` above is.
    static func formattedTextCostUSD(inputTokens: Int, cachedTokens: Int, cacheWriteTokens: Int, outputTokens: Int) -> String {
        String(format: "$%.4f", estimatedTextCostUSD(inputTokens: inputTokens, cachedTokens: cachedTokens, cacheWriteTokens: cacheWriteTokens, outputTokens: outputTokens))
    }

    /// A separate blended rate for `gpt-image-2.5-sunburst` cover-art
    /// tokens (`Story.totalImageTokensUsed`) — priced completely apart
    /// from `blendedPricePerMillionTokensUSD` above because image tokens
    /// cost roughly two orders of magnitude more than text tokens. As of
    /// this writing, `gpt-image-2.5-sunburst`'s (and `-flare`'s — same
    /// published rates) per-1M-token pricing is three-way rather than a
    /// plain input/output split: $5.00 for text input, $8.00 for image
    /// input (a reference photo on an edit call, or — for
    /// `OpenAICoverArtGenerationService`'s Responses-API chained path —
    /// whatever of the prior conversation the model reads to ground the
    /// image), and $30.00 for output (the generated image itself). This
    /// is the straight average of those three, same "one blended figure"
    /// methodology as the text rate above — this app only tracks each
    /// call's combined `total_tokens`, not the split, so there's no way
    /// to price it exactly after the fact either way.
    ///
    /// Unlike the text rate, this one likely UNDERestimates real cost: a
    /// cover-art call's `total_tokens` is dominated by the expensive
    /// output side (a single generated image commonly runs well over a
    /// thousand output tokens) rather than the cheap input side — the
    /// opposite skew from the text services above. Update this constant
    /// by hand if OpenAI's pricing changes, or if the model this app uses
    /// for cover art changes (alongside `OpenAICoverArtGenerationService
    /// .model`).
    static let imageBlendedPricePerMillionTokensUSD = 14.33

    static func estimatedImageCostUSD(forTokens tokens: Int) -> Double {
        Double(tokens) / 1_000_000 * imageBlendedPricePerMillionTokensUSD
    }

    static func formattedImageCostUSD(forTokens tokens: Int) -> String {
        String(format: "$%.4f", estimatedImageCostUSD(forTokens: tokens))
    }
    // MARK: - Precise image pricing

    /// `gpt-image-2.5-sunburst` per-1M-token rates (STANDARD): text input,
    /// image input (a reference photo), and output (the generated image).
    /// Same figures `imageBlendedPricePerMillionTokensUSD` above averages.
    static let imageToolTextInputRatePerMillionUSD = 5.00
    static let imageToolImageInputRatePerMillionUSD = 8.00
    static let imageToolOutputRatePerMillionUSD = 30.00

    static func estimatedImageToolCostUSD(textInputTokens: Int, imageInputTokens: Int, outputTokens: Int) -> Double {
        Double(textInputTokens) / 1_000_000 * imageToolTextInputRatePerMillionUSD
            + Double(imageInputTokens) / 1_000_000 * imageToolImageInputRatePerMillionUSD
            + Double(outputTokens) / 1_000_000 * imageToolOutputRatePerMillionUSD
    }

    /// The cost of one cover-art request.
    /// - With `imageToolUsage` (Responses API): `usage` is the TEXT model's,
    ///   priced as text, plus the image model's own tokens priced as image
    ///   tokens.
    /// - Without it, if `usage` carries a text/image input split (the plain
    ///   Images API, where `usage` IS the image model's): priced as image
    ///   tokens.
    /// - Otherwise: the old blended-rate estimate off `usage.total_tokens`.
    static func estimatedImageGenerationCostUSD(usage: OpenAIClient.TokenUsageDetail?, imageToolUsage: OpenAIClient.ImageToolUsage?) -> Double {
        if let imageToolUsage {
            var cost = estimatedImageToolCostUSD(
                textInputTokens: imageToolUsage.textInputTokens,
                imageInputTokens: imageToolUsage.imageInputTokens,
                outputTokens: imageToolUsage.outputTokens
            )
            if let usage {
                cost += estimatedTextCostUSD(
                    inputTokens: usage.input_tokens ?? 0,
                    cachedTokens: usage.input_tokens_details?.cached_tokens ?? 0,
                    cacheWriteTokens: usage.input_tokens_details?.cache_write_tokens ?? 0,
                    outputTokens: usage.output_tokens ?? 0
                )
            }
            return cost
        }
        guard let usage else { return 0 }
        let textIn = usage.input_tokens_details?.text_tokens ?? 0
        let imageIn = usage.input_tokens_details?.image_tokens ?? 0
        if textIn + imageIn > 0 {
            return estimatedImageToolCostUSD(textInputTokens: textIn, imageInputTokens: imageIn, outputTokens: usage.output_tokens ?? 0)
        }
        return estimatedImageCostUSD(forTokens: usage.total_tokens)
    }
}

/// A provider-agnostic slice of one call's token usage — just enough to
/// separate cached and cache-write input tokens (each billed at their own
/// OpenAI rate — see `TokenCostEstimator`) from ordinary input and output
/// tokens, without leaking `OpenAIClient`'s own Responses-API-shaped
/// `TokenUsageDetail` type through this protocol. Nil wherever a provider
/// doesn't report a real breakdown (Mock, MLX — same cases where
/// `tokensUsed` itself is always 0); populated by every OpenAI-backed
/// conformer here from its own call's `usage`. `cachedTokens` and
/// `cacheWriteTokens` are both a SUBSET of `inputTokens`, per OpenAI's own
/// accounting — see `OpenAIClient.TokenUsageDetail.InputTokensDetails
/// .cache_write_tokens`'s doc comment.
struct TokenUsageBreakdown {
    var inputTokens: Int
    var cachedTokens: Int
    var cacheWriteTokens: Int
}
