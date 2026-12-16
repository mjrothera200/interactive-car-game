import SwiftUI

/// The made-up podcast interview with the hero of a finished story (hidden test feature, `AppConfig.podcastEnabled`).
/// Opened from the Podcast button on the story sheet. There is one episode per story: once it is made it is kept with
/// the story (and shared through iCloud like the story's other extras), and this sheet only shows it. It is text only
/// for now. See the "Family Road Show Podcast Feature Design" doc.
struct PodcastSheet: View {
    var storyID: RoadGame.ID

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var errorMessage: String?

    private var story: RoadGame? { appState.story(with: storyID) }
    private var episode: StoryExtra? { appState.savedPodcast(for: storyID) }
    private var isGenerating: Bool { appState.podcastGenerating.contains(storyID) }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Podcast")
                        .font(.wpSerif(21, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Text(story?.title ?? "")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .lineLimit(2)
                }
                Spacer()
                if let episode, let text = episode.text, !text.isEmpty {
                    ShareLink(item: shareText(for: episode, transcript: text)) {
                        Image(systemName: "square.and.arrow.up").foregroundStyle(WPColor.ink)
                    }
                    .accessibilityLabel("Share transcript")
                    .padding(.trailing, 14)
                }
                Button { dismiss() } label: {
                    Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)

            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 6)
                    .padding(.bottom, 32)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let episode, let text = episode.text, !text.isEmpty {
            transcriptView(episode: episode, text: text)
        } else if isGenerating {
            VStack(spacing: 12) {
                ProgressView()
                Text("Recording your episode…")
                    .font(.wpSerifItalic(15))
                    .foregroundStyle(WPColor.inkSoft)
                Text("This takes a minute or two. You can close this screen; the episode will be waiting here when it is ready.")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkFaint)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 40)
        } else {
            startView
        }
    }

    private var startView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("A funny podcast interview with \(heroFirstName), recorded after the story ended.")
                .font(.wpSerif(16))
                .foregroundStyle(WPColor.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("A host asks \(heroFirstName) what really happened, what \(heroFirstName) was thinking, and what has changed since. You get the transcript to read.")
                .font(.wpSans(13.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Text("Each story gets one episode. Once it is made it stays with the story and cannot be remade.")
                .font(.wpSans(12.5, weight: .semibold))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            if let errorMessage {
                Text(errorMessage)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.error)
                    .fixedSize(horizontal: false, vertical: true)
            }

            PrimaryPillButton(title: errorMessage == nil ? "Make the Podcast" : "Try Again", systemImage: "mic", action: start)
                .padding(.top, 4)
        }
        .padding(.top, 8)
    }

    private func transcriptView(episode: StoryExtra, text: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title = episode.title, !title.isEmpty {
                Text(title)
                    .font(.wpSerif(19, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(lines(of: text).enumerated()), id: \.offset) { _, line in
                lineView(line)
            }
            if AppConfig.logPodcast {
                if let info = testInfo(for: episode) {
                    Text(info)
                        .font(.wpSans(11))
                        .foregroundStyle(WPColor.inkFaint)
                        .padding(.top, 10)
                }
                // Test builds only: empties the episode so a changed prompt can be tried on the same story.
                TextLinkButton(title: "Remove this episode (test only)", color: WPColor.error) {
                    appState.clearPodcastForTesting(for: storyID)
                }
            }
        }
    }

    @ViewBuilder
    private func lineView(_ line: String) -> some View {
        if let (speaker, spoken) = Self.split(line) {
            (Text(speaker.capitalized + ": ")
                .font(.wpSans(13, weight: .bold))
                .foregroundColor(WPColor.amberDeep)
             + Text(spoken)
                .font(.wpSerif(16))
                .foregroundColor(WPColor.ink))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(line)
                .font(.wpSerifItalic(14))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Helpers

    private var heroFirstName: String {
        LocalLLMGuard.firstName(of: story?.heroName ?? "the hero")
    }

    private func lines(of text: String) -> [String] {
        text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// "KIM: I walk toward it slowly." -> ("KIM", "I walk toward it slowly."). Nil for a stage direction or any line
    /// that does not start with a capitalized speaker label.
    private static func split(_ line: String) -> (String, String)? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let label = String(line[..<colon])
        guard !label.isEmpty, label.count <= 24, label == label.uppercased(), label.contains(where: \.isLetter) else { return nil }
        let rest = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (label, rest)
    }

    private func shareText(for episode: StoryExtra, transcript: String) -> String {
        let title = (episode.title ?? "").isEmpty ? "Podcast" : episode.title ?? ""
        return "\(title)\n\n\(transcript)"
    }

    /// One line of test numbers under the transcript while Podcast logging is on.
    private func testInfo(for episode: StoryExtra) -> String? {
        guard let json = episode.details, let data = json.data(using: .utf8),
              let d = try? JSONDecoder().decode(PodcastEpisodeDetails.self, from: data) else { return nil }
        let hostPart = d.host.map { " · host \($0), \(d.turns ?? 0) turns" } ?? ""
        return "Test info: \(d.words) words\(hostPart) · \(String(format: "%.0f", d.seconds)) s · \(d.chained ? "on the story's chain" : "full text") · input \(d.inputTokens) (cached \(d.cachedTokens), cache write \(d.cacheWriteTokens)) · output \(d.outputTokens) (reasoning \(d.reasoningTokens)) · about $\(String(format: "%.3f", d.estimatedCostUSD))"
    }

    private func start() {
        errorMessage = nil
        let id = storyID
        // Not tied to this sheet: closing the sheet must not cancel a request that is already being paid for.
        Task { @MainActor in
            do {
                _ = try await appState.generatePodcast(for: id)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
