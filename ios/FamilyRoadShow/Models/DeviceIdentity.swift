import Foundation
import CryptoKit
#if canImport(UIKit)
import UIKit
#endif

/// The one stable per-device identifier this app sends to OpenAI as
/// `safety_identifier` on every Responses API call (see `OpenAIClient`),
/// and as `device_id` in each call's `metadata`, so OpenAI's abuse/safety
/// systems can attribute a pattern of requests to one device without this
/// app handing over anything that identifies who is holding it.
///
/// What leaves the phone is NEVER the raw device identifier. The raw value
/// (`UIDevice.current.identifierForVendor` — unique per device per vendor,
/// needs no permission, stable across launches and updates, changes only
/// if every app from this vendor is deleted and one is reinstalled) is run
/// through HMAC-SHA256 keyed with an app-specific secret, and only the
/// first 24 bytes of the result are used, written as 48 hex characters.
/// That makes the value:
/// - one-way: OpenAI (or anyone reading a request or a shared `.wander`
///   file) cannot turn it back into the raw identifier;
/// - app-specific: `identifierForVendor` is the same in every app from
///   this vendor, and the keyed hash stops this app's code from being
///   matched against another Three Coves app's;
/// - still stable: the same device always produces the same code, which
///   is all abuse monitoring and Matt's "narrow a reported problem to one
///   device" supportability need.
///
/// The hashed value is persisted in `UserDefaults` the first time it's
/// built and served from there afterward, because `identifierForVendor`
/// can rarely be nil for a moment right after a fresh install/boot
/// before the device has been unlocked once; persisting the first real
/// value means the code never changes for the same install because of
/// that timing. The earlier raw value this app used to persist under
/// `legacyKey` is deleted the first time the new one is created.
///
/// Like the API key (see `OpenAIAPIKeyProvider`), the HMAC secret is kept
/// as XOR-obfuscated bytes rather than a string literal. That is
/// obfuscation, not security: the hash protects the raw identifier from
/// whoever receives the code, not from someone who decompiles this app.
///
/// Matt's own plan: this may become the reader's email address in a
/// later release, once the app actually collects one — nothing else
/// needs to change when that happens, since `OpenAIClient` reads this
/// through the one `identifier` property below, not `UIDevice` directly.
enum DeviceIdentity {
    private static let key = "deviceIdentity.hashedSafetyIdentifier.v2"
    /// Where the previous, unhashed identifier used to be persisted.
    /// Removed on first use of the hashed one.
    private static let legacyKey = "deviceIdentity.safetyIdentifier"

    /// HMAC secret XORed with `salt`. Only valid paired with `salt`.
    private static let obfuscatedSecret: [UInt8] = [
        80, 184, 48, 182, 135, 182, 153, 103, 18, 48, 40, 33,
        8, 192, 89, 120, 147, 18, 0, 173, 9, 235, 126, 183,
        110, 6, 52, 60, 43, 205, 234, 127, 242, 0, 169, 186,
        224, 175, 134,
    ]

    private static let salt: [UInt8] = [
        51, 215, 93, 152, 243, 222, 235, 2, 119, 83, 71, 87,
        109, 179, 119, 15, 242, 124, 100, 200, 123, 152, 10, 216,
        28, 127, 26, 88, 78, 187, 131, 28, 151, 45, 192, 222,
        206, 217, 183,
    ]

    private static var secret: Data {
        Data(zip(obfuscatedSecret, salt).map { $0 ^ $1 })
    }

    /// The obfuscated (hashed) device code — safe to send to OpenAI.
    static var identifier: String {
        if let stored = UserDefaults.standard.string(forKey: key), !stored.isEmpty {
            return stored
        }
        let fresh = hashed(rawDeviceIdentifier())
        UserDefaults.standard.set(fresh, forKey: key)
        UserDefaults.standard.removeObject(forKey: legacyKey)
        return fresh
    }

    /// One-way keyed hash: 24 bytes of HMAC-SHA256, as 48 hex characters
    /// (well inside OpenAI's 64-character limit for `safety_identifier`).
    private static func hashed(_ raw: String) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(raw.utf8), using: SymmetricKey(data: secret))
        return mac.prefix(24).map { String(format: "%02x", $0) }.joined()
    }

    /// `identifierForVendor` when available (every real device, and the
    /// overwhelming majority of the time in the Simulator too); a freshly
    /// generated UUID on the rare occasion it's nil, so this never sends
    /// an empty `safety_identifier`. The result is hashed and persisted
    /// by `identifier` exactly like a real `identifierForVendor` would
    /// be, so it still stays stable for this install even though it
    /// isn't actually tied to the device hardware. The raw value itself
    /// is never stored or sent.
    private static func rawDeviceIdentifier() -> String {
        #if canImport(UIKit)
        if let vendorID = UIDevice.current.identifierForVendor?.uuidString {
            return vendorID
        }
        #endif
        return UUID().uuidString
    }
}
