import SwiftUI

/// The full list of tones and styles, each with a one-line explanation — opened from the Voice step when a reader wants
/// something other than the recommendation. Modeled on `GenrePickerView`: a sheet over the setup flow with a Done button.
///
/// Tones are multi-select (at least one stays selected); style is single-select. Any tap marks the choice as the
/// reader's own (`isCustomized`), so changing the genre later never replaces it. "Use the recommendation" puts both back.
struct ToneStylePickerView: View {
    @Binding var tones: Set<StoryToneDescriptor>
    @Binding var style: StoryStyle?
    @Binding var isCustomized: Bool
    /// Where the recommendation comes from, shown as "Recommended for <genre>".
    var genreName: String
    var recommended: GenreCraftDefaults

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Recommended for \(genreName)")
                            .font(.wpSans(14.5, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text("Tone: \(recommended.tones.map(\.rawValue).joined(separator: ", ")). Style: \(recommended.style.rawValue).")
                            .font(.wpSans(14))
                            .foregroundStyle(WPColor.inkSoft)
                        if isCustomized {
                            Button("Use the recommendation") {
                                tones = Set(recommended.tones)
                                style = recommended.style
                                isCustomized = false
                            }
                            .font(.wpSans(14.5, weight: .bold))
                            .foregroundStyle(WPColor.amberDeep)
                            .padding(.top, 2)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section {
                    ForEach(StoryToneDescriptor.allCases) { tone in
                        optionRow(title: tone.rawValue, definition: tone.definition, isSelected: tones.contains(tone)) {
                            toggle(tone)
                        }
                    }
                } header: {
                    sectionHeader("Tone", note: "The mood of the writing. Pick as many as fit; at least one stays selected.")
                }

                Section {
                    ForEach(StoryStyle.allCases) { option in
                        optionRow(title: option.rawValue, definition: option.definition, isSelected: style == option) {
                            if style != option {
                                style = option
                                isCustomized = true
                            }
                        }
                    }
                } header: {
                    sectionHeader("Style", note: "How the writing sounds: its voice, not what happens in it. Pick one.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Tone and Style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .tint(WPColor.amberDeep)
    }

    private func toggle(_ tone: StoryToneDescriptor) {
        if tones.contains(tone) {
            // Always keep one tone: the story needs a mood to write in.
            guard tones.count > 1 else { return }
            tones.remove(tone)
        } else {
            tones.insert(tone)
        }
        isCustomized = true
    }

    private func sectionHeader(_ title: String, note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.wpSans(18, weight: .bold))
                .foregroundStyle(WPColor.ink)
            Text(note)
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)
        }
        .textCase(nil)
        .padding(.bottom, 4)
    }

    private func optionRow(title: String, definition: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.wpSans(15.5, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text(definition)
                        .font(.wpSans(13.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(WPColor.amberDeep)
                        .fontWeight(.bold)
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
