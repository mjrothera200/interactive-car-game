import SwiftUI

/// Explains why Microfiction (the free tier) isn't available on this
/// device — shown from two places, both reading the same
/// `DeviceCapability.meetsFreeTierHardwareRequirement` check: once, a
/// single time per install, right after launch (`RootTabView`), and
/// again every time the reader taps the now-locked Microfiction row on
/// `NewStoryTypePickerView`. Purely informational — dismissing it is the
/// only action; Short Story and Novelette stay normally tappable on the
/// New Story screen underneath, since neither of those runs the
/// on-device model this check is protecting against. See
/// `DeviceCapability`'s own doc comment for the full reasoning behind
/// checking RAM rather than a device list.
struct HardwareRequirementSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            SheetGrabber()

            Image(systemName: "memorychip")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(WPColor.amberDeep)
                .padding(.top, 4)

            VStack(spacing: 10) {
                Text("More Memory Needed for Free Games")
                    .font(.wpSerifItalic(20, weight: .semibold))
                    .multilineTextAlignment(.center)

                Text("The free games run their AI right on your device, which needs at least \(DeviceCapability.minimumMemoryDisplayString) of memory to do that reliably. This device doesn't meet that requirement, so the free games aren't available here.")
                    .font(.wpSans(13.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)

                Text("Some games added later will use our cloud AI instead of your device's own memory, so they will work here.")
                    .font(.wpSans(13.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)
            .fixedSize(horizontal: false, vertical: true)

            PrimaryPillButton(title: "Got It", systemImage: "checkmark") {
                dismiss()
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)

            Spacer(minLength: 8)
        }
        .padding(.bottom, 20)
        .background(WPColor.cream.ignoresSafeArea())
    }
}
