import SwiftUI
import UIKit

/// "My Profile": the reader's first name and a camera selfie, used only to put themselves in a story as the hero
/// (design: `design/hero-myself-selfie-v1.md`). Both are optional and both stay on this phone (see `UserProfile`).
///
/// One screen, three places:
/// - `.firstLaunch`: a sheet shown once after install or update (`OnboardingState.hasSeenProfileIntro`), with "Skip for now".
/// - `.sheet`: the sheet that opens from the "Someone else | Myself" control on a story setup screen.
/// - `.settings`: the "My Profile" row in Settings.
///
/// The selfie comes from the camera only; there is no photo-library picker. The Allow button is the explicit permission
/// to send the selfie to OpenAI for cover art; until it is tapped, a story's cover is never made from the selfie.
struct MyProfileView: View {
    enum Presentation { case firstLaunch, sheet, settings }

    var presentation: Presentation
    var onClose: () -> Void = {}

    @EnvironmentObject private var profile: UserProfile

    @State private var nameText = ""
    @State private var nameError: String?
    @State private var showCamera = false
    @State private var showNoCamera = false
    @State private var showCameraBlocked = false
    @State private var saveFailed = false
    @State private var confirmDelete = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        Group {
            switch presentation {
            case .settings:
                SettingsDetailScaffold(title: "My Profile") {
                    // Tapping empty space closes the keyboard; dragging the page down does too.
                    VStack(alignment: .leading, spacing: 20) { content }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { dismissKeyboard() }
                }
                .scrollDismissesKeyboard(.interactively)
                .toolbar { keyboardDone }
            case .firstLaunch, .sheet:
                // Its own navigation container (bar hidden) so the keyboard's Done button below belongs to THIS screen: in a
                // sheet opened from Begin Your Story the screen underneath put its own Done there, which did nothing here.
                NavigationStack {
                    sheetLayout
                        .toolbar(.hidden, for: .navigationBar)
                        .toolbar { keyboardDone }
                }
            }
        }
        .onAppear { nameText = profile.firstName }
        .onDisappear { if presentation == .settings { _ = commitName() } }
        .fullScreenCover(isPresented: $showCamera) {
            CameraCaptureView(
                onCapture: { image in
                    showCamera = false
                    if profile.saveSelfie(image) {
                        // Taking a selfie here means the reader means to use it, so sharing it for cover art starts On. The
                        // "Selfie in Cover Art" box below says so and has a Turn Off button.
                        profile.setSelfieSharingAllowed(true)
                    } else {
                        saveFailed = true
                    }
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .alert("No camera", isPresented: $showNoCamera) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("This device has no camera, so a selfie can't be taken here.")
        }
        .alert("Camera is off", isPresented: $showCameraBlocked) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Camera access is turned off for Family Road Show. Turn it on in Settings to take a selfie.")
        }
        .alert("Couldn't save the selfie", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try taking it again.")
        }
        .confirmationDialog("Delete your selfie from this phone?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Selfie", role: .destructive) { profile.deleteSelfie() }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// The Done button above the keyboard: closes it. Attached inside each layout's own navigation container.
    @ToolbarContentBuilder
    private var keyboardDone: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { dismissKeyboard() }
                .fontWeight(.semibold)
        }
    }

    // MARK: Layouts

    private var sheetLayout: some View {
        VStack(spacing: 0) {
            SheetGrabber()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("My Profile")
                        .font(.wpSerifItalic(26))
                        .foregroundStyle(WPColor.ink)
                    content
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
                .onTapGesture { dismissKeyboard() }
            }
            .scrollDismissesKeyboard(.interactively)

            // While the name is being typed the keyboard has its own Done key (and a tap anywhere else closes it), so the
            // screen's Done and Skip are hidden: otherwise they ride up above the keyboard and end the sheet before the selfie.
            if !nameFocused {
                VStack(spacing: 6) {
                    PrimaryPillButton(title: "Done", systemImage: "checkmark") {
                        if commitName() { onClose() }
                    }
                    if presentation == .firstLaunch {
                        Button("Skip for now") { onClose() }
                            .font(.wpSans(13.5, weight: .semibold))
                            .foregroundStyle(WPColor.inkSoft)
                            .padding(.vertical, 6)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
    }

    /// Everything on the screen, shared by the sheet and the Settings page.
    @ViewBuilder
    private var content: some View {
        Text("Join the show. Add your first name and a selfie so the host can call you by name and you can star in the games. Both are optional, and both are used only for this.")
            .font(.wpSans(13.5))
            .foregroundStyle(WPColor.inkSoft)
            .fixedSize(horizontal: false, vertical: true)

        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Your First Name")
            TextField("e.g. Alex", text: $nameText)
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit {
                    _ = commitName()
                    dismissKeyboard()
                }
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .font(.wpSerifItalic(16))
                .padding(14)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(nameError == nil ? WPColor.line : WPColor.error, lineWidth: 1.5))
                .onChange(of: nameText) { _, _ in nameError = nil }
            Text(nameError ?? "A first name only. It is saved on this phone.")
                .font(.wpSans(12, weight: nameError == nil ? .regular : .semibold))
                .foregroundStyle(nameError == nil ? WPColor.inkFaint : WPColor.error)
                .fixedSize(horizontal: false, vertical: true)
        }

        selfieSection

        if profile.hasSelfie { sharingSection }
    }

    private var selfieSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Your Selfie")

            HStack(spacing: 14) {
                selfiePreview
                VStack(alignment: .leading, spacing: 8) {
                    SecondaryPillButton(title: profile.hasSelfie ? "Retake Selfie" : "Take a Selfie", systemImage: "camera") {
                        takeSelfie()
                    }
                    if profile.hasSelfie {
                        Button("Delete My Selfie", role: .destructive) { confirmDelete = true }
                            .font(.wpSans(13, weight: .semibold))
                    }
                }
            }

            Text("Taken with the camera and kept on this phone only. If you are under 18, ask a parent or guardian before adding a selfie.")
                .font(.wpSans(12))
                .foregroundStyle(WPColor.inkFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var selfiePreview: some View {
        if let data = profile.selfieData, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 84, height: 84)
                .clipShape(Circle())
                .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                .accessibilityLabel("Your selfie")
        } else {
            Image(systemName: "person.crop.circle")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(WPColor.inkFaint)
                .frame(width: 84, height: 84)
                .background(WPColor.paper, in: Circle())
                .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                .accessibilityLabel("No selfie saved")
        }
    }

    /// The disclosure and the permission. Shown once there is a selfie to share.
    private var sharingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: "Selfie in Cover Art")
            if profile.selfieSharingAllowed {
                HStack {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(WPColor.amberDeep)
                    Text("Allowed")
                        .font(.wpSans(14, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Spacer()
                    Button("Turn Off") { profile.setSelfieSharingAllowed(false) }
                        .font(.wpSans(13, weight: .bold))
                        .foregroundStyle(WPColor.tealDeep)
                }
                Text("When you make cover art for a story whose hero is Myself, your selfie is sent to OpenAI so the hero can look like you. You can turn this off for any one cover on the Cover Art screen.")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkFaint)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Your selfie stays on this phone. If you allow it, your selfie is sent to OpenAI, over a secure connection, only when you make cover art for a story whose hero is Myself, so the hero can look like you. It is never added to a story you share or export, and it is not stored in iCloud. You can delete it here at any time.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryPillButton(title: "Allow Selfie in Cover Art", systemImage: "checkmark.shield") {
                    profile.setSelfieSharingAllowed(true)
                }
                Text("Without this, covers are made from the story alone and your selfie is never sent.")
                    .font(.wpSans(12))
                    .foregroundStyle(WPColor.inkFaint)
            }
        }
        .padding(14)
        .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.amber.opacity(0.5), lineWidth: 1.5))
    }

    // MARK: Actions

    /// Saves the typed name when it is fine, or shows why it is not. True when there is nothing wrong.
    private func commitName() -> Bool {
        if let message = profile.saveFirstName(nameText) {
            nameError = message
            return false
        }
        nameError = nil
        nameText = profile.firstName
        return true
    }

    /// Closes the keyboard: drops the field's focus and also asks UIKit to resign the first responder directly, since
    /// clearing the focus state alone did not always close it when called from the keyboard's own Done key.
    private func dismissKeyboard() {
        nameFocused = false
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func takeSelfie() {
        dismissKeyboard()
        if !CameraCaptureView.isAvailable {
            showNoCamera = true
        } else if CameraCaptureView.isBlocked {
            showCameraBlocked = true
        } else {
            showCamera = true
        }
    }
}
