import Foundation

/// When to ask the reader to rate the app (Apple's own star-rating dialog, `requestReview`).
///
/// The dialog is Apple's: it decides whether to show it (at most three times a year per reader, and never in TestFlight
/// builds), and the app cannot tell whether the reader rated, dismissed it or never saw it. So the app keeps its own, gentler
/// rule on top: the first time is right after the reader finishes a story, and it asks again only if at least
/// `minimumDaysBetweenAsks` days have passed, and no more than `maximumAsks` times in all. It is never asked in Audio Mode
/// (often used while driving): `StoryLibraryView` asks, after the "Your Story is Complete!" sheet is closed
/// (`AppState.reviewAskPending`). Settings > About > Rate Family Road Show (`AppStoreLink.writeReviewURL`) is always available.
enum ReviewPrompt {
    static let minimumDaysBetweenAsks = 120
    static let maximumAsks = 3

    private static let lastAskedKey = "roadshow.review.lastAskedAt"
    private static let countKey = "roadshow.review.askCount"

    /// True when the reader may be asked now.
    static func isDue(now: Date = Date(), defaults: UserDefaults = .standard) -> Bool {
        let count = defaults.integer(forKey: countKey)
        guard count < maximumAsks else { return false }
        guard let last = defaults.object(forKey: lastAskedKey) as? Date else { return true }
        let days = now.timeIntervalSince(last) / 86_400
        return days >= Double(minimumDaysBetweenAsks)
    }

    /// Notes that the dialog was requested, whether or not Apple chose to show it.
    static func recordAsk(now: Date = Date(), defaults: UserDefaults = .standard) {
        defaults.set(now, forKey: lastAskedKey)
        defaults.set(defaults.integer(forKey: countKey) + 1, forKey: countKey)
    }
}
