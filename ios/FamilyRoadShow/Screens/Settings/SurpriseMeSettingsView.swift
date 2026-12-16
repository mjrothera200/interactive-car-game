import SwiftUI

/// Settings > Surprise Me: what a Surprise Me tap picks from, in the app and in the car. "Anything" is every genre except
/// Children's and Young Adult; "My mix" is the genres ticked here (so a reader who never wants Horror unticks it, and a
/// family can tick Children's). Kept on this phone only (`SurpriseHistory`).
struct SurpriseMeSettingsView: View {
    @State private var usesMix: Bool
    @State private var mix: Set<StoryGenreCategory>
    @State private var showsKeepOneNote = false

    init() {
        let saved = SurpriseHistory.shared.mixCategories
        // My mix always has at least one genre: a mix that was saved empty starts from the "Anything" genres.
        let start = saved.isEmpty ? Self.anythingGenres : saved
        if saved.isEmpty, SurpriseHistory.shared.usesMix { SurpriseHistory.shared.mixCategories = start }
        _usesMix = State(initialValue: SurpriseHistory.shared.usesMix)
        _mix = State(initialValue: start)
    }

    /// The genres "Anything" covers: the starting point for a new mix.
    private static var anythingGenres: Set<StoryGenreCategory> {
        Set(StoryGenreCategory.allCases.filter { SurpriseScope.anything.allows($0) })
    }

    var body: some View {
        SettingsDetailScaffold(title: "Surprise Me") {
            Text("Surprise Me starts a story for you in one tap: from the New Story screen, and from the Surprise Me tab in CarPlay. Choose which genres it picks from for Short and Long Stories.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            DetailCard {
                scopeRow(title: "Anything", detail: "Short and Long Stories: every genre except Children's and Young Adult", isOn: !usesMix, showDivider: true) {
                    usesMix = false
                }
                scopeRow(title: "My mix", detail: "Short and Long Stories: only the genres you tick below", isOn: usesMix, showDivider: false) {
                    if mix.isEmpty { mix = Self.anythingGenres }
                    showsKeepOneNote = false
                    usesMix = true
                }
            }

            Text("My mix applies to Short and Long Stories only. A Mini Story always picks from its six genres: Fantasy, Mystery, Science Fiction, Adventure, Romance and Horror.")
                .font(.wpSans(11.5))
                .foregroundStyle(WPColor.inkFaint)
                .fixedSize(horizontal: false, vertical: true)

            if usesMix {
                SectionLabel(text: "My mix")
                DetailCard {
                    ForEach(Array(StoryGenreCategory.allCases.enumerated()), id: \.element) { index, category in
                        genreRow(category, showDivider: index < StoryGenreCategory.allCases.count - 1)
                    }
                }
                Text(showsKeepOneNote ? "My mix needs at least one genre. To leave it empty, choose Anything instead." : "Tick the genres to include. At least one must stay ticked.")
                    .font(.wpSans(11.5, weight: showsKeepOneNote ? .semibold : .regular))
                    .foregroundStyle(showsKeepOneNote ? WPColor.inkSoft : WPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
                Text("These genres are used for Short and Long Stories only. A Mini Story always picks from its six genres: Fantasy, Mystery, Science Fiction, Adventure, Romance and Horror.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onChange(of: usesMix) { _, value in SurpriseHistory.shared.usesMix = value }
        .onChange(of: mix) { _, value in SurpriseHistory.shared.mixCategories = value }
    }

    private func scopeRow(title: String, detail: String, isOn: Bool, showDivider: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.wpSans(14.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text(detail)
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                    Spacer()
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isOn ? WPColor.amberDeep : WPColor.inkFaint)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                if showDivider { Divider().overlay(WPColor.line) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func genreRow(_ category: StoryGenreCategory, showDivider: Bool) -> some View {
        let isOn = mix.contains(category)
        return Button {
            if isOn {
                // The last ticked genre stays ticked.
                if mix.count > 1 {
                    mix.remove(category)
                    showsKeepOneNote = false
                } else {
                    showsKeepOneNote = true
                }
            } else {
                mix.insert(category)
                showsKeepOneNote = false
            }
        } label: {
            VStack(spacing: 0) {
                HStack {
                    Text(category.rawValue)
                        .font(.wpSans(14.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Spacer()
                    Image(systemName: isOn ? "checkmark.square.fill" : "square")
                        .foregroundStyle(isOn ? WPColor.amberDeep : WPColor.inkFaint)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                if showDivider { Divider().overlay(WPColor.line) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
