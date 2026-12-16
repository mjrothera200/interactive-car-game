import SwiftUI
import UIKit

/// A player's round picture: the selfie if there is one, otherwise the first letter of their name.
struct PlayerAvatar: View {
    let player: Player
    var size: CGFloat = 44

    @ObservedObject private var store = PlayerStore.shared
    /// Observed too, because the owner's picture is My Profile's selfie.
    @ObservedObject private var profile = UserProfile.shared

    var body: some View {
        // Reading `selfieRevision` makes the picture redraw when a selfie is taken or deleted.
        let _ = (store.selfieRevision, profile.selfieData?.count)
        Group {
            if let data = store.selfieData(for: player.id), let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(player.initial)
                    .font(.wpSerif(size * 0.45, weight: .bold))
                    .foregroundStyle(WPColor.onAccent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(WPColor.tealDeep)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}
