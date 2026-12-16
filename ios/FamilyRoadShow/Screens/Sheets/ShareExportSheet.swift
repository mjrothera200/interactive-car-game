import SwiftUI
import UIKit

struct ShareExportSheet: View {
    var storyID: Story.ID

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var scope: Scope = .wholeStory
    @State private var showShareCover = false

    @State private var pdfURL: URL?
    @State private var isPreparingPDF = false
    @State private var exportError: String?

    /// The ".wander" file — see `StoryPortableFile` — prepared alongside
    /// the PDF above, from the same `.task(id: storyID)`. Kept entirely
    /// separate from `pdfURL`/`isPreparingPDF`/`exportError`: the two
    /// exports are independent and one failing (a bad write to the temp
    /// directory, say) shouldn't block the other from still offering
    /// itself.
    @State private var wanderFileURL: URL?
    @State private var isPreparingWanderFile = false
    @State private var wanderExportError: String?

    /// Mini Story Markup Mode (debug): the marked-up text file, see `MiniStoryMarkupExport`.
    @State private var markupFileURL: URL?
    @State private var markupExportError: String?

    private enum Scope: String, CaseIterable, Identifiable, Hashable {
        case wholeStory = "Whole Story"
        case thisChapter = "This Chapter"
        var id: String { rawValue }
    }

    private var story: Story? { appState.story(with: storyID) }

    /// The line added to the message when the story is shared (the subject of an email is the story's title), followed by
    /// the app's link (`AppStoreLink.appURL`: the website until the app is listed, then the App Store page). Mail makes
    /// the link tappable. The blank lines in front leave room above it for the sender to type their own note.
    private static var createdByLine: String { "\n\n\nCreated by Family Road Show\n\(AppStoreLink.appURL.absoluteString)" }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            if let story {
                HStack {
                    Text("Share / Export")
                        .font(.wpSerif(21, weight: .semibold))
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)

                ScrollView {
                    VStack(spacing: 20) {
                        Picker("Scope", selection: $scope) {
                            ForEach(Scope.allCases) { s in Text(s.rawValue).tag(s) }
                        }
                        .pickerStyle(.segmented)

                        CoverArtView(palette: story.coverPalette, coverImageName: story.coverImageName, coverImageData: story.coverImageData, title: story.title, cornerRadius: 12)
                            .frame(width: 120, height: 155)
                            .shadow(color: .black.opacity(0.15), radius: 10, y: 6)

                        // No longer lettered onto the cover image itself —
                        // shown as its own text instead, wrapping rather
                        // than truncating.
                        Text(story.title)
                            .font(.wpSerif(16, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        // A picture for Instagram, Facebook, Messages and so on: the generated cover with the title and a few
                        // words from the reader. Only for a real generated cover; the stock theme art is greyed out.
                        VStack(spacing: 6) {
                            SecondaryPillButton(title: "Share Cover Image", systemImage: "photo") {
                                showShareCover = true
                            }
                            .disabled(story.coverImageData == nil)
                            .opacity(story.coverImageData == nil ? 0.55 : 1.0)

                            if story.coverImageData == nil {
                                Text("Available once the story has generated cover art.")
                                    .font(.wpSans(11.5))
                                    .foregroundStyle(WPColor.inkSoft)
                                    .multilineTextAlignment(.center)
                            }
                        }

                        // A ".wander" file is always the WHOLE story — see
                        // `StoryPortableFile`'s own doc comment — so it
                        // makes no sense to offer while "This Chapter" is
                        // selected above; a single chapter has no useful
                        // way to "continue" on its own, cut loose from
                        // everything before it. Hidden entirely rather
                        // than shown disabled, since there's no reading
                        // this scope picker as applying to it at all.
                        if scope == .wholeStory {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("A Family Road Show file keeps the whole story — every chapter, its cover art, and everything the AI needs to keep writing it — in one file you can save, AirDrop, email, or text. Bring it back in with Import on your library screen.")
                                    .font(.wpSans(11.5))
                                    .foregroundStyle(WPColor.inkSoft)

                                if let wanderFileURL {
                                    ShareLink(item: wanderFileURL, subject: Text(story.title), message: Text(Self.createdByLine)) {
                                        HStack {
                                            Image(systemName: "square.and.arrow.up")
                                            Text("Export Story File (.wander)").fontWeight(.bold)
                                        }
                                        .font(.wpSans(15.5))
                                        .foregroundStyle(WPColor.onAccent)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, WPMetrics.pillPadding)
                                        .background(WPColor.tealDeep, in: Capsule())
                                    }
                                } else if isPreparingWanderFile {
                                    HStack(spacing: 8) {
                                        ProgressView()
                                        Text("Preparing story file…")
                                            .font(.wpSans(13, weight: .semibold))
                                            .foregroundStyle(WPColor.inkFaint)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, WPMetrics.pillPadding)
                                } else if let wanderExportError {
                                    VStack(spacing: 8) {
                                        Text(wanderExportError)
                                            .font(.wpSans(12, weight: .semibold))
                                            .foregroundStyle(WPColor.error)
                                            .multilineTextAlignment(.center)
                                        SecondaryPillButton(title: "Try Again", systemImage: "arrow.clockwise") {
                                            Task { await prepareWanderFile() }
                                        }
                                    }
                                }
                            }
                        }

                        VStack(spacing: 10) {
                            if let pdfURL {
                                ShareLink(item: pdfURL, subject: Text(story.title), message: Text(Self.createdByLine)) {
                                    HStack {
                                        Image(systemName: "square.and.arrow.up")
                                        Text("Export PDF").fontWeight(.bold)
                                    }
                                    .font(.wpSans(15.5))
                                    .foregroundStyle(WPColor.onAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, WPMetrics.pillPadding)
                                    .background(WPColor.amberDeep, in: Capsule())
                                }

                                SecondaryPillButton(title: "Print", systemImage: "printer") {
                                    printPDF(url: pdfURL)
                                }
                            } else if isPreparingPDF {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("Preparing PDF…")
                                        .font(.wpSans(13, weight: .semibold))
                                        .foregroundStyle(WPColor.inkFaint)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, WPMetrics.pillPadding)
                            } else if let exportError {
                                VStack(spacing: 8) {
                                    Text(exportError)
                                        .font(.wpSans(12, weight: .semibold))
                                        .foregroundStyle(WPColor.error)
                                        .multilineTextAlignment(.center)
                                    SecondaryPillButton(title: "Try Again", systemImage: "arrow.clockwise") {
                                        Task { await preparePDF() }
                                    }
                                }
                            }
                        }

                        if scope == .wholeStory, MiniStoryMarkupExport.isAvailable(for: story) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("DEBUG: Mini Story markup. A text file of the story with the model's words, the code's values and the stock sentences tagged, plus the case, the prompts, the model's replies and the checks for each part, to share for analysis. Shown only while a Markup Mode switch is on in AppConfig.")
                                    .font(.wpSans(11.5))
                                    .foregroundStyle(WPColor.inkSoft)
                                if let markupFileURL {
                                    ShareLink(item: markupFileURL) {
                                        HStack {
                                            Image(systemName: "square.and.arrow.up")
                                            Text("Export Marked-Up Text (debug)").fontWeight(.bold)
                                        }
                                        .font(.wpSans(15.5))
                                        .foregroundStyle(WPColor.onAccent)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, WPMetrics.pillPadding)
                                        .background(WPColor.inkSoft, in: Capsule())
                                    }
                                } else if let markupExportError {
                                    Text(markupExportError)
                                        .font(.wpSans(12, weight: .semibold))
                                        .foregroundStyle(WPColor.error)
                                }
                            }
                        }

                        if AppConfig.showAITokenUsageDebugInfo {
                            tokenUsageDebugPanel(for: story)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showShareCover) {
            ShareCoverSheet(storyID: storyID)
                .presentationDetents([.large])
        }
        .task(id: storyID) {
            // Both run from the moment this sheet appears, independently
            // (`async let` rather than two sequential `await`s), so
            // neither export waits on the other to finish preparing —
            // whichever the reader reaches for first is ready sooner.
            prepareMarkupFile()
            async let pdf: Void = preparePDF()
            async let wanderFile: Void = prepareWanderFile()
            _ = await (pdf, wanderFile)
        }
    }

    /// Builds the PDF once, off the main thread — `StoryPDFExporter` only
    /// touches the `Story` value it's handed, so this is safe to run
    /// detached from `AppState`'s `@MainActor` isolation. Kicked off from
    /// `.task` as soon as this sheet appears, so by the time the reader
    /// reaches for "Export PDF" it's normally already sitting there ready.
    private func preparePDF() async {
        guard let story else { return }
        isPreparingPDF = true
        exportError = nil

        let generated = await Task.detached(priority: .userInitiated) {
            StoryPDFExporter.makePDF(for: story)
        }.value

        isPreparingPDF = false
        guard let generated else {
            exportError = "Couldn't prepare the PDF. Try again."
            return
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(pdfFilename(for: story.title))
        do {
            try generated.write(to: url, options: .atomic)
            pdfURL = url
        } catch {
            exportError = "Couldn't save the PDF. Try again."
        }
    }

    private func pdfFilename(for title: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " -_"))
        let cleaned = String(String.UnicodeScalarView(title.unicodeScalars.filter { allowed.contains($0) }))
            .trimmingCharacters(in: .whitespaces)
        return (cleaned.isEmpty ? "Story" : cleaned) + ".pdf"
    }

    /// Writes the Mini Story Markup Mode text file (see `MiniStoryMarkupExport`) when a switch is on. Plain string work,
    /// quick enough to do on the main actor.
    private func prepareMarkupFile() {
        guard let story, MiniStoryMarkupExport.isAvailable(for: story) else { return }
        markupExportError = nil
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(MiniStoryMarkupExport.filename(for: story.title))
        do {
            try MiniStoryMarkupExport.text(for: story).write(to: url, atomically: true, encoding: .utf8)
            markupFileURL = url
        } catch {
            markupExportError = "Couldn't prepare the marked-up text. Try again."
        }
    }

    /// Builds the ".wander" export once — see `StoryPortableFile` for the
    /// format itself. Plain JSON encoding of one `Story` (including its
    /// base64 cover art), so unlike `preparePDF()` above this doesn't
    /// strictly need `Task.detached` to stay off the main thread, but does
    /// it anyway: a very long story's full text plus a multi-megabyte
    /// generated cover image is still enough work to not want blocking a
    /// UI-driven `@MainActor` method on, and it costs nothing to be
    /// consistent with the PDF path here.
    private func prepareWanderFile() async {
        guard let story else { return }
        isPreparingWanderFile = true
        wanderExportError = nil

        let data = await Task.detached(priority: .userInitiated) {
            try? StoryPortableFile(story: story).encoded()
        }.value

        isPreparingWanderFile = false
        guard let data else {
            wanderExportError = "Couldn't prepare the story file. Try again."
            return
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(StoryPortableFile.filename(for: story.title))
        do {
            try data.write(to: url, options: .atomic)
            wanderFileURL = url
        } catch {
            wanderExportError = "Couldn't save the story file. Try again."
        }
    }

    /// The precise per-bucket text cost for `story` when it tracked a
    /// real usage breakdown, falling back to the old single-blended-rate
    /// estimate otherwise (a story saved before `totalInputTokens`
    /// existed, or built entirely under a provider that never reports
    /// one) — see `TokenCostEstimator.estimatedTextCostUSD(...)`'s own
    /// doc comment.
    ///
    /// Deliberately a plain helper function, NOT inlined as an `if/else`
    /// directly inside `tokenUsageDebugPanel(for:)` below: that function
    /// is `@ViewBuilder`, and Swift's result-builder transform applies to
    /// every top-level `if` in its body, not just ones that produce a
    /// `View` — an `if/else` there whose branches only assign to a
    /// `Double` still gets wrapped via `buildEither`, and since neither
    /// branch's value conforms to `View`, that fails to compile with
    /// "Type '()' cannot conform to 'View'". Any non-View control flow
    /// needed inside a `@ViewBuilder` body has to live in an ordinary
    /// function (or an immediately-invoked closure) like this one, never
    /// as a bare statement in the builder's own body.
    private func computedTextCostUSD(for story: Story, totalTextTokens: Int, cachedTokens: Int, cacheWriteTokens: Int) -> Double {
        guard let inputTokens = story.totalInputTokens else {
            return TokenCostEstimator.estimatedCostUSD(forTokens: totalTextTokens)
        }
        return TokenCostEstimator.estimatedTextCostUSD(
            inputTokens: inputTokens,
            cachedTokens: cachedTokens,
            cacheWriteTokens: cacheWriteTokens,
            outputTokens: totalTextTokens - inputTokens
        )
    }

    /// Debug-only panel showing this story's accumulated AI token usage and
    /// its estimated dollar cost — see `AppConfig.showAITokenUsageDebugInfo`
    /// for why this exists and why it's meant to be removed (or flipped
    /// off) before a real release. Deliberately plain/unstyled compared to
    /// the rest of this sheet, so it reads as a developer readout rather
    /// than a polished feature.
    ///
    /// Splits text tokens into Cached/Net New/Total (rather than one
    /// "Text tokens" row, as this used to show) now that
    /// `Story.totalCachedTokens`/`totalCacheWriteTokens`/
    /// `totalInputTokens` track OpenAI's real usage breakdown for a story
    /// whose calls went through `OpenAIResponsesStoryTextGenerationService`
    /// (confirmed actually hitting the cache — see
    /// `AppConfig.logPromptCacheDiagnostics`). "Net New" is `total -
    /// cached`: everything NOT reused from the cache at the steep
    /// discount (ordinary input, any cache-write tokens, and all output
    /// tokens) — same definition `OpenAIDiagnostics`'s
    /// `USAGE_CSV_RUNNING:` log line uses, so the two stay comparable. A
    /// story saved before this breakdown existed (`totalInputTokens ==
    /// nil`) shows 0 cached/all net-new and falls back to the old
    /// single-blended-rate cost — see `computedTextCostUSD(...)` above.
    @ViewBuilder
    private func tokenUsageDebugPanel(for story: Story) -> some View {
        let totalTextTokens = story.totalTokensUsed ?? 0
        let cachedTokens = story.totalCachedTokens ?? 0
        let cacheWriteTokens = story.totalCacheWriteTokens ?? 0
        let netNewTextTokens = totalTextTokens - cachedTokens
        let imageTokens = story.totalImageTokensUsed ?? 0

        // Precise per-bucket pricing when this story tracked a real usage
        // breakdown; the old single-blended-rate estimate otherwise — see
        // `computedTextCostUSD(for:totalTextTokens:cachedTokens:cacheWriteTokens:)`.
        let textCost = computedTextCostUSD(for: story, totalTextTokens: totalTextTokens, cachedTokens: cachedTokens, cacheWriteTokens: cacheWriteTokens)
        let cachedCost = Double(cachedTokens) / 1_000_000 * TokenCostEstimator.cachedInputRatePerMillionUSD
        // The precise running cost (text model + image model priced
        // separately) when this story tracked it; the blended-rate estimate
        // for a story saved before that existed.
        let imageCost = story.totalImageCostUSD ?? TokenCostEstimator.estimatedImageCostUSD(forTokens: imageTokens)
        let totalCostString = String(format: "$%.4f", textCost + imageCost)

        VStack(alignment: .leading, spacing: 6) {
            Text("DEBUG: AI Usage")
                .font(.wpSans(11, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
                .textCase(.uppercase)

            tokenUsageDebugRow(label: "Cached tokens", value: "\(cachedTokens)", cost: String(format: "$%.4f", cachedCost))
            tokenUsageDebugRow(label: "Net new tokens", value: "\(netNewTextTokens)", cost: String(format: "$%.4f", textCost - cachedCost))
            tokenUsageDebugRow(label: "Total text tokens", value: "\(totalTextTokens)", cost: String(format: "$%.4f", textCost))
            tokenUsageDebugRow(label: "Cover art tokens", value: "\(imageTokens)", cost: String(format: "$%.4f", imageCost))

            Divider().overlay(WPColor.line)

            HStack {
                Text("Total estimated cost")
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                Text(totalCostString)
                    .font(.wpSans(13, weight: .bold))
                    .foregroundStyle(WPColor.ink)
            }

            Text("Cached text tokens are priced at OpenAI's steep prompt-caching discount; net-new text and cover-art tokens each at their own real rate — see TokenCostEstimator. Debug-only; see AppConfig.showAITokenUsageDebugInfo. Not shown to end users.")
                .font(.wpSans(10))
                .foregroundStyle(WPColor.inkFaint)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.inkFaint.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }

    /// One "label — count — per-category cost" row in the debug panel
    /// above, factored out since the text and cover-art rows are otherwise
    /// identical apart from their numbers.
    private func tokenUsageDebugRow(label: String, value: String, cost: String) -> some View {
        HStack {
            Text(label)
                .font(.wpSans(13))
                .foregroundStyle(WPColor.ink)
            Spacer()
            Text(value)
                .font(.wpSans(13, weight: .semibold))
                .foregroundStyle(WPColor.ink)
            Text(cost)
                .font(.wpSans(12))
                .foregroundStyle(WPColor.inkFaint)
                .frame(width: 72, alignment: .trailing)
        }
    }

    private func printPDF(url: URL) {
        guard UIPrintInteractionController.canPrint(url) else { return }
        let printInfo = UIPrintInfo(dictionary: nil)
        printInfo.outputType = .general
        printInfo.jobName = story?.title ?? "Story"

        let controller = UIPrintInteractionController.shared
        controller.printInfo = printInfo
        controller.printingItem = url
        controller.present(animated: true)
    }
}
