import SwiftUI

/// Setup step 3 for Silly Story: pick a shelf. A shelf with no template that suits these players is shown but
/// can't be picked ("Coming soon" while the template library is still being written).
struct SillyStoryCategoryStep: View {
    let players: [Player]
    @Binding var selectedCategory: SillyStoryCategory?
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

                    ForEach(SillyStoryCategory.allCases) { category in
                        let count = library.eligible(in: category, players: players).count
                        CategoryRow(category: category, isSelected: selectedCategory == category, available: count > 0,
                                    note: note(for: category, count: count)) {
                            selectedCategory = category
                        }
                    }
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
            selectedCategory = SillyStoryCategory.allCases.first { !library.eligible(in: $0, players: players).isEmpty }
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

/// The end of setup: which story was drawn, for whom, on which trip. Play starts here in step 8.
struct SillyStoryReadyStep: View {
    let template: SillyStoryTemplate
    let trip: Trip?
    let players: [Player]
    /// Who plays each part (see `SillyStoryTemplate.casting`); a part with no player shows its stand-in.
    let casting: [String: Player?]
    var onDrawAgain: (() -> Void)?

    /// Markup Mode only: the template rendered with each word's example (the real words come in play), so the
    /// template can be checked before play exists, and exported.
    @State private var preview: SillyStoryRenderer.Rendering?
    @State private var exportURL: URL?
    @ObservedObject private var flavorStore = SillyStoryFlavorStore.shared

    /// The trip's flavor lists once the on-device model has answered (empty until then: fallbacks fill in).
    private var flavor: SillyStoryFlavor { trip.flatMap { flavorStore.current(for: $0) } ?? SillyStoryFlavor() }
    private var isAskingModel: Bool { trip.map { flavorStore.asking.contains($0.id) } ?? false }

    private var renderer: SillyStoryRenderer {
        SillyStoryRenderer(template: template, trip: trip, players: players, casting: casting, words: [:],
                           askedOf: template.wordAssignments(players, short: false), picks: preview?.picks ?? [:],
                           flavor: flavor, short: false)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: template.category.systemImage)
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(WPColor.amberDeep)
                        .padding(.top, 24)
                    Text("You're playing")
                        .font(.wpSans(14, weight: .semibold))
                        .foregroundStyle(WPColor.inkSoft)
                    Text(template.title)
                        .font(.wpSerif(30, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                        .multilineTextAlignment(.center)
                    if let trip {
                        Label(trip.name, systemImage: "car.fill")
                            .font(.wpSans(14, weight: .semibold))
                            .foregroundStyle(WPColor.tealDeep)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Starring")
                            .font(.wpSans(12, weight: .bold))
                            .foregroundStyle(WPColor.inkFaint)
                        ForEach(template.cast, id: \.key) { member in
                            let player = casting[member.key] ?? nil
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(player?.displayName ?? member.fallback)
                                    .font(.wpSans(14, weight: .bold))
                                    .foregroundStyle(player == nil ? WPColor.inkSoft : WPColor.ink)
                                Text("as " + member.part)
                                    .font(.wpSans(13))
                                    .foregroundStyle(WPColor.inkSoft)
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                    Text("\(template.wordSlots.count) silly words to collect · \(template.category.displayName)")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkFaint)
                    if isAskingModel, let trip {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Adding a little \(trip.to.trimmedText) flavor…")
                                .font(.wpSans(12.5, weight: .semibold))
                                .foregroundStyle(WPColor.tealDeep)
                        }
                    }

                    if AppConfig.sillyStoryMarkupMode, let preview {
                        markupPreview(preview)
                    }
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: 10) {
                PrimaryPillButton(title: "Start the show", systemImage: "play.fill") {}
                    .disabled(true)
                    .opacity(0.45)
                Text("Playing comes in the next step.")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkFaint)
                if let onDrawAgain {
                    SecondaryPillButton(title: "Spin again", systemImage: "arrow.clockwise", action: onDrawAgain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .onAppear { buildPreview() }
        .task {
            // Usually already asked when the trip was picked; this covers a trip whose flavor isn't saved yet.
            if let trip { _ = await flavorStore.flavor(for: trip) }
        }
        .onChange(of: flavor) { _, _ in buildPreview(force: true) }
    }

    private func markupPreview(_ rendering: SillyStoryRenderer.Rendering) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Markup Mode", systemImage: "highlighter")
                    .font(.wpSans(12, weight: .bold))
                    .foregroundStyle(WPColor.inkSoft)
                Spacer()
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("Export Markup", systemImage: "square.and.arrow.up")
                            .font(.wpSans(12.5, weight: .semibold))
                    }
                }
            }
            Text("Preview with each word's example. Green: cast · yellow: player word · blue: trip flavor (src says trip, model or fallback) · purple: choice · orange: trip.")
                .font(.wpSans(11))
                .foregroundStyle(WPColor.inkFaint)
            if let trip {
                Button {
                    Task { _ = await flavorStore.flavor(for: trip, refresh: true) }
                } label: {
                    Label(isAskingModel ? "Asking the model…" : "Ask the model again", systemImage: "arrow.triangle.2.circlepath")
                        .font(.wpSans(12.5, weight: .semibold))
                }
                .disabled(isAskingModel)
            }
            Text(rendering.markupAttributed)
                .font(.wpSans(14))
                .foregroundStyle(WPColor.ink)
                .textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .padding(.top, 8)
    }

    /// Renders once per drawn story (so the random choices hold still) and writes the export file; renders again,
    /// keeping the same choices, when the trip's flavor arrives.
    private func buildPreview(force: Bool = false) {
        guard AppConfig.sillyStoryMarkupMode, preview == nil || force else { return }
        let rendering = renderer.render()
        preview = rendering
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(SillyStoryRenderer.exportFilename(for: template))
        let text = renderer.exportText(rendering, note: "Preview from the setup screen: words are each slot's example.")
        if (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil { exportURL = url }
    }
}
