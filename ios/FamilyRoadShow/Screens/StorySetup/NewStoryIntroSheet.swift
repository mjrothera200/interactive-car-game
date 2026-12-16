import SwiftUI

/// One-time explainer shown the first time a reader opens "Begin Your
/// Story" — sets expectations up front that this form is just a starting
/// point, not a full brief: a few basic details are enough, the story
/// grows fragment by fragment from there, and both the title and cover art
/// are only placeholders for now that can be changed anytime, including
/// right at the end (the one exception: with Myself as the hero, the cover
/// can be made automatically after the first part). Styled to match `AudioModeExplainerView` — the same
/// icon-row layout and a single "Got it" button — so first-time-only
/// guidance reads as one consistent pattern across the app rather than two
/// different UI languages. Shown once ever, tracked in `OnboardingState`.
struct NewStoryIntroSheet: View {
    var onGotIt: () -> Void

    private struct Row: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let subtitle: String
    }

    private let rows: [Row] = [
        Row(icon: "square.and.pencil", title: "Just the basics to start", subtitle: "A theme, a tone, a hero, and a setting — that's all it takes"),
        Row(icon: "sparkles", title: "Your story grows from there", subtitle: "Add an idea each time it's your turn, and AI writes the next part"),
        Row(icon: "photo.on.rectangle", title: "Title and cover art are up to you", subtitle: "Placeholders stand in for both — update either one anytime, including at the end. With Myself as the hero, your cover can be made for you right after the first part")
    ]

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            VStack(spacing: 3) {
                Text("Begin Your Story")
                    .font(.wpSerif(21, weight: .semibold))
                Text("A few details is all it takes to get started")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
            }
            .padding(.bottom, 20)

            VStack(spacing: 16) {
                ForEach(rows) { row in
                    HStack(spacing: 14) {
                        Image(systemName: row.icon)
                            .foregroundStyle(WPColor.tealDeep)
                            .frame(width: 40, height: 40)
                            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.title).font(.wpSans(14, weight: .bold)).foregroundStyle(WPColor.ink)
                            Text(row.subtitle).font(.wpSans(11.5)).foregroundStyle(WPColor.inkSoft)
                        }
                        Spacer()
                    }
                }
            }
            .padding(.bottom, 24)

            PrimaryPillButton(title: "Got it", systemImage: "sparkle", action: onGotIt)

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
    }
}
