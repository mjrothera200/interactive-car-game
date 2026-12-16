import SwiftUI

struct StoryCardView: View {
    var story: Story

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverArtView(palette: story.coverPalette, coverImageName: story.coverImageName, coverImageData: story.coverImageData, title: story.title)
                .aspectRatio(0.78, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) { statusBadge.padding(8) }

            // Wraps to two lines instead of truncating to one — every
            // title in the app is capped at Story.maxTitleLength
            // characters (see CoverArtEditorSheet and the AI title
            // suggestions), specifically so two lines at this width is
            // always enough to show the whole thing.
            Text(story.title)
                .font(.wpSerif(13.5, weight: .semibold))
                .foregroundStyle(WPColor.ink)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 4) {
                Text(story.genreDisplayName)
                Text("·")
                Text("\(story.chapterCount) ch")
            }
            .font(.wpSans(11, weight: .semibold))
            .foregroundStyle(WPColor.inkFaint)

            if story.isMultiUser, !story.collaborators.isEmpty {
                HStack(spacing: -6) {
                    ForEach(story.collaborators.prefix(3)) { collaborator in
                        Text(collaborator.initials)
                            .font(.wpSans(9, weight: .bold))
                            .foregroundStyle(WPColor.onAccent)
                            .frame(width: 20, height: 20)
                            .background(WPColor.tealDeep, in: Circle())
                            .overlay(Circle().stroke(WPColor.cream, lineWidth: 1.5))
                    }
                }
                .padding(.top, 2)
            }
        }
        .contentShape(Rectangle())
    }

    /// Small pill overlaid on the cover art so a story's status is visible
    /// right from the library grid, without opening it. Sits at the lower right, away from the faces that usually
    /// fill the upper part of a cover.
    private var statusBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: story.isComplete ? "checkmark.circle.fill" : "pencil.circle.fill")
            Text(story.isComplete ? "Complete" : "Active")
        }
        .font(.wpSans(9.5, weight: .bold))
        .foregroundStyle(WPColor.onAccent)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(story.isComplete ? WPColor.tealDeep : WPColor.amberDeep, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
    }
}
