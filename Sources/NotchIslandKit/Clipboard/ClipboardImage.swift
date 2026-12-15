import AppKit

/// Turns copied image data into the PNG stored in the clipboard history.
/// Encoding a large picture takes a while, so `ClipboardService` runs this off the main thread.
enum ClipboardImage {
    /// PNG data for `data` (PNG or TIFF from the pasteboard), or nil if it isn't an image or
    /// the PNG would be larger than `maxBytes`.
    static func encodePNG(_ data: Data, maxBytes: Int) -> Data? {
        guard let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]),
              png.count <= maxBytes else { return nil }
        return png
    }
}
