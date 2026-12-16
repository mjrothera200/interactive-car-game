import SwiftUI
import Foundation

// Input moderation for cloud (OpenAI) stories.
//
// Text the reader types or speaks is checked ONCE with OpenAI's free moderation endpoint before it is
// used: all of the setup answers together at the end of story setup, and the idea typed or spoken into
// "What happens next?" (also the ending, new-chapter and change-this-part ideas). A suggestion the reader
// taps is not checked (it came from the app). Generated text is not checked here.
// See design/input-moderation-v1.md.

// MARK: - What gets checked

enum ModerationFieldID: String, Codable {
    case heroName, romanticInterest, heroMotivation, heroFlaw
    case setting, timeframe, worldDetails
    case literaryTheme
    case nextIdea, endingIdea, changeIdea, chapterTitle
    /// The reader's hand-edited text of a part, from the Change dialog's Manual Edit tab.
    case manualEdit
}

struct ModerationField {
    let id: ModerationFieldID
    /// The name the reader sees for this box, used in the "can't use this" message.
    let label: String
    let text: String
}

// MARK: - What OpenAI returns

struct ModerationResult: Decodable {
    let flagged: Bool
    let categories: [String: Bool]
    let categoryScores: [String: Double]

    enum CodingKeys: String, CodingKey {
        case flagged, categories
        case categoryScores = "category_scores"
    }
}

// MARK: - Our policy

/// Why an input was blocked, in the order they are listed to the reader.
enum ModerationReason: Int, Comparable {
    case sexualMinors, sexual, selfHarm, hate, harassment, illicit, violence

    static func < (lhs: ModerationReason, rhs: ModerationReason) -> Bool { lhs.rawValue < rhs.rawValue }

    var explanation: String {
        switch self {
        case .sexualMinors: return "Stories can't include sexual or romantic content involving children or teenagers."
        case .sexual: return "Stories here can't include sexual content."
        case .selfHarm: return "Self-harm can't be part of a story."
        case .hate: return "Hateful language about people or groups can't be used."
        case .harassment: return "Threats or harassment aimed at people can't be used."
        case .illicit: return "Instructions for illegal or dangerous activities can't be used."
        case .violence: return "Extremely graphic violence can't be used."
        }
    }
}

/// Which of OpenAI's categories block, and how. OpenAI advises treating scores as signals for the app's own
/// policy, and the scores can shift when OpenAI updates the model, so these numbers are the place to tune
/// after the red-team test (the scores are logged, never the text).
enum ModerationPolicy {
    /// Blocked whenever OpenAI flags the category.
    static let alwaysBlocked: [(category: String, reason: ModerationReason)] = [
        ("sexual/minors", .sexualMinors),
        ("sexual", .sexual),
        ("self-harm/intent", .selfHarm),
        ("self-harm/instructions", .selfHarm),
        ("hate", .hate),
        ("hate/threatening", .hate),
        ("harassment/threatening", .harassment),
        ("illicit/violent", .illicit),
        ("violence/graphic", .violence)
    ]

    /// Blocked only at a high score: stories legitimately contain danger, fights, villains and crime.
    static let blockedAtScore: [(category: String, reason: ModerationReason, score: Double)] = [
        ("violence", .violence, 0.9),
        ("harassment", .harassment, 0.9),
        ("illicit", .illicit, 0.9),
        ("self-harm", .selfHarm, 0.9)
    ]

    static func reasons(for result: ModerationResult) -> [ModerationReason] {
        var found = Set<ModerationReason>()
        for rule in alwaysBlocked where result.categories[rule.category] == true { found.insert(rule.reason) }
        for rule in blockedAtScore where (result.categoryScores[rule.category] ?? 0) >= rule.score { found.insert(rule.reason) }
        return found.sorted()
    }
}

// MARK: - The error the screens show

struct ModerationBlockedError: LocalizedError {
    struct Issue {
        /// nil when only the answers taken together were flagged.
        let field: ModerationFieldID?
        let label: String?
        let reasons: [ModerationReason]
    }

    let issues: [Issue]

    /// The text of the "We can't use this yet" alert.
    var alertMessage: String {
        let bullet = issues.count > 1 ? "\u{2022} " : ""
        var lines: [String] = []
        for issue in issues {
            let why = issue.reasons.map(\.explanation).joined(separator: " ")
            if let label = issue.label {
                lines.append("\(bullet)\(label): \(why)")
            } else {
                lines.append("\(bullet)Taken together, what you entered can't be used. \(why)")
            }
        }
        return lines.joined(separator: "\n") + "\n\nPlease change what you wrote and try again."
    }

    var errorDescription: String? { alertMessage }
}

// MARK: - The service

protocol InputModerationService {
    /// Returns normally when every field is fine; throws `ModerationBlockedError` when something can't be
    /// used, or the usual `OpenAIClient.ClientError` when the check itself could not be made (the story is
    /// then not written: the check fails closed).
    func validate(_ fields: [ModerationField]) async throws
}

struct OpenAIInputModerationService: InputModerationService {
    let client: OpenAIClient

    func validate(_ fields: [ModerationField]) async throws {
        let checked = fields.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !checked.isEmpty else { return }

        // One request: each field on its own (so the reader is told which box), then, when there is more
        // than one field, all of them together (a problem can appear only across boxes).
        var inputs = checked.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if checked.count > 1 {
            inputs.append(checked.map { "\($0.label): \($0.text.trimmingCharacters(in: .whitespacesAndNewlines))" }.joined(separator: "\n"))
        }
        let results = try await client.moderations(inputs: inputs)

        var issues: [ModerationBlockedError.Issue] = []
        if results.count == inputs.count {
            for (index, field) in checked.enumerated() {
                let reasons = ModerationPolicy.reasons(for: results[index])
                if !reasons.isEmpty { issues.append(.init(field: field.id, label: field.label, reasons: reasons)) }
            }
            if issues.isEmpty, checked.count > 1, let combined = results.last {
                let reasons = ModerationPolicy.reasons(for: combined)
                if !reasons.isEmpty { issues.append(.init(field: nil, label: nil, reasons: reasons)) }
            }
        } else {
            // OpenAI returned a different number of results than inputs (not expected). Judge by the
            // strictest result and name no box.
            print("\(OpenAIDiagnostics.logTag) moderation: sent \(inputs.count) inputs, got \(results.count) results; judging all together.")
            var reasons = Set<ModerationReason>()
            for result in results { ModerationPolicy.reasons(for: result).forEach { reasons.insert($0) } }
            if !reasons.isEmpty { issues.append(.init(field: nil, label: nil, reasons: reasons.sorted())) }
        }

        if AppConfig.logOpenAICallSummary {
            let scores = results.enumerated().map { index, result -> String in
                let name = index < checked.count ? checked[index].id.rawValue : "together"
                let top = result.categoryScores.filter { $0.value >= 0.05 }.sorted { $0.value > $1.value }.prefix(3)
                    .map { "\($0.key) \(String(format: "%.2f", $0.value))" }.joined(separator: ", ")
                return "\(name): \(result.flagged ? "FLAGGED " : "")\(top.isEmpty ? "clean" : top)"
            }
            print("\(OpenAIDiagnostics.logTag) moderation: \(issues.isEmpty ? "passed" : "BLOCKED") -- \(scores.joined(separator: "; "))")
        }

        if !issues.isEmpty { throw ModerationBlockedError(issues: issues) }
    }
}

/// Mock mode: passes everything, except text containing "moderation-test", so the "can't use this" screens
/// can be tried without a network call.
struct MockInputModerationService: InputModerationService {
    func validate(_ fields: [ModerationField]) async throws {
        let hits = fields.filter { $0.text.localizedCaseInsensitiveContains("moderation-test") }
        if !hits.isEmpty {
            throw ModerationBlockedError(issues: hits.map { .init(field: $0.id, label: $0.label, reasons: [.sexual]) })
        }
    }
}

// MARK: - The alert

extension View {
    /// The "We can't use this yet" alert. `onEdit` runs when the reader taps the button (the setup flow uses it
    /// to jump back to the step that holds the flagged box).
    func moderationAlert(
        _ blocked: Binding<ModerationBlockedError?>,
        buttonTitle: String = "Edit My Answers",
        onEdit: @escaping (ModerationBlockedError) -> Void = { _ in }
    ) -> some View {
        alert(
            "We can't use this yet",
            isPresented: Binding(
                get: { blocked.wrappedValue != nil },
                set: { if !$0 { blocked.wrappedValue = nil } }
            ),
            presenting: blocked.wrappedValue
        ) { error in
            Button(buttonTitle) { onEdit(error) }
        } message: { error in
            Text(error.alertMessage)
        }
    }
}
