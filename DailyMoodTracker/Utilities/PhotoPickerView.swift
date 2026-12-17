//
//  PhotoPickerView.swift
//  DailyMoodTracker
//
//  PHPickerViewController wrapper for photo gallery selection
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import ImageIO

extension Data {
    var isGIF: Bool {
        guard count >= 6 else { return false }
        let header = String(decoding: prefix(6), as: UTF8.self)
        return header == "GIF87a" || header == "GIF89a"
    }
}

/// Renders either an animated GIF or a standard static image cleanly
struct AnimatedMediaView: View {
    let data: Data
    var contentMode: ContentMode = .fill

    var body: some View {
        if data.isGIF, let animated = Self.animatedUIImage(from: data) {
            GIFImageRepresentable(image: animated, contentMode: contentMode)
        } else if let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        }
    }

    private static func animatedUIImage(from data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 1 else { return UIImage(data: data) }

        var images: [UIImage] = []
        var totalDuration: TimeInterval = 0

        for i in 0..<count {
            if let cgImage = CGImageSourceCreateImageAtIndex(source, i, nil) {
                images.append(UIImage(cgImage: cgImage))
                let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
                let gifProps = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let delay = (gifProps?[kCGImagePropertyGIFUnclampedDelayTime] as? TimeInterval)
                    ?? (gifProps?[kCGImagePropertyGIFDelayTime] as? TimeInterval)
                    ?? 0.1
                totalDuration += max(delay, 0.02)
            }
        }
        return UIImage.animatedImage(with: images, duration: max(totalDuration, 0.2))
    }
}

private struct GIFImageRepresentable: UIViewRepresentable {
    let image: UIImage
    let contentMode: ContentMode

    func makeUIView(context: Context) -> UIImageView {
        let iv = UIImageView(image: image)
        iv.clipsToBounds = true
        iv.contentMode = contentMode == .fit ? .scaleAspectFit : .scaleAspectFill
        iv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        iv.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return iv
    }

    func updateUIView(_ uiView: UIImageView, context: Context) {
        uiView.image = image
        uiView.contentMode = contentMode == .fit ? .scaleAspectFit : .scaleAspectFill
    }
}

struct PhotoPickerView: UIViewControllerRepresentable {
    @Binding var selectedImageData: Data?
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())

        // Configure picker to show photos
        configuration.filter = .images
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator

        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPickerView

        init(_ parent: PhotoPickerView) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()

            guard let result = results.first else { return }

            // Preserve raw animated GIF data if selected
            if result.itemProvider.hasItemConformingToTypeIdentifier(UTType.gif.identifier) {
                result.itemProvider.loadDataRepresentation(forTypeIdentifier: UTType.gif.identifier) { [weak self] data, _ in
                    if let data {
                        DispatchQueue.main.async {
                            self?.parent.selectedImageData = data
                        }
                    }
                }
                return
            }

            // Load standard image data
            result.itemProvider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
                guard let self = self, let image = object as? UIImage else { return }

                // Compress image on background thread
                DispatchQueue.global(qos: .userInitiated).async {
                    let compressedData = self.compressImage(image)

                    // Update on main thread
                    DispatchQueue.main.async {
                        self.parent.selectedImageData = compressedData
                    }
                }
            }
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
