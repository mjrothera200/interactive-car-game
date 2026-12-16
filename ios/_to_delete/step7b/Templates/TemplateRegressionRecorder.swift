import Foundation

// MARK: - Collects a compact report while a story is written (Mode 2, all genres)
//
// The regression test (`FamilyRoadShowLocalTests/MysteryRegressionTests`) writes several stories in a
// row. The normal test-run log is far too long to paste back for ten stories (it holds every prompt
// and every raw reply), so while this recorder is on, the story service hands it one COMPACT block
// per part (the case, the slots that fell back to stock text and why, the part with the model's
// words marked, the audit flags and the common-sense check) and a few notes (the hero's gender, how
// the case was made). Nothing here is Mystery-specific. It does nothing unless `start()` was called.

final class TemplateRegressionRecorder {
    static let shared = TemplateRegressionRecorder()

    private let lock = NSLock()
    private var recording = false
    private var parts: [String] = []
    private var notes: [String] = []

    var isRecording: Bool {
        lock.lock(); defer { lock.unlock() }
        return recording
    }

    /// Starts recording (and forgets anything recorded before).
    func start() {
        lock.lock(); defer { lock.unlock() }
        recording = true
        parts = []
        notes = []
    }

    /// Stops recording.
    func stop() {
        lock.lock(); defer { lock.unlock() }
        recording = false
    }

    /// Hands back what was recorded for the story just written, and forgets it.
    func takeStory() -> (notes: [String], parts: [String]) {
        lock.lock(); defer { lock.unlock() }
        let result = (notes, parts)
        notes = []
        parts = []
        return result
    }

    func note(_ text: String) {
        lock.lock(); defer { lock.unlock() }
        if recording { notes.append(text) }
    }

    func addPart(_ report: String) {
        lock.lock(); defer { lock.unlock() }
        if recording { parts.append(report) }
    }
}
