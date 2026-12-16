import SwiftUI
import UIKit

/// The picture that gets shared: the story's generated cover, its title, a few words from the reader, and a small
/// signature. Drawn at 360 x 450 points (the cover takes about 60% to 70% of the height; it gives way a little only when the title and message need the room) and saved at three times that (1080 x 1350, the 4:5 shape Instagram and Facebook
/// feeds like). Always the light look, whatever the phone's appearance setting.
struct ShareCardView: View {
    var coverImageData: Data?
    var title: String
    var message: String

    static let size = CGSize(width: 360, height: 450)

    var body: some View {
        VStack(spacing: 8) {
            if let coverImageData, let uiImage = UIImage(data: coverImageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 5)
                    .frame(maxHeight: 310)
            }

            Text(title)
                .font(.wpSerif(18, weight: .semibold))
                .foregroundStyle(WPColor.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            if !message.isEmpty {
                Text(message)
                    .font(.wpSerifItalic(14))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Text("Created by Family Road Show for iPhone")
                .font(.wpSans(11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(WPColor.amberDeep)
        }
        .padding(14)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(WPColor.cream)
        .environment(\.colorScheme, .light)
    }
}

/// "Share Cover": the reader types a few words, sees the picture, and sends it with the system share sheet (so Instagram,
/// Facebook, Messages and the rest appear when installed). Instagram and Facebook ignore a caption sent along with a picture,
/// so the reader's words are drawn into the picture itself. Only offered for a story with a generated cover (not the stock
/// theme art): see `Story.coverImageData`.
struct ShareCoverSheet: View {
    var storyID: RoadGame.ID

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var picture: UIImage?
    @FocusState private var isTyping: Bool

    private static let maxLength = 140
    private static let previewScale: CGFloat = 0.95

    private var story: RoadGame? { appState.story(with: storyID) }

    /// The words sent along with the picture to apps that do take text (Messages, Mail).
    private var signature: String { "Created by Family Road Show\n\(AppStoreLink.appURL.absoluteString)" }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()

            HStack {
                Text("Share Your Cover")
                    .font(.wpSerif(21, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            if let story, story.coverImageData != nil {
                ScrollView {
                    VStack(spacing: 16) {
                        ShareCardView(coverImageData: story.coverImageData, title: story.title, message: message)
                            .scaleEffect(Self.previewScale)
                            .frame(width: ShareCardView.size.width * Self.previewScale, height: ShareCardView.size.height * Self.previewScale)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Add a few words (optional)", text: $message, axis: .vertical)
                                .lineLimit(1...4)
                                .focused($isTyping)
                                .font(.wpSans(15))
                                .padding(12)
                                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                                .onChange(of: message) { _, newValue in
                                    if newValue.count > Self.maxLength { message = String(newValue.prefix(Self.maxLength)) }
                                }
                            Text("\(message.count) of \(Self.maxLength). Your words are part of the picture, since Instagram and Facebook do not take a caption from another app.")
                                .font(.wpSans(11.5))
                                .foregroundStyle(WPColor.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                            InputSafetyNotice(labels: InputSafety.blockedLabels([("message", message)]))
                        }

                        if let picture, InputSafety.isAllowed(message) {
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
                        } else {
                            ProgressView().padding(.vertical, WPMetrics.pillPadding)
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                // Redrawn a moment after the reader stops typing, not on every key.
                .task(id: message) {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard !Task.isCancelled else { return }
                    picture = render(for: story)
                }
            } else {
                Text("Sharing needs generated cover art. Add it from the Cover Art and Title screen, then come back.")
                    .font(.wpSans(13))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 20)
                Spacer()
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
    }

    /// Draws the picture at three times its point size. nil if the system could not draw it.
    @MainActor
    private func render(for story: RoadGame) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(coverImageData: story.coverImageData, title: story.title, message: message))
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// Opens the system share sheet with the picture as a plain image. Facebook's share extension takes a link OR a picture, and
/// when a link is sent along it shows only the link, so the link text is left out for Facebook and Instagram (Messages, Mail
/// and the rest still get it). SwiftUI's `ShareLink` cannot do that per app, so this uses `UIActivityViewController`.
enum CoverShareSheet {
    private final class LinkTextSource: NSObject, UIActivityItemSource {
        let text: String
        init(text: String) { self.text = text }

        func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any { text }

        func activityViewController(_ activityViewController: UIActivityViewController,
                                    itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
            let name = (activityType?.rawValue ?? "").lowercased()
            if name.contains("facebook") || name.contains("instagram") || name.contains("fb") { return nil }
            return text
        }
    }

    @MainActor
    static func present(image: UIImage, text: String) {
        let controller = UIActivityViewController(activityItems: [image, LinkTextSource(text: text)], applicationActivities: nil)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              let window = scene.keyWindow ?? scene.windows.first,
              var top = window.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }
        // iPad and Mac (iPhone app on a Mac) show the sheet as a popover, which needs somewhere to point.
        controller.popoverPresentationController?.sourceView = top.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
        top.present(controller, animated: true)
    }
}
