import SwiftUI

struct ClipboardTabView: View {
    let service: ClipboardService
    let snippets: SnippetStore
    @Bindable var state: ClipboardTabState
    @State private var query = ""
    @State private var copiedID: UUID?
    @Environment(\.react) private var react

    private var visibleItems: [ClipboardItem] {
        ClipboardHistory.filter(service.items, query: query)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbar
            switch state.section {
            case .history: history
            case .snippets: SnippetsView(store: snippets, state: state, clipboard: service, query: query)
            }
        }
    }

    @ViewBuilder private var history: some View {
        if service.items.isEmpty {
            EmptyTabMessage(symbol: "doc.on.clipboard", text: "Copy text or an image and it shows up here.")
        } else if visibleItems.isEmpty {
            EmptyTabMessage(symbol: "magnifyingglass", text: "Nothing matches “\(query)”.")
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130, maximum: 160), spacing: 8)], spacing: 8) {
                    ForEach(visibleItems) { item in
                        ClipboardCard(item: item, service: service, snippets: snippets, query: query, copied: copiedID == item.id) {
                            service.copy(item)
                            copiedID = item.id
                        } onTransformed: {
                            copiedID = item.id
                        }
                        .cardTransition()
                    }
                }
                .listMotion(ids: service.items.map(\.id))
            }
            .scrollIndicators(.never)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            SegmentedPills(options: [.history, .snippets], selection: $state.section) { $0 == .history ? "History" : "Snippets" }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondaryText)
                TextField(searchPrompt, text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel(searchPrompt)
                if !query.isEmpty {
                    IconButton(symbol: "xmark.circle.fill", label: "Clear search") { query = "" }
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 12)
            .frame(width: 230, height: 26)
            .background(Capsule().fill(Theme.controlFill))

            switch state.section {
            case .history: historyControls
            case .snippets: snippetControls
            }
        }
    }

    private var searchPrompt: String {
        state.section == .history ? "Search clipboard" : "Search snippets"
    }

    @ViewBuilder private var snippetControls: some View {
        Spacer()
        if state.draft == nil {
            PillButton(title: "Snippet", symbol: "plus") {
                state.draft = Snippet(title: "", text: "", folderID: state.folderID)
            }
            .help("Write a new snippet")
        }
    }

    @ViewBuilder private var historyControls: some View {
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

        UndoNotice(count: service.undoableCount, undo: service.undoRemoval)
            .padding(.trailing, 6)

        Button("Clear History") {
            service.clearHistory()
            react(.removed)
        }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .bold))
            .disabled(service.items.allSatisfy(\.pinned))
            .help("Remove everything except pinned items")
    }
}

/// One history entry as a square card: click to copy, hover for pin and remove.
private struct ClipboardCard: View {
    let item: ClipboardItem
    let service: ClipboardService
    let snippets: SnippetStore
    let query: String
    let copied: Bool
    let onCopy: () -> Void
    let onTransformed: () -> Void
    @State private var hovering = false
    @State private var grab: TextGrabStatus?
    @State private var savedAsSnippet = false
    @Environment(\.react) private var react

    var body: some View {
        Button {
            savedAsSnippet = false
            onCopy()
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                content
                Spacer(minLength: 0)
                if let grab {
                    Text(grab.message).font(.system(size: 10, weight: .bold)).foregroundStyle(grab.color)
                } else if savedAsSnippet {
                    Text("Saved").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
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
                        IconButton(symbol: "xmark", label: "Remove", action: remove)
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

    private func remove() {
        service.remove(item)
        react(.removed)
    }

    private func copyText() {
        guard let file = service.imageFile(for: item), grab != .reading else { return }
        TextGrab.copyText(from: file, into: service) { grab = $0 }
    }

    @ViewBuilder private var content: some View {
        if let thumbnail = service.thumbnail(for: item) {
            Image(decorative: thumbnail, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: 60)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else if item.sensitive {
            Label("Sensitive · hidden", systemImage: "lock.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.secondaryText)
        } else {
            Text(SearchMatch.highlighted(SearchMatch.excerpt(of: item.preview, query: query), query: query))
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
            // Never offered for a secret: snippets are stored as plain text.
            Menu("Save as Snippet") {
                SnippetFolderButtons(folders: snippets.library.folders) { folderID in
                    savedAsSnippet = snippets.update { $0.add(text: text, to: folderID) }
                    if savedAsSnippet { react(.saved) }
                }
            }
        }
        Button(item.pinned ? "Unpin" : "Pin") { service.togglePin(item) }
        Button("Remove", role: .destructive, action: remove)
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
