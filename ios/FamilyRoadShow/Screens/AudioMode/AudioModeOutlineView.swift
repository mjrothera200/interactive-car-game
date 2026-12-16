import SwiftUI

struct AudioModeOutlineView: View {
    var storyID: RoadGame.ID
    /// The chapter Now Playing is currently showing — highlighted here as
    /// "Now Playing" instead of always assuming it's the last chapter.
    var currentChapterIndex: Int
    var onBack: () -> Void
    /// Jumps Now Playing to the tapped chapter and returns to it.
    var onJumpTo: (Int) -> Void

    @EnvironmentObject private var appState: AppState

    private var story: RoadGame? { appState.story(with: storyID) }

    var body: some View {
        ZStack {
            WPColor.carBg.ignoresSafeArea()

            if let story {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        Button(action: onBack) {
                            Image(systemName: "chevron.left").foregroundStyle(WPColor.carCream)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Story Outline")
                                .font(.wpSerif(21, weight: .semibold))
                                .foregroundStyle(WPColor.carCream)
                            Text("\(story.title) · Audio Only Mode")
                                .font(.wpSans(12))
                                .foregroundStyle(WPColor.carInkFaint)
                        }
                        Spacer()
                    }
                    .padding(.top, 12)

                    VStack(spacing: 8) {
                        ForEach(Array(story.chapters.enumerated()), id: \.offset) { index, chapter in
                            let isCurrent = index == currentChapterIndex
                            Button {
                                onJumpTo(index)
                            } label: {
                                HStack(spacing: 14) {
                                    Text("\(index + 1)")
                                        .font(.wpSerif(14, weight: .semibold))
                                        .foregroundStyle(WPColor.carBg)
                                        .frame(width: 36, height: 36)
                                        .background(isCurrent ? WPColor.carAmber : WPColor.carAmberDeep, in: Circle())

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(chapter.title)
                                            .font(.wpSerif(16.5, weight: .semibold))
                                            .foregroundStyle(WPColor.carCream)
                                        Text(isCurrent ? "Part \(chapter.fragments.count) of \(chapter.fragments.count)" : "\(chapter.fragments.count) \(chapter.fragments.count == 1 ? "part" : "parts")")
                                            .font(.wpSans(12))
                                            .foregroundStyle(WPColor.carInkFaint)
                                    }
                                    Spacer()
                                    if isCurrent {
                                        Text("Now Playing")
                                            .font(.wpSans(10.5, weight: .bold))
                                            .tracking(0.6)
                                            .textCase(.uppercase)
                                            .foregroundStyle(WPColor.carAmber)
                                    } else {
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(WPColor.carInkFaint)
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(isCurrent ? WPColor.carSurfaceHi : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer()
                }
                .padding(.horizontal, 22)
            }
        }
    }
}
