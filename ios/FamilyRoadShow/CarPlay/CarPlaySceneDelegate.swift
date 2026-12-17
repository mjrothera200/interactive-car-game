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
    private var libraryObserver: AnyCancellable?

    // MARK: - Scene life

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController

        let continueTemplate = CPListTemplate(title: "Continue", sections: continueSections())
        continueTemplate.tabTitle = "Continue"
        continueTemplate.tabImage = UIImage(systemName: "play.circle")
        continueTemplate.emptyViewTitleVariants = ["No games in progress"]
        continueTemplate.emptyViewSubtitleVariants = ["Games you have started and not finished appear here. Start one in Family Road Show on your iPhone, or open My Games."]
        self.continueTemplate = continueTemplate

        let storiesTemplate = CPListTemplate(title: "My Games", sections: storySections())
        storiesTemplate.tabTitle = "My Games"
        storiesTemplate.tabImage = UIImage(systemName: "books.vertical")
        storiesTemplate.emptyViewTitleVariants = ["No games yet"]
        storiesTemplate.emptyViewSubtitleVariants = ["Create a game in Family Road Show on your iPhone. It will be here the next time you drive."]
        self.storiesTemplate = storiesTemplate

        let tabs: [CPTemplate] = [continueTemplate, storiesTemplate]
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

    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        NotificationCenter.default.post(name: .carPlayDidDisconnect, object: nil)
        libraryObserver = nil
        continueTemplate = nil
        storiesTemplate = nil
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
    private func stopPlaybackIfAnotherStory(than id: RoadGame.ID) {
        let audio = SharedApp.audio
        guard audio.isActive, audio.storyID != id else { return }
        audio.exitAudioMode()
    }

    /// One story's list: "Continue where you left off" (or "Play the whole story" for a finished one), then its chapters.
    private func showChapters(of id: RoadGame.ID) {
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

    // MARK: - Starting narration

    /// Asks Audio Mode to open on `id` (from `chapter` when given), makes sure the phone has a window to host it, and shows
    /// the system Now Playing screen.
    private func play(_ id: RoadGame.ID, startingAtChapter chapter: Int?) {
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
