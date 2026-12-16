import SwiftUI

/// The "story so far" recap OpenAI wrote with the newest part, shown in a sheet. It is opened from the "Story so far"
/// link on the turn screen (`AddInputSheet`), which only offers it when `Story.hasRecap` is true. The recap is read from
/// the story's saved "recap" Extras (see `Story.latestRecap`); nothing is written or waited for here, so it opens at
/// once. The Outline shows the same recap as an expandable card (`SummaryOutlineSheet`).
///
/// Tolerant of a missing recap: if the sheet is ever opened without one (it was just replaced by a sync, say) it shows
/// nothing and closes itself rather than showing an empty box, an error or a spinner.
struct RecapSheet: View {
    var storyID: RoadGame.ID

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    private var story: RoadGame? { appState.story(with: storyID) }

    /// The recap saved for the newest part, with its text; nil when there is none.
    private var recap: (text: String, extra: StoryExtra)? {
        guard let extra = story?.latestRecap, let text = extra.text, !text.isEmpty else { return nil }
        return (text, extra)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            if let recap, let story {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Story so far")
                            .font(.wpSerif(21, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text(StoryRecapText.subtitle(story: story, recap: recap.extra))
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkSoft)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                    }
                    .accessibilityLabel("Close")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(recap.text)
                            .font(.wpSerif(16))
                            .foregroundStyle(WPColor.ink)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)

                        if let line = recap.extra.partLine, !recap.extra.isEndingRecap {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Latest part")
                                    .font(.wpSans(11, weight: .bold))
                                    .textCase(.uppercase)
                                    .foregroundStyle(WPColor.inkFaint)
                                Text(line)
                                    .font(.wpSerifItalic(15))
                                    .foregroundStyle(WPColor.inkSoft)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.top, 6)
                    .padding(.bottom, 32)
                }
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .onAppear { if recap == nil { dismiss() } }
    }
}

/// Small wording helpers shared by the places that show a recap.
enum StoryRecapText {
    /// "The Lantern · through part 4", or "The Lantern · the whole story" for the ending's recap.
    static func subtitle(story: RoadGame, recap: StoryExtra) -> String {
        if recap.isEndingRecap { return "\(story.title) · the whole story" }
        let part = recap.builtFromPartCount ?? story.fragmentCount
        return "\(story.title) · through part \(part)"
    }
}
