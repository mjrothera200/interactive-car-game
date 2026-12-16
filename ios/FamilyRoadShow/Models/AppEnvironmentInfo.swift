import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Reads the running app/OS version at the moment it's called — used to
/// stamp a `Story`'s "created with" and "last updated with" metadata.
enum AppEnvironmentInfo {
    /// The app's marketing version (`CFBundleShortVersionString`), e.g.
    /// "1.0". Falls back to "unknown" if it's ever missing (shouldn't
    /// happen in a real build, but this is metadata, not something worth
    /// crashing over).
    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
    }

    /// The build number (`CFBundleVersion`, the "Build" field on the target's General tab, `CURRENT_PROJECT_VERSION`),
    /// e.g. "1". Shown on the Settings screen so a tester can say exactly which TestFlight build they are on.
    static var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
    }

    /// The OS version of the device running right now, e.g. "17.6".
    static var osVersion: String {
        #if canImport(UIKit)
        return UIDevice.current.systemVersion
        #else
        return ProcessInfo.processInfo.operatingSystemVersionString
        #endif
    }
}
