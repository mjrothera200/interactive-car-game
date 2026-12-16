import Foundation
#if canImport(Darwin)
import Darwin
#endif

// MARK: - Shared plumbing for the manual-only OpenAI regression tests
//
// Every test in `FamilyRoadShowOpenAITests` writes its results under
// `other/regression-results/<timestamp>_<kind>/` and wants the same raw
// console capture + usage-CSV extraction, so that machinery lives here
// once rather than being copy-pasted into every new test file added to
// this target.
enum RegressionTestSupport {

    /// Creates (and returns) a fresh, timestamped results folder under
    /// `other/regression-results/` -- `yyyy-MM-dd_HH-mm-ss_<kind>`, e.g.
    /// `2026-09-27_16-04-11_end-to-end` -- both a valid Mac folder name and
    /// self-describing when several tests' results sit side by side in the
    /// same parent folder. `kind` should be a short, filesystem-safe slug
    /// naming which test produced it (e.g. "end-to-end",
    /// "full-parameters").
    ///
    /// `callerFilePath` defaults to `#filePath`, which Swift evaluates AT
    /// THE CALL SITE, not here -- so every test file gets its own correct
    /// path (this file's own `#filePath` would be wrong for all of them)
    /// without having to pass it explicitly. Repo root is resolved by
    /// stripping this file's own name plus its two parent directories
    /// (`FamilyRoadShowOpenAITests/`, `ios/`) -- every test file lives at that
    /// same depth, so this works unchanged for all of them, on whichever
    /// Mac actually compiles the target.
    static func makeResultsDirectory(kind: String, callerFilePath: String = #filePath) throws -> URL {
        var repoRoot = URL(fileURLWithPath: callerFilePath)
        repoRoot.deleteLastPathComponent() // the calling file's own name
        repoRoot.deleteLastPathComponent() // FamilyRoadShowOpenAITests/
        repoRoot.deleteLastPathComponent() // ios/

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss" // no colons/slashes -- a valid Mac folder name
        let stamp = formatter.string(from: Date())
        let safeKind = kind.replacingOccurrences(of: " ", with: "-")

        let dir = repoRoot
            .appendingPathComponent("other")
            .appendingPathComponent("regression-results")
            .appendingPathComponent("\(stamp)_\(safeKind)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Filters a raw captured console log down to just the
    /// `USAGE_CSV:`/`USAGE_CSV_RUNNING:` lines `OpenAIDiagnostics` prints,
    /// in the order they occurred -- ready to paste into the pricing
    /// workbook the same way every hand-pasted console log has been used
    /// so far this project.
    static func writeUsageCSV(fromRawLog rawLog: URL, to destination: URL) {
        guard let raw = try? String(contentsOf: rawLog, encoding: .utf8) else { return }
        let usageLines = raw
            .components(separatedBy: .newlines)
            .filter { $0.contains("USAGE_CSV") }
        try? usageLines.joined(separator: "\n").write(to: destination, atomically: true, encoding: .utf8)
    }

    /// A random "what happens next" suggestion, or "Surprise Me!" when
    /// there isn't one -- the picking rule every test in this target uses
    /// at each fragment-adding/changing step.
    static func pickIdea(from suggestions: [String]?) -> String {
        guard let suggestions, let picked = suggestions.randomElement(), !picked.isEmpty else {
            return "Surprise Me!"
        }
        return picked
    }
}

/// Redirects the process's stdout to a file for as long as this object is
/// alive (until `stop()` is called), then restores the original stdout --
/// how these tests capture `OpenAIDiagnostics`'s `print(...)`-based
/// `USAGE_CSV`/`USAGE_CSV_RUNNING` lines verbatim without `OpenAIDiagnostics`
/// itself needing to know it's being tested. Standard `dup`/`dup2` around
/// `STDOUT_FILENO` -- Xcode's live console pane goes quiet for the duration
/// (everything's going to the file instead); check `console_raw.log` or
/// `usage_csv.txt` afterward instead of watching it live.
final class StdoutCapture {
    private let originalStdoutFD: Int32
    private let fileHandle: FileHandle
    private var stopped = false

    init(to fileURL: URL) throws {
        FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        guard let handle = FileHandle(forWritingAtPath: fileURL.path) else {
            throw NSError(
                domain: "StdoutCapture", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not open \(fileURL.path) for writing"]
            )
        }
        fileHandle = handle
        originalStdoutFD = dup(STDOUT_FILENO)
        fflush(stdout)
        dup2(handle.fileDescriptor, STDOUT_FILENO)
    }

    func stop() {
        guard !stopped else { return }
        stopped = true
        fflush(stdout)
        dup2(originalStdoutFD, STDOUT_FILENO)
        close(originalStdoutFD)
        try? fileHandle.close()
    }

    deinit {
        stop()
    }
}
