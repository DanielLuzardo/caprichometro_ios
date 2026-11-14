import Foundation
import ImageIO
import SDWebImageWebPCoder
import UIKit

enum CapriceImageError: LocalizedError {
    case invalidImage
    case encodingFailed

    nonisolated var errorDescription: String? {
        switch self {
        case .invalidImage:
            "No se pudo leer la foto. Prueba con otra imagen."
        case .encodingFailed:
            "No se pudo preparar la foto para publicarla."
        }
    }
}

enum CapriceImageProcessor {
    nonisolated static func cameraImageData(from image: UIImage) async throws -> Data {
        let imageData = try await Task.detached(priority: .userInitiated) {
            try autoreleasepool {
                guard let data = image.jpegData(compressionQuality: 1) else {
                    throw CapriceImageError.invalidImage
                }
                return data
            }
        }.value

        try Task.checkCancellation()
        return imageData
    }

    nonisolated static func compressToWebP(
        _ imageData: Data,
        maxPixelSize: Int = 800
    ) async throws -> Data {
        let compressedData = try await Task.detached(priority: .userInitiated) {
            try autoreleasepool {
                let image = try thumbnail(from: imageData, maxPixelSize: maxPixelSize)

                guard let compressedData = SDImageWebPCoder.shared.encodedData(
                    with: image,
                    format: .webP,
                    options: [.encodeCompressionQuality: 0.75]
                ), !compressedData.isEmpty else {
                    throw CapriceImageError.encodingFailed
                }

                return compressedData
            }
        }.value

        try Task.checkCancellation()
        return compressedData
    }

    nonisolated static func decodeImage(_ imageData: Data) async throws -> UIImage {
        let image = try await Task.detached(priority: .userInitiated) {
            try autoreleasepool {
                try thumbnail(from: imageData)
            }
        }.value

        try Task.checkCancellation()
        return image
    }

    nonisolated private static func thumbnail(
        from imageData: Data,
        maxPixelSize: Int = 800
    ) throws -> UIImage {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary

        guard let source = CGImageSourceCreateWithData(
            imageData as CFData,
            sourceOptions
        ) else {
            throw CapriceImageError.invalidImage
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]

        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(
            source,
            0,
            options as CFDictionary
        ) else {
            throw CapriceImageError.invalidImage
        }

        return UIImage(cgImage: thumbnail)
    }
}
