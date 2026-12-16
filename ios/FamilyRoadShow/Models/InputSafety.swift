import SwiftUI

/// The app's built-in, on-device safety check for anything a person types (`LocalLLMGuard.screenInput`: sexual
/// content, profanity, hate, graphic violence, self-harm, dangerous instructions, prompt injection). It needs no
/// network, so it works in the car. Every input box whose words can end up in a game, read aloud, saved or shared
/// runs through it, and the screen shows `InputSafetyNotice` and keeps Save or Share off until the words are changed.
enum InputSafety {
    /// The labels of the fields whose text the check blocks, in the order given. Empty when everything is fine.
    static func blockedLabels(_ fields: [(label: String, text: String)]) -> [String] {
        fields.filter { !$0.text.trimmedText.isEmpty && LocalLLMGuard.screenInput($0.text) != nil }.map(\.label)
    }

    /// True when `text` passes the check.
    static func isAllowed(_ text: String) -> Bool {
        text.trimmedText.isEmpty || LocalLLMGuard.screenInput(text) == nil
    }

    /// The message for blocked fields ("Some words in the trip name can't be used ..."), or nil when none is blocked.
    static func message(for labels: [String]) -> String? {
        guard !labels.isEmpty else { return nil }
        let list: String
        switch labels.count {
        case 1: list = labels[0]
        case 2: list = "\(labels[0]) and \(labels[1])"
        default: list = labels.dropLast().joined(separator: ", ") + " and " + (labels.last ?? "")
        }
        return "Some words in the \(list) can't be used in a family game. Please change them."
    }
}

/// The red line shown under a form when `InputSafety` blocks something.
struct InputSafetyNotice: View {
    let labels: [String]

    var body: some View {
        if let message = InputSafety.message(for: labels) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.wpSans(13, weight: .semibold))
                .foregroundStyle(WPColor.error)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
