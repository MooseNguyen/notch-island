import AppKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct TrayTabView: View {
    @ObservedObject var store: TrayStore
    let airDrop: AirDropSender

    var body: some View {
        if store.items.isEmpty {
            EmptyTabMessage(symbol: "tray.and.arrow.down", text: "Drop files on the notch to keep them here.\nDrag them out when you need them.")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112, maximum: 112), spacing: 8)], spacing: 8) {
                        ForEach(store.items) { item in
                            TrayCard(item: item, onAirDrop: { airDrop.send([item.url]) }) { store.remove(item) }
                        }
                    }
                }
                .scrollIndicators(.never)
                HStack {
                    Text(store.items.count == 1 ? "1 file" : "\(store.items.count) files")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                    Button {
                        airDrop.send(store.items.map(\.url))
                    } label: {
                        Label("AirDrop All", systemImage: "paperplane")
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .bold))
                    .help("Send every file in the tray with AirDrop")
                    Button("Clear All", action: store.clear)
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .bold))
                        .help("Remove every file from the tray (the files themselves stay put)")
                }
            }
        }
    }
}

private struct TrayCard: View {
    let item: TrayItem
    let onAirDrop: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false
    @State private var thumbnail: NSImage?

    private static let previewSize = CGSize(width: 96, height: 60)

    var body: some View {
        VStack(spacing: 6) {
            preview
                .frame(width: Self.previewSize.width, height: Self.previewSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(item.name)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .truncationMode(.middle)
        }
        .padding(8)
        .frame(width: 112, height: 108, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(hovering ? 0.14 : 0.08))
        )
        .overlay(alignment: .topTrailing) {
            if hovering {
                IconButton(symbol: "xmark.circle.fill", label: "Remove from tray", size: 14, action: onRemove)
                    .foregroundStyle(.white)
                    .padding(2)
            }
        }
        .overlay(alignment: .topLeading) {
            if hovering {
                IconButton(symbol: "paperplane.circle.fill", label: "Send with AirDrop", size: 14, action: onAirDrop)
                    .foregroundStyle(.white)
                    .padding(2)
            }
        }
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(item.url) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .task(id: item.path) { thumbnail = await Self.loadThumbnail(for: item.url) }
        .help("Drag out, or double-click to open")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Open") { NSWorkspace.shared.open(item.url) }
        .accessibilityAction(named: "Send with AirDrop", onAirDrop)
        .accessibilityAction(named: "Remove from tray", onRemove)
    }

    @ViewBuilder private var preview: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill)
        } else {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .padding(8)
        }
    }

    /// Quick Look preview of the file; images fall back to the picture itself, anything
    /// else to nil (the file icon is shown).
    private static func loadThumbnail(for url: URL) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: previewSize,
            scale: NSScreen.main?.backingScaleFactor ?? 2,
            representationTypes: .thumbnail
        )
        if let preview = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage {
            return preview
        }
        return TrayPreview.isImage(path: url.path) ? NSImage(contentsOf: url) : nil
    }
}

enum TrayPreview {
    /// Image files (PNG screenshots, JPEG, HEIC…) show the picture rather than an icon.
    static func isImage(path: String) -> Bool {
        let ext = (path as NSString).pathExtension
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .image)
    }
}
