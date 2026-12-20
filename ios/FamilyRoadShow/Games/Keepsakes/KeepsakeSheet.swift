import SwiftUI
import UIKit

/// One keepsake, full size: the finished picture and a Share button (the system share sheet, so Messages, Instagram,
/// Save Image and the rest appear). The picture is drawn on the phone from the game's cover art and text; no network.
struct KeepsakeSheet: View {
    let gameID: RoadGame.ID
    let layout: KeepsakeLayout

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var picture: UIImage?
    @State private var writing = false

    private var signature: String { "Made with Family Road Show\n\(AppStoreLink.appURL.absoluteString)" }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()
            HStack {
                Text(layout.name)
                    .font(.wpSerif(21, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").foregroundStyle(WPColor.ink) }
                    .accessibilityLabel("Close")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            ScrollView {
                VStack(spacing: 16) {
                    if let picture {
                        Image(uiImage: picture)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .shadow(color: .black.opacity(0.18), radius: 10, y: 6)
                    } else {
                        VStack(spacing: 10) {
                            ProgressView()
                            if writing {
                                Text("Writing the words for your \(layout.name.lowercased())…")
                                    .font(.wpSans(13, weight: .semibold))
                                    .foregroundStyle(WPColor.inkFaint)
                            }
                        }
                        .frame(height: 300)
                    }

                    if let picture {
                        Button {
                            CoverShareSheet.present(image: picture, text: signature)
                        } label: {
                            HStack {
                                Image(systemName: "square.and.arrow.up")
                                Text("Share").fontWeight(.bold)
                            }
                            .font(.wpSans(15.5))
                            .foregroundStyle(WPColor.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, WPMetrics.pillPadding)
                            .background(WPColor.amberDeep, in: Capsule())
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .task {
            guard let game = appState.story(with: gameID) else { return }
            var content = KeepsakeContent.make(from: game)
            if case .retold = layout.textNeed {
                writing = true
                content.retold = await KeepsakeTextService.shared.text(for: layout, content: content, gameID: gameID, appState: appState)
                writing = false
            }
            picture = layout.render(content)
        }
    }
}

/// A row on the Share screen for one keepsake format: a small preview, the name and what it is.
struct KeepsakeRow: View {
    let layout: KeepsakeLayout
    let content: KeepsakeContent?
    @State private var thumbnail: UIImage?

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: layout.systemImage)
                        .font(.system(size: 22))
                        .foregroundStyle(WPColor.amberDeep)
                }
            }
            .frame(width: 64, height: 64)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .shadow(color: .black.opacity(0.1), radius: 3, y: 2)

            VStack(alignment: .leading, spacing: 3) {
                Text(layout.name)
                    .font(.wpSans(15, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Text(layout.blurb)
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(WPColor.inkFaint)
        }
        .padding(12)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .contentShape(Rectangle())
        .task(id: content?.title) {
            guard let content else { return }
            thumbnail = layout.render(content, scale: 0.3)
        }
    }
}
