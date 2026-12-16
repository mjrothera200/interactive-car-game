import Foundation
import Darwin
import MLX

/// Prints one CSV line of memory metrics to the console, gated by
/// `AppConfig.logMemoryMetrics` — see that flag's own doc comment for
/// when to flip it on. Added after a real on-device crash (an OS jetsam
/// kill generating the 3rd fragment of a Microfiction story) that
/// Instruments' Allocations template traced to `MLXModelProvider
/// .respond(...)` leaving roughly 0.5-0.75GB of MLX GPU cache
/// uncollected on every call — see that file's `defer { MLX.Memory
/// .clearCache() }`, added for the same crash. This logger is how to
/// confirm that fix holds (and catch any regression) from a plain
/// console log pasted into a spreadsheet, without needing Instruments
/// attached on every run.
///
/// Columns, in order — every one is either an Apple/MLX API with a
/// well-defined unit, or ISO8601 wall-clock time, so a run's output
/// pastes directly into a spreadsheet as CSV:
///
///   timestamp, event, engine, durationSeconds, residentMB, availableMB, mlxActiveMB, mlxCacheMB, mlxPeakMB, fileSizeKB
///
/// - `event` is a short, engine-agnostic label from a shared vocabulary
///   both narration engines log identically — `"copy_start"`/
///   `"copy_done"` (copying the bundled model into the on-disk cache),
///   `"load_start"`/`"load_done"` (`fromPretrained(_:)`, reading those
///   files into memory/GPU), `"generation_start"`/`"generation_done"`,
///   and `"narration_request"` — plus a few app-level events that
///   aren't engine-specific at all (`"launch"`, `"scenePhase_*"`,
///   `"memoryWarning"`). Deliberately NOT prefixed `qwen_`/`soprano_`
///   the way earlier revisions of this file were — see `engine` below
///   for how to tell the two apart instead — specifically so the two
///   engines' CSV lines line up under the exact same `event` value and
///   can be filtered/grouped/compared directly in a spreadsheet.
/// - `engine` — which narration engine logged this line: `"qwen"` or
///   `"soprano"`. Empty for the app-level events above, which aren't
///   tied to either engine.
/// - `durationSeconds` — how long the stage that just finished took,
///   logged only on a `"_done"` event, computed from a `Date()`
///   captured right before the matching `"_start"` event. Empty on
///   every other row. Answers "how long did each stage take" directly
///   from this one column, without having to subtract two `timestamp`
///   values by hand — useful in general, but especially for comparing
///   Soprano against Qwen, since the two engines' own timestamps are
///   never from the same run.
/// - `residentMB` — the process's actual resident memory (RSS), the
///   same number Xcode's own memory gauge shows. Read via
///   `mach_task_basic_info`/`task_info`, the standard low-level way to
///   get this on Apple platforms — there's no public Foundation/Swift
///   wrapper for it.
/// - `availableMB` — `os_proc_available_memory()`: headroom before iOS
///   is likely to jetsam this process, i.e. how close to that crash the
///   app is right now. !!! VERIFY ON DEVICE: this call couldn't be
///   compile-checked from the session that wrote it (no Xcode/SDK
///   headers available there) — it's a real, stable public API
///   (`<os/proc.h>`, iOS 13+/macOS 10.15+), but if it fails to build,
///   delete just this one field/column; nothing else in this file
///   depends on it.
/// - `mlxActiveMB`/`mlxCacheMB`/`mlxPeakMB` — `MLX.Memory`'s own stats,
///   confirmed against mlx-swift 0.31.6 source (the version this
///   project pins, per `Package.resolved`): `activeMemory` is what MLX
///   currently has genuinely in use, `cacheMemory` is what it's holding
///   but not using — exactly what `clearCache()` frees — and
///   `peakMemory` is the high-water mark since process launch. These
///   three, read right after `respond(...)`'s own `clearCache()` call
///   has already run, are what actually shows whether that fix is
///   working, as distinct from `residentMB`/`availableMB`, which
///   reflect the whole app (SwiftUI, image caches, everything else),
///   not just MLX.
/// - `fileSizeKB` — the size, in KB, of the audio file a narration engine
///   just wrote to `NarrationCache` for this fragment. Empty for every
///   event except `"narration_request"`, where a narration engine passes
///   it in explicitly (see `SopranoNarrationEngine.renderFragment(_:)`)
///   — lets a run's output show, per fragment, how big the on-disk clip
///   actually came out, useful for comparing engines' output size
///   alongside how much memory/time each one took.
///
/// Every line also gets appended to a file on disk
/// (`Documents/DebugLogs/memory_metrics.csv`), not just printed — added
/// after a real on-device narration hang (Qwen's first run: the app
/// stopped responding and was gone, with nothing in Xcode's console,
/// because it wasn't tethered, and nothing in Analytics, either because
/// no crash report was ever generated or the OS hadn't synced one yet).
/// A `print()`-only log is worthless for exactly the case it's most
/// needed: a crash/hang nobody was watching live. The file survives
/// that — each line is flushed to disk the moment it's written (open,
/// append, close), so even a hard kill only loses whatever would have
/// been logged AFTER the last completed line, and the file itself is
/// reachable afterward two ways: `UIFileSharingEnabled` (see
/// `project.yml`'s Info.plist block) exposes the app's whole Documents
/// folder — this file included — directly in the Files app under "On My
/// iPhone," no cable or Xcode needed; `HelpSupportDetailView`'s "Share
/// Debug Log" button is the faster path when the phone's right there.
/// Fine-grained stage events (`"copy_start"`/`"_done"`,
/// `"load_start"`/`"_done"`, `"generation_start"`/`"_done"`) bracket
/// every step of a narration engine's model-load and generate calls
/// specifically so that if one of them hangs again, the LAST line in
/// this file says exactly which step it never came back from, rather
/// than just "somewhere in narration." See
/// `QwenNarrationEngine.loadModelIfNeeded()`/`renderFragment(_:)` (and
/// the equivalent `SopranoNarrationEngine` methods) for where these
/// actually get logged — identically shaped on both engines, so a run
/// of one compares directly against a run of the other via the
/// `engine` column.
///
/// This is the deliberately TRIMMED default event set for both
/// engines as of the Soprano/Qwen logging cleanup. Three Qwen-only
/// diagnostics that predate this cleanup — the full
/// `generationParameters` dump, the 5-second
/// `qwen_generate_still_running_*s` heartbeat, and `generateStream`'s
/// own `qwen_generateStream_info` telemetry (these three keep their
/// own free-form, Qwen-specific event text rather than joining the
/// shared vocabulary above, since Soprano has no equivalent to compare
/// them against) — are OFF by default, gated behind
/// `QwenNarrationEngine.verboseDiagnosticLogging`; flip that switch
/// back to `true` (not deleted, specifically so this remains one-line
/// to undo) if a future run — e.g. a full-text test running far
/// longer than anything tested so far — needs that level of detail
/// again, particularly the heartbeat, which is the one signal here
/// that would catch a genuine hang rather than just a slow
/// completion.
enum MemoryMetricsLogger {
    private static let logTag = "[FamilyRoadShow/Memory]"

    /// `Documents/DebugLogs/memory_metrics.csv` — `Documents` (not
    /// `Library/Caches`, where `NarrationCache` lives) specifically
    /// because `UIFileSharingEnabled` only exposes Documents to the
    /// Files app, and because Documents is what iOS backs up and is
    /// slower to evict than Caches — this log needs to still be there
    /// after whatever just went wrong.
    private static let logDirectory: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DebugLogs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Exposed so `HelpSupportDetailView`'s "Share Debug Log" button can
    /// hand this exact file to a share sheet without duplicating the
    /// path logic above.
    static let logFileURL = logDirectory.appendingPathComponent("memory_metrics.csv")

    private static let csvHeader = "timestamp,event,engine,durationSeconds,residentMB,availableMB,mlxActiveMB,mlxCacheMB,mlxPeakMB,fileSizeKB"

    /// Appends one line, creating the file (with a header row) on first
    /// write. Opens, writes, and closes fresh every call rather than
    /// holding a long-lived `FileHandle` open across calls — a little
    /// slower, but that's irrelevant at this call volume (at most a
    /// couple dozen lines per narrated chapter), and it means every
    /// single line is its own complete, flushed, closed write: nothing
    /// is ever sitting in a buffer that a hard kill could still lose.
    private static func appendToFile(_ line: String) {
        let fileExists = FileManager.default.fileExists(atPath: logFileURL.path)
        let content = fileExists ? (line + "\n") : (csvHeader + "\n" + line + "\n")
        guard let data = content.data(using: .utf8) else { return }
        if fileExists, let handle = try? FileHandle(forWritingTo: logFileURL) {
            defer { try? handle.close() }
            handle.seekToEndOfFile()
            handle.write(data)
        } else {
            try? data.write(to: logFileURL, options: .atomic)
        }
    }

    /// Prints one CSV line when `AppConfig.logMemoryMetrics` is `true`;
    /// a no-op otherwise, cheap enough to call unconditionally from
    /// every call site rather than guarding each call with the flag
    /// itself. `event` is a short, fixed, engine-agnostic label (see
    /// the type-level doc comment's event vocabulary); `engine` names
    /// which narration engine logged it (`"qwen"`/`"soprano"`, nil for
    /// app-level events); `durationSeconds` belongs on a `"_done"`
    /// event only, timed from the matching `"_start"`.
    static func log(event: String, engine: String? = nil, durationSeconds: Double? = nil, fileSizeKB: Double? = nil) {
        guard AppConfig.logMemoryMetrics else { return }
        #if targetEnvironment(simulator)
        // MLX is Apple-Silicon-GPU-only and does not run in the iOS
        // Simulator at all (a known MLX limitation — see
        // `SopranoNarrationEngine`'s own note on ml-explore/mlx#2605).
        // Merely READING `MLX.Memory.activeMemory`/`cacheMemory`/
        // `peakMemory` below is enough to reach into MLX's underlying
        // device/allocator machinery, which crashes on the Simulator
        // with a libc++ hardening assertion deep in MLX's own C++
        // internals (`basic_string(const char*) detected nullptr`)
        // instead of failing gracefully — confirmed on a real Simulator
        // run. Since `log(event:)` fires unconditionally at every app
        // launch (see `FamilyRoadShowApp`), that took down Simulator runs
        // entirely, not just local-model testing. There's no MLX GPU to
        // measure on the Simulator anyway (see this flag's own doc
        // comment — the metrics only need to work on a real device), so
        // this just no-ops here instead of crashing.
        return
        #else
        let timestamp = ISO8601DateFormatter().string(from: Date())
        let fields = [
            timestamp,
            event,
            engine ?? "",
            formatDuration(durationSeconds),
            format(residentMemoryMB()),
            format(availableMemoryMB()),
            format(Double(MLX.Memory.activeMemory) / 1_048_576),
            format(Double(MLX.Memory.cacheMemory) / 1_048_576),
            format(Double(MLX.Memory.peakMemory) / 1_048_576),
            format(fileSizeKB),
        ]
        let line = fields.joined(separator: ",")
        print("\(logTag) CSV \(line)")
        appendToFile(line)
        #endif
    }

    private static func format(_ megabytes: Double?) -> String {
        guard let megabytes else { return "" }
        return String(format: "%.1f", megabytes)
    }

    /// Same idea as `format(_:)` above but with two decimal places
    /// rather than one — a render typically takes single-digit-to-low-
    /// double-digit seconds, where a tenth-of-a-second's precision is
    /// too coarse to usefully compare two engines' timings against each
    /// other.
    private static func formatDuration(_ seconds: Double?) -> String {
        guard let seconds else { return "" }
        return String(format: "%.2f", seconds)
    }

    /// The process's resident memory (RSS) in MB — the same number
    /// Xcode's own memory gauge shows. This exact `mach_task_basic_info`
    /// / `task_info` pattern is the long-established, widely-used way to
    /// read it on Apple platforms.
    private static func residentMemoryMB() -> Double? {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Double(info.resident_size) / 1_048_576
    }

    /// Headroom before iOS is likely to jetsam this process, per
    /// `os_proc_available_memory()`. See the type-level doc comment's
    /// "!!! VERIFY ON DEVICE" note — this is the one line in this file
    /// that couldn't be checked against a real SDK before landing here.
    private static func availableMemoryMB() -> Double? {
        Double(os_proc_available_memory()) / 1_048_576
    }
}
