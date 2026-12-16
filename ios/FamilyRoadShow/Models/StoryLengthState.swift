import Foundation

/// Whether a story length can be started right now, from the reader's plan and device. One definition for every place that
/// asks: the story-length picker, the Surprise Me card and the CarPlay Surprise Me tab, so the phone and the car always agree
/// (a length that is locked or used up on the phone is greyed out in the car for the same reason).
enum StoryLengthState: Equatable {
    /// Mini Story on a device that can run the on-device model.
    case unlimited
    /// Mini Story on a device without enough memory for the on-device model.
    case hardwareLocked
    /// A paid length no owned plan grants.
    case lockedNoEntitlement
    /// A paid length whose allowance for the period is used up.
    case exhausted(granted: Int)
    /// A paid length with stories left.
    case available(remaining: Int, granted: Int)

    /// The state of `type` for the reader's current plan. Reads only `SubscriptionManager`'s published state, so a view that
    /// reads it updates itself when a plan is bought or a story is used.
    @MainActor
    static func current(for type: StoryType, subscriptionManager: SubscriptionManager) -> StoryLengthState {
        guard type != .microfiction else {
            return DeviceCapability.meetsFreeTierHardwareRequirement ? .unlimited : .hardwareLocked
        }
        let granted = subscriptionManager.granted(for: type) ?? 0
        guard granted > 0 else { return .lockedNoEntitlement }
        let remaining = subscriptionManager.remaining(for: type) ?? 0
        guard remaining > 0 else { return .exhausted(granted: granted) }
        return .available(remaining: remaining, granted: granted)
    }

    /// True when a story of this length can be started.
    var canStart: Bool {
        switch self {
        case .unlimited, .available: return true
        case .hardwareLocked, .lockedNoEntitlement, .exhausted: return false
        }
    }

    /// Why a length cannot be started, in a few words (shown under a greyed-out button or CarPlay row), or nil when it can.
    var unavailableReason: String? {
        switch self {
        case .unlimited, .available: return nil
        case .hardwareLocked: return "Not available on this device"
        case .lockedNoEntitlement: return "Needs an upgrade"
        case .exhausted: return "No stories left this period"
        }
    }
}
