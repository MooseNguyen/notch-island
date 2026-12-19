import Foundation

struct SnippetFolder: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
}

/// A piece of text kept for good, unlike the clipboard history.
struct Snippet: Identifiable, Codable, Equatable {
    var id = UUID()
    /// Empty when the user gave none; see `displayTitle`.
    var title: String
    var text: String
    /// nil: in no folder, listed only under "All".
    var folderID: UUID?

    static let derivedTitleLimit = 60

    /// The title, or the first line with something on it.
    var displayTitle: String {
        if !title.isEmpty { return title }
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
        return line.count > Self.derivedTitleLimit ? line.prefix(Self.derivedTitleLimit) + "…" : line
    }
}

/// The snippets, newest first, and their folders in the order they were made.
struct SnippetLibrary: Codable, Equatable {
    private(set) var folders: [SnippetFolder] = []
    private(set) var snippets: [Snippet] = []

    // MARK: Snippets

    /// Adds `snippet`, or replaces the one with its id. False when its text can't be kept.
    @discardableResult
    mutating func save(_ snippet: Snippet) -> Bool {
        guard ClipboardHistory.accepts(text: snippet.text) else { return false }
        var snippet = snippet
        snippet.title = snippet.title.trimmingCharacters(in: .whitespacesAndNewlines)
        snippet.folderID = existingFolder(snippet.folderID)
        if let index = snippets.firstIndex(where: { $0.id == snippet.id }) {
            snippets[index] = snippet
        } else {
            snippets.insert(snippet, at: 0)
        }
        return true
    }

    /// Keeps a clipboard entry. Saving the same text in the same folder again adds nothing.
    @discardableResult
    mutating func add(text: String, to folderID: UUID?) -> Bool {
        let folderID = existingFolder(folderID)
        if snippets.contains(where: { $0.text == text && $0.folderID == folderID }) { return true }
        return save(Snippet(title: "", text: text, folderID: folderID))
    }

    mutating func move(_ id: UUID, to folderID: UUID?) {
        guard let index = snippets.firstIndex(where: { $0.id == id }) else { return }
        snippets[index].folderID = existingFolder(folderID)
    }

    mutating func remove(_ id: UUID) {
        snippets.removeAll { $0.id == id }
    }

    /// Snippets of a folder (nil: all of them) whose title or text contains `query`.
    func snippets(in folderID: UUID?, matching query: String) -> [Snippet] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return snippets.filter { snippet in
            guard folderID == nil || snippet.folderID == folderID else { return false }
            return query.isEmpty
                || snippet.title.localizedCaseInsensitiveContains(query)
                || snippet.text.localizedCaseInsensitiveContains(query)
        }
    }

    func count(in folderID: UUID) -> Int {
        snippets.lazy.filter { $0.folderID == folderID }.count
    }

    // MARK: Folders

    /// The new folder, or nil when the name is blank or taken.
    @discardableResult
    mutating func addFolder(named name: String) -> SnippetFolder? {
        guard let name = usableName(name, for: nil) else { return nil }
        let folder = SnippetFolder(name: name)
        folders.append(folder)
        return folder
    }

    /// False when the name is blank or taken.
    @discardableResult
    mutating func renameFolder(_ id: UUID, to name: String) -> Bool {
        guard let name = usableName(name, for: id), let index = folders.firstIndex(where: { $0.id == id }) else { return false }
        folders[index].name = name
        return true
    }

    /// Deletes only the folder: its snippets stay, in no folder.
    mutating func removeFolder(_ id: UUID) {
        folders.removeAll { $0.id == id }
        for index in snippets.indices where snippets[index].folderID == id {
            snippets[index].folderID = nil
        }
    }

    private func existingFolder(_ id: UUID?) -> UUID? {
        folders.contains { $0.id == id } ? id : nil
    }

    private func usableName(_ name: String, for id: UUID?) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let taken = folders.contains { $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
        return name.isEmpty || taken ? nil : name
    }
}
