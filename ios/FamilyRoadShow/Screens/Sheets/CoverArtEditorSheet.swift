import SwiftUI
import PhotosUI
import UIKit

/// Lets the reader propose a new title and/or new cover art, review it
/// side by side against the story's current title/cover, and only commit
/// it to the story by tapping Save — nothing here touches `AppState` until
/// then. Checking "New Title" immediately fetches AI suggestions (typing
/// your own is always fine too); checking "New Cover Art" reveals a source
/// choice — "From the Story" generates on demand via its own button,
/// "From a Photo" generates automatically the moment a photo finishes
/// loading. Generation only ever updates the "Proposed" preview at the
/// top; Save is what makes it permanent.
///
/// "From a Photo" is hidden for the 1.0 release
/// (`AppConfig.coverArtPhotoUploadEnabled` — see `coverSourcePickerActive`)
/// — "New Cover Art" goes straight to "From the Story" with no source
/// picker shown. All the photo-path code stays in place underneath, ready
/// to switch back on later.
struct CoverArtEditorSheet: View {
    var storyID: RoadGame.ID

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    private enum CoverSource { case story, photo }

    // Both start unchecked — nothing is proposed until the reader opts in.
    @State private var wantsTitle = false
    @State private var wantsCoverArt = false
    @State private var coverSource: CoverSource = .story

    @State private var titleText: String = ""
    @State private var suggestedTitles: [String] = []
    @State private var isFetchingTitles = false

    /// The proposed cover image, held only in memory until Save — nil means
    /// "no proposed change," and the Proposed preview falls back to the
    /// story's own current art.
    @State private var proposedCoverImageData: Data?
    @State private var isGeneratingCover = false
    /// The current phase from `progressPhases` (e.g. "Almost there") —
    /// bare, undecorated text; every place that shows it (the image
    /// overlay, the "Generate" button, the photo-path status line) adds
    /// its own surrounding words/ellipsis, so this one value drives all
    /// three consistently. Set by `startStatusCycle()`.
    @State private var statusMessage: String = ""
    @State private var statusCycleTask: Task<Void, Never>?

    @State private var pickedItem: PhotosPickerItem?
    @State private var pickedPhotoData: Data?
    @State private var photoLoadError: String?

    @State private var isSaving = false
    @State private var errorMessage: String?
    /// True when the last generation failed because the cover art credit is used up (offers the upgrade screen).
    @State private var outOfCredits = false
    @State private var showUpgradePlans = false

    /// "Myself" stories only (see `Story.heroIsSelf`): whether THIS cover is painted from the reader's selfie. On by
    /// default; the reader can turn it off here for this one cover.
    @State private var useSelfieForThisCover = true
    /// True when the last attempt used the selfie and OpenAI could not make the cover (a blocked or failed photo
    /// request): the sheet then offers "Generate without my photo". A failed attempt does not use up the story's one cover.
    @State private var selfieAttemptFailed = false

    private var story: RoadGame? { appState.story(with: storyID) }

    /// The reader has a selfie they allowed to be shared and this story's hero is Myself, so the cover would use it.
    private var selfieIsAvailableForCover: Bool { appState.coverWouldUseSelfie(for: storyID) }

    /// How many cover-art generations this story has left before hitting
    /// `AppConfig.maxCoverArtGenerationsPerStory` — "From the Story" and
    /// "Upload a Photo" draw from the same shared count (see
    /// `Story.coverArtGenerationCount`). Falls back to the full cap when
    /// the story can't be found, same "don't block on a missing story"
    /// posture as the rest of this sheet.
    private var coverArtGenerationsRemaining: Int {
        appState.coverArtGenerationsRemaining(for: storyID)
    }

    /// The same count without the repair `AppState.coverArtGenerationsRemaining` applies (a counted generation whose
    /// picture never reached the story): true when the story's cap is really used up. A generation that has just come
    /// back is saved at once only in that case.
    private var capIsUsedUp: Bool {
        (story?.coverArtGenerationCount ?? 0) >= AppConfig.maxCoverArtGenerationsPerStory
    }

    private var isCoverArtCapReached: Bool { coverArtGenerationsRemaining <= 0 }

    /// Short phase labels cycled while a cover generation is in flight, so
    /// an image call that can legitimately take a couple of minutes (see
    /// `OpenAIClient.requestTimeoutInterval`) still feels alive instead of
    /// looking stuck. Shown two ways from the same source: alone, with a
    /// trailing "…", in the status overlay on the Proposed cover art
    /// (`statusOverlayText`); and appended after "Generating…" in the
    /// "Generate from the Story" button's own title while it's running
    /// (`generateButtonTitle`, e.g. "Generating… Almost there") and in the
    /// "From a Photo" status line, so the reader can tell things are still
    /// progressing without needing to look at the image at all. Holds on
    /// the last phase rather than looping back to the first.
    private static let progressPhases = [
        "Getting started",
        "Be patient",
        "Still working on it",
        "Almost there"
    ]

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            if let story {
                header
                comparisonPreview(story: story)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        optionsSection

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.wpSans(11.5, weight: .semibold))
                                .foregroundStyle(WPColor.error)
                                .multilineTextAlignment(.leading)
                        }

                        if outOfCredits {
                            CoverArtOutOfCreditsNotice { showUpgradePlans = true }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
                }
                .sheet(isPresented: $showUpgradePlans) {
                    UpgradePlansSheet()
                        .presentationDetents([.large])
                }

                PrimaryPillButton(
                    title: isSaving ? "Saving…" : (isFinishState ? "Finish" : "Save"),
                    systemImage: "checkmark"
                ) {
                    if isFinishState {
                        finish()
                    } else {
                        save()
                    }
                }
                .padding(.horizontal, 24)
                .disabled(isFinishState ? (isSaving || isFetchingTitles) : (!canSave || isSaving))

                Text(isFinishState
                     ? "Your cover art is already saved. Change the title above if you'd like, then Finish."
                     : "Choose Title, Cover Art, or both, review the Proposed preview above, then Save to make it permanent.")
                    .font(.wpSans(10.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 40)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .onAppear {
            CoverArtLog.log("editor_opened", story: storyID, type: story?.storyType,
                            "generations left=\(coverArtGenerationsRemaining); raw count=\(story?.coverArtGenerationCount ?? 0); story cover: \(CoverArtLog.describePicture(story?.coverImageData)); row says saved=\(isCoverArtCapReached); selfie would be used=\(selfieIsAvailableForCover); out of credits shown=\(outOfCredits); a request is already running here=\(isGeneratingCover)")
            titleText = story?.title ?? ""
            // Titles already fetched for this story are shown straight away
            // (no second request); see `AppState.suggestTitles(for:)`.
            if let saved = story?.generatedTitleSuggestions, !saved.isEmpty { suggestedTitles = saved }
        }
        .onDisappear {
            CoverArtLog.log("editor_closed", story: storyID, type: story?.storyType, essential: isGeneratingCover || proposedCoverImageData != nil,
                            "request still running=\(isGeneratingCover); a picture waiting unsaved=\(proposedCoverImageData != nil ? CoverArtLog.describePicture(proposedCoverImageData) : "none"); story cover: \(CoverArtLog.describePicture(story?.coverImageData)); raw count=\(story?.coverArtGenerationCount ?? 0)")
            statusCycleTask?.cancel()
        }
        .onChange(of: wantsTitle) { _, isOn in
            if isOn && suggestedTitles.isEmpty && !isFetchingTitles {
                fetchTitleSuggestions()
            }
        }
        .onChange(of: pickedItem) { _, newItem in
            guard let newItem else { return }
            photoLoadError = nil
            pickedPhotoData = nil
            Task {
                guard let data = try? await newItem.loadTransferable(type: Data.self),
                      let normalized = normalizedPNGData(from: data) else {
                    photoLoadError = "Couldn't read that photo. Try a different one."
                    return
                }
                pickedPhotoData = normalized
                // "From a Photo" generates the instant the photo is ready —
                // no separate Generate tap, unlike "From the Story" below.
                generateCoverFromPhoto(normalized)
            }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var header: some View {
        HStack(alignment: .top) {
            Text("Cover Art and Title").font(.wpSerif(21, weight: .semibold))
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark").foregroundStyle(WPColor.ink)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    /// The story's current title/cover next to whatever's been proposed so
    /// far — the whole point of not auto-saving is that this stays visible
    /// while the reader tries things, so it's the first thing under the
    /// header rather than tucked away.
    @ViewBuilder
    private func comparisonPreview(story: RoadGame) -> some View {
        HStack(spacing: 14) {
            VStack(spacing: 6) {
                Text("Current")
                    .font(.wpSans(10, weight: .bold))
                    .textCase(.uppercase)
                    .foregroundStyle(WPColor.inkFaint)
                CoverArtView(palette: story.coverPalette, coverImageName: story.displayCoverImageName, coverImageData: story.coverImageData, title: story.title, cornerRadius: 12)
                    .frame(width: 104, height: 134)
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                Text(story.title)
                    .font(.wpSans(11, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }

            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WPColor.inkFaint)

            VStack(spacing: 6) {
                Text("Proposed")
                    .font(.wpSans(10, weight: .bold))
                    .textCase(.uppercase)
                    .foregroundStyle(hasProposedChanges ? WPColor.amberDeep : WPColor.inkFaint)
                ZStack {
                    CoverArtView(
                        palette: story.coverPalette,
                        coverImageName: proposedCoverImageData == nil ? story.displayCoverImageName : nil,
                        coverImageData: proposedCoverImageData ?? story.coverImageData,
                        title: proposedTitle,
                        cornerRadius: 12
                    )
                    .frame(width: 104, height: 134)
                    .shadow(color: .black.opacity(0.2), radius: 10, y: 6)
                    .opacity(isGeneratingCover ? 0.4 : 1)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(hasProposedChanges ? WPColor.amberDeep : .clear, lineWidth: 2)
                    )

                    if isGeneratingCover {
                        VStack(spacing: 6) {
                            ProgressView()
                            // `.frame(maxWidth:)` here, sized so this plus
                            // its own `.padding(.horizontal, 8)` below
                            // never exceeds the 104pt cover art frame this
                            // overlay sits on top of, is what actually
                            // keeps this wrapping to multiple lines INSIDE
                            // the image instead of overflowing past its
                            // edges — `.multilineTextAlignment(.center)`
                            // alone only controls alignment once text
                            // wraps, it doesn't force the wrap to happen.
                            Text("\(statusMessage)…")
                                .font(.wpSans(9.5, weight: .bold))
                                .foregroundStyle(WPColor.overImage)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: 88)
                                .shadow(color: .black.opacity(0.35), radius: 3)
                        }
                        .padding(.horizontal, 8)
                    }
                }
                Text(proposedTitle)
                    .font(.wpSans(11, weight: .semibold))
                    .foregroundStyle(hasProposedChanges ? WPColor.ink : WPColor.inkSoft)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var optionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "What Would You Like to Change?")
                .padding(.bottom, 2)

            optionRow(
                isOn: $wantsTitle,
                icon: "textformat",
                title: "New Title",
                subtitle: "AI suggests a title based on the story so far"
            )
            if wantsTitle {
                titleReveal
            }

            optionRow(
                isOn: $wantsCoverArt,
                icon: "photo.on.rectangle",
                title: "New Cover Art",
                // With the cap at 1 (`AppConfig.maxCoverArtGenerationsPerStory`),
                // there's no partial-progress state left to describe here —
                // just "not generated yet" vs. "already generated."
                subtitle: isCoverArtCapReached
                    ? "Cover Art saved to Story"
                    : "Let AI reimagine your cover"
            )
            if wantsCoverArt {
                coverSourcePicker
            }
        }
    }

    /// The editable title field and its suggestion chips — nested under the
    /// "New Title" row and only shown while it's checked. Checking the row
    /// (see `onChange(of: wantsTitle)`) kicks off the AI suggestion fetch
    /// right away; editing here, or tapping a chip, only ever updates
    /// `titleText` — the Proposed preview above reflects it live, but
    /// nothing reaches the story until Save.
    @ViewBuilder
    private var titleReveal: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Story title", text: $titleText)
                .font(.wpSerif(16, weight: .semibold))
                .foregroundStyle(WPColor.ink)
                .submitLabel(.done)
                .onChange(of: titleText) { _, newValue in
                    if newValue.count > RoadGame.maxTitleLength {
                        titleText = String(newValue.prefix(RoadGame.maxTitleLength))
                    }
                }
                .padding(12)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))

            Text("\(titleText.count)/\(RoadGame.maxTitleLength)")
                .font(.wpSans(10.5))
                .foregroundStyle(WPColor.inkFaint)
                .frame(maxWidth: .infinity, alignment: .trailing)
            InputSafetyNotice(labels: InputSafety.blockedLabels([("title", titleText)]))

            if isFetchingTitles {
                HStack(spacing: 6) {
                    ProgressView()
                    Text("Fetching ideas…")
                        .font(.wpSans(11, weight: .semibold))
                        .foregroundStyle(WPColor.inkFaint)
                }
                .padding(.top, 2)
            } else if !suggestedTitles.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(suggestedTitles, id: \.self) { suggestion in
                            Button {
                                titleText = suggestion.truncatedTitle()
                            } label: {
                                SuggestionChip(title: suggestion)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.leading, 50)
        .padding(.top, 2)
    }

    @ViewBuilder
    private var coverSourcePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            if coverArtGenerationsRemaining == 1 {
                lastGenerationWarning
            }
            if isCoverArtCapReached {
                coverArtCapReachedMessage
            } else {
                coverSourcePickerActive
            }
        }
        .padding(.leading, 50)
        .padding(.top, 2)
    }

    /// Shown before the reader's only cover-art generation this story
    /// (`coverArtGenerationsRemaining == 1`, i.e. none used yet — cap is
    /// `AppConfig.maxCoverArtGenerationsPerStory` = 1), so they know
    /// going in that whatever comes back is getting kept automatically.
    /// See `autoSaveIfLastGeneration()`, which is what actually makes
    /// that true. Framed as an upfront note rather than a warning, since
    /// there's no earlier generation this could be confused with — this
    /// is the only one there'll ever be for this story.
    private var lastGenerationWarning: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 13))
                .foregroundStyle(WPColor.amberDeep)
            Text("Note: You can generate cover art one time per story and it will be automatically saved with this story.")
                .font(.wpSans(11.5, weight: .semibold))
                .foregroundStyle(WPColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    /// Shown in place of the source picker/generate controls once
    /// `isCoverArtCapReached` — mirrors the fragment cap's locked-message
    /// pattern in `StoryReadingView`: no actionable button once the limit
    /// is truly reached, regardless of how the reader got back here. By
    /// the time this shows, the story's only generation (cap is
    /// `AppConfig.maxCoverArtGenerationsPerStory` = 1) has always already
    /// been auto-saved (see `autoSaveIfLastGeneration()`), so this is
    /// just confirmation, not a warning — Matt's own simplified wording,
    /// replacing an earlier, longer explanation of the auto-save.
    private var coverArtCapReachedMessage: some View {
        Text("Cover Art saved to Story")
            .font(.wpSans(11.5, weight: .semibold))
            .foregroundStyle(WPColor.inkFaint)
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder
    private var coverSourcePickerActive: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Hidden for 1.0 (`AppConfig.coverArtPhotoUploadEnabled`) —
            // with no picker shown, `coverSource` never leaves its
            // default `.story`, so the `else` branch below ("From a
            // Photo," `PhotosPicker` and all) stays fully in place in
            // source, just unreachable from the UI until this flips back.
            if AppConfig.coverArtPhotoUploadEnabled {
                Picker("Cover Source", selection: $coverSource) {
                    Text("From the Story").tag(CoverSource.story)
                    Text("From a Photo").tag(CoverSource.photo)
                }
                .pickerStyle(.segmented)
            }

            if coverSource == .story {
                if selfieIsAvailableForCover { selfieLine }

                // The only place "Generate" still appears — tied
                // specifically to "From the Story," since "From a Photo"
                // generates on its own as soon as a photo is picked below.
                Button {
                    generateCoverFromStory()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isGeneratingCover ? "hourglass" : "sparkles")
                        // Progresses through `progressPhases` while
                        // running (e.g. "Generating… Almost there") rather
                        // than sitting on a static "Generating…" for
                        // however long the call actually takes — same
                        // source as the overlay on the image itself, see
                        // `progressPhases`' own doc comment.
                        Text(isGeneratingCover ? "Generating… \(statusMessage)" : "Generate from the Story")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .font(.wpSans(13, weight: .bold))
                    .foregroundStyle(WPColor.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(WPColor.tealDeep, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isGeneratingCover)

                if selfieAttemptFailed {
                    Button {
                        useSelfieForThisCover = false
                        generateCoverFromStory()
                    } label: {
                        Text("Generate without my photo")
                            .font(.wpSans(13, weight: .bold))
                            .foregroundStyle(WPColor.tealDeep)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.tealDeep.opacity(0.5), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(isGeneratingCover)
                }
            } else {
                PhotosPicker(selection: $pickedItem, matching: .images) {
                    HStack(spacing: 10) {
                        if let pickedPhotoData, let preview = UIImage(data: pickedPhotoData) {
                            Image(uiImage: preview)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 34, height: 34)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        } else {
                            Image(systemName: "photo.on.rectangle")
                                .foregroundStyle(WPColor.tealDeep)
                        }
                        Text(pickedPhotoData == nil ? "Choose a Photo" : "Change Photo")
                            .font(.wpSans(12.5, weight: .bold))
                            .foregroundStyle(WPColor.tealDeep)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    )
                }
                .buttonStyle(.plain)
                .disabled(isGeneratingCover)

                if let photoLoadError {
                    Text(photoLoadError)
                        .font(.wpSans(11, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                }

                Text(isGeneratingCover
                     ? "Generating from your photo… \(statusMessage)"
                     : "Your photo becomes the basis for new art — never used as-is. Generates automatically once it's picked.")
                    .font(.wpSans(10.5))
                    .foregroundStyle(WPColor.inkFaint)
            }
        }
    }

    /// The per-cover line for a Myself story: says the selfie will be used and lets the reader switch that off.
    private var selfieLine: some View {
        Toggle(isOn: $useSelfieForThisCover) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Use my selfie for this cover")
                    .font(.wpSans(13, weight: .bold))
                    .foregroundStyle(WPColor.ink)
                Text(useSelfieForThisCover
                     ? "Your selfie will be used for this cover. It is sent to OpenAI to paint your likeness, for this one cover only."
                     : "This cover will be made from the story alone. Your selfie is not sent.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(WPColor.amberDeep)
        .disabled(isGeneratingCover)
        .onChange(of: useSelfieForThisCover) { _, _ in selfieAttemptFailed = false }
        .padding(10)
        .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    @ViewBuilder
    private func optionRow(isOn: Binding<Bool>, icon: String, title: String, subtitle: String) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isOn.wrappedValue ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18))
                    .foregroundStyle(isOn.wrappedValue ? WPColor.amberDeep : WPColor.inkFaint)
                    .padding(.top, 2)

                Image(systemName: icon)
                    .foregroundStyle(WPColor.tealDeep)
                    .frame(width: 34, height: 34)
                    .background(WPColor.cream, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.wpSans(14, weight: .bold)).foregroundStyle(WPColor.ink)
                    Text(subtitle).font(.wpSans(11.5)).foregroundStyle(WPColor.inkSoft)
                }
                Spacer()
            }
            .padding(10)
            .background(isOn.wrappedValue ? WPColor.amberTint : WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(isOn.wrappedValue ? WPColor.amber.opacity(0.5) : WPColor.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Derived state

    private var proposedTitle: String {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? (story?.title ?? "") : trimmed
    }

    private var titleChanged: Bool {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != story?.title && InputSafety.isAllowed(trimmed)
    }

    private var coverChanged: Bool { proposedCoverImageData != nil }

    private var hasProposedChanges: Bool { titleChanged || coverChanged }

    private var canSave: Bool { hasProposedChanges && !isGeneratingCover && !isFetchingTitles }

    /// True once the reader has opted into cover art AND its cap is
    /// reached (`wantsCoverArt && isCoverArtCapReached`) — the primary
    /// button reads "Finish" and behaves differently here, because
    /// there's nothing left to commit for the cover itself: the story's
    /// last generation was already auto-saved the moment it came back
    /// (`autoSaveIfLastGeneration()`), so `coverChanged` is already
    /// false by the time this is true. Gated on `wantsCoverArt` too, not
    /// just the cap, so a reader who never checked "New Cover Art" this
    /// visit — and is only here to change the title on a story whose
    /// cover-art cap happens to already be reached from a prior visit —
    /// still sees the ordinary "Save" for that title-only edit.
    private var isFinishState: Bool { wantsCoverArt && isCoverArtCapReached }

    // MARK: - Actions

    private func fetchTitleSuggestions() {
        guard !isFetchingTitles else { return }
        errorMessage = nil
        isFetchingTitles = true
        Task {
            do {
                suggestedTitles = try await appState.suggestTitles(for: storyID)
            } catch {
                errorMessage = error.localizedDescription
            }
            isFetchingTitles = false
        }
    }

    private func generateCoverFromStory() {
        guard !isGeneratingCover else { return }
        errorMessage = nil
        outOfCredits = false
        selfieAttemptFailed = false
        // Decided before the request, so a failure below knows whether the selfie was part of it.
        let triedSelfie = selfieIsAvailableForCover && useSelfieForThisCover
        isGeneratingCover = true
        startStatusCycle()
        Task {
            do {
                proposedCoverImageData = try await appState.generateCoverArtPreview(for: storyID, usingSelfie: useSelfieForThisCover)
                CoverArtLog.log("editor_got_picture", story: storyID, type: story?.storyType,
                                "the editor received the picture (from story, selfie asked for=\(triedSelfie)); held in the editor: \(CoverArtLog.describePicture(proposedCoverImageData)); raw count now \(story?.coverArtGenerationCount ?? 0)")
                autoSaveIfLastGeneration()
            } catch {
                CoverArtLog.log("editor_error_shown", story: storyID, type: story?.storyType, essential: true,
                                "the reader sees: \"\(error.localizedDescription)\"; \(CoverArtLog.errorText(error)); selfie asked for=\(triedSelfie)")
                errorMessage = error.localizedDescription
                if let coverError = error as? CoverArtGenerationError, case .entitlementExhausted = coverError { outOfCredits = true }
                // A problem with the cover itself (not the plan limits, not a missing permission or network): when the
                // selfie was part of the request it may be the reason, so say so and offer to go on without it.
                var pictureUnusable = false
                if let coverError = error as? CoverArtGenerationError, case .unusablePicture = coverError { pictureUnusable = true }
                if triedSelfie, !(error is CoverArtGenerationError) || pictureUnusable {
                    let clientCategory = (error as? OpenAIClient.ClientError)?.category
                    if clientCategory != .consent && clientCategory != .network {
                        selfieAttemptFailed = true
                        errorMessage = "We couldn't make your cover from your selfie. You can try again, or make it without your photo."
                    }
                }
            }
            stopStatusCycle()
            isGeneratingCover = false
        }
    }

    private func generateCoverFromPhoto(_ photo: Data) {
        guard !isGeneratingCover else { return }
        errorMessage = nil
        outOfCredits = false
        isGeneratingCover = true
        startStatusCycle()
        Task {
            do {
                proposedCoverImageData = try await appState.generateCoverArtPreview(for: storyID, usingPhoto: photo)
                CoverArtLog.log("editor_got_picture", story: storyID, type: story?.storyType,
                                "the editor received the picture (from a photo the reader chose); held in the editor: \(CoverArtLog.describePicture(proposedCoverImageData)); raw count now \(story?.coverArtGenerationCount ?? 0)")
                autoSaveIfLastGeneration()
            } catch {
                CoverArtLog.log("editor_error_shown", story: storyID, type: story?.storyType, essential: true,
                                "the reader sees: \"\(error.localizedDescription)\"; \(CoverArtLog.errorText(error)); photo sent: \(CoverArtLog.describePicture(photo))")
                errorMessage = error.localizedDescription
                if let coverError = error as? CoverArtGenerationError, case .entitlementExhausted = coverError { outOfCredits = true }
            }
            stopStatusCycle()
            isGeneratingCover = false
        }
    }

    /// Called right after a generation completes, from either source —
    /// commits it immediately, same as tapping Save would, the moment
    /// that generation turns out to have been the story's LAST available
    /// one (`coverArtGenerationsRemaining` just dropped to 0, checked
    /// fresh off `story`, which already reflects the just-incremented
    /// `coverArtGenerationCount` by the time `generateCoverArtPreview`
    /// returns). There's no budget left to try again, so leaving it as a
    /// discardable preview would only risk the reader losing their one
    /// remaining shot — e.g. by navigating away before tapping Save. Any
    /// title change already pending gets swept in too, same as a manual
    /// Save would do. A no-op if the generation call itself failed
    /// (`proposedCoverImageData` stays nil on that path).
    private func autoSaveIfLastGeneration() {
        guard let proposedCoverImageData, capIsUsedUp else {
            CoverArtLog.log("editor_autosave_skipped", story: storyID, type: story?.storyType, essential: true,
                            "NOT saved automatically: picture held=\(self.proposedCoverImageData != nil); cap used up=\(capIsUsedUp); raw count=\(story?.coverArtGenerationCount ?? 0). The reader must tap Save or the picture is lost when this sheet closes.")
            return
        }
        CoverArtLog.log("editor_autosave", story: storyID, type: story?.storyType, "saving the picture on the story now (last generation); \(CoverArtLog.describePicture(proposedCoverImageData))")
        appState.commitCoverArtEdits(
            storyID,
            title: titleChanged ? titleText : nil,
            coverImageData: proposedCoverImageData
        )
        self.proposedCoverImageData = nil
    }

    /// Commits whatever's actually changed — title, cover, or both — in one
    /// call, then closes the sheet. The only place either ever reaches the
    /// story; everything above this was just a preview.
    private func save() {
        guard canSave, !isSaving else { return }
        isSaving = true
        CoverArtLog.log("editor_save_tapped", story: storyID, type: story?.storyType, "Save tapped; cover changed=\(coverChanged); title changed=\(titleChanged)")
        appState.commitCoverArtEdits(
            storyID,
            title: titleChanged ? titleText : nil,
            coverImageData: coverChanged ? proposedCoverImageData : nil
        )
        isSaving = false
        dismiss()
    }

    /// What the primary button does instead of `save()` once
    /// `isFinishState` is true — the cover art is already on the story
    /// (`autoSaveIfLastGeneration()` saw to that the moment the last
    /// generation came back), so this only needs to commit a pending
    /// title change, if there is one, then close the sheet. Never passes
    /// `coverImageData` — `proposedCoverImageData` is already nil by the
    /// time this is reachable, but naming that explicitly here (rather
    /// than reusing `save()`'s `coverChanged ? ... : nil`) keeps this
    /// function's one job — title only, always dismiss — obvious on its
    /// own, without leaning on that invariant holding elsewhere.
    private func finish() {
        guard !isSaving, !isFetchingTitles else { return }
        if titleChanged {
            isSaving = true
            appState.commitCoverArtEdits(storyID, title: titleText, coverImageData: nil)
            isSaving = false
        }
        dismiss()
    }

    /// Advances through `progressPhases` every few seconds for as long as
    /// a cover generation is running, holding on the last one — cancelled
    /// the moment the real work finishes, on either the success or error
    /// path.
    private func startStatusCycle() {
        statusMessage = Self.progressPhases[0]
        statusCycleTask = Task {
            var index = 0
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if Task.isCancelled { break }
                index = min(index + 1, Self.progressPhases.count - 1)
                statusMessage = Self.progressPhases[index]
            }
        }
    }

    private func stopStatusCycle() {
        statusCycleTask?.cancel()
        statusCycleTask = nil
    }

    /// Normalizes a picked Photos-library image into clean, correctly
    /// labeled PNG bytes before it's ever handed to the AI backend.
    ///
    /// The Photos library can return HEIC (or other formats/color modes)
    /// as raw `Data` with no guarantee it matches what's actually sent —
    /// `OpenAIClient.editImage` hardcodes `image/png`/`"reference.png"`,
    /// so a mismatched source previously reached OpenAI's edit endpoint as
    /// something it flatly rejected ("Invalid image file or mode").
    /// Decoding to a `UIImage` and redrawing through `UIGraphicsImageRenderer`
    /// guarantees standard sRGB RGBA8 output regardless of the source
    /// format, and downscaling keeps the upload a reasonable size.
    private func normalizedPNGData(from data: Data, maxDimension: CGFloat = 1536) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        let rendered = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return rendered.pngData()
    }
}
