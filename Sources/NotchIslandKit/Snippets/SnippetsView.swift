import SwiftUI

/// The Snippets side of the Clipboard tab: folders on the left, their snippets or the editor
/// on the right.
struct SnippetsView: View {
    let store: SnippetStore
    let state: ClipboardTabState
    let clipboard: ClipboardService
    let query: String
    @State private var copiedID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let problem = store.problem {
                Label(Self.message(for: problem), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .help(Self.message(for: problem))
            }
            if state.draft != nil {
                SnippetEditor(store: store, state: state)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    SnippetFolderList(store: store, state: state)
                        .frame(width: 180)
                    grid
                }
            }
        }
    }

    private static func message(for problem: SnippetStore.Problem) -> String {
        switch problem {
        case .setAside(let name): return "Your snippets file couldn't be read. It was kept as \(name)."
        case .notSaved: return "Couldn't save your snippets to disk. The latest changes are lost when the app quits."
        }
    }

    @ViewBuilder private var grid: some View {
        let visible = store.library.snippets(in: state.folderID, matching: query)
        if visible.isEmpty {
            if query.isEmpty {
                EmptyTabMessage(
                    symbol: "text.quote",
                    text: state.folderID == nil
                        ? "Keep text you use often here. Click + Snippet, or right-click an entry in History."
                        : "This folder is empty."
                )
            } else {
                EmptyTabMessage(symbol: "magnifyingglass", text: "Nothing matches “\(query)”.")
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 8)], spacing: 8) {
                    ForEach(visible) { snippet in
                        SnippetCard(snippet: snippet, store: store, query: query, copied: copiedID == snippet.id) {
                            clipboard.copySnippet(snippet)
                            copiedID = snippet.id
                        } onEdit: {
                            state.draft = snippet
                        }
                        .cardTransition()
                    }
                }
                .listMotion(ids: store.library.snippets.map(\.id))
            }
            .scrollIndicators(.never)
        }
    }
}

/// "No Folder" and every folder, as menu items.
struct SnippetFolderButtons: View {
    let folders: [SnippetFolder]
    let onPick: (UUID?) -> Void

    var body: some View {
        Button("No Folder") { onPick(nil) }
        if !folders.isEmpty { Divider() }
        ForEach(folders) { folder in
            Button(folder.name) { onPick(folder.id) }
        }
    }
}

// MARK: - Folders

private struct SnippetFolderList: View {
    let store: SnippetStore
    let state: ClipboardTabState
    @State private var naming: Naming?
    @State private var name = ""
    @State private var nameRejected = false
    @Environment(\.react) private var react
    @FocusState private var nameFocused: Bool

    private enum Naming: Equatable {
        case new
        case renaming(UUID)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 2) {
                row(title: "All", symbol: "square.stack", count: store.library.snippets.count, id: nil)
                ForEach(store.library.folders) { folder in
                    if naming == .renaming(folder.id) {
                        nameField
                    } else {
                        row(title: folder.name, symbol: "folder", count: store.library.count(in: folder.id), id: folder.id)
                    }
                }
                if naming == .new {
                    nameField
                } else {
                    Button { begin(.new, name: "") } label: {
                        Label("New Folder", systemImage: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.secondaryText)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.never)
    }

    private func row(title: String, symbol: String, count: Int, id: UUID?) -> some View {
        SnippetFolderRow(
            title: title, symbol: symbol, count: count, selected: state.folderID == id,
            onSelect: { state.folderID = id },
            onRename: id.map { id in { begin(.renaming(id), name: title) } },
            onDelete: id.map { id in
                {
                    store.update { $0.removeFolder(id) }
                    react(.removed)
                    if state.folderID == id { state.folderID = nil }
                }
            }
        )
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                TextField("Folder name", text: $name)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .focused($nameFocused)
                    .onSubmit(finishNaming)
                    .onExitCommand { naming = nil }
                    .onChange(of: name) { _, _ in nameRejected = false }
                IconButton(symbol: "checkmark", label: "Save folder name", size: 10, action: finishNaming)
                IconButton(symbol: "xmark", label: "Cancel", size: 10) { naming = nil }
            }
            .padding(.leading, 8)
            .frame(minHeight: 24)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.controlFill))
            if nameRejected {
                Text("Use a name no other folder has.")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .padding(.leading, 8)
            }
        }
    }

    private func begin(_ target: Naming, name: String) {
        self.name = name
        nameRejected = false
        naming = target
        // The field has to be on screen before it can take the keyboard.
        DispatchQueue.main.async { nameFocused = true }
    }

    private func finishNaming() {
        switch naming {
        case .new:
            guard let folder = store.update({ $0.addFolder(named: name) }) else { return nameRejected = true }
            state.folderID = folder.id
            react(.saved)
        case .renaming(let id):
            guard store.update({ $0.renameFolder(id, to: name) }) else { return nameRejected = true }
        case nil:
            return
        }
        naming = nil
    }
}

private struct SnippetFolderRow: View {
    let title: String
    let symbol: String
    let count: Int
    let selected: Bool
    let onSelect: () -> Void
    /// nil for "All", which can't be changed.
    let onRename: (() -> Void)?
    let onDelete: (() -> Void)?
    @State private var hovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 6) {
                Image(systemName: symbol).frame(width: 14)
                Text(verbatim: title).lineLimit(1)
                Spacer(minLength: 4)
                if !showsActions {
                    Text(verbatim: String(count))
                        .monospacedDigit()
                        .foregroundStyle(selected ? Color.white : Theme.secondaryText)
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.trailing, showsActions ? 38 : 0)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Theme.accent : hovering ? Theme.cardFill : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(count) snippets")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay(alignment: .trailing) {
            if showsActions, let onRename, let onDelete {
                HStack(spacing: 0) {
                    IconButton(symbol: "pencil", label: "Rename \(title)", size: 10, action: onRename)
                    IconButton(symbol: "trash", label: "Delete folder \(title)", size: 10, action: onDelete)
                        .help("Delete the folder; its snippets stay under All")
                }
                .padding(.trailing, 4)
            }
        }
        .onHover { hovering = $0 }
        .contextMenu {
            if let onRename, let onDelete {
                Button("Rename", action: onRename)
                Button("Delete Folder, Keep Snippets", role: .destructive, action: onDelete)
            }
        }
    }

    private var showsActions: Bool { hovering && onRename != nil }
}

// MARK: - Card

/// One snippet: click to copy, hover to edit or delete. Deleting can't be undone, so it asks
/// for a second click.
private struct SnippetCard: View {
    let snippet: Snippet
    let store: SnippetStore
    let query: String
    let copied: Bool
    let onCopy: () -> Void
    let onEdit: () -> Void
    @State private var hovering = false
    @State private var confirmation = StopConfirmation()
    @Environment(\.react) private var react
    @State private var now = Date()

    private var armed: Bool { confirmation.isArmed(snippet.id.uuidString, now: now) }

    var body: some View {
        Button(action: onCopy) {
            VStack(alignment: .leading, spacing: 4) {
                Text(SearchMatch.highlighted(snippet.displayTitle, query: query))
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                    .padding(.trailing, hovering || armed ? 40 : 0)
                Text(SearchMatch.highlighted(SearchMatch.excerpt(of: snippet.text, query: query), query: query))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(copied ? 2 : 3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if copied {
                    Text("Copied").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.14 : 0.08))
            )
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if armed {
                Button(action: delete) {
                    Text("Delete?")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(Capsule().fill(Color.red))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Confirm deleting \(snippet.displayTitle)")
                .padding(6)
            } else if hovering {
                HStack(spacing: 0) {
                    IconButton(symbol: "pencil", label: "Edit", action: onEdit)
                    IconButton(symbol: "trash", label: "Delete", action: delete)
                }
                .padding(4)
            }
        }
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Edit", action: onEdit)
            Menu("Move to") {
                SnippetFolderButtons(folders: store.library.folders) { folderID in
                    store.update { $0.move(snippet.id, to: folderID) }
                }
            }
            Button("Delete…", role: .destructive, action: delete)
        }
        .help("Click to copy")
        .accessibilityLabel(snippet.displayTitle)
        .accessibilityHint("Copies to the clipboard")
        .accessibilityAction(named: "Edit", onEdit)
        .accessibilityAction(named: armed ? "Confirm Delete" : "Delete", delete)
    }

    private func delete() {
        now = Date()
        if confirmation.tap(snippet.id.uuidString, now: now) {
            store.update { $0.remove(snippet.id) }
            react(.removed)
            return
        }
        // Redraw once the confirmation runs out, so the button goes back to the trash.
        DispatchQueue.main.asyncAfter(deadline: .now() + StopConfirmation.window + 0.1) { now = Date() }
    }
}

// MARK: - Editor

private struct SnippetEditor: View {
    let store: SnippetStore
    let state: ClipboardTabState
    @Environment(\.react) private var react
    @FocusState private var titleFocused: Bool

    private var draft: Binding<Snippet> {
        Binding(
            get: { state.draft ?? Snippet(title: "", text: "") },
            // The text view can report one last change after the editor closed.
            set: { if state.draft != nil { state.draft = $0 } }
        )
    }

    var body: some View {
        let text = draft.wrappedValue.text
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Name (optional)", text: draft.title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .focused($titleFocused)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Capsule().fill(Theme.controlFill))
                Picker("Folder", selection: draft.folderID) {
                    Text("No Folder").tag(UUID?.none)
                    ForEach(store.library.folders) { folder in
                        Text(verbatim: folder.name).tag(UUID?.some(folder.id))
                    }
                }
                .pickerStyle(.menu)
                .font(.system(size: 12))
                note(for: text)
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    PillButton(title: "Save", tint: Theme.action, action: save)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!ClipboardHistory.accepts(text: text))
                        .opacity(ClipboardHistory.accepts(text: text) ? 1 : 0.5)
                        .help("Save (⌘↩)")
                    PillButton(title: "Cancel") { state.draft = nil }
                }
            }
            .frame(width: 220)
            PlaceholderEditor(text: draft.text, placeholder: "Snippet text", monospaced: true)
        }
        .onAppear { titleFocused = true }
    }

    @ViewBuilder private func note(for text: String) -> some View {
        if text.utf8.count > ClipboardHistory.maxTextBytes {
            warning("Too long to save (over 200 KB).")
        } else if ClipboardClassifier.isSensitive(text) {
            warning("This looks like a secret. Snippets are stored as plain text on this Mac.")
        }
    }

    private func warning(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func save() {
        guard let draft = state.draft, store.update({ $0.save(draft) }) else { return }
        // Show the folder it went to, unless everything is already listed.
        if state.folderID != nil { state.folderID = draft.folderID }
        state.draft = nil
        react(.saved)
    }
}
