import SwiftUI

/// Small, reusable "give a chapter a title" sheet — used both to start a
/// brand-new chapter and to rename an existing one, since both are really
/// the same interaction (one text field, one confirm) with different
/// copy and a different save action.
struct ChapterTitleSheet: View {
    var headerText: String
    var placeholder: String
    var confirmTitle: String
    var initialTitle: String = ""
    var onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var titleText: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetGrabber()

            HStack(alignment: .top) {
                Text(headerText)
                    .font(.wpSerif(21, weight: .semibold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)

            TextField(placeholder, text: $titleText)
                .font(.wpSerifItalic(16))
                .padding(14)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                .padding(.horizontal, 24)
                .submitLabel(.done)
                .onSubmit { save() }

            PrimaryPillButton(title: confirmTitle, systemImage: "checkmark") {
                save()
            }
            .padding(.horizontal, 24)
            .padding(.top, 18)

            Spacer(minLength: 0)
        }
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
        .onAppear { titleText = initialTitle }
    }

    private func save() {
        let trimmed = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Dismiss this sheet first, then bubble the save up — mirrors the
        // "close self, then notify parent" order used elsewhere (e.g. the
        // End Story flow), so the parent's own dismissal/navigation doesn't
        // race with this sheet's own teardown.
        dismiss()
        onSave(trimmed)
    }
}
