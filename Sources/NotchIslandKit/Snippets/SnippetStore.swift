import Foundation
import os

/// The snippet library and its file. The file is read once at launch and written on each change.
final class SnippetStore: ObservableObject {
    enum Problem: Equatable {
        /// The file couldn't be read; it was set aside under this name.
        case setAside(String)
        /// The last change is only in memory.
        case notSaved
    }

    @Published private(set) var library = SnippetLibrary()
    @Published private(set) var problem: Problem?

    private let file: URL
    /// False while an unreadable file is still in place: writing would destroy it.
    private var canWrite = true
    private let log = Logger(subsystem: "dev.notchisland.app", category: "snippets")

    init(directory: URL = SupportDirectory.root) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("snippets.json")
        load()
    }

    /// Applies `change` and saves the library if it changed anything.
    @discardableResult
    func update<Result>(_ change: (inout SnippetLibrary) -> Result) -> Result {
        var next = library
        let result = change(&next)
        if next != library {
            library = next
            save()
        }
        return result
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            library = try JSONDecoder().decode(SnippetLibrary.self, from: Data(contentsOf: file))
        } catch {
            log.error("Could not read the snippets: \(error.localizedDescription, privacy: .public)")
            setAside()
        }
    }

    private func setAside() {
        let name = "snippets-unreadable-\(UUID().uuidString.prefix(8)).json"
        do {
            try FileManager.default.moveItem(at: file, to: file.deletingLastPathComponent().appendingPathComponent(name))
            problem = .setAside(name)
        } catch {
            log.error("Could not set the snippets file aside: \(error.localizedDescription, privacy: .public)")
            canWrite = false
            problem = .notSaved
        }
    }

    private func save() {
        guard canWrite else { return }
        do {
            try JSONEncoder().encode(library).write(to: file, options: [.atomic, .completeFileProtection])
            if problem == .notSaved { problem = nil }
        } catch {
            log.error("Could not save the snippets: \(error.localizedDescription, privacy: .public)")
            problem = .notSaved
        }
    }
}

/// Where the user is in the Clipboard tab. Lives on the environment, so closing the notch
/// keeps the open folder and a half-written snippet.
final class ClipboardTabState: ObservableObject {
    enum Section: Hashable {
        case history, snippets
    }

    @Published var section = Section.history
    /// nil: all snippets.
    @Published var folderID: UUID?
    /// The snippet being written or edited.
    @Published var draft: Snippet?
}
