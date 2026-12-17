import SwiftUI

struct SummaryOutlineSheet: View {
    var storyID: RoadGame.ID
    /// True when the sheet opens with the "Story so far" card already expanded (the Welcome Back offer's "Yes").
    var showRecapAtStart: Bool = false
    var onJumpTo: (_ chapterIndex: Int, _ fragmentIndex: Int) -> Void
    var onFinished: () -> Void

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var expandedChapters: Set<Int> = []
    @State private var showEndPrompt = false
    @State private var recapExpanded = false

    private var story: RoadGame? { appState.story(with: storyID) }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            if let story {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Story Outline")
                            .font(.wpSerif(21, weight: .semibold))
                        Text("\(story.title) · \(story.chapterCount) chapters written")
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        // Shown only when a recap was saved for the newest part; without one the list starts where it always did.
                        if AppConfig.recapEnabled, let recap = story.latestRecap, let text = recap.text, !text.isEmpty {
                            recapCard(story: story, recap: recap, text: text)
                        }
                        ForEach(Array(story.chapters.enumerated()), id: \.offset) { ci, chapter in
                            chapterRow(story: story, chapter: chapter, chapterIndex: ci)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 6)
                }

                Button {
                    showEndPrompt = true
                } label: {
                    Text("End the Story")
                        .font(.wpSans(13, weight: .bold))
                        .foregroundStyle(WPColor.inkSoft)
                        .frame(maxWidth: .infinity)
                }
                .padding(.top, 14)
                .padding(.bottom, 30)
                .overlay(Divider().overlay(WPColor.line), alignment: .top)
                .padding(.horizontal, 24)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .onAppear {
            if let lastIndex = appState.story(with: storyID)?.chapters.indices.last {
                expandedChapters = [lastIndex]
            }
            recapExpanded = showRecapAtStart
        }
        .sheet(isPresented: $showEndPrompt) {
            EndStoryCoverPromptSheet(storyID: storyID, onFinished: {
                showEndPrompt = false
                onFinished()
            })
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
    }

    /// "Story so far": a card at the top of the outline, collapsed until it is tapped, that reads out the saved recap.
    @ViewBuilder
    private func recapCard(story: RoadGame, recap: StoryExtra, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { recapExpanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "text.quote")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(WPColor.amberDeep)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Story so far")
                            .font(.wpSerif(15, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text(StoryRecapText.subtitle(story: story, recap: recap))
                            .font(.wpSans(11))
                            .foregroundStyle(WPColor.inkFaint)
                            .lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: recapExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(WPColor.inkFaint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(recapExpanded ? "Hides the recap" : "Shows the recap")

            if recapExpanded {
                Text(text)
                    .font(.wpSerif(15))
                    .foregroundStyle(WPColor.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let line = recap.partLine, !recap.isEndingRecap {
                    Text("Latest part: \(line)")
                        .font(.wpSerifItalic(13))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1))
    }

    @ViewBuilder
    private func chapterRow(story: RoadGame, chapter: Chapter, chapterIndex: Int) -> some View {
        let isExpanded = expandedChapters.contains(chapterIndex)

        VStack(alignment: .leading, spacing: 8) {
            Button {
                if isExpanded { expandedChapters.remove(chapterIndex) } else { expandedChapters.insert(chapterIndex) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(WPColor.inkFaint)

                    Text("\(chapterIndex + 1)")
                        .font(.wpSerif(12, weight: .semibold))
                        .foregroundStyle(WPColor.onAccent)
                        .frame(width: 28, height: 28)
                        .background(WPColor.amberDeep, in: Circle())

                    VStack(alignment: .leading, spacing: 1) {
                        Text(chapter.title)
                            .font(.wpSerif(15, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text("\(chapter.fragments.count) \(chapter.fragments.count == 1 ? "part" : "parts")")
                            .font(.wpSans(11))
                            .foregroundStyle(WPColor.inkFaint)
                    }

                    Spacer()
                }
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(chapter.fragments.enumerated()), id: \.offset) { fi, fragment in
                        Button {
                            onJumpTo(chapterIndex, fi)
                        } label: {
                            HStack(spacing: 10) {
                                Circle().fill(WPColor.inkFaint).frame(width: 6, height: 6)
                                Text(fragment.text)
                                    .font(.wpSerifItalic(13))
                                    .foregroundStyle(WPColor.inkSoft)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.leading, 38)
            }
        }
    }
}
