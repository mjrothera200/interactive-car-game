import Combine
import CarPlay
import UIKit

extension Notification.Name {
    /// Posted when the car's CarPlay screen disconnects (unplugged, engine off). Audio Mode pauses narration on it instead
    /// of carrying on through the phone's speaker.
    static let carPlayDidDisconnect = Notification.Name("FamilyRoadShow.carPlayDidDisconnect")
}

/// The CarPlay screens (an audio app, `com.apple.developer.carplay-audio`). Everything on them is Apple's own templates:
/// a tab bar with two lists, a list of chapters for one story, and the system Now Playing screen. No custom screens.
///
///   Tab "Continue":    every story still in progress, newest change first (cover, title, parts). One tap resumes it.
///   Tab "My Stories":  up to 12 stories, newest change first. A tap opens that story's list.
///   Tab "Surprise Me": one tap starts a new Mini, Short or Long Story from a ready-made pick (`SurpriseLauncher`), plus a
///                      Children's Short Story shortcut. A length the reader has no plan for, or has used up, is greyed out
///                      with the reason, the same states as the New Story screen (`StoryLengthState`).
///   Story list:        "Continue where you left off" (or "Play the whole story" for a finished one), then the chapters.
///   Now Playing:       pushed on top of the list once narration has been asked for. Its title, chapter, cover and the
///                      play, pause, previous and next buttons come from `VoiceController` (`MPNowPlayingInfoCenter` and
///                      `MPRemoteCommandCenter`), exactly as on the phone's lock screen.
///
/// Navigation depth: tab bar (1), story list (2), Now Playing (3). Apple's limit is 5.
///
/// HOW A STORY STARTS (the spike, "option A" in other/carplay-audio-entitlement-design.md): the whole voice loop lives in
/// `AudioModeFlowView`, a SwiftUI screen on the phone's window. A tap here only asks for it: it sets
/// `SharedApp.nav.audioModeSession` (the same call the phone's own buttons make) and, if the phone has no window yet (a cold
/// launch from the car), asks iOS to create one. Whether that works with the phone locked, and whether the microphone can
/// open for the first spoken reply, is what the spike has to find out.
///
/// The reader's turn (the three options and the spoken reply) is NOT a CarPlay screen. It stays voice only, through the
/// app's own listening loop, which already works over the car's Bluetooth link.
///
/// The class name is fixed with `@objc(CarPlaySceneDelegate)` because the scene manifest in `project.yml` refers to it by
/// that name (Swift would otherwise prefix it with the module name).
@objc(CarPlaySceneDelegate)
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {

    private var interfaceController: CPInterfaceController?
    private var continueTemplate: CPListTemplate?
    private var storiesTemplate: CPListTemplate?
    private var surpriseTemplate: CPListTemplate?
    private var libraryObserver: AnyCancellable?
    private var planObserver: AnyCancellable?

    // MARK: - Scene life

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController

        let continueTemplate = CPListTemplate(title: "Continue", sections: continueSections())
        continueTemplate.tabTitle = "Continue"
        continueTemplate.tabImage = UIImage(systemName: "play.circle")
        continueTemplate.emptyViewTitleVariants = ["No stories in progress"]
        continueTemplate.emptyViewSubtitleVariants = ["Stories you have started and not finished appear here. Start one in Family Road Show on your iPhone, try Surprise Me, or open My Stories."]
        self.continueTemplate = continueTemplate

        let storiesTemplate = CPListTemplate(title: "My Stories", sections: storySections())
        storiesTemplate.tabTitle = "My Stories"
        storiesTemplate.tabImage = UIImage(systemName: "books.vertical")
        storiesTemplate.emptyViewTitleVariants = ["No stories yet"]
        storiesTemplate.emptyViewSubtitleVariants = ["Create a story in Family Road Show on your iPhone. It will be here the next time you drive."]
        self.storiesTemplate = storiesTemplate

        var tabs: [CPTemplate] = [continueTemplate, storiesTemplate]
        if AppConfig.surpriseMeEnabled {
            let surpriseTemplate = CPListTemplate(title: "Surprise Me", sections: surpriseSections())
            surpriseTemplate.tabTitle = "Surprise Me"
            surpriseTemplate.tabImage = UIImage(systemName: "wand.and.stars")
            self.surpriseTemplate = surpriseTemplate
            tabs.append(surpriseTemplate)
        }
        let tabBar = CPTabBarTemplate(templates: tabs)
        interfaceController.setRootTemplate(tabBar, animated: false, completion: nil)

        // Reconnecting mid-story (the phone is still narrating): go straight back to Now Playing.
        if SharedApp.nav.audioModeSession != nil {
            interfaceController.pushTemplate(CPNowPlayingTemplate.shared, animated: false, completion: nil)
        }

        // The library changes while the car is connected (iCloud Sync brings a story in, a story is finished or deleted on
        // the phone): rebuild the rows.
        libraryObserver = SharedApp.appState.$soloStories
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshLists() }

        // A plan is bought or a credit is used (on the phone, or by a story started from this tab): the Surprise Me rows
        // grey out or come back to match. `objectWillChange` fires before the change, so the rebuild waits a moment.
        planObserver = SharedApp.subscriptionManager.objectWillChange
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.surpriseTemplate?.updateSections(self?.surpriseSections() ?? []) }
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        NotificationCenter.default.post(name: .carPlayDidDisconnect, object: nil)
        libraryObserver = nil
        planObserver = nil
        continueTemplate = nil
        storiesTemplate = nil
        surpriseTemplate = nil
        self.interfaceController = nil
    }

    // MARK: - Lists

    private func refreshLists() {
        if AppConfig.logCoverArt {
            let covers = CarPlayLibrary.activeStories().prefix(6).map { "\(String($0.id.uuidString.prefix(8))):\($0.coverImageData?.count ?? 0)B" }.joined(separator: " ")
            CoverArtLog.log("carplay_lists_rebuilt", "the library changed while CarPlay is connected; rebuilding the Continue and My Stories lists. Newest in-progress stories (id:cover bytes) \(covers)")
        }
        continueTemplate?.updateSections(continueSections())
        storiesTemplate?.updateSections(storySections())
    }

    /// The Continue tab: every story still in progress, newest change first (`CarPlayLibrary.activeStories`). Empty when
    /// there is none (the template then shows its empty-state text).
    private func continueSections() -> [CPListSection] {
        let items = CarPlayLibrary.activeStories().map { story -> CPListItem in
            let item = CPListItem(
                text: story.title,
                detailText: CarPlayLibrary.summary(of: story),
                image: CarPlayLibrary.listImage(for: story),
                accessoryImage: nil,
                accessoryType: .none
            )
            let id = story.id
            item.handler = { [weak self] _, completion in
                self?.play(id, startingAtChapter: nil)
                completion()
            }
            return item
        }
        return items.isEmpty ? [] : [CPListSection(items: items)]
    }

    /// The My Stories tab: up to 12 stories, each opening its own chapter list.
    private func storySections() -> [CPListSection] {
        let items = CarPlayLibrary.stories().map { story -> CPListItem in
            let item = CPListItem(
                text: story.title,
                detailText: CarPlayLibrary.summary(of: story),
                image: CarPlayLibrary.listImage(for: story),
                accessoryImage: nil,
                accessoryType: .disclosureIndicator
            )
            let id = story.id
            item.handler = { [weak self] _, completion in
                self?.showChapters(of: id)
                completion()
            }
            return item
        }
        return items.isEmpty ? [] : [CPListSection(items: items)]
    }

    /// Browsing to a DIFFERENT story's list is how a driver stops what is playing (Back from Now Playing keeps it going):
    /// narration stops, the microphone closes and the audio session is released, so the car can have its other sources back.
    /// Nothing plays until a row ("Continue where you left off", "Play the whole story" or a chapter) is chosen. Opening the
    /// list of the story that is playing leaves it playing, so its chapters can be looked at while listening.
    private func stopPlaybackIfAnotherStory(than id: Story.ID) {
        let audio = SharedApp.audio
        guard audio.isActive, audio.storyID != id else { return }
        audio.exitAudioMode()
    }

    /// One story's list: "Continue where you left off" (or "Play the whole story" for a finished one), then its chapters.
    private func showChapters(of id: Story.ID) {
        guard let story = SharedApp.appState.story(with: id) else { return }
        stopPlaybackIfAnotherStory(than: id)
        var items: [CPListItem] = []

        let first = CPListItem(
            text: story.isComplete ? "Play the whole story" : "Continue where you left off",
            detailText: CarPlayLibrary.summary(of: story)
        )
        first.handler = { [weak self] _, completion in
            self?.play(id, startingAtChapter: nil)
            completion()
        }
        items.append(first)

        for row in CarPlayLibrary.chapterRows(of: story) {
            let item = CPListItem(text: row.label, detailText: row.detail)
            let index = row.index
            item.handler = { [weak self] _, completion in
                self?.play(id, startingAtChapter: index)
                completion()
            }
            items.append(item)
        }

        let template = CPListTemplate(title: story.title, sections: [CPListSection(items: items)])
        interfaceController?.pushTemplate(template, animated: true, completion: nil)
    }

    // MARK: - Surprise Me

    /// The Surprise Me tab: a row for each story length (the saved default scope: Anything, or My mix from Settings for Short and Long Stories), then the
    /// Children's Short Story shortcut. A length that cannot be started is greyed out and says why; the car cannot open the
    /// upgrade sheet, so it only points to the phone. A Mini Story is not listed on a phone that cannot run it.
    private func surpriseSections() -> [CPListSection] {
        let manager = SharedApp.subscriptionManager
        var rows: [CPListItem] = []
        for type in StoryType.allCases {
            let state = StoryLengthState.current(for: type, subscriptionManager: manager)
            if case .hardwareLocked = state { continue }
            let item = CPListItem(text: type.displayName, detailText: surpriseDetail(for: type, state: state))
            item.isEnabled = state.canStart
            item.handler = { [weak self] _, completion in
                self?.startSurprise(type, scope: SurpriseHistory.shared.defaultScope(for: type))
                completion()
            }
            rows.append(item)
        }

        var sections = [CPListSection(items: rows, header: "Surprise me", sectionIndexTitle: nil)]
        let shortState = StoryLengthState.current(for: .shortStory, subscriptionManager: manager)
        let children = CPListItem(text: "Children's Short Story", detailText: surpriseDetail(for: .shortStory, state: shortState, children: true))
        children.isEnabled = shortState.canStart
        children.handler = { [weak self] _, completion in
            self?.startSurprise(.shortStory, scope: .oneGenre(.childrens))
            completion()
        }
        sections.append(CPListSection(items: [children], header: "Surprise Me Children's", sectionIndexTitle: nil))
        return sections
    }

    private func surpriseDetail(for type: StoryType, state: StoryLengthState, children: Bool = false) -> String {
        switch state {
        case .unlimited:
            return "Made on your iPhone"
        case .available(let remaining, let granted):
            return children ? "A story for young listeners. \(remaining) of \(granted) left" : "\(remaining) of \(granted) left"
        case .lockedNoEntitlement:
            return "Needs a plan. Open Family Road Show on your iPhone."
        case .exhausted:
            return "None left this period."
        case .hardwareLocked:
            return "Not available on this iPhone"
        }
    }

    /// One tap starts the story, with no confirmation: the seed is picked here, then Audio Mode opens and says "Stand by.
    /// Generating the start of your story." as for any new story. The plan is checked again at the tap (it may have changed
    /// since the rows were built), and a Short or Long Story needs the reader's earlier permission to send to OpenAI, which
    /// cannot be asked in the car.
    private func startSurprise(_ type: StoryType, scope: SurpriseScope) {
        let state = StoryLengthState.current(for: type, subscriptionManager: SharedApp.subscriptionManager)
        guard state.canStart else {
            surpriseTemplate?.updateSections(surpriseSections())
            return
        }
        if type != .microfiction && !CloudAIConsent.isGranted {
            showNotice("Open Family Road Show on your iPhone and start a Short or Long Story once to allow it.")
            return
        }
        // A scope with no story for this length (a Mini Story and a mix of genres it does not have) falls back to Anything.
        var usedScope = scope
        var pick = SurpriseLauncher.pick(type: type, scope: usedScope)
        if pick == nil, scope != .anything, scope != .oneGenre(.childrens) {
            usedScope = .anything
            pick = SurpriseLauncher.pick(type: type, scope: usedScope)
        }
        guard let pick else {
            showNotice("There is no story to start for that choice yet.")
            return
        }
        let appState = SharedApp.appState
        let chosenScope = usedScope
        SharedApp.nav.presentAudioMode(creating: {
            try await SurpriseLauncher.create(pick, scope: chosenScope, appState: appState)
        }, placeholderCoverName: pick.theme.coverArtAssetName)
        openPhoneWindowIfNeeded()
        showNowPlaying()
    }

    /// A short message on the car's screen with one OK button.
    private func showNotice(_ text: String) {
        let ok = CPAlertAction(title: "OK", style: .default) { [weak self] _ in
            self?.interfaceController?.dismissTemplate(animated: true, completion: nil)
        }
        let alert = CPAlertTemplate(titleVariants: [text], actions: [ok])
        interfaceController?.presentTemplate(alert, animated: true, completion: nil)
    }

    // MARK: - Starting narration

    /// Asks Audio Mode to open on `id` (from `chapter` when given), makes sure the phone has a window to host it, and shows
    /// the system Now Playing screen.
    private func play(_ id: Story.ID, startingAtChapter chapter: Int?) {
        SharedApp.nav.presentAudioMode(for: id, startingAtChapter: chapter)
        openPhoneWindowIfNeeded()
        showNowPlaying()
    }

    /// Audio Mode is a full-screen cover on the phone's window. When CarPlay launched the app on its own there is no such
    /// window yet, so ask iOS to create one; `RootTabView` then finds `nav.audioModeSession` already set and opens Audio Mode.
    private func openPhoneWindowIfNeeded() {
        let hasPhoneWindow = UIApplication.shared.connectedScenes.contains { $0.session.role == .windowApplication }
        guard !hasPhoneWindow else { return }
        UIApplication.shared.requestSceneSessionActivation(nil, userActivity: nil, options: nil, errorHandler: { error in
            print("CarPlay: could not open the phone window: \(error.localizedDescription)")
        })
    }

    private func showNowPlaying() {
        guard let interfaceController else { return }
        let nowPlaying = CPNowPlayingTemplate.shared
        if interfaceController.templates.contains(where: { $0 === nowPlaying }) {
            interfaceController.pop(to: nowPlaying, animated: true, completion: nil)
        } else {
            interfaceController.pushTemplate(nowPlaying, animated: true, completion: nil)
        }
    }
}
