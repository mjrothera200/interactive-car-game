import SwiftUI

/// A searchable picker over the full `StoryGenreCategory` taxonomy —
/// reused for both Primary Genre (single-select, dismisses on tap) and
/// Secondary Genres (multi-select, a "Done" button confirms) in
/// `OpenAIStorySetupFlow`. Tapping a category's own row selects "just the
/// category" (no subgenre, a deliberately broader choice); tapping one of
/// its listed subgenres narrows to that specific `StoryGenreSelection`.
///
/// Presented as a sheet rather than pushed onto the setup flow's own step
/// sequence — the taxonomy is large enough (16 categories, hundreds of
/// subgenres combined) to want its own focused, searchable surface rather
/// than competing for space with the step it's answering.
struct GenrePickerView: View {
    var isMultiSelect: Bool
    /// When set, this exact category+subgenre combination is hidden from
    /// the list — used by the Secondary Genres picker to hide whatever was
    /// already chosen as Primary Genre. Only the exact combination is
    /// excluded, not the whole category — Primary "Fantasy" alone still
    /// leaves "Fantasy — Grimdark" available as a distinct secondary pick.
    var excluding: StoryGenreSelection? = nil
    /// The genres already chosen that the ones listed must fit with (the primary genre, for the Secondary Genres
    /// picker). With a Children's genre among them, only the genres that suit a Children's story are listed. Empty for
    /// the Primary Genre picker, which lists everything (the setup flow then drops any secondary genre that no longer fits).
    var blendingWith: [StoryGenreSelection] = []
    @Binding var singleSelection: StoryGenreSelection?
    @Binding var multiSelection: [StoryGenreSelection]

    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    /// Which categories the reader has manually expanded to see their
    /// subgenre list — every category starts collapsed (just its "Just
    /// <category>" row and description showing) so 16 categories and
    /// hundreds of subgenres combined don't turn into one overwhelming
    /// wall of rows. Ignored while searching — `isExpanded(_:)` always
    /// shows subgenres then, since a search result set is already
    /// narrowed to what's relevant.
    @State private var expandedCategories: Set<StoryGenreCategory> = []

    /// The genres a choice here must fit with: `blendingWith` plus the other secondary genres already ticked.
    private func others(for selection: StoryGenreSelection) -> [StoryGenreSelection] {
        isMultiSelect ? blendingWith + multiSelection.filter { $0 != selection } : blendingWith
    }

    private func isOffered(_ selection: StoryGenreSelection) -> Bool {
        excluding != selection && selection.isAllowed(among: others(for: selection))
    }

    /// True when a Children's genre is already chosen, so the list is cut down to genres that suit it.
    private var isChildrensRestricted: Bool {
        isMultiSelect && (blendingWith + multiSelection).contains { $0.category == .childrens }
    }

    private func offeredSubgenres(of category: StoryGenreCategory) -> [String] {
        category.subgenres.filter { isOffered(StoryGenreSelection(category: category, subgenre: $0)) }
    }

    private var filteredCategories: [StoryGenreCategory] {
        let offered = StoryGenreCategory.allCases.filter { category in
            isOffered(StoryGenreSelection(category: category, subgenre: nil)) || !offeredSubgenres(of: category).isEmpty
        }
        guard !searchText.isEmpty else { return offered }
        let query = searchText.lowercased()
        return offered.filter { category in
            category.rawValue.lowercased().contains(query) || !matchingSubgenres(of: category).isEmpty
        }
    }

    private func matchingSubgenres(of category: StoryGenreCategory) -> [String] {
        let subgenres = offeredSubgenres(of: category)
        guard !searchText.isEmpty else { return subgenres }
        let query = searchText.lowercased()
        // The category's own name matching (e.g. searching "Horror") shows
        // every one of its subgenres, not just ones that happen to repeat
        // the word "Horror" in their own name.
        if category.rawValue.lowercased().contains(query) { return subgenres }
        return subgenres.filter { $0.lowercased().contains(query) }
    }

    private func isExpanded(_ category: StoryGenreCategory) -> Bool {
        // Searching already narrows each category down to its matching
        // subgenres, so there's nothing to gain from also making the
        // reader expand it by hand — only the manual, no-search case is
        // collapsible.
        !searchText.isEmpty || expandedCategories.contains(category)
    }

    private func toggleExpanded(_ category: StoryGenreCategory) {
        if expandedCategories.contains(category) {
            expandedCategories.remove(category)
        } else {
            expandedCategories.insert(category)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if isChildrensRestricted {
                    Section {
                        Text("Because this is a Children's story, only genres that suit young listeners are shown.")
                            .font(.wpSans(14))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                }
                ForEach(filteredCategories) { category in
                    Section {
                        // Always the first row, always visible even
                        // collapsed — selecting the broader category alone
                        // never requires expanding its subgenre list.
                        row(for: StoryGenreSelection(category: category, subgenre: nil), label: "Just \(category.rawValue)")
                        if isExpanded(category) {
                            ForEach(matchingSubgenres(of: category), id: \.self) { subgenre in
                                row(for: StoryGenreSelection(category: category, subgenre: subgenre), label: subgenre)
                            }
                        }
                    } header: {
                        // The whole header row is the button (a wide, tall target), with a larger genre name and a
                        // pill-shaped "N subgenres" cue, so expanding a genre is easy to hit.
                        if searchText.isEmpty {
                            Button {
                                withAnimation { toggleExpanded(category) }
                            } label: {
                                HStack(spacing: 10) {
                                    Text(category.rawValue)
                                        .font(.wpSans(18, weight: .bold))
                                        .foregroundStyle(WPColor.ink)
                                    Spacer()
                                    HStack(spacing: 6) {
                                        Text("\(offeredSubgenres(of: category).count) subgenres")
                                            .font(.wpSans(15, weight: .semibold))
                                        Image(systemName: isExpanded(category) ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 14, weight: .bold))
                                    }
                                    .foregroundStyle(WPColor.amberDeep)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(WPColor.amberTint, in: Capsule())
                                }
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint(isExpanded(category) ? "Hides the subgenres" : "Shows the subgenres")
                            .textCase(nil)
                        } else {
                            Text(category.rawValue)
                                .font(.wpSans(18, weight: .bold))
                                .foregroundStyle(WPColor.ink)
                                .textCase(nil)
                        }
                    } footer: {
                        if searchText.isEmpty && !isExpanded(category) {
                            Text(category.summary)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $searchText, prompt: "Search genres and subgenres")
            .navigationTitle(isMultiSelect ? "Secondary Genres" : "Primary Genre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(isMultiSelect ? "Done" : "Close") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .tint(WPColor.amberDeep)
    }

    @ViewBuilder
    private func row(for selection: StoryGenreSelection, label: String) -> some View {
        if !isOffered(selection) {
            EmptyView()
        } else {
            Button {
                if isMultiSelect {
                    if let index = multiSelection.firstIndex(of: selection) {
                        multiSelection.remove(at: index)
                    } else {
                        multiSelection.append(selection)
                    }
                } else {
                    singleSelection = selection
                    dismiss()
                }
            } label: {
                HStack {
                    Text(label)
                        .font(.wpSans(14.5, weight: selection.subgenre == nil ? .bold : .regular))
                        .foregroundStyle(WPColor.ink)
                    Spacer()
                    if isSelected(selection) {
                        Image(systemName: "checkmark")
                            .foregroundStyle(WPColor.amberDeep)
                            .fontWeight(.bold)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func isSelected(_ selection: StoryGenreSelection) -> Bool {
        isMultiSelect ? multiSelection.contains(selection) : singleSelection == selection
    }
}
