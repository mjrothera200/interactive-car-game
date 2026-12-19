import SwiftUI
import UIKit
import PhotosUI

/// Add or edit one player: name (required), age (or grown-up) and an optional picture, either a selfie taken with the
/// front camera or a face cut out of a photo from the library (`FaceCropper`, on the phone).
struct PlayerEditorView: View {
    /// The player being edited, or nil to add a new one.
    let existing: Player?
    /// Shown once on first launch for the owner: a welcome, "Join the Show" title and "Skip for now".
    var isFirstLaunch: Bool = false
    /// Called with the saved player after Save.
    var onSaved: (Player) -> Void = { _ in }
    /// Inside the first-launch welcome (`WelcomeFlowView`): Save and "Skip for now" move to the next step instead of
    /// closing the sheet. Nil everywhere else.
    var onSkip: (() -> Void)? = nil

    private var staysOpen: Bool { onSkip != nil }

    @ObservedObject private var store = PlayerStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var playerID = UUID()
    @State private var name = ""
    /// 0 means grown-up; otherwise the kid's age.
    @State private var ageChoice = 0
    @State private var allowPhotoInCovers = true
    @State private var showCamera = false
    @State private var showNoCamera = false
    @State private var showCameraBlocked = false
    @State private var saveFailed = false
    @State private var confirmDelete = false
    @State private var photoItem: PhotosPickerItem?
    @State private var loadingPhoto = false
    /// Faces found in the picked photo when there is more than one; the player picks theirs.
    @State private var faceChoices: [UIImage] = []
    @State private var noFaceFound = false

    private var isMe: Bool { existing?.isMe == true }

    /// "Take a Selfie" for the owner; "Take a Photo" for anyone else, since someone else is being photographed.
    private var cameraButtonTitle: String {
        let retake = store.hasSelfie(playerID)
        if isMe { return retake ? "Retake Selfie" : "Take a Selfie" }
        return retake ? "Retake Photo" : "Take a Photo"
    }

    private var trimmedName: String { String(name.trimmedText.prefix(Player.maxNameLength)) }

    private var draft: Player {
        var player = existing ?? Player(id: playerID, name: "")
        player.name = trimmedName
        player.age = ageChoice == 0 ? nil : ageChoice
        player.allowPhotoInCovers = allowPhotoInCovers
        return player
    }

    var body: some View {
        NavigationStack {
            Form {
                if isFirstLaunch {
                    Section {
                        Text("Welcome to Family Road Show! Add your name and a picture so the host can call you by name. You can change this anytime in Settings > Players.")
                            .font(.wpSans(14))
                            .foregroundStyle(WPColor.inkSoft)
                        if staysOpen {
                            Text("Step 1 of 3: you. Next, everyone else who plays, then your first trip.")
                                .font(.wpSans(12.5, weight: .semibold))
                                .foregroundStyle(WPColor.tealDeep)
                        }
                    }
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("First name or nickname", text: $name)
                        .textInputAutocapitalization(.words)
                    Picker("Age", selection: $ageChoice) {
                        Text("Grown-up").tag(0)
                        ForEach(Player.kidAges, id: \.self) { age in
                            Text("\(age)").tag(age)
                        }
                    }
                } header: {
                    Text("Player")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        InputSafetyNotice(labels: InputSafety.blockedLabels([("name", name)]))
                        Text(isMe
                             ? "This is you, from My Profile. You're always in the player list."
                             : "The host uses the name out loud, and the age to pick words each player can answer.")
                    }
                }

                Section {
                    HStack {
                        Spacer()
                        PlayerAvatar(player: draft, size: 88)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                    PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                        HStack {
                            Text("Choose from Photos")
                            if loadingPhoto {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(loadingPhoto)
                    Button(cameraButtonTitle, action: takeSelfie)
                    if store.hasSelfie(playerID) {
                        Button("Remove Picture", role: .destructive) { store.deleteSelfie(for: playerID) }
                    }
                } footer: {
                    Text(isMe ? "Optional. Pick a photo and the face is cut out for you, or take a selfie. The picture stays on this phone." : "Optional. Pick a family photo and the face is cut out for you, or take a photo. The picture stays on this phone.")
                }

                Section {
                    Toggle("Allow photo in generated cover art", isOn: $allowPhotoInCovers)
                } footer: {
                    Text("Used only if you get Custom Cover Art or a keepsake for a game. \(isMe ? "Your" : "This player's") picture is sent to OpenAI to draw \(isMe ? "you" : "them") as a cartoon in that picture, and isn't kept there. Turn it off and \(isMe ? "you're" : "they're") drawn as a made-up cartoon character instead.")
                }

                if existing != nil && !isMe {
                    Section {
                        Button("Delete Player", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            // The keyboard closes with a drag, a tap outside a text box, or the Done bar above it.
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnTapOutside()
            .keyboardDoneBar()
            .background(WPColor.cream.ignoresSafeArea())
            .navigationTitle(isFirstLaunch ? "Join the Show" : (existing == nil ? "New Player" : "Edit Player"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isFirstLaunch ? "Skip for now" : "Cancel") {
                        // A selfie taken for a player who was never saved is thrown away.
                        if existing == nil { store.deleteSelfie(for: playerID) }
                        if let onSkip { onSkip() } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let player = draft
                        store.save(player)
                        // The owner's name is My Profile's name.
                        if player.isMe { _ = UserProfile.shared.saveFirstName(player.name) }
                        onSaved(player)
                        if !staysOpen { dismiss() }
                    }
                    .disabled(trimmedName.isEmpty || !InputSafety.isAllowed(name))
                }
            }
            .onAppear {
                guard let existing else { return }
                playerID = existing.id
                name = existing.name
                ageChoice = existing.age ?? 0
                allowPhotoInCovers = existing.allowPhotoInCovers
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraCaptureView(
                    onCapture: { image in
                        showCamera = false
                        applyPicture(image)
                    },
                    onCancel: { showCamera = false },
                    prefersFrontCamera: isMe
                )
                .ignoresSafeArea()
            }
            .alert("No camera", isPresented: $showNoCamera) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("This device has no camera, so a selfie can't be taken here.")
            }
            .alert("Camera is off", isPresented: $showCameraBlocked) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Turn on camera access for Family Road Show in the Settings app to take a selfie.")
            }
            .alert("Couldn't save the picture", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
            .alert("No face found", isPresented: $noFaceFound) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The middle of the photo was used instead. Try a photo where the face is clear and facing the camera.")
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            .sheet(isPresented: Binding(get: { !faceChoices.isEmpty }, set: { if !$0 { faceChoices = [] } })) {
                FaceChoiceSheet(faces: faceChoices) { face in
                    applyPicture(face)
                    faceChoices = []
                }
            }
            .confirmationDialog("Delete \(existing?.name ?? "this player")?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Player", role: .destructive) {
                    if let existing { store.delete(existing.id) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the player and their selfie from this phone.")
            }
        }
        .tint(WPColor.amberDeep)
    }

    /// Saves the picture for this player (for the owner, the store saves it as My Profile's selfie).
    private func applyPicture(_ image: UIImage) {
        if !store.saveSelfie(image, for: playerID) { saveFailed = true }
    }

    /// Loads the picked photo, finds the faces and uses the only one, asks which when there are several, or falls back to
    /// the middle of the photo when there are none.
    private func loadPhoto(_ item: PhotosPickerItem) async {
        loadingPhoto = true
        defer {
            loadingPhoto = false
            photoItem = nil
        }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
            saveFailed = true
            return
        }
        let faces = await FaceCropper.faceCrops(from: image)
        switch faces.count {
        case 0:
            if let square = FaceCropper.centerSquare(of: image) {
                applyPicture(square)
                noFaceFound = true
            } else {
                saveFailed = true
            }
        case 1:
            applyPicture(faces[0])
        default:
            faceChoices = faces
        }
    }

    private func takeSelfie() {
        if !CameraCaptureView.isAvailable {
            showNoCamera = true
        } else if CameraCaptureView.isBlocked {
            showCameraBlocked = true
        } else {
            showCamera = true
        }
    }
}

/// "Which one is it?": the faces found in a photo, largest first. Tap one to use it.
private struct FaceChoiceSheet: View {
    let faces: [UIImage]
    var onPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(faces.indices, id: \.self) { index in
                        Button {
                            onPick(faces[index])
                        } label: {
                            Image(uiImage: faces[index])
                                .resizable()
                                .scaledToFill()
                                .frame(width: 96, height: 96)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Face \(index + 1)")
                    }
                }
                .padding(20)
            }
            .background(WPColor.cream.ignoresSafeArea())
            .navigationTitle("Which one is it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .tint(WPColor.amberDeep)
    }
}
