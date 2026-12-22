import SwiftUI
import UIKit

struct ShareExportSheet: View {
    var storyID: RoadGame.ID
    /// Opened right after a cover failed to draw (`CustomCoverFlow`): say so above the Draw button.
    var coverJustFailed = false

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @ObservedObject private var coverMaker = CustomCoverArtMaker.shared
    @Environment(\.dismiss) private var dismiss
    /// The Custom Cover Art and Keepsakes plans, for a game with no custom cover and no covers left.
    @State private var showPacks = false
    @State private var coverFailed = false
    @State private var boughtPlan = false
    @State private var showShareCover = false
    /// The keepsake format being previewed and shared.
    @State private var keepsake: KeepsakeLayout?
    /// What the keepsake rows draw their small previews from; made once when the sheet opens.
    @State private var keepsakeContent: KeepsakeContent?

    @State private var pdfURL: URL?
    @State private var isPreparingPDF = false
    @State private var exportError: String?
    /// Markup Mode: the game's saved markup and log as a .txt file, for checking a template.
    @State private var markupURL: URL?

    private var story: RoadGame? { appState.story(with: storyID) }

    /// The line added to the message when the story is shared (the subject of an email is the story's title), followed by
    /// the app's link (`AppStoreLink.appURL`: the website until the app is listed, then the App Store page). Mail makes
    /// the link tappable. The blank lines in front leave room above it for the sender to type their own note.
    private static var createdByLine: String { "\n\n\nCreated by Family Road Show\n\(AppStoreLink.appURL.absoluteString)" }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            if let story {
                HStack {
                    Text("Share")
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
                        CoverArtView(palette: story.coverPalette, coverImageName: story.displayCoverImageName, coverImageData: story.coverImageData, title: story.title, cornerRadius: 12)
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

                        // 1) PDF: the story and its picture on a page. Always free.
                        shareSection("PDF", detail: "The story and its picture, ready to print or send. Always free.") {
                            VStack(spacing: 10) {
                                if let pdfURL {
                                    ShareLink(item: pdfURL, subject: Text(story.title), message: Text(Self.createdByLine)) {
                                        HStack {
                                            Image(systemName: "doc.richtext")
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
                        }

                        // 2) Custom Cover: the custom cover art with the title and a few words, as a picture. Without a
                        // custom cover the button is greyed and the Get/Draw Custom Cover Art button sits above it
                        // (Matt, Dec 22: Share always opens here first; the plans carousel is one tap away).
                        shareSection("Custom Cover", detail: story.coverImageData == nil
                                     ? "Share your game's own custom cover art, with the title and a few words. Available once the game has its custom cover."
                                     : "Your custom cover art with the title and a few words of your own.") {
                            VStack(spacing: 10) {
                                if story.coverImageData == nil { customCoverAction(for: story, showsError: true) }
                                SecondaryPillButton(title: "Share Cover Image", systemImage: "photo") {
                                    showShareCover = true
                                }
                                .disabled(story.coverImageData == nil)
                                .opacity(story.coverImageData == nil ? 0.5 : 1.0)
                            }
                        }

                        // 3) Keepsakes: the cover art and the text laid out together as one picture. Formats come from
                        // `KeepsakeLayouts.all`, so a new one shows up here by itself.
                        // Keepsakes need the game's custom cover art (that's what the in-app purchase buys, Matt Dec 20);
                        // the PDF above works with the default cover.
                        shareSection("Keepsakes", detail: story.coverImageData == nil
                                     ? "Keepsakes put your custom cover art and the game together in one picture. Give this game its own cover to make them, at no extra cost."
                                     : "Your custom cover art and the game laid out together as one picture to share or print.") {
                            VStack(spacing: 10) {
                                if story.coverImageData == nil { customCoverAction(for: story, showsError: false) }
                                ForEach(KeepsakeLayouts.all) { layout in
                                    Button { keepsake = layout } label: {
                                        KeepsakeRow(layout: layout, content: keepsakeContent)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(story.coverImageData == nil)
                                    .opacity(story.coverImageData == nil ? 0.5 : 1)
                                }
                            }
                        }

                        if AppConfig.sillyStoryMarkupMode, let markupURL {
                            ShareLink(item: markupURL, subject: Text("\(story.title) markup and log")) {
                                HStack {
                                    Image(systemName: "highlighter")
                                    Text("Export Markup and Log").fontWeight(.bold)
                                }
                                .font(.wpSans(15.5))
                                .foregroundStyle(WPColor.tealDeep)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, WPMetrics.pillPadding)
                                .overlay(Capsule().stroke(WPColor.tealDeep, lineWidth: 1.5))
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
        .sheet(item: $keepsake) { layout in
            KeepsakeSheet(gameID: storyID, layout: layout)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showPacks, onDismiss: drawIfBought) {
            CoverArtPlansCarousel { boughtPlan = true }
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        }
        .onChange(of: story?.coverImageData) { _, _ in
            // A cover drawn from here: the keepsake previews pick it up.
            if let story { keepsakeContent = KeepsakeContent.make(from: story) }
        }
        .task(id: storyID) {
            if coverJustFailed { coverFailed = true }
            if let story { keepsakeContent = KeepsakeContent.make(from: story) }
            prepareMarkup()
            await preparePDF()
        }
    }

    /// For a game that ended without custom cover art: draw it now with a plan cover, or get a plan.
    @ViewBuilder
    private func customCoverAction(for story: RoadGame, showsError: Bool) -> some View {
        if coverMaker.drawing.contains(story.id) {
            HStack(spacing: 10) {
                ProgressView()
                Text("Customizing your cover art. This takes about a minute.")
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 6)
        } else if CustomCoverArtMaker.isEntitled {
            PrimaryPillButton(title: "Draw Custom Cover Art (\(subscriptionManager.coverArtRemaining) left)",
                              systemImage: "photo.on.rectangle.angled") {
                coverFailed = false
                Task { coverFailed = !(await coverMaker.drawLater(for: story, appState: appState)) }
            }
            if coverFailed && showsError {
                Text("The cover couldn't be drawn, so no cover was used. Check your connection and try again.")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            PrimaryPillButton(title: "Get Custom Cover Art", systemImage: "sparkles") { showPacks = true }
        }
    }

    /// A plan bought from the carousel here: draw this game's cover straight away.
    private func drawIfBought() {
        guard boughtPlan, let story else { return }
        boughtPlan = false
        coverFailed = false
        Task { coverFailed = !(await coverMaker.drawLater(for: story, appState: appState)) }
    }

    /// One way to share: a heading, a line about it, then its buttons.
    private func shareSection<Content: View>(_ title: String, detail: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: title)
            Text(detail)
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Writes the game's saved markup and log (`RoadGame.markupExport`) to a .txt file to share; none for a game without one.
    private func prepareMarkup() {
        guard AppConfig.sillyStoryMarkupMode, let story, let text = story.markupExport else { return }
        let name = (story.templateID ?? "game") + "-markup.txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        if (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil { markupURL = url }
    }

    /// Builds the PDF once, off the main thread — `StoryPDFExporter` only
    /// touches the `Story` value it's handed, so this is safe to run
    /// detached from `AppState`'s `@MainActor` isolation. Kicked off from
    /// `.task` as soon as this sheet appears, so by the time the reader
    /// reaches for "Export PDF" it's normally already sitting there ready.
    private func preparePDF() async {
        guard var story else { return }
        // The PDF is drawn off the main thread, so the default cover is looked up here first.
        story.coverImageName = story.displayCoverImageName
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
        return (cleaned.isEmpty ? "Game" : cleaned) + ".pdf"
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
    private func computedTextCostUSD(for story: RoadGame, totalTextTokens: Int, cachedTokens: Int, cacheWriteTokens: Int) -> Double {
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
    private func tokenUsageDebugPanel(for story: RoadGame) -> some View {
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
        printInfo.jobName = story?.title ?? "Game"

        let controller = UIPrintInteractionController.shared
        controller.printInfo = printInfo
        controller.printingItem = url
        controller.present(animated: true)
    }
}
