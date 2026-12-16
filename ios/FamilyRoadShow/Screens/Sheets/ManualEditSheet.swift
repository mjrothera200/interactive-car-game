import SwiftUI

/// A plain text editor for a single fragment, offered alongside "Change
/// this Part of the Story" as a manual escape hatch — for a reader who
/// already knows exactly what they want changed (a name, a typo, one line
/// that isn't landing) and would rather write it themselves than describe
/// it as a prompt and wait for a regeneration. Saves the typed text
/// verbatim via `AppState.setFragmentText`, which never touches the
/// generation service at all.
struct ManualEditSheet: View {
    var storyID: RoadGame.ID
    var chapterIndex: Int
    var fragmentIndex: Int
    var initialText: String
    var onSaved: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SheetGrabber()

            HStack(alignment: .top) {
                Text("Edit This Text")
                    .font(.wpSerif(21, weight: .semibold))
                Spacer()
                Button { onCancel() } label: {
                    Image(systemName: "xmark").foregroundStyle(WPColor.ink)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 6)

            ManualEditPanel(storyID: storyID, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex, initialText: initialText, onSaved: onSaved)

            Spacer(minLength: 0)
        }
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
        // The same keyboard behaviour as in the Change dialog's Manual Edit tab.
        .keyboardDoneToolbar()
        .contentShape(Rectangle())
        .onTapGesture { KeyboardDismiss.now() }
    }
}

/// Closes the keyboard, whichever text box has it.
enum KeyboardDismiss {
    static func now() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension View {
    /// A "Done" bar just above the keyboard that closes it, for every text box in the view. It is drawn by the view
    /// itself (a bar at the bottom of the safe area, shown while the keyboard is up) and does not rely on a navigation
    /// bar, which a sheet does not have: the system's own keyboard toolbar does not appear in a sheet without one.
    func keyboardDoneToolbar() -> some View {
        modifier(KeyboardDoneBar(explicitlyShown: nil))
    }

    /// The same bar, shown while `isShown` is true (for a view that knows which of its text boxes has the focus).
    func keyboardDoneBar(isShown: Bool) -> some View {
        modifier(KeyboardDoneBar(explicitlyShown: isShown))
    }
}

private struct KeyboardDoneBar: ViewModifier {
    /// nil: follow the keyboard (shown while it is up). Otherwise: shown while this is true.
    let explicitlyShown: Bool?
    @State private var keyboardUp = false

    private var isShown: Bool { explicitlyShown ?? keyboardUp }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isShown {
                    HStack {
                        Spacer()
                        Button("Done") { KeyboardDismiss.now() }
                            .font(.wpSans(15, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 9)
                    }
                    .background(WPColor.paper)
                    .overlay(alignment: .top) { Rectangle().fill(WPColor.line).frame(height: 1) }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeOut(duration: 0.2), value: isShown)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardUp = false
            }
    }
}

/// The manual-edit editor itself (explanation, text box, Save button), without a sheet around it, so the Change
/// dialog's "Manual Edit" tab shows exactly the editor `ManualEditSheet` has always shown.
struct ManualEditPanel: View {
    var storyID: RoadGame.ID
    var chapterIndex: Int
    var fragmentIndex: Int
    var initialText: String
    var onSaved: () -> Void

    @EnvironmentObject private var appState: AppState
    @State private var text: String = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var moderationBlocked: ModerationBlockedError?

    private var isUnchanged: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines) == initialText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Change the words directly — this replaces the text exactly as written, with nothing regenerated.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .padding(.horizontal, 24)
                .padding(.bottom, 14)

            // Takes all the height the dialog has left (down to the Save button), so the whole text is visible
            // without scrolling for as long as it fits.
            TextEditor(text: $text)
                .font(.wpSerif(16))
                .foregroundStyle(WPColor.ink)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .padding(10)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                .padding(.horizontal, 24)
                // The editor takes the room that is left; with the keyboard open it shrinks (down to this) instead of
                // pushing the Save button under the keyboard.
                .frame(minHeight: 110, maxHeight: .infinity)

            if isSaving {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Checking and saving...")
                        .font(.wpSans(12, weight: .semibold))
                        .foregroundStyle(WPColor.inkFaint)
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
            }

            PrimaryPillButton(title: "Save This Text", systemImage: "checkmark") {
                save()
            }
            .disabled(isSaving || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isUnchanged)
            .opacity(isSaving || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isUnchanged ? 0.4 : 1)
            .padding(.horizontal, 24)
            .padding(.top, 16)

            if let errorMessage {
                Text(errorMessage)
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.error)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
            }
        }
        .frame(maxHeight: .infinity)
        .onAppear { text = initialText }
        .moderationAlert($moderationBlocked, buttonTitle: "Edit")
    }

    /// Checks the text (OpenAI moderation, or the on-device guard), tells the Open AI chain about it when the story
    /// has one, then saves it. When any step fails the text is not saved, a message says why, and the reader's
    /// words stay in the box so they can fix them and try again.
    private func save() {
        errorMessage = nil
        isSaving = true
        let edited = text
        Task {
            do {
                try await appState.setFragmentText(storyID, chapterIndex: chapterIndex, fragmentIndex: fragmentIndex, to: edited)
                isSaving = false
                onSaved()
            } catch {
                isSaving = false
                if let blocked = error as? ModerationBlockedError {
                    moderationBlocked = blocked
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
