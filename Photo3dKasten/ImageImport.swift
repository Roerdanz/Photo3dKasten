import CoreGraphics
import Foundation
import ImageIO
import LithoCore

/// Lädt Fotos (inklusive EXIF-Drehung) und wandelt zwischen CGImage und GrayImage um.
enum ImageImport {
    /// Größere Fotos werden beim Laden verkleinert. 3000 px reichen für 0,1 mm Auflösung bei 300 mm.
    static let maxPixelSize = 3000

    static func cgImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, // Kamera-Drehung anwenden
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Wandelt ein Farbfoto in Graustufen um (transparente Bereiche werden weiß).
    static func grayImage(from image: CGImage) -> GrayImage? {
        let width = image.width, height = image.height
        guard width > 0, height > 0 else { return nil }
        var bytes = [UInt8](repeating: 255, count: width * height)
        let ok = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(rect)
            context.interpolationQuality = .high
            context.draw(image, in: rect)
            return true
        }
        return ok ? GrayImage(width: width, height: height, bytes: bytes) : nil
    }

    static func cgImage(from gray: GrayImage) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(gray.bytes) as CFData) else { return nil }
        return CGImage(width: gray.width, height: gray.height,
                       bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: gray.width,
                       space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
