import SwiftUI

struct ClipboardTabView: View {
    @ObservedObject var service: ClipboardService
    @State private var query = ""
    @State private var copiedID: UUID?

    private var visibleItems: [ClipboardItem] {
        ClipboardHistory.filter(service.items, query: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbar
            if service.items.isEmpty {
                EmptyTabMessage(symbol: "doc.on.clipboard", text: "Copy text or an image and it shows up here.")
            } else if visibleItems.isEmpty {
                EmptyTabMessage(symbol: "magnifyingglass", text: "Nothing matches “\(query)”.")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 160), spacing: 8)], spacing: 8) {
                        ForEach(visibleItems) { item in
                            ClipboardCard(item: item, service: service, copied: copiedID == item.id) {
                                service.copy(item)
                                copiedID = item.id
                            } onTransformed: {
                                copiedID = item.id
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Label("History", systemImage: "clock")
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule().fill(Color.white.opacity(0.18)))

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondaryText)
                TextField("Search clipboard", text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search clipboard")
                if !query.isEmpty {
                    IconButton(symbol: "xmark.circle.fill", label: "Clear search") { query = "" }
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(width: 230, height: 26)
            .background(Capsule().fill(Theme.controlFill))

            Button {
                service.isRecording.toggle()
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(service.isRecording ? Color.red : Color.gray)
                        .frame(width: 8, height: 8)
                    Text(service.isRecording ? "Recording" : "Paused")
                }
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule().fill(Theme.controlFill))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(service.isRecording ? "Pause recording copies" : "Resume recording copies")

            Spacer()

            Button("Clear History", action: service.clearHistory)
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .bold))
                .disabled(service.items.allSatisfy(\.pinned))
                .help("Remove everything except pinned items")
        }
    }
}

/// One history entry as a square card: click to copy, hover for pin and remove.
private struct ClipboardCard: View {
    let item: ClipboardItem
    let service: ClipboardService
    let copied: Bool
    let onCopy: () -> Void
    let onTransformed: () -> Void
    @State private var hovering = false
    @State private var grab: TextGrabStatus?

    var body: some View {
        Button(action: onCopy) {
            VStack(alignment: .leading, spacing: 4) {
                content
                Spacer(minLength: 0)
                if let grab {
                    Text(grab.message).font(.system(size: 10, weight: .bold)).foregroundStyle(grab.color)
                } else if copied {
                    Text("Copied").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.14 : 0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if hovering || item.pinned {
                HStack(spacing: 0) {
                    if hovering, isImage {
                        IconButton(symbol: "text.viewfinder", label: "Copy Text", action: copyText)
                            .disabled(grab == .reading)
                            .help("Copy the text in this image")
                    }
                    if hovering {
                        IconButton(symbol: "xmark", label: "Remove") { service.remove(item) }
                    }
                    IconButton(symbol: item.pinned ? "pin.fill" : "pin", label: item.pinned ? "Unpin" : "Pin") {
                        service.togglePin(item)
                    }
                    .foregroundStyle(item.pinned ? .yellow : .white)
                }
                .padding(4)
            }
        }
        .onHover { hovering = $0 }
        .contextMenu { menu }
        .help("Click to copy")
        .accessibilityLabel(item.accessibilityText)
        .accessibilityHint("Copies to the clipboard")
        .accessibilityAction(named: "Copy Text") { if isImage { copyText() } }
    }

    private var isImage: Bool { service.imageFile(for: item) != nil }

    private func copyText() {
        guard let file = service.imageFile(for: item), grab != .reading else { return }
        TextGrab.copyText(from: file, into: service) { grab = $0 }
    }

    @ViewBuilder private var content: some View {
        if let image = service.image(for: item) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else if item.sensitive {
            Label("Sensitive · hidden", systemImage: "lock.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
        } else {
            Text(item.preview)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .padding(.trailing, 14)
        }
    }

    @ViewBuilder private var menu: some View {
        if isImage {
            Button("Copy Text", action: copyText).disabled(grab == .reading)
        }
        if let text = item.text, !item.sensitive {
            Menu("Convert and Copy") {
                TransformMenuItems(text: text) { output in
                    service.copy(text: output)
                    onTransformed()
                }
            }
        }
        Button(item.pinned ? "Unpin" : "Pin") { service.togglePin(item) }
        Button("Remove", role: .destructive) { service.remove(item) }
    }
}

/// The "Convert and Copy" items. A separate view, so the transforms only run when the menu is
/// built, not every time a clipboard card redraws.
private struct TransformMenuItems: View {
    let text: String
    let onCopy: (String) -> Void

    var body: some View {
        ForEach(TextTransform.allCases) { transform in
            let output = transform.apply(text)
            Button(transform.title) {
                if let output { onCopy(output) }
            }
            .disabled(output == nil)
        }
    }
}
