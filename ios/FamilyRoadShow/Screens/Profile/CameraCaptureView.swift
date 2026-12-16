import SwiftUI
import UIKit
import AVFoundation

/// The camera, front-facing, for taking a selfie. Camera only, on purpose: there is no photo-library picker for the
/// hero's picture, so the reader is not nudged toward using an arbitrary person's photo (this cannot be enforced, but
/// a picture taken now with the front camera limits the risk). The picture comes back unchanged; `UserProfile`
/// scales it down and saves it.
struct CameraCaptureView: UIViewControllerRepresentable {
    var onCapture: (UIImage) -> Void
    var onCancel: () -> Void
    /// Front camera for a selfie (the default); the back camera when photographing someone else (another player).
    var prefersFrontCamera: Bool = true

    /// False on a device or simulator with no camera.
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    /// True when the reader has said no to camera access in Settings (or it is restricted): the system will not ask again,
    /// so the screen shows how to turn it on instead of opening the camera.
    static var isBlocked: Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return status == .denied || status == .restricted
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        if prefersFrontCamera, UIImagePickerController.isCameraDeviceAvailable(.front) { picker.cameraDevice = .front }
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraCaptureView
        init(_ parent: CameraCaptureView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onCapture(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}
