import SwiftUI

/// Where the custom cover flow starts from.
enum CustomCoverStart {
    /// "Add Custom Cover Art" at the end of a game.
    case addCover
    /// Share in My Games (the game intro and the reading view).
    case share
}

/// The custom cover flow for one saved game (Matt, Dec 22), shared by the game end and My Games:
///
/// - Add Custom Cover Art: with a plan cover left, draw the cover ("Stand by…"), then open Share. Without a plan or
///   covers left, show the plans carousel (`CoverArtPlansCarousel`); a purchase there draws the cover, then opens Share.
/// - Share: always opens Share first (Matt, Dec 22). PDF and Print work with the default cover; without a custom cover,
///   the Custom Cover and Keepsakes sections are greyed under a Get Custom Cover Art button that opens the carousel.
///
/// Set `start` to begin; the flow sets it back to nil.
struct CustomCoverFlow: ViewModifier {
    let gameID: RoadGame.ID
    @Binding var start: CustomCoverStart?

    @EnvironmentObject private var appState: AppState
    @ObservedObject private var coverMaker = CustomCoverArtMaker.shared
    @State private var showPlans = false
    @State private var showShare = false
    @State private var bought = false
    @State private var standingBy = false
    @State private var coverFailed = false

    func body(content: Content) -> some View {
        content
            .overlay { if standingBy { standBy } }
            .onChange(of: start) { _, value in
                guard let value else { return }
                start = nil
                begin(value)
            }
            .sheet(isPresented: $showPlans, onDismiss: plansClosed) {
                CoverArtPlansCarousel { bought = true }
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            }
            .sheet(isPresented: $showShare) {
                ShareExportSheet(storyID: gameID, coverJustFailed: coverFailed)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
            }
    }

    private var game: RoadGame? { appState.story(with: gameID) }

    /// A plan cover is left and this game hasn't had its one custom cover.
    private var canDraw: Bool {
        CustomCoverArtMaker.isEntitled && appState.coverArtGenerationsRemaining(for: gameID) > 0
    }

    private func begin(_ start: CustomCoverStart) {
        guard let game else { return }
        coverFailed = false
        let hasCustomCover = game.coverImageData != nil
        switch start {
        case .addCover:
            if canDraw {
                drawThenShare()
            } else if hasCustomCover {
                showShare = true
            } else {
                showPlans = true
            }
        case .share:
            showShare = true
        }
    }

    private func plansClosed() {
        if bought {
            bought = false
            drawThenShare()
        }
    }

    private func drawThenShare() {
        guard let game else { return }
        standingBy = true
        Task {
            let drew = await coverMaker.drawLater(for: game, appState: appState)
            // Still waiting (not skipped with "Go to Share now"): open Share with the new cover.
            guard standingBy else { return }
            standingBy = false
            coverFailed = !drew
            showShare = true
        }
    }

    /// "Stand by, customizing your cover art": shown over the screen while the cover is drawn.
    private var standBy: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                Text("Stand by, customizing your cover art…")
                    .font(.wpSans(15, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)
                Text("This takes about a minute.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkFaint)
                Button("Go to Share now") {
                    // The cover keeps drawing; Share shows it arriving.
                    standingBy = false
                    showShare = true
                }
                .font(.wpSans(14, weight: .semibold))
                .padding(.top, 4)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(32)
        }
    }
}

extension View {
    /// The custom cover flow for `gameID`: set `start` to begin it (see `CustomCoverFlow`).
    func customCoverFlow(gameID: RoadGame.ID, start: Binding<CustomCoverStart?>) -> some View {
        modifier(CustomCoverFlow(gameID: gameID, start: start))
    }
}
