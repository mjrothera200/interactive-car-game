import SwiftUI

/// Setup step 3 for Silly Story: pick a shelf. A shelf with no template that suits these players is shown but
/// can't be picked ("Coming soon" while the template library is still being written).
struct SillyStoryCategoryStep: View {
    let players: [Player]
    @Binding var selectedCategory: SillyStoryCategory?
    /// A quick game asks only each story's core words.
    @Binding var quickGame: Bool
    /// Each word has a countdown (`SillyStoryPlayView.wordTimerSeconds`); when it runs out the example word is used.
    @Binding var wordTimer: Bool
    var onContinue: () -> Void

    private let library = SillyStoryTemplateLibrary.shared

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Pick a category")
                        .font(.wpSerif(26, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text("Then spin the wheel for a surprise story, filled with your trip.")
                        .font(.wpSans(13.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .padding(.bottom, 4)

                    ForEach(SillyStoryCategory.shelves(for: players)) { category in
                        let count = library.eligible(in: category, players: players).count
                        CategoryRow(category: category, isSelected: selectedCategory == category, available: count > 0,
                                    note: note(for: category, count: count)) {
                            selectedCategory = category
                        }
                    }

                    Toggle(isOn: $quickGame) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Quick game")
                                .font(.wpSans(15, weight: .bold))
                                .foregroundStyle(WPColor.ink)
                            Text("Fewer silly words to collect.")
                                .font(.wpSans(12.5))
                                .foregroundStyle(WPColor.inkSoft)
                        }
                    }
                    .tint(WPColor.tealDeep)
                    .padding(12)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                    .padding(.top, 6)

                    Toggle(isOn: $wordTimer) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Word Countdown Timer")
                                .font(.wpSans(15, weight: .bold))
                                .foregroundStyle(WPColor.ink)
                            Text("\(SillyStoryPlayView.wordTimerSeconds) seconds for each word, or the host picks one.")
                                .font(.wpSans(12.5))
                                .foregroundStyle(WPColor.inkSoft)
                        }
                    }
                    .tint(WPColor.tealDeep)
                    .padding(12)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }

            PrimaryPillButton(title: "Spin for a Story", systemImage: "arrow.clockwise.circle.fill", action: onContinue)
                .disabled(selectedCategory == nil)
                .opacity(selectedCategory == nil ? 0.45 : 1)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .onAppear {
            // Keep a still-valid pick (coming back from the next screen); otherwise start on the first shelf that works.
            if let picked = selectedCategory, !library.eligible(in: picked, players: players).isEmpty { return }
            selectedCategory = SillyStoryCategory.shelves(for: players).first { !library.eligible(in: $0, players: players).isEmpty }
        }
    }

    private func note(for category: SillyStoryCategory, count: Int) -> String {
        if count > 0 { return count == 1 ? "1 story" : "\(count) stories" }
        return library.templates(in: category).isEmpty ? "Coming soon" : "Not for these ages yet"
    }
}

private struct CategoryRow: View {
    let category: SillyStoryCategory
    let isSelected: Bool
    let available: Bool
    let note: String
    var onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 12) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(available ? WPColor.amberDeep : WPColor.inkFaint)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.displayName)
                        .font(.wpSans(16, weight: .bold))
                        .foregroundStyle(available ? WPColor.ink : WPColor.inkFaint)
                    Text(category.blurb)
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                }
                Spacer(minLength: 0)
                Text(note)
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.inkFaint)
            }
            .padding(12)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
                .stroke(isSelected ? WPColor.amberDeep : WPColor.line, lineWidth: isSelected ? 2 : 1.5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : 0.6)
    }
}
