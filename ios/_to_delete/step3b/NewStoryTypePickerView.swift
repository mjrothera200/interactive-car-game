import SwiftUI

/// Shown between tapping "New Story" and the actual setup screen — now
/// ALWAYS, for every reader, so the app can put the two paid lengths in
/// front of every reader as a selection with locked options, rather than
/// only showing this screen to readers who already own more than
/// Microfiction. See `StoryLibraryView`'s `NewStoryRoute` destination,
/// which always routes here in `.live` mode. Matt's own framing: this is
/// meant to "drive upgrades" at the exact moment a reader is starting a
/// story, not just to disambiguate an existing choice.
///
/// Each paid row (Short Story, Novelette) is in one of three states —
/// see `rowState(for:)`:
/// - **Never entitled** (no owned plan grants this type at all): locked,
///   tapping opens `UpgradeCarouselSheet` right here.
/// - **Exhausted** (entitled, but this period's allowance is used up):
///   greyed out and disabled — this isn't something tapping again fixes,
///   so there's no action, just a status message explaining why.
/// - **Available**: tappable as normal, with a live "X out of Y
///   remaining this year" count.
///
/// Picking an UNLOCKED-and-AVAILABLE type here is also what decides
/// which AI provider actually generates the story: choosing Microfiction
/// sets `AIProviderPreference.selected = .local` (the on-device model,
/// unlimited, the simple setup screen); choosing Short Story or
/// Novelette sets it to `.openAI` (the richer setup flow those types'
/// entitlement pools and fragment caps are built for). That's the same
/// global switch Settings → AI Provider exposes — this screen is just a
/// friendlier, per-story way to set it at the moment it actually
/// matters, rather than requiring a trip to Settings beforehand.
///
/// A successful purchase from the upgrade sheet unlocks the row
/// immediately (every check below reads `@Published` state on
/// `SubscriptionManager`) without this view needing any callback — the
/// reader just taps the now-unlocked row again to actually proceed.
struct NewStoryTypePickerView: View {
    var isMultiUser: Bool
    @Binding var path: NavigationPath

    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var upgradeTarget: StoryType?
    /// Set when the reader taps a length whose allowance is used up for the period (`.exhausted`). Opens
    /// `StoriesOutOfCreditsSheet`, a plain message with a link to the Upgrade Plans screen from Settings, NOT the
    /// sales carousel that `upgradeTarget` opens for a reader who owns nothing that grants the length.
    @State private var exhaustedTarget: StoryType?
    /// Shown when the reader taps Microfiction while `rowState(for:)`
    /// reports `.hardwareLocked` — see `HardwareRequirementSheet` and
    /// `DeviceCapability`. A plain `Bool`, not a `.sheet(item:)` like
    /// `upgradeTarget`, since this sheet isn't parameterized by type —
    /// it only ever applies to Microfiction.
    @State private var showHardwareRequirementSheet = false
    /// Whether the Surprise Me rows are showing (hidden until the reader taps the "Surprise Me" link).
    @State private var showSurpriseRows = false

    private var offeredTypes: [StoryType] { StoryType.allCases }

    /// A paid `StoryType`'s row state, from the reader's current pooled
    /// entitlement — see `SubscriptionManager.granted(for:)`/
    /// `remaining(for:)`. Microfiction is `.unlimited` on hardware that
    /// meets `DeviceCapability.meetsFreeTierHardwareRequirement`, and
    /// `.hardwareLocked` otherwise — it never reaches the
    /// `granted <= 0`/`remaining <= 0` branches below, those are for the
    /// two paid types' entitlement pools only.
    private typealias RowState = StoryLengthState

    private func rowState(for type: StoryType) -> RowState {
        StoryLengthState.current(for: type, subscriptionManager: subscriptionManager)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Choose a Story Length")
                        .font(.wpSerif(22, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Text("Pick which kind of story this is — longer lengths need an upgrade.")
                        .font(.wpSans(13))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 10) {
                    ForEach(offeredTypes) { type in
                        optionRow(type)
                    }
                }

                // Surprise Me starts a solo story from a ready-made pick (a Together story needs the reader's own setup).
                // Hidden at first so a new reader is not faced with six choices at once; the link reveals the rows.
                if !isMultiUser && AppConfig.surpriseMeEnabled {
                    VStack(alignment: .leading, spacing: 10) {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { showSurpriseRows.toggle() }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "wand.and.stars")
                                Text("Surprise Me")
                                    .fontWeight(.semibold)
                                Image(systemName: showSurpriseRows ? "chevron.up" : "chevron.down")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .font(.wpSans(14))
                            .foregroundStyle(WPColor.tealDeep)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Surprise Me")
                        .accessibilityValue(showSurpriseRows ? "Shown" : "Hidden")
                        .accessibilityHint(showSurpriseRows ? "Hides the Surprise Me choices" : "Shows the Surprise Me choices")

                        if showSurpriseRows {
                            Text("Skip the setup. We pick a genre, a hero and a place, and you can shuffle or change anything before you begin.")
                                .font(.wpSans(12))
                                .foregroundStyle(WPColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(offeredTypes) { type in
                                surpriseRow(type)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            }
            .padding(20)
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle("New Story")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $upgradeTarget) { type in
            UpgradeCarouselSheet(
                plans: upgradePlans(for: type),
                headline: upgradeHeadline(for: type),
                subheadline: upgradeSubheadline(for: type),
                slides: upgradeSlides(for: type)
            )
            .presentationDetents([.large])
        }
        .sheet(item: $exhaustedTarget) { type in
            StoriesOutOfCreditsSheet(type: type)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $showHardwareRequirementSheet) {
            HardwareRequirementSheet()
                .presentationDetents([.medium])
        }
    }

    /// One Surprise Me row: the same locks as the length row above it (a length with no plan opens the upgrade sheet, a used-up
    /// one the out-of-credits message), so Surprise Me never gets around them. See `SurpriseCardView`.
    @ViewBuilder
    private func surpriseRow(_ type: StoryType) -> some View {
        let state = rowState(for: type)
        let dimmed = !state.canStart

        Button {
            switch state {
            case .hardwareLocked:
                showHardwareRequirementSheet = true
            case .lockedNoEntitlement:
                upgradeTarget = type
            case .exhausted:
                exhaustedTarget = type
            case .unlimited, .available:
                chooseSurprise(type)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(dimmed ? WPColor.inkFaint : WPColor.amberDeep)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Surprise Me: \(type.displayName)")
                        .font(.wpSerif(16, weight: .semibold))
                        .foregroundStyle(dimmed ? WPColor.inkFaint : WPColor.ink)
                    Text(state.unavailableReason ?? "A story picked for you")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkFaint)
                }
                Spacer()
                trailingIcon(for: state)
            }
            .padding(14)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(strokeColor(for: state), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .opacity(dimmed ? 0.75 : 1.0)
    }

    private func chooseSurprise(_ type: StoryType) {
        // A Short or Long Story is written by OpenAI, so permission is asked first, as for a story set up by hand.
        guard type != .microfiction else { openSurprise(type); return }
        CloudAIConsent.ensure { openSurprise(type) }
    }

    private func openSurprise(_ type: StoryType) {
        AIProviderPreference.selected = (type == .microfiction) ? .local : .openAI
        path.append(SurpriseRoute(storyType: type))
    }

    @ViewBuilder
    private func optionRow(_ type: StoryType) -> some View {
        let state = rowState(for: type)
        let isDimmed: Bool = { if case .lockedNoEntitlement = state { return true }; if case .hardwareLocked = state { return true }; if case .exhausted = state { return true }; return false }()
        let isExhausted: Bool = { if case .exhausted = state { return true }; return false }()

        Button {
            switch state {
            case .hardwareLocked:
                showHardwareRequirementSheet = true
            case .lockedNoEntitlement:
                upgradeTarget = type
            case .exhausted:
                exhaustedTarget = type
            case .unlimited, .available:
                choose(type)
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(type.displayName)
                            .font(.wpSerif(17, weight: .semibold))
                            .foregroundStyle(isDimmed ? WPColor.inkFaint : WPColor.ink)
                        if case .lockedNoEntitlement = state {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(WPColor.inkFaint)
                        } else if case .hardwareLocked = state {
                            Image(systemName: "memorychip")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(WPColor.inkFaint)
                        } else if isExhausted {
                            Image(systemName: "hourglass")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(WPColor.inkFaint)
                        }
                    }
                    Text(subtitle(for: type, state: state))
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                trailingIcon(for: state)
            }
            .padding(16)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(strokeColor(for: state), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .opacity(isExhausted ? 0.75 : 1.0)
    }

    @ViewBuilder
    private func trailingIcon(for state: RowState) -> some View {
        switch state {
        case .unlimited, .available:
            Image(systemName: "chevron.right").foregroundStyle(WPColor.inkFaint)
        case .lockedNoEntitlement:
            Image(systemName: "crown.fill").foregroundStyle(WPColor.amberDeep)
        case .hardwareLocked:
            // Deliberately not the "crown.fill" upgrade affordance above —
            // this isn't something a purchase fixes, so it shouldn't look
            // like one. Matches `HardwareRequirementSheet`'s own icon.
            Image(systemName: "memorychip").foregroundStyle(WPColor.inkFaint)
        case .exhausted:
            Image(systemName: "info.circle").foregroundStyle(WPColor.inkFaint)
        }
    }

    private func strokeColor(for state: RowState) -> Color {
        if case .lockedNoEntitlement = state { return WPColor.amberDeep.opacity(0.4) }
        return WPColor.line
    }

    /// Deliberately doesn't mention on-device/no-network for Microfiction
    /// anymore, or "the richer setup flow" as Short Story/Novelette's only
    /// selling point — Matt's own framing: this row is what sells the
    /// reader on which story length to start, so each case now carries a
    /// bit of what actually makes it worth picking, matching the same
    /// "Your Collaborative Story Partner"/"Longer Stories" language
    /// `UpgradePlansView`'s shared-features row uses for the paid types.
    /// A locked row's subtitle sells the upgrade, and an exhausted row's
    /// subtitle explains why it's greyed out, instead of a remaining
    /// count that would always read "0 of 0" or "0 of 12" either way.
    private func subtitle(for type: StoryType, state: RowState) -> String {
        let detail: String
        switch type {
        case .microfiction:
            if case .hardwareLocked = state {
                return "Not available on this device · needs at least \(DeviceCapability.minimumMemoryDisplayString) of memory."
            }
            return "Lightweight story generator — great for short stories of up to \(type.fragmentCap) parts."
        case .shortStory:
            detail = "Up to \(type.fragmentCap) parts, built continuously on your characters and plot."
        case .novelette:
            detail = "Up to \(type.fragmentCap) parts, with a full story world — characters, relationships, and plot threads — carried forward as it grows."
        }
        switch state {
        case .unlimited:
            return detail
        case .hardwareLocked:
            // Unreachable here — rowState(for:) only ever produces
            // .hardwareLocked for .microfiction, which already returned
            // above — but the switch has to stay exhaustive over every
            // RowState case regardless of which `type` branch we're in.
            return detail
        case .lockedNoEntitlement:
            return "Requires an upgrade · \(detail)"
        case .exhausted:
            return "You've used the maximum number of stories for this time period. Tap for options · \(detail)"
        case .available(let remaining, let granted):
            return "\(remaining) out of \(granted) remaining this year · \(detail)"
        }
    }

    /// Short Story can be unlocked by EITHER Starter or Short Story
    /// Writer — both grant `.shortStory` entitlement, just at different
    /// quantities/prices — so its sheet offers a choice; Novelette has
    /// exactly one plan that grants it.
    private func upgradePlans(for type: StoryType) -> [SubscriptionPlan] {
        switch type {
        case .microfiction: return []
        case .shortStory: return [PlanCatalog.starter, PlanCatalog.shortStoryWriter]
        case .novelette: return [PlanCatalog.novelWriter]
        }
    }

    private func upgradeHeadline(for type: StoryType) -> String {
        switch type {
        case .microfiction: return ""
        case .shortStory: return "Unlock Short Stories"
        case .novelette: return "Unlock Long Stories"
        }
    }

    private func upgradeSubheadline(for type: StoryType) -> String {
        switch type {
        case .microfiction: return ""
        case .shortStory: return "Richer storytelling in up to \(StoryType.shortStory.fragmentCap) parts — deeper characters, stronger plots, and a satisfying ending, with real cover art included."
        case .novelette: return "Richer storytelling in up to \(StoryType.novelette.fragmentCap) parts, with a full story world — characters, relationships, and plot threads — carried forward as it grows, with real cover art included."
        }
    }

    /// Short Stories and Long Stories share the same "Richer Storytelling"
    /// slides (`RicherStorytelling.slides`) — an intro slide that frames
    /// the pitch (it's about craft, not just length), then the five
    /// points. Each of those six slides shows a sample genre cover on the
    /// right, tilted alternately left and right (`withGenreCovers`).
    /// There's no separate cover-art slide: the sheet's subheadline
    /// already says cover art is included. Copy lives in
    /// `RicherStorytelling.swift` and is mirrored on the website.
    private func upgradeSlides(for type: StoryType) -> [UpgradeCarouselSlide] {
        switch type {
        case .microfiction:
            return []
        case .shortStory:
            return Self.shortStoryPitchSlides
        case .novelette:
            let slides = ([
                UpgradeCarouselSlide(
                    systemImage: "sparkles",
                    title: "Richer Storytelling, Not Just Longer",
                    detail: "Up to \(StoryType.novelette.fragmentCap) parts — the longest form Family Road Show tells, with a full story world that grows as you go. Swipe to see what makes it richer."
                ),
                Self.genreChoiceSlide,
            ] + RicherStorytelling.slides)
            // Start the Long Story pitch on a different genre than Short
            // Story's, so a reader who opens both doesn't see the same
            // cover paired with the same slide.
            return Self.withGenreCovers(slides, order: Array(Self.genreCoverOrder.dropFirst(3) + Self.genreCoverOrder.prefix(3)))
                + [UpgradeCarouselSlide.putYourselfInTheStory].compactMap { $0 }
        }
    }

    /// The Short Story pitch slides, in order: used by the upgrade carousel here and by the screens shown while a Mini
    /// Story is being made (`ShortStoryPitchCarousel`), so the copy and artwork cannot drift apart.
    static var shortStoryPitchSlides: [UpgradeCarouselSlide] {
        let slides = ([
            UpgradeCarouselSlide(
                systemImage: "sparkles",
                title: "Richer Storytelling, Not Just Longer",
                detail: "Up to \(StoryType.shortStory.fragmentCap) parts of deeper, better-crafted story. Swipe to see what makes it richer."
            ),
            genreChoiceSlide,
        ] + RicherStorytelling.slides)
        return withGenreCovers(slides, order: genreCoverOrder)
            + [UpgradeCarouselSlide.putYourselfInTheStory].compactMap { $0 }
    }

    /// The "genres without limits" slide shared by the Short and Long Story pitches. The numbers come from the real
    /// taxonomy (`StoryGenreCategory`): the genre count and the number of subgenre entries listed in the picker are
    /// computed from it, so the copy cannot drift when subgenres are added or removed (216 entries on Oct 24, 2026;
    /// the website and App Store text are written by hand and must be updated by hand). `GenrePickerView` lets a reader
    /// pick a primary genre plus secondary ones in any mix.
    private static var genreChoiceSlide: UpgradeCarouselSlide {
        UpgradeCarouselSlide(
            systemImage: "square.stack.3d.up",
            title: "Genres, Your Way",
            detail: "Choose from \(StoryGenreCategory.allCases.count) genres and \(StoryGenreCategory.allCases.reduce(0) { $0 + $1.subgenres.count }) subgenres, then combine them any way you like. Let your imagination run wild."
        )
    }

    /// Asset names of the six genre sample covers (`GenreSample*` in the
    /// asset catalog), in the order the Short Story carousel uses them.
    private static let genreCoverOrder = [
        "GenreSampleHorror", "GenreSampleAdventure", "GenreSampleFantasy",
        "GenreSampleRomance", "GenreSampleSciFi", "GenreSampleMystery",
    ]

    /// Pairs the first slides with a genre cover each, tilted alternately
    /// left (-6°) and right (+6°) for a little visual movement. Slides
    /// beyond the number of covers are left as plain icon slides.
    private static func withGenreCovers(_ slides: [UpgradeCarouselSlide], order: [String]) -> [UpgradeCarouselSlide] {
        slides.enumerated().map { index, slide in
            guard index < order.count else { return slide }
            var copy = slide
            copy.coverImageName = order[index]
            copy.coverTilt = index.isMultiple(of: 2) ? -6 : 6
            return copy
        }
    }

    /// Sets the global AI-provider switch to match the chosen type, then
    /// carries that choice forward — see this type's own doc comment for
    /// why setting `AIProviderPreference.selected` here is what makes
    /// Microfiction actually use the on-device model even if Settings →
    /// AI Provider was last left on Open AI (or vice versa).
    private func choose(_ type: StoryType) {
        // Short and Long Stories are written by OpenAI, so ask permission to send before the reader types anything
        // (see `CloudAIConsent`). Mini Stories stay on the phone and need no permission.
        guard type != .microfiction else { proceed(type); return }
        CloudAIConsent.ensure { proceed(type) }
    }

    private func proceed(_ type: StoryType) {
        AIProviderPreference.selected = (type == .microfiction) ? .local : .openAI
        path.append(NewStoryTypeRoute(isMultiUser: isMultiUser, storyType: type))
    }
}
