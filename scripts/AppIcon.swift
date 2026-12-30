// Draws the app icon: the notch with its face, in the app's own NotchShape.
// Run by scripts/make-icon.sh; not part of the app.
import AppKit
import SwiftUI

/// Laid out on Apple's 1024-point icon grid, with the tile 824 points wide.
struct AppIcon: View {
    /// The face has to be bigger to be seen in the smallest icons.
    let isSmall: Bool

    private let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(white: 0.24), Color(white: 0.06)], startPoint: .top, endPoint: .bottom)
            ZStack {
                NotchShape(earRadius: 60, bottomRadius: 120, bulge: 70)
                    .fill(LinearGradient(colors: [.white, Color(red: 0.82, green: 0.86, blue: 0.95)],
                                         startPoint: .top, endPoint: .bottom))
                HStack(spacing: isSmall ? 90 : 75) {
                    eye
                    eye
                }
                .offset(y: 30)
            }
            .frame(width: 640, height: 400)
        }
        .frame(width: 824, height: 824)
        .clipShape(tile)
        // Keeps the dark tile apart from a dark window behind it.
        .overlay { tile.strokeBorder(Color.white.opacity(0.22), lineWidth: isSmall ? 20 : 6) }
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 12, y: 10)
        .frame(width: 1024, height: 1024)
    }

    private var eye: some View {
        Capsule()
            .fill(Color.black)
            .frame(width: isSmall ? 85 : 43, height: isSmall ? 135 : 68)
    }
}

@main
struct MakeIcon {
    struct RenderError: Error {}

    @MainActor
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            FileHandle.standardError.write(Data("usage: AppIcon <output.iconset>\n".utf8))
            exit(64)
        }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = points * scale
                let renderer = ImageRenderer(content: AppIcon(isSmall: pixels <= 32))
                renderer.scale = CGFloat(pixels) / 1024
                guard let image = renderer.cgImage,
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { throw RenderError() }
                let suffix = scale == 2 ? "@2x" : ""
                try png.write(to: folder.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
            }
        }
    }
}
