import AVFoundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
struct CapriceCameraPicker: UIViewControllerRepresentable {
    let onCapture: (UIImage) -> Void
    let onCancel: () -> Void

    enum AccessError: String, LocalizedError, Identifiable {
        case unavailable
        case permissionDenied
        case permissionRestricted

        nonisolated var id: String { rawValue }

        nonisolated var errorDescription: String? {
            switch self {
            case .unavailable:
                "La cámara no está disponible en este dispositivo. Puedes elegir una foto de la galería."
            case .permissionDenied:
                "Permite el acceso a la cámara desde Ajustes para hacer una foto."
            case .permissionRestricted:
                "El uso de la cámara está restringido en este dispositivo."
            }
        }
    }

    static func requestAccess() async throws {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            throw AccessError.unavailable
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                throw AccessError.permissionDenied
            }
        case .denied:
            throw AccessError.permissionDenied
        case .restricted:
            throw AccessError.permissionRestricted
        @unknown default:
            throw AccessError.unavailable
        }
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier]
        picker.cameraCaptureMode = .photo
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(
        _ uiViewController: UIImagePickerController,
        context: Context
    ) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture, onCancel: onCancel)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onCapture: (UIImage) -> Void
        private let onCancel: () -> Void

        init(
            onCapture: @escaping (UIImage) -> Void,
            onCancel: @escaping () -> Void
        ) {
            self.onCapture = onCapture
            self.onCancel = onCancel
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            guard let image = info[.originalImage] as? UIImage else {
                onCancel()
                return
            }

            onCapture(image)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCancel()
        }
    }
}
