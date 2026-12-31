import AppKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct TrayTabView: View {
    let store: TrayStore
    let airDrop: AirDropSender
    let clipboard: ClipboardService
    @State private var reorder: TrayReorder
    @Environment(\.react) private var react

    init(store: TrayStore, airDrop: AirDropSender, clipboard: ClipboardService) {
        self.store = store
        self.airDrop = airDrop
        self.clipboard = clipboard
        _reorder = State(initialValue: TrayReorder(store: store))
    }

    var body: some View {
        HStack(spacing: 10) {
            files
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            AirDropBox(airDrop: airDrop, trayFiles: store.items.map(\.url))
                .frame(width: 150)
        }
    }

    @ViewBuilder private var files: some View {
        if store.items.isEmpty {
            VStack(spacing: 6) {
                EmptyTabMessage(symbol: "tray.and.arrow.down", text: "Drop files on the notch to keep them here.\nDrag them out when you need them.")
                UndoNotice(count: store.undoableCount, undo: store.undoRemoval)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 112, maximum: 112), spacing: 8)], spacing: 8) {
                        ForEach(store.items) { item in
                            TrayCard(item: item, clipboard: clipboard, reorder: reorder, onAirDrop: { airDrop.send([item.url]) }) {
                                store.remove(item)
                                react(.removed)
                            }
                            .cardTransition()
                            .overlay { TrayReorderTarget(reorder: reorder, target: item.id) }
                            .accessibilityAction(named: "Move Earlier") { move(item, by: -1) }
                            .accessibilityAction(named: "Move Later") { move(item, by: 1) }
                        }
                    }
                    .listMotion(ids: store.items.map(\.id))
                }
                .scrollIndicators(.never)
                .background { TrayReorderTarget(reorder: reorder) }
                HStack {
                    Text(store.items.count == 1 ? "1 file" : "\(store.items.count) files")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                    Spacer()
                    UndoNotice(count: store.undoableCount, undo: store.undoRemoval)
                        .padding(.trailing, 6)
                    Button("Clear All") {
                        store.clear()
                        react(.removed)
                    }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .bold))
                        .help("Remove every file from the tray (the files themselves stay put)")
                }
            }
        }
    }

    private func move(_ item: TrayItem, by step: Int) {
        guard let index = store.items.firstIndex(where: { $0.id == item.id }),
              store.items.indices.contains(index + step) else { return }
        store.move(item.id, to: store.items[index + step].id)
        store.keepOrder()
    }
}

/// Drop files here to AirDrop them without keeping them; click to AirDrop everything in the
/// Tray. It shows what is about to be sent: the files dragged over it, or a pile of those in the
/// Tray that fans out under the pointer.
private struct AirDropBox: View {
    let airDrop: AirDropSender
    let trayFiles: [URL]
    @State private var targeted = false
    @State private var hovering = false
    @State private var dragged: [URL] = []
    @State private var previews: [NSImage] = []
    @State private var trayPreviews: [NSImage] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let previewSize = CGSize(width: 56, height: 44)
    private static let maxPreviews = 3

    var body: some View {
        Button {
            if !trayFiles.isEmpty { airDrop.send(trayFiles) }
        } label: {
            VStack(spacing: 8) {
                if targeted, !previews.isEmpty {
                    fan(previews, isOpen: true)
                        .transition(.scale.combined(with: .opacity))
                } else if !targeted, let sent = airDrop.sent {
                    sentBadge(sent)
                } else if !targeted, !trayPreviews.isEmpty {
                    fan(trayPreviews, isOpen: hovering)
                } else {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(targeted ? Color.cyan : Color.white)
                }
                Text("AirDrop")
                    .font(.system(size: 13, weight: .bold))
                Text(caption)
                    .font(.system(size: 10, weight: targeted ? .semibold : .regular))
                    .foregroundStyle(targeted ? Color.white : Theme.secondaryText)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .multilineTextAlignment(.center)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(targeted ? 0.18 : hovering ? 0.12 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(targeted ? Color.cyan : Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .onDrop(of: [.fileURL], delegate: AirDropBoxDropDelegate(
            targeted: $targeted,
            onEnter: preview,
            onExit: clearPreview,
            onDrop: { urls in airDrop.send(urls) }
        ))
        .animation(.easeOut(duration: 0.15), value: targeted)
        .animation(.easeOut(duration: 0.15), value: previews.count)
        .animation(.spring(duration: 0.3), value: airDrop.sent)
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: hovering)
        .task(id: trayFiles.prefix(Self.maxPreviews).map(\.path)) { await loadTrayPreviews() }
        .help(trayFiles.isEmpty ? "Drop files to send them with AirDrop" : "Click to send every file in the tray with AirDrop")
        .accessibilityLabel("AirDrop")
        .accessibilityHint(trayFiles.isEmpty ? "Drop files here to send them" : "Sends every file in the tray")
    }

    private var caption: String {
        if !targeted, let sent = airDrop.sent { return AirDropBoxCaption.sent(count: sent.count) }
        return AirDropBoxCaption.text(names: dragged.map(\.lastPathComponent), dragging: targeted, trayCount: trayFiles.count)
    }

    /// The file just sent, with a green check.
    private func sentBadge(_ sent: SentAirDrop) -> some View {
        Group {
            if let preview = sent.preview {
                Image(nsImage: preview)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: Self.previewSize.width, height: Self.previewSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 24, weight: .semibold))
            }
        }
        .overlay(alignment: .bottomTrailing) {
            DrawnCheck(trigger: sent, size: 18, tint: .white, fill: .green)
                .offset(x: 6, y: 6)
        }
        .frame(height: Self.previewSize.height + 8)
        .transition(.scale.combined(with: .opacity))
        .accessibilityHidden(true)
    }

    /// Up to three thumbnails: a tidy pile, or spread like a hand of cards.
    private func fan(_ images: [NSImage], isOpen: Bool) -> some View {
        let shown = Array(images.prefix(Self.maxPreviews).enumerated())
        return ZStack {
            ForEach(shown, id: \.offset) { index, image in
                let place = CGFloat(index) - CGFloat(shown.count - 1) / 2
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: Self.previewSize.width, height: Self.previewSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                    .rotationEffect(.degrees(Double(place) * (isOpen ? 10 : 3)))
                    .offset(x: place * (isOpen ? 24 : 4), y: isOpen ? abs(place) * 4 : 0)
            }
        }
        .frame(height: Self.previewSize.height + 8)
        .accessibilityHidden(true)
    }

    private func loadTrayPreviews() async {
        var images: [NSImage] = []
        for url in trayFiles.prefix(Self.maxPreviews) {
            images.append(await TrayPreview.thumbnail(for: url, size: Self.previewSize)
                ?? NSWorkspace.shared.icon(forFile: url.path))
        }
        if !Task.isCancelled { trayPreviews = images }
    }

    private func preview(_ urls: [URL]) {
        dragged = urls
        previews = []
        for url in urls.prefix(Self.maxPreviews) {
            Task {
                let image = await TrayPreview.thumbnail(for: url, size: Self.previewSize)
                    ?? NSWorkspace.shared.icon(forFile: url.path)
                if dragged.contains(url) { previews.append(image) }
            }
        }
    }

    private func clearPreview() {
        dragged = []
        previews = []
    }
}

/// Reads the dragged files as soon as they enter the box, so it can show them.
private struct AirDropBoxDropDelegate: DropDelegate {
    @Binding var targeted: Bool
    let onEnter: ([URL]) -> Void
    let onExit: () -> Void
    let onDrop: ([URL]) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        info.hasItemsConforming(to: [.fileURL])
    }

    func dropEntered(info: DropInfo) {
        targeted = true
        FileDrop.loadURLs(from: info.itemProviders(for: [.fileURL])) { urls in
            if targeted { onEnter(urls) }
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .copy)
    }

    func dropExited(info: DropInfo) {
        targeted = false
        onExit()
    }

    func performDrop(info: DropInfo) -> Bool {
        targeted = false
        FileDrop.loadURLs(from: info.itemProviders(for: [.fileURL])) { urls in
            onExit()
            if !urls.isEmpty { onDrop(urls) }
        }
        return true
    }
}

private struct TrayCard: View {
    let item: TrayItem
    let clipboard: ClipboardService
    let reorder: TrayReorder
    let onAirDrop: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false
    @State private var thumbnail: NSImage?
    @State private var grab: TextGrabStatus?

    private static let previewSize = CGSize(width: 96, height: 60)

    var body: some View {
        VStack(spacing: 6) {
            preview
                .frame(width: Self.previewSize.width, height: Self.previewSize.height)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            if let grab {
                Text(grab.message)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(grab.color)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            } else {
                Text(item.name)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .truncationMode(.middle)
            }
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
        // The card itself is under the pointer; its place stays marked until it lands.
        .opacity(reorder.draggedID == item.id ? 0.35 : 1)
        .onDrag { reorder.begin(item) } preview: { lifted }
        .task(id: item.path) { thumbnail = await TrayPreview.thumbnail(for: item.url, size: Self.previewSize) }
        .contextMenu {
            if isImage {
                Button("Copy Text", action: copyText).disabled(grab == .reading)
            }
            Button("Send with AirDrop", action: onAirDrop)
            Button("Remove from Tray", action: onRemove)
        }
        .help("Drag out or to another place, or double-click to open")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.name)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Open") { NSWorkspace.shared.open(item.url) }
        .accessibilityAction(named: "Send with AirDrop", onAirDrop)
        .accessibilityAction(named: "Remove from tray", onRemove)
        .accessibilityAction(named: "Copy Text") { if isImage { copyText() } }
    }

    private var isImage: Bool { TrayPreview.isImage(path: item.path) }

    private func copyText() {
        guard isImage, grab != .reading else { return }
        TextGrab.copyText(from: item.url, into: clipboard) { grab = $0 }
    }

    /// What follows the pointer: the card, a little larger and raised.
    private var lifted: some View {
        preview
            .frame(width: Self.previewSize.width, height: Self.previewSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(white: 0.2)))
            .scaleEffect(1.06)
            .shadow(color: .black.opacity(0.5), radius: 8, y: 5)
            .padding(16)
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
}

enum TrayPreview {
    /// Quick Look preview of the file; images fall back to the picture itself, anything
    /// else to nil (the file icon is shown).
    static func thumbnail(for url: URL, size: CGSize) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: NSScreen.main?.backingScaleFactor ?? 2,
            representationTypes: .thumbnail
        )
        if let preview = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage {
            return preview
        }
        return TrayPreview.isImage(path: url.path) ? NSImage(contentsOf: url) : nil
    }

    /// Image files (PNG screenshots, JPEG, HEIC…) show the picture rather than an icon.
    static func isImage(path: String) -> Bool {
        let ext = (path as NSString).pathExtension
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .image)
    }
}
