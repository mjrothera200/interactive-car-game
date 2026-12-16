import SwiftUI

/// The "Someone else | Myself" choice above the Hero's name box, on every story setup screen (Mini Story, and Short and
/// Long Story). Myself is the DEFAULT. The setup screen keeps its own `heroName` text: this control fills it with the
/// saved first name while Myself is chosen (the screen then shows `HeroMyselfDetail` instead of the name box), and puts
/// back what they had typed when they go to Someone else.
///
/// - Myself needs a first name, a selfie AND Allow Selfie in Cover Art turned on. Without all three `HeroMyselfDetail` shows "Edit your profile..." and says so,
///   and the story cannot begin until they are added or Someone else is chosen.
/// - The story records the choice (`Story.heroIsSelf`); that is what makes the cover use the selfie, automatically after
///   the first scene (`AppState.startLikenessCoverIfNeeded`).
///
/// Hidden entirely when `AppConfig.heroSelfEnabled` is false.
struct HeroMyselfControl: View {
    @Binding var isMyself: Bool
    @Binding var name: String

    @EnvironmentObject private var profile: UserProfile
    /// What the reader had typed in the name box before choosing Myself, put back if they change their mind.
    @State private var typedName = ""

    var body: some View {
        if AppConfig.heroSelfEnabled {
            Picker("Hero", selection: Binding(get: { isMyself }, set: { choose(myself: $0) })) {
                Text("Someone else").tag(false)
                Text("Myself").tag(true)
            }
            .pickerStyle(.segmented)
            .onAppear { syncName() }
            .onChange(of: profile.firstName) { _, _ in syncName() }
        }
    }

    private func choose(myself wantsMyself: Bool) {
        if wantsMyself {
            if !isMyself { typedName = name }
            isMyself = true
            name = profile.firstName
        } else {
            if isMyself, name == profile.firstName { name = typedName }
            isMyself = false
        }
    }

    /// Keeps the name box in step with the saved name while Myself is chosen (it may have been edited in My Profile).
    private func syncName() {
        guard isMyself else { return }
        if name != profile.firstName { name = profile.firstName }
    }
}

/// What is shown under the "Someone else | Myself" choice while Myself is chosen.
///
/// - Profile complete (a first name, a selfie AND Allow Selfie in Cover Art turned on): the name, read-only, with a "My Profile" link, and one line about the
///   cover (on Mini Story with no plan at all: that they can upgrade at the end of the story for Cover Art): it will be made with the reader's likeness automatically after the first scene; or, when they have no cover art
///   left, that they can upgrade from Settings.
/// - Profile incomplete: an "Edit your profile..." row in place of the name, and the message that Myself needs all three.
struct HeroMyselfDetail: View {
    var name: String
    /// True on the Mini Story setup screen, where a reader on no plan at all (so no cover art) is told they can upgrade at
    /// the end of the mini story, instead of "No more cover art images".
    var isMiniStory = false

    @EnvironmentObject private var profile: UserProfile
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @State private var showProfile = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if profile.isReadyToBeHero {
                HeroSelfNameBox(name: name.isEmpty ? profile.firstName : name)
                HStack(alignment: .top, spacing: 8) {
                    Text(coverMessage)
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("My Profile") { showProfile = true }
                        .font(.wpSans(12, weight: .bold))
                        .foregroundStyle(WPColor.tealDeep)
                }
            } else {
                Button { showProfile = true } label: {
                    HStack {
                        Text("Edit your profile...")
                            .font(.wpSerifItalic(16))
                            .foregroundStyle(WPColor.tealDeep)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                    .padding(14)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                Text(UserProfile.myselfNeedsProfileMessage)
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sheet(isPresented: $showProfile) {
            MyProfileView(presentation: .sheet) { showProfile = false }
                .environmentObject(profile)
                .presentationDetents([.large])
        }
    }

    private var coverMessage: String {
        if isMiniStory, subscriptionManager.coverArtGrantedTotal == 0 {
            return "You can upgrade at the end of this mini-story for Cover Art to see yourself in the story."
        }
        if !subscriptionManager.canGenerateCoverArt {
            return "No more cover art images, but you can upgrade to another plan from Settings."
        }
        return "Your cover art image will be generated with your likeness automatically after the first scene."
    }
}

/// The hero's name shown read-only (with a lock) while Myself is chosen, in the same box shape as the setup screens'
/// text boxes, so the name and the face always match; the way to change it is "My Profile" in `HeroMyselfDetail`.
struct HeroSelfNameBox: View {
    var name: String

    var body: some View {
        HStack {
            Text(name)
                .font(.wpSerifItalic(16))
                .foregroundStyle(WPColor.ink)
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 12))
                .foregroundStyle(WPColor.inkFaint)
        }
        .padding(14)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
        .accessibilityLabel("Your hero's name: \(name). Change it in My Profile.")
    }
}
