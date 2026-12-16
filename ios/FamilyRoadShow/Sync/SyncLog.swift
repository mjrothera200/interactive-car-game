import Foundation

/// Debug output for iCloud Sync. Every line starts with "[iCloudSync]", so typing that into the filter box at the
/// bottom of Xcode's console shows only sync. Printed in DEBUG builds only, and only while
/// `AppConfig.iCloudSyncLogging` is true. Never logs story text, only counts, ids and error codes.
enum SyncLog {
    static func log(_ message: @autoclosure () -> String) {
        #if DEBUG
        guard AppConfig.iCloudSyncLogging else { return }
        print("[iCloudSync] \(message())")
        #endif
    }
}
