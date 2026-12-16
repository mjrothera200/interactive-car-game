import Foundation

/// Whether this device has enough RAM to safely run the free/Microfiction
/// tier's on-device MLX model without risking an OS memory (jetsam) kill.
/// Added after a real on-device crash generating a Microfiction story's
/// 3rd fragment — see `MLXModelProvider.respond(...)`'s `defer { MLX
/// .Memory.clearCache() }` and `MemoryMetricsLogger` for the rest of that
/// investigation, and Matt's own framing for this check: target roughly
/// "iPhone 15 Pro or later," the tier Apple itself drew the line at for
/// its own on-device Apple Intelligence models.
///
/// Checked by RAM amount, not a hardcoded list of device identifiers —
/// RAM is what actually determines the crash risk, and it happens to
/// line up with "iPhone 15 Pro or later" almost exactly (that's the
/// exact device where Apple bumped to 8GB RAM alongside the A17 Pro
/// chip). A RAM floor also automatically covers every future device at
/// or above it with no maintenance, where a device-identifier list would
/// need an app update every time Apple ships a new iPhone — see the
/// conversation that settled on this approach for the fuller reasoning
/// (Apple doesn't offer a clean App Store-level way to restrict install
/// to a specific hardware tier; `UIRequiredDeviceCapabilities`' closest
/// match, `iphone-performance-gaming-tier`, is GPU-tier-based rather
/// than RAM-based and flags the app as a game — not used here).
///
/// Only gates the FREE tier (Microfiction, the only story type that runs
/// the on-device model) — Short Story and Novelette both run through
/// OpenAI regardless of device, so they're unaffected by this check on
/// purpose. See `NewStoryTypePickerView` and `RootTabView`, the two
/// places this is read.
enum DeviceCapability {
    /// The device's physical RAM, in bytes, as `ProcessInfo` reports it.
    /// Logged once — the first time anything here is touched, which
    /// happens at app launch (see `meetsFreeTierHardwareRequirement`
    /// below) — specifically so the REAL number can be read off actual
    /// hardware and used to sanity-check/calibrate
    /// `minimumPhysicalMemoryBytes` below.  `ProcessInfo.physicalMemory`
    /// is documented to report somewhat less than a device's marketed
    /// RAM figure (the OS reserves some), so the exact boundary between
    /// e.g. a 6GB and an 8GB device isn't something to guess at without
    /// a real reading from hardware on both sides of it.
    static let physicalMemoryBytes: UInt64 = {
        let bytes = ProcessInfo.processInfo.physicalMemory
        let gib = Double(bytes) / 1_073_741_824
        print("[FamilyRoadShow/Hardware] physicalMemory: \(bytes) bytes (\(String(format: "%.2f", gib)) GiB)")
        return bytes
    }()

    /// Calibrated against a real reading, not guessed: a real iPhone 16
    /// Pro (8GB-marketed) reported `physicalMemoryBytes` as
    /// 8,014,741,504 bytes — close to the decimal 8,000,000,000 the
    /// marketed figure suggests, not the binary 8 GiB (8,589,934,592)
    /// the raw chip capacity would be; some of that gap is the OS's own
    /// reservation, some is decimal-vs-binary units, and the exact split
    /// doesn't matter — what matters is this one real number to anchor
    /// against. 7,000,000,000 bytes sits comfortably below it (about
    /// 1 billion bytes / ~1GB of margin) while still comfortably above
    /// where a 6GB-marketed device should land (proportionally, close to
    /// 6,000,000,000 bytes — roughly another 1 billion bytes of margin
    /// on that side). Still no confirmed reading from an actual 6GB
    /// device, so that side is inference from the same unit pattern
    /// rather than a second measurement — but the margin on both sides
    /// is wide enough that this should hold even if that inference is
    /// slightly off. Revisit if a real 6GB-device reading ever becomes
    /// available.
    static let minimumPhysicalMemoryBytes: UInt64 = 7_000_000_000

    /// User-facing figure for sheet copy — the MARKETED RAM amount this
    /// floor is meant to represent, not the raw byte threshold above
    /// (which reads a bit lower — see `physicalMemoryBytes`'s doc
    /// comment). Nobody should see "7,000,000,000 bytes" in the UI.
    /// Update this alongside `minimumPhysicalMemoryBytes` if the floor
    /// ever moves to a different RAM tier.
    static let minimumMemoryDisplayString = "8GB"

    /// Whether this device meets the RAM floor for the free/Microfiction
    /// tier. A `static let`, not a computed property, so it's evaluated
    /// — and `physicalMemoryBytes` logged — exactly once per launch no
    /// matter how many places read it (the New Story picker, the
    /// startup notice, anywhere else that cares later).
    ///
    /// Checks `AppConfig.forceInsufficientHardwareForTesting` first —
    /// see that flag's own doc comment. That's the one to flip to test
    /// this on real qualifying hardware; this line shouldn't need
    /// editing by hand for that.
    static let meetsFreeTierHardwareRequirement: Bool = {
        if AppConfig.forceInsufficientHardwareForTesting { return false }
        return physicalMemoryBytes >= minimumPhysicalMemoryBytes
    }()
}
