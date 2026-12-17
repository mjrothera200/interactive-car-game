import Foundation

/// What Surprise Me remembers on the phone (never synced): the seeds used lately, so a repeat is rare, and the reader's
/// default scope from Settings ("Anything", or "My mix" with the genres they ticked).
final class SurpriseHistory {
    static let shared = SurpriseHistory()

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private enum Key {
        static let recent = "surpriseMe.recentSeedIDs"
        static let usesMix = "surpriseMe.usesMix"
        static let mix = "surpriseMe.mixCategories"
    }

    // MARK: Recent seeds

    var recentSeedIDs: [String] { defaults.stringArray(forKey: Key.recent) ?? [] }

    /// Remembers a seed as used (called once its story has been made), keeping only the latest `SurprisePicker.recentLimit`.
    func noteUsed(_ seedID: String) {
        var ids = recentSeedIDs.filter { $0 != seedID }
        ids.append(seedID)
        if ids.count > SurprisePicker.recentLimit { ids.removeFirst(ids.count - SurprisePicker.recentLimit) }
        defaults.set(ids, forKey: Key.recent)
    }

    // MARK: Default scope (Settings)

    /// True when the reader chose "My mix" in Settings.
    var usesMix: Bool {
        get { defaults.bool(forKey: Key.usesMix) }
        set { defaults.set(newValue, forKey: Key.usesMix) }
    }

    /// The genres ticked for "My mix".
    var mixCategories: Set<StoryGenreCategory> {
        get { Set((defaults.stringArray(forKey: Key.mix) ?? []).compactMap { StoryGenreCategory(rawValue: $0) }) }
        set { defaults.set(newValue.map(\.rawValue).sorted(), forKey: Key.mix) }
    }

    /// What a Surprise Me tap uses unless the reader picks one genre on the card: "My mix" when chosen and at least one genre
    /// is ticked, else "Anything".
    var defaultScope: SurpriseScope {
        let ticked = mixCategories
        return usesMix && !ticked.isEmpty ? .myMix(ticked) : .anything
    }

    /// The default scope for one story length. "My mix" applies to Short and Long Stories only; a Mini Story always uses
    /// Anything, which for it means its six genres.
    func defaultScope(for type: StoryType) -> SurpriseScope {
        type == .microfiction ? .anything : defaultScope
    }
}
