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
