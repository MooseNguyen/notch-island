import AppKit
import ImageIO

/// Turns copied image data into the PNG stored in the clipboard history, and that into the small
/// copy shown on its card. Encoding a large picture takes a while, so `ClipboardService` runs this off the main thread.
enum ClipboardImage {
    /// PNG data for `data` (PNG or TIFF from the pasteboard), or nil if it isn't an image or
    /// the PNG would be larger than `maxBytes`.
    static func encodePNG(_ data: Data, maxBytes: Int) -> Data? {
        guard let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]),
              png.count <= maxBytes else { return nil }
        return png
    }

    /// A copy of the image in `file` at most `maxPixels` wide and high, or nil if it isn't one.
    /// Showing the file itself would keep every pixel in memory: 24 MB for one full-screen shot.
    static func thumbnail(of file: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }
}
