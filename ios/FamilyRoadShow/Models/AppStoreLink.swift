import Foundation

/// Where the app lives on the web. Until the app is listed on the App Store both links point at the website.
///
/// When the app has an App Store id (App Store Connect > the app > App Information > Apple ID, a number such as
/// 1234567890), put it in `appStoreID`: the share message ("Created by Family Road Show"), the Settings > About
/// "Rate Family Road Show" row and anything else that uses these links then switch to the App Store by themselves.
enum AppStoreLink {
    /// The numeric App Store id (App Store Connect > the app > App Information > Apple ID).
    static let appStoreID: String? = "6822722289"

    /// The website, used until there is an App Store page.
    static let placeholder = URL(string: "https://wanderstory.three-coves.com")!

    /// The app's page: the App Store when the id is known, else the website.
    static var appURL: URL {
        guard let appStoreID, !appStoreID.isEmpty else { return placeholder }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)") ?? placeholder
    }

    /// The page that opens straight onto "Write a Review" in the App Store, else the website.
    static var writeReviewURL: URL {
        guard let appStoreID, !appStoreID.isEmpty else { return placeholder }
        return URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review") ?? placeholder
    }
}
