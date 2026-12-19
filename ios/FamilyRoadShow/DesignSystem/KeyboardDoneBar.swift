import SwiftUI
import UIKit

/// Closes the keyboard, whichever text box has it.
enum KeyboardDismiss {
    static func now() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

extension View {
    /// A "Done" bar just above the keyboard that closes it, shown while `isShown` is true.
    func keyboardDoneBar(isShown: Bool) -> some View {
        modifier(KeyboardDoneBar(explicitlyShown: isShown))
    }

    /// A "Done" bar just above the keyboard that closes it, shown whenever the keyboard is up.
    func keyboardDoneBar() -> some View {
        modifier(KeyboardDoneBar(explicitlyShown: nil))
    }

    /// A tap anywhere outside a text box closes the keyboard. The tap still reaches whatever was tapped (a button, a
    /// picker, a toggle), and taps inside text boxes are left alone. Works in a Form, where a SwiftUI tap gesture would
    /// swallow the rows' own taps.
    func dismissesKeyboardOnTapOutside() -> some View {
        background(KeyboardTapOutsideDismisser().frame(width: 0, height: 0))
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

/// Puts a tap recognizer on the window while the view is on screen (see `dismissesKeyboardOnTapOutside`).
private struct KeyboardTapOutsideDismisser: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> InstallerView {
        let view = InstallerView()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ uiView: InstallerView, context: Context) {}

    static func dismantleUIView(_ uiView: InstallerView, coordinator: Coordinator) {
        coordinator.uninstall()
    }

    final class InstallerView: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let window { coordinator?.install(on: window) } else { coordinator?.uninstall() }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var recognizer: UITapGestureRecognizer?

        func install(on window: UIWindow) {
            guard recognizer == nil else { return }
            let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
            tap.cancelsTouchesInView = false
            tap.delegate = self
            window.addGestureRecognizer(tap)
            recognizer = tap
        }

        func uninstall() {
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
        }

        @objc private func tapped() { KeyboardDismiss.now() }

        /// Not for taps in a text box (that would close the keyboard the tap just opened).
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let current = view {
                if current is UITextField || current is UITextView { return false }
                view = current.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
