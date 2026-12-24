import SwiftUI

/// The New Game screen: every game in `GameType.catalog` as a card. Tapping a card opens that game's setup.
struct GameCatalogView: View {
    @Binding var path: NavigationPath
    @State private var surpriseMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pick a game")
                        .font(.wpSerif(30, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text("Everyone in the car can play, even the driver.")
                        .font(.wpSans(13.5))
                        .foregroundStyle(WPColor.inkSoft)
                }
                .padding(.bottom, 4)

                ForEach(GameType.catalog) { game in
                    Button {
                        path.append(GameSetupRoute(gameType: game))
                    } label: {
                        GameCatalogCard(game: game)
                    }
                    .buttonStyle(.plain)
                }

                if AppConfig.surpriseMeEnabled {
                    VStack(spacing: 8) {
                        ForEach(SurpriseAudience.allCases) { audience in
                            SecondaryPillButton(title: audience.title, systemImage: audience.systemImage) {
                                startSurprise(audience)
                            }
                        }
                        Text("A surprise game on your latest trip, with up to four players. 13+ picks only players who are 13 or older, or grown-ups.")
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle("New Game")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Surprise Me", isPresented: Binding(get: { surpriseMessage != nil }, set: { if !$0 { surpriseMessage = nil } })) {
            Button("OK", role: .cancel) { surpriseMessage = nil }
        } message: {
            Text(surpriseMessage ?? "")
        }
    }

    /// Opens the setup of a random entitled game that has a round for this audience's players, already filled in.
    private func startSurprise(_ audience: SurpriseAudience) {
        switch GameSurprise.pickGame(audience: audience) {
        case .success(let game):
            path.append(GameSetupRoute(gameType: game, surprise: audience))
        case .failure(.noPlayers):
            surpriseMessage = audience.noPlayersMessage
        case .failure(.noGame):
            surpriseMessage = SurpriseAudience.noGameMessage
        }
    }
}

/// One game's card in the catalog.
struct GameCatalogCard: View {
    let game: GameType

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: game.systemImage)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(WPColor.onAccent)
                .frame(width: 52, height: 52)
                .background(WPColor.amberDeep, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(game.displayName)
                        .font(.wpSerif(20, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    if game.isFree {
                        Text("FREE")
                            .font(.wpSans(10, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(WPColor.tealDeep)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(WPColor.teal.opacity(0.15), in: Capsule())
                    }
                }
                Text(game.pitch)
                    .font(.wpSans(13.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(game.playersLabel) · \(game.lengthLabel)")
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.inkFaint)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(WPColor.inkFaint)
                .padding(.top, 4)
        }
        .padding(16)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
        .contentShape(Rectangle())
    }
}
