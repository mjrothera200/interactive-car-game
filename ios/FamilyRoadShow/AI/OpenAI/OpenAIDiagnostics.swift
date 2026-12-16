import CoreTelephony
import Foundation
import ImageIO
import Network
import UIKit

/// Shared logging tag and human-readable HTTP-status explanations for
/// every call this app makes to the OpenAI API (chat completions and image
/// generation alike), so the tag stays grep-able across every log line and
/// the explanations don't drift between call sites or go stale
/// independently. The explanations below summarize OpenAI's own
/// documentation: https://developers.openai.com/api/docs/guides/error-codes
enum OpenAIDiagnostics {
    /// Every diagnostic line this app prints about an OpenAI call shares
    /// this prefix, so it's trivial to isolate in the Xcode console (or
    /// grep out of a pasted log) regardless of what else is printing at
    /// the same time.
    static let logTag = "[FamilyRoadShow/AI]"

    /// A human-readable explanation of what an HTTP status code from the
    /// OpenAI API means and how to resolve it, for the diagnostic log.
    /// Several distinct OpenAI error conditions can share one HTTP status
    /// — 429 alone covers five separate causes — so this lists every
    /// documented cause for that status rather than guessing which one
    /// applies; the raw error message logged alongside it (see callers,
    /// which log the actual response body from OpenAI right next to this)
    /// is what actually says which one it was this time.
    static func statusExplanation(_ statusCode: Int) -> String {
        switch statusCode {
        case 400:
            // Deliberately NOT a single hardcoded cause the way this case
            // used to read ("Invalid service_tier argument...") — that
            // turned out to be actively misleading: real 400s hit while
            // building this app have included at least an invalid/
            // unsupported model parameter (e.g. `temperature` sent to a
            // reasoning model that rejects it — see
            // `OpenAIClient.ResponsesRequest.temperature`'s doc comment)
            // and a malformed request body, with nothing about the status
            // code alone distinguishing which. Same "list every documented
            // cause, let the raw body logged alongside this say which one"
            // approach as 401/429 below, not a guess presented as fact.
            return """
            HTTP 400 Bad Request — one of:
              • Invalid or unsupported parameter for this request/model: a field's value isn't valid, or isn't supported at all by the specific model used (e.g. some models reject `temperature`). Check the `param` field and `message` in the raw response body logged alongside this line.
              • Malformed request body: the JSON sent didn't match what the endpoint expects.
              • Invalid "service_tier" argument: the requested or resolved service tier isn't allowed for this project. Adjust the service tier in the project's configuration.
              • Context length exceeded: the combined input/output would exceed the model's context window.
            The raw response body logged next to this line has the actual `message`/`param` — that's what says which of these applies this time, not this status code alone.
            """
        case 401:
            return """
            HTTP 401 Unauthorized — one of:
              • Invalid Authentication: the credentials are invalid, revoked, or lack permission. Verify the API key and organization ID, or generate new credentials.
              • Incorrect API key provided: the key has a typo, belongs to the wrong organization, or is cached/revoked. Re-check the key or generate a replacement.
              • You must be a member of an organization to use the API: the account has no organization. Create or join one.
              • IP not authorized: the request came from an IP outside the configured allowlist. Send from an authorized IP or update the allowlist.
            """
        case 403:
            return "HTTP 403 Forbidden — Country, region, or territory not supported: API access is geographically restricted from this location. See OpenAI's supported-countries documentation."
        case 404:
            return "HTTP 404 Not Found — the requested endpoint, model, or resource doesn't exist, or isn't available to this account/API key."
        case 429:
            return """
            HTTP 429 Too Many Requests — one of:
              • Rate limit reached for requests: too many requests in the current time window. Reduce request frequency, back off exponentially, and follow any Retry-After header.
              • Slow down: the request rate increased faster than the service can safely handle. Observe Retry-After, reduce rate, and ramp up gradually.
              • Credit balance exhausted: the organization's prepaid credits are used up. Add credits in billing settings.
              • Organization or project spend limit reached: an enforced spend limit was hit. Raise or remove it in organization/project settings.
              • Organization usage limit reached: the OpenAI-assigned monthly usage limit was hit. Request a higher limit or contact OpenAI support.
            """
        case 500:
            return "HTTP 500 Internal Server Error — the server had an error while processing the request. Retry after a brief delay; check OpenAI's status page if it persists."
        case 503:
            return "HTTP 503 Service Unavailable — Model temporarily overloaded: the requested model doesn't have enough capacity right now. Wait per any Retry-After header, retry with a delay, or check OpenAI's status page."
        default:
            return "HTTP \(statusCode) — not one of OpenAI's specifically documented error codes; see https://developers.openai.com/api/docs/guides/error-codes for the current list."
        }
    }

    /// Whether the one-time CSV header (see `logUsageCSV(storyName:usage:)`
    /// below) has already been printed this app launch — a plain `static
    /// var` on this `enum` namespace, same as any other piece of
    /// process-lifetime state would be, reset naturally on the next launch.
    private static var hasLoggedUsageCSVHeader = false

    /// Whether the one-time header for the RUNNING-totals line (see
    /// `logUsageCSV(storyName:usage:)` below) has already been printed
    /// this app launch — kept separate from `hasLoggedUsageCSVHeader`
    /// since the two lines have different columns and are meant to be
    /// pasted into a spreadsheet as two separate tables, not one.
    private static var hasLoggedRunningTotalsCSVHeader = false

    /// This app-launch's running cumulative token totals per story, keyed
    /// by `storyName` — updated by every `logUsageCSV` call so the
    /// `USAGE_CSV_RUNNING:`-tagged line below can show "the story so far"
    /// after every single request, without `AppState`/`Story` having to
    /// be involved (this is pure debug logging — the REAL running totals
    /// this app actually keeps are `Story.totalInputTokens`/
    /// `totalCachedTokens`/`totalCacheWriteTokens`/`totalTokensUsed`,
    /// updated separately by `AppState.addTokenUsage(_:usage:to:)`). Two
    /// stories sharing a name would share one running total here — a
    /// harmless quirk of this being a lightweight, launch-lifetime debug
    /// aid rather than a real per-story-id ledger.
    private static var runningUsageTotals: [String: (inputTokens: Int, cachedTokens: Int, cacheWriteTokens: Int, outputTokens: Int)] = [:]

    /// This app-launch's running cumulative IMAGE-generation totals per
    /// story — kept entirely separate from `runningUsageTotals` above,
    /// same reasoning as `TokenCostEstimator.imageBlendedPricePerMillionTokensUSD`
    /// being its own rate rather than folded into the text rates: an
    /// image call's tokens aren't priced with the cached/cache-write/
    /// ordinary-input split text calls use (OpenAI doesn't document a
    /// per-bucket image-token cache rate the way it does for text), so
    /// there's no honest way to fold an image call's tokens into the text
    /// bucket's cached/net-new accounting — see `logUsageCSV`'s
    /// `isImageGeneration` parameter.
    private static var runningImageTokens: [String: Int] = [:]
    private static var runningImageCostUSD: [String: Double] = [:]

    /// Logs one `AppConfig.logAIUsageCSV`-gated CSV row of token usage for
    /// a single OpenAI call, immediately followed by a second row with
    /// this story's running cumulative totals so far — tagged `USAGE_CSV:`
    /// and `USAGE_CSV_RUNNING:` respectively (alongside the shared
    /// `logTag` every other diagnostic line here uses), so either can be
    /// grepped out of a pasted console log and pasted into its own
    /// spreadsheet table.
    ///
    /// `isImageGeneration` matters: `OpenAICoverArtGenerationService`
    /// calls this same function for its 4 call sites, passing `true` —
    /// image tokens are priced at a completely different rate than text
    /// tokens (see `TokenCostEstimator.imageBlendedPricePerMillionTokensUSD`'s
    /// own doc comment: roughly 2 orders of magnitude more expensive),
    /// and have no documented cached/cache-write discount the way text
    /// tokens do. Pricing an image call's usage with
    /// `estimatedTextCostUSD(...)` — this function's ORIGINAL behavior,
    /// before this parameter existed — silently UNDERstated real cost:
    /// it billed expensive image output tokens at the cheap $20/1M text
    /// output rate instead of the real $30/1M image rate, and any
    /// `cached_tokens` OpenAI happened to report on an image call's usage
    /// object got the steep 90% text-caching discount applied to it with
    /// no evidence that discount actually applies to image calls at all.
    /// Defaults to `false` so every existing text call site (story
    /// fragments, title suggestions, conclusion suggestions) needs no
    /// change.
    ///
    /// `USAGE_CSV:` columns: Story Name,Input Tokens,Cached Tokens,Output
    /// Tokens,Reasoning Tokens,Total Tokens,Estimated Cost — the same six
    /// token columns as before (raw, as OpenAI reported them, regardless
    /// of call kind), plus this one call's own cost — from
    /// `TokenCostEstimator.estimatedTextCostUSD(...)` for a text call, or
    /// `estimatedImageCostUSD(forTokens:)` (off `usage.total_tokens`,
    /// ignoring the cached/cache-write split — same treatment
    /// `ShareExportSheet`'s "Cover art tokens" row already gives image
    /// tokens) for an image one.
    ///
    /// `USAGE_CSV_RUNNING:` columns: Story Name,Cumulative Cached
    /// Tokens,Cumulative Net New Tokens,Cumulative Total Tokens,Cumulative
    /// Estimated Cost — "Cumulative Cached"/"Cumulative Net New" stay
    /// TEXT-only concepts (an image call's tokens fold into "Net New"
    /// only, never "Cached," for the reason above), but "Cumulative
    /// Total Tokens" and "Cumulative Estimated Cost" combine BOTH text
    /// and image usage for this story — this is "the story's real running
    /// cost so far," which should include cover art once it's generated,
    /// not just the text side.
    ///
    /// Prints each header row once per app launch, before its first data
    /// row. A `nil` usage (OpenAI omitted the field entirely — see
    /// `TokenUsageDetail`'s own doc comment) or the flag being off is a
    /// silent no-op for BOTH rows — this is opt-in data collection, not
    /// something that should ever throw or interrupt a call.
    static func logUsageCSV(storyName: String, usage: OpenAIClient.TokenUsageDetail?, isImageGeneration: Bool = false, imageToolUsage: OpenAIClient.ImageToolUsage? = nil, callSite: String = "") {
        guard AppConfig.logAIUsageCSV, let usage else { return }
        let inputTokens = usage.input_tokens ?? 0
        let cachedTokens = usage.input_tokens_details?.cached_tokens ?? 0
        let cacheWriteTokens = usage.input_tokens_details?.cache_write_tokens ?? 0
        let outputTokens = usage.output_tokens ?? 0
        // For a Responses-API cover-art call, `imageToolUsage` is the image
        // model's own usage (reported separately from `usage`, which is the
        // text model's); the cost and token totals below include both.
        let imageToolTotalTokens = imageToolUsage?.combinedTotalTokens ?? 0
        let costUSD = isImageGeneration
            ? TokenCostEstimator.estimatedImageGenerationCostUSD(usage: usage, imageToolUsage: imageToolUsage)
            : TokenCostEstimator.estimatedTextCostUSD(
                inputTokens: inputTokens,
                cachedTokens: cachedTokens,
                cacheWriteTokens: cacheWriteTokens,
                outputTokens: outputTokens
            )

        if !hasLoggedUsageCSVHeader {
            print("\(logTag) USAGE_CSV: Story Name,Input Tokens,Cached Tokens,Cache Write Tokens,Output Tokens,Reasoning Tokens,Total Tokens,Estimated Cost,Image Tool Text Input Tokens,Image Tool Image Input Tokens,Image Tool Output Tokens,Call")
            hasLoggedUsageCSVHeader = true
        }
        // Built in small typed steps: as one expression the compiler could not type-check it in reasonable time.
        let reasoningTokens: Int = usage.output_tokens_details?.reasoning_tokens ?? 0
        let costText: String = String(format: "$%.4f", costUSD)
        var fields: [String] = []
        fields.append(csvField(storyName))
        fields.append(String(inputTokens))
        fields.append(String(cachedTokens))
        fields.append(String(cacheWriteTokens))
        fields.append(String(outputTokens))
        fields.append(String(reasoningTokens))
        fields.append(String(usage.total_tokens))
        fields.append(costText)
        if let tool = imageToolUsage {
            fields.append(String(tool.textInputTokens))
            fields.append(String(tool.imageInputTokens))
            fields.append(String(tool.outputTokens))
        } else {
            fields.append(contentsOf: ["", "", ""])
        }
        fields.append(callSite)
        print("\(logTag) USAGE_CSV: \(fields.joined(separator: ","))")

        if isImageGeneration {
            runningImageTokens[storyName, default: 0] += usage.total_tokens + imageToolTotalTokens
            runningImageCostUSD[storyName, default: 0] += costUSD
        } else {
            var running = runningUsageTotals[storyName] ?? (inputTokens: 0, cachedTokens: 0, cacheWriteTokens: 0, outputTokens: 0)
            running.inputTokens += inputTokens
            running.cachedTokens += cachedTokens
            running.cacheWriteTokens += cacheWriteTokens
            running.outputTokens += outputTokens
            runningUsageTotals[storyName] = running
        }

        let runningText = runningUsageTotals[storyName] ?? (inputTokens: 0, cachedTokens: 0, cacheWriteTokens: 0, outputTokens: 0)
        let runningTextTotalTokens = runningText.inputTokens + runningText.outputTokens
        let runningTextCostUSD = TokenCostEstimator.estimatedTextCostUSD(
            inputTokens: runningText.inputTokens,
            cachedTokens: runningText.cachedTokens,
            cacheWriteTokens: runningText.cacheWriteTokens,
            outputTokens: runningText.outputTokens
        )
        let runningImageTokenCount = runningImageTokens[storyName] ?? 0
        let runningImageCost = runningImageCostUSD[storyName] ?? 0
        let runningCombinedTotalTokens = runningTextTotalTokens + runningImageTokenCount
        // Cached tokens are only ever a text-call concept here (see this
        // function's own doc comment) — an image call's tokens count
        // fully as "net new" rather than diluting what "cached" means.
        let runningNetNewTokens = runningCombinedTotalTokens - runningText.cachedTokens
        let runningCombinedCostUSD = runningTextCostUSD + runningImageCost

        if !hasLoggedRunningTotalsCSVHeader {
            print("\(logTag) USAGE_CSV_RUNNING: Story Name,Cumulative Cached Tokens,Cumulative Net New Tokens,Cumulative Total Tokens,Cumulative Estimated Cost")
            hasLoggedRunningTotalsCSVHeader = true
        }
        let runningFields = [
            csvField(storyName),
            String(runningText.cachedTokens),
            String(runningNetNewTokens),
            String(runningCombinedTotalTokens),
            String(format: "$%.4f", runningCombinedCostUSD),
        ]
        print("\(logTag) USAGE_CSV_RUNNING: \(runningFields.joined(separator: ","))")
    }

    /// Quotes a CSV field per the standard escaping rule (RFC 4180) only
    /// when it actually needs it — a story title can contain commas,
    /// quotation marks, or line breaks, any of which would otherwise
    /// silently corrupt the column alignment once pasted into a
    /// spreadsheet.
    private static func csvField(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") else { return value }
        return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    /// Prints what OpenAI's prompt-cache diagnostics said about one call —
    /// see `OpenAIClient.PromptCacheDiagnostics` and
    /// `OpenAIClient.responsesCompletion(...comparisonResponseID:)`. Gated
    /// on `AppConfig.logPromptCacheDiagnostics`, same as this app's other
    /// debugging log switches — though in practice a caller with that
    /// flag off already passes `comparisonResponseID: nil` (see
    /// `OpenAIResponsesStoryTextGenerationService.callResponses`), so
    /// `diagnostics` comes back nil from OpenAI anyway; the flag check
    /// here is just belt-and-suspenders for any future caller that
    /// forgets to gate the request side. A nil `diagnostics` (no
    /// comparison was requested, or the flag's off) is a silent no-op.
    static func logCacheDiagnostics(storyName: String, callSite: String, diagnostics: OpenAIClient.PromptCacheDiagnostics?) {
        guard AppConfig.logPromptCacheDiagnostics, let diagnostics else { return }
        switch diagnostics.type {
        case "cache_hit":
            print("\(logTag) \(callSite) [\(storyName)]: prompt cache HIT — reusable tokens: \(diagnostics.comparison_reusable_tokens.map(String.init) ?? "n/a").")
        case "cache_miss":
            print("\(logTag) \(callSite) [\(storyName)]: prompt cache MISS — reason: \(diagnostics.reason ?? "unknown"). comparison_reusable_tokens: \(diagnostics.comparison_reusable_tokens.map(String.init) ?? "n/a"), cache_missed_tokens: \(diagnostics.cache_missed_tokens.map(String.init) ?? "n/a").")
        case "comparison_response_not_found":
            print("\(logTag) \(callSite) [\(storyName)]: prompt cache diagnostics unavailable — the comparison response's diagnostic record has expired.")
        default:
            print("\(logTag) \(callSite) [\(storyName)]: prompt cache diagnostics \(diagnostics.type).")
        }
    }
}


// MARK: - Cover-art trace

/// The cover-art trace behind `AppConfig.logCoverArt` (one switch, all of it). Every call is a no-op while the switch is
/// off. Each line carries the same snapshot of the situation it happened in (app state, whether the phone is locked, the
/// network and the radio type), because the questions it answers are "was the phone on 5G, in the background or locked
/// while the request was out?" and "where did the picture go after it came back?".
///
/// Rows go to the support audit log (category `coverlog`, `event` = the stage name, `story_ref` = the first 8 characters
/// of the story id, so Help & Support > Send Audit Log carries them) and, in a DEBUG build, to the Xcode console as
/// `[FamilyRoadShow/CoverArt]`. Never put story text, titles, names or picture bytes in a line: sizes, counts, timings, codes
/// and yes/no facts only.
enum CoverArtLog {
    private static let lock = NSLock()
    private static var started = false
    private static var appStateText = "not-started"
    private static var protectedDataText = "unknown"
    private static var netText = "net=unknown"
    private static var inFlight = 0
    private static var monitor: NWPathMonitor?
    private static let telephony = CTTelephonyNetworkInfo()

    /// Starts watching the app state, the lock state and the network. Called from the main actor, once (later calls do
    /// nothing). Safe to call when the switch is off.
    @MainActor
    static func start() {
        lock.lock()
        if started { lock.unlock(); return }
        started = true
        lock.unlock()

        setAppState(UIApplication.shared.applicationState)
        setProtectedData(UIApplication.shared.isProtectedDataAvailable)
        let center = NotificationCenter.default
        let names: [(Notification.Name, String)] = [
            (UIApplication.didBecomeActiveNotification, "active"),
            (UIApplication.willResignActiveNotification, "inactive"),
            (UIApplication.didEnterBackgroundNotification, "background"),
            (UIApplication.willEnterForegroundNotification, "foreground-returning")
        ]
        for (name, label) in names {
            center.addObserver(forName: name, object: nil, queue: .main) { _ in
                lock.lock(); appStateText = label; lock.unlock()
                if inFlightCount() > 0 { log("app_state_changed", essential: true, "now \(label)") }
            }
        }
        center.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { _ in
            lock.lock(); protectedDataText = "unlocked"; lock.unlock()
            if inFlightCount() > 0 { log("lock_state_changed", essential: true, "phone unlocked (protected files readable)") }
        }
        center.addObserver(forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main) { _ in
            lock.lock(); protectedDataText = "locking"; lock.unlock()
            if inFlightCount() > 0 { log("lock_state_changed", essential: true, "phone locking (protected files will be unreadable)") }
        }

        let pathMonitor = NWPathMonitor()
        pathMonitor.pathUpdateHandler = { path in
            let text = describe(path)
            lock.lock()
            let changed = text != netText
            netText = text
            lock.unlock()
            if changed, inFlightCount() > 0 { log("network_changed", essential: true, "while a cover request is out") }
        }
        pathMonitor.start(queue: DispatchQueue(label: "com.three-coves.familyroadshow.coverartlog.net"))
        monitor = pathMonitor
        log("trace_started", "cover-art trace on")
    }

    private static func inFlightCount() -> Int {
        lock.lock(); defer { lock.unlock() }
        return inFlight
    }

    private static func setAppState(_ state: UIApplication.State) {
        lock.lock(); defer { lock.unlock() }
        switch state {
        case .active: appStateText = "active"
        case .inactive: appStateText = "inactive"
        case .background: appStateText = "background"
        @unknown default: appStateText = "unknown"
        }
    }

    private static func setProtectedData(_ available: Bool) {
        lock.lock(); defer { lock.unlock() }
        protectedDataText = available ? "unlocked" : "locked"
    }

    private static func describe(_ path: NWPath) -> String {
        var kind: [String] = []
        if path.usesInterfaceType(.wifi) { kind.append("wifi") }
        if path.usesInterfaceType(.cellular) { kind.append("cellular") }
        if path.usesInterfaceType(.wiredEthernet) { kind.append("wired") }
        if path.usesInterfaceType(.other) { kind.append("other") }
        let status: String
        switch path.status {
        case .satisfied: status = "up"
        case .unsatisfied: status = "DOWN"
        case .requiresConnection: status = "needs-connection"
        @unknown default: status = "unknown"
        }
        return "net=\(status) \(kind.isEmpty ? "none" : kind.joined(separator: "+")) expensive=\(path.isExpensive ? 1 : 0) constrained=\(path.isConstrained ? 1 : 0)"
    }

    /// The cellular radio type in words ("5G-NR", "5G-NSA", "LTE", ...), or "none" when there is no cellular data.
    private static func radio() -> String {
        guard let values = telephony.serviceCurrentRadioAccessTechnology?.values, !values.isEmpty else { return "none" }
        return values.map { raw -> String in
            switch raw {
            case "CTRadioAccessTechnologyNR": return "5G-NR"
            case "CTRadioAccessTechnologyNRNSA": return "5G-NSA"
            case "CTRadioAccessTechnologyLTE": return "LTE"
            default: return raw.replacingOccurrences(of: "CTRadioAccessTechnology", with: "")
            }
        }.sorted().joined(separator: "/")
    }

    /// The situation right now, in one short string.
    static func snapshot() -> String {
        lock.lock()
        let text = "app=\(appStateText) files=\(protectedDataText) \(netText) radio=\(radio())"
        lock.unlock()
        return text
    }

    /// Marks a cover request as started (so network and lock changes are logged while it is out). Pair with `endRequest`.
    static func beginRequest() {
        lock.lock(); inFlight += 1; lock.unlock()
    }

    static func endRequest() {
        lock.lock(); inFlight = max(0, inFlight - 1); lock.unlock()
    }

    /// Writes one trace line. `stage` is a short snake_case name; `detail` is facts only (no story text, titles or names).
    ///
    /// `essential: true` marks the small set of lines that are ALWAYS written to the audit log, even with
    /// `AppConfig.logCoverArt` off (about six rows for a cover that works, a few more for one that does not): the hero
    /// decision, the request and what came back, any failure with its code, the network at that moment, and the save. Every
    /// other line needs the switch. The Xcode console only prints with the switch on.
    static func log(_ stage: String, story: RoadGame.ID? = nil, type: StoryType? = nil, essential: Bool = false,
                    _ detail: @autoclosure () -> String = "") {
        guard AppConfig.logCoverArt || essential else { return }
        let ref = story.map { String($0.uuidString.prefix(8)) } ?? ""
        let line = "\(detail()) | \(snapshot())"
        if AppConfig.logCoverArt {
            print("[FamilyRoadShow/CoverArt] \(stage) story=\(ref.isEmpty ? "-" : ref) \(line)")
        }
        AuditLog.shared.record(category: "coverlog", event: stage, storyType: AuditLog.label(for: type), story: ref, detail: line)
    }

    /// "1.4 MB (1468210 bytes)" style size.
    static func size(_ bytes: Int) -> String {
        let mb = Double(bytes) / 1_048_576
        return mb >= 0.1 ? String(format: "%.2f MB (%d bytes)", mb, bytes) : "\(bytes) bytes"
    }

    /// A failure in words and codes, without anything the reader wrote: the kind of error, the URL error code when it is
    /// one (for example -1001 timed out, -1005 connection lost, -1009 offline, -999 cancelled), OpenAI's own error code,
    /// and the technical message cut short.
    static func errorText(_ error: Error) -> String {
        func short(_ text: String) -> String { text.count > 220 ? String(text.prefix(220)) + "..." : text }
        if let client = error as? OpenAIClient.ClientError {
            return "client error category=\(client.category) openai_code=\(client.code ?? "-") detail=\(short(client.diagnosticMessage))"
        }
        if error is CancellationError { return "CANCELLED (the task was cancelled)" }
        if let url = error as? URLError { return "URLError \(url.code.rawValue) (\(url.code)) \(short(url.localizedDescription))" }
        if let cover = error as? CoverArtGenerationError { return "cover error: \(short(cover.localizedDescription))" }
        let ns = error as NSError
        return "\(ns.domain) \(ns.code): \(short(error.localizedDescription))"
    }

    /// What a picture is, read from its header without decoding it: "none", or size in bytes, pixel size and format.
    static func describePicture(_ data: Data?) -> String {
        guard let data, !data.isEmpty else { return "none" }
        var text = size(data.count)
        if let source = CGImageSourceCreateWithData(data as CFData, nil) {
            let type = (CGImageSourceGetType(source) as String?) ?? "unknown-type"
            text += ", \(type)"
            if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
               let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int {
                text += ", \(w)x\(h) px"
            } else {
                text += ", no readable size"
            }
        } else {
            text += ", NOT AN IMAGE the system can open"
        }
        return text
    }
}
