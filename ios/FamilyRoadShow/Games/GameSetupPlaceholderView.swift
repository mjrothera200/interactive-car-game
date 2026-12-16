import SwiftUI

/// Temporary setup screen for a game, shown until steps 4, 5 and 7 build the real setup (trip, players, category).
/// Delete this file when Silly Story's setup replaces it.
struct GameSetupPlaceholderView: View {
    let gameType: GameType

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: gameType.systemImage)
                .font(.system(size: 40))
                .foregroundStyle(WPColor.amberDeep)
            Text(gameType.displayName)
                .font(.wpSerif(26, weight: .bold))
                .foregroundStyle(WPColor.ink)
            Text("Setup is coming next: pick the trip, who's playing and a category.")
                .font(.wpSans(14))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle(gameType.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}
