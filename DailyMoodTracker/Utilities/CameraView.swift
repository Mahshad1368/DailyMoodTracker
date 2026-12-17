//
//  CameraView.swift
//  DailyMoodTracker
//
//  UIImagePickerController wrapper for camera access
//

import SwiftUI
import UIKit
import Photos

struct CameraView: UIViewControllerRepresentable {
    @Binding var selectedImageData: Data?
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()

        // Check if camera is available
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            // If no camera, dismiss and return empty picker
            DispatchQueue.main.async {
                dismiss()
            }
            return picker
        }

        picker.sourceType = .camera
        picker.delegate = context.coordinator
        picker.allowsEditing = false

        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView

        init(_ parent: CameraView) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let image = info[.originalImage] as? UIImage {
                // Automatically save captured photo to the device's Photo Library
                saveToPhotoLibrary(image)

                // Compress image to max 2MB
                if let data = compressImage(image) {
                    parent.selectedImageData = data
                }
            }
            parent.dismiss()
        }

        private func saveToPhotoLibrary(_ image: UIImage) {
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else {
                    print("⚠️ Photo Library add permission not granted")
                    return
                }
                PHPhotoLibrary.shared().performChanges({
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }) { success, error in
                    if let error = error {
                        print("❌ Failed to save photo to gallery: \(error.localizedDescription)")
                    } else if success {
                        print("✅ Photo automatically saved to Photo Library")
                    }
                }
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }

        private func compressImage(_ image: UIImage) -> Data? {
            let maxSize: Int = 2 * 1024 * 1024 // 2MB max
            var compression: CGFloat = 0.8

            // Try different compression levels
            while compression > 0.1 {
                if let data = image.jpegData(compressionQuality: compression) {
                    if data.count <= maxSize {
                        return data
                    }
                }
                compression -= 0.1
            }

            // If still too large, resize
            let resizedImage = resizeImage(image, maxDimension: 1920)
            return resizedImage.jpegData(compressionQuality: 0.7)
        }

        private func resizeImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
            let size = image.size
            let ratio = max(size.width, size.height) / maxDimension

            if ratio <= 1 {
                return image
            }

            let newSize = CGSize(width: size.width / ratio, height: size.height / ratio)

            // Use UIGraphicsImageRenderer instead of deprecated UIGraphics APIs
            let renderer = UIGraphicsImageRenderer(size: newSize)
            let newImage = renderer.image { context in
                image.draw(in: CGRect(origin: .zero, size: newSize))
            }

            return newImage
        }
    }
}
