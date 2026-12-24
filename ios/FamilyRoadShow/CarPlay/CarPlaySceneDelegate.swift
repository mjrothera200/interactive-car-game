import Combine
import CarPlay
import UIKit

extension Notification.Name {
    /// Posted when the car's CarPlay screen disconnects (unplugged, engine off). Audio Mode pauses narration on it instead
    /// of carrying on through the phone's speaker.
    static let carPlayDidDisconnect = Notification.Name("FamilyRoadShow.carPlayDidDisconnect")
}

/// The CarPlay screen (an audio app, `com.apple.developer.carplay-audio`). Everything on it is Apple's own templates:
/// one list of saved games and the system Now Playing screen. No custom screens.
///
///   My Games:     "Surprise Me Any Age" / "Surprise Me 13+" on top: a new round of a random entitled game on the latest trip, hosted by voice
///                 (`GameSurprise`; nothing to read or type in the car). Then up to 11 saved games, newest first
///                 (cover, title, "Silly Story · trip name"); one tap plays the finished story, narrated.
///   Now Playing:  pushed on top once narration starts. Its title, cover and the play, pause, previous and next buttons
///                 come from `VoiceController` (`MPNowPlayingInfoCenter` and `MPRemoteCommandCenter`), exactly as on the
///                 phone's lock screen.
///
/// Navigation depth: list (1), Now Playing (2). Apple's limit is 5.
///
/// A tap here only asks for playback: it calls `SharedApp.nav.presentAudioMode` (the same call the phone's own buttons
/// make, which starts the voice loop at once) and, if the phone has no window yet (a cold launch from the car), asks iOS
/// to create one for the Audio Mode screen.
///
/// The class name is fixed with `@objc(CarPlaySceneDelegate)` because the scene manifest in `project.yml` refers to it by
/// that name (Swift would otherwise prefix it with the module name).
@objc(CarPlaySceneDelegate)
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {

    private var interfaceController: CPInterfaceController?
    private var gamesTemplate: CPListTemplate?
    private var libraryObserver: AnyCancellable?

    // MARK: - Scene life

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController

        let gamesTemplate = CPListTemplate(title: "My Games", sections: gameSections())
        self.gamesTemplate = gamesTemplate
        interfaceController.setRootTemplate(gamesTemplate, animated: false, completion: nil)

        // Reconnecting mid-game (the phone is still hosting or narrating): go straight back to Now Playing.
        if SharedApp.nav.audioModeSession != nil {
            interfaceController.pushTemplate(CPNowPlayingTemplate.shared, animated: false, completion: nil)
        }

        // The library changes while the car is connected (a game is finished or deleted on the phone, iCloud Sync
        // brings one in): rebuild the rows.
        libraryObserver = SharedApp.appState.$soloStories
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshList() }
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        NotificationCenter.default.post(name: .carPlayDidDisconnect, object: nil)
        libraryObserver = nil
        gamesTemplate = nil
        self.interfaceController = nil
    }

    // MARK: - List

    private func refreshList() {
        gamesTemplate?.updateSections(gameSections())
    }

    /// "Surprise Me Any Age" and "Surprise Me 13+", then the saved games (`CarPlayLibrary.games`, fewer to stay within
    /// 12 rows).
    private func gameSections() -> [CPListSection] {
        let surprises = SurpriseAudience.allCases.map { audience -> CPListItem in
            let item = CPListItem(text: audience.title, detailText: nil,
                                  image: UIImage(systemName: audience.systemImage), accessoryImage: nil, accessoryType: .none)
            item.handler = { [weak self] _, completion in
                self?.startSurprise(audience)
                completion()
            }
            return item
        }
        let games = CarPlayLibrary.games().prefix(CarPlayLibrary.maximumRows - surprises.count)
        let items = games.map { game -> CPListItem in
            let item = CPListItem(
                text: game.title,
                detailText: CarPlayLibrary.summary(of: game),
                image: CarPlayLibrary.listImage(for: game),
                accessoryImage: nil,
                accessoryType: .none
            )
            let id = game.id
            item.handler = { [weak self] _, completion in
                self?.play(id)
                completion()
            }
            return item
        }
        return [CPListSection(items: surprises)] + (items.isEmpty ? [] : [CPListSection(items: Array(items), header: "My Games", sectionIndexTitle: nil)])
    }

    /// Starts a hands-free game (`GameSurprise`) for this audience, or says what's missing.
    private func startSurprise(_ audience: SurpriseAudience) {
        switch GameSurprise.make(audience: audience, savedGames: SharedApp.appState.soloStories) {
        case .success(let launch):
            SharedApp.nav.presentAudioMode(launching: launch)
            openPhoneWindowIfNeeded()
            showNowPlaying()
        case .failure(.noPlayers):
            showAlert(audience.noPlayersMessage)
        case .failure(.noGame):
            showAlert(SurpriseAudience.noGameMessage)
        }
    }

    private func showAlert(_ message: String) {
        guard let interfaceController else { return }
        let ok = CPAlertAction(title: "OK", style: .cancel) { [weak interfaceController] _ in
            interfaceController?.dismissTemplate(animated: true, completion: nil)
        }
        interfaceController.presentTemplate(CPAlertTemplate(titleVariants: [message], actions: [ok]), animated: true, completion: nil)
    }

    // MARK: - Starting narration

    /// Asks Audio Mode to narrate game `id` (replacing whatever was playing), makes sure the phone has a window to host
    /// it, and shows the system Now Playing screen.
    private func play(_ id: RoadGame.ID) {
        SharedApp.nav.presentAudioMode(for: id)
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
