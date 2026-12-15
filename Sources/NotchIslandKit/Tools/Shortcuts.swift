import Foundation

/// A shortcut from the Shortcuts app. It is run by `id`, which stays the same when renamed.
struct ShortcutItem: Equatable, Identifiable {
    let id: String
    let name: String
}

/// Reads `shortcuts list --show-identifiers`: one "Name (UUID)" per line.
enum ShortcutList {
    static func items(from output: String) -> [ShortcutItem] {
        var seen = Set<String>()
        var items: [ShortcutItem] = []
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasSuffix(")"), let open = line.range(of: " (", options: .backwards) else { continue }
            let id = String(line[open.upperBound..<line.index(before: line.endIndex)])
            let name = line[..<open.lowerBound].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, isIdentifier(id), seen.insert(id.uppercased()).inserted else { continue }
            items.append(ShortcutItem(id: id, name: name))
        }
        return items
    }

    static func isIdentifier(_ text: String) -> Bool {
        UUID(uuidString: text) != nil
    }
}

/// Shortcuts pinned as buttons in the Tools tab, saved as identifiers.
enum ShortcutPins {
    static let limit = 4

    static func pinning(_ id: String, to pins: [String]) -> [String] {
        guard !pins.contains(id), pins.count < limit else { return pins }
        return pins + [id]
    }

    static func unpinning(_ id: String, from pins: [String]) -> [String] {
        pins.filter { $0 != id }
    }

    /// Pins whose shortcut still exists.
    static func pruned(_ pins: [String], available: [ShortcutItem]) -> [String] {
        let ids = Set(available.map(\.id))
        return pins.filter(ids.contains)
    }

    /// The pinned shortcuts, in pin order.
    static func shown(_ pins: [String], available: [ShortcutItem]) -> [ShortcutItem] {
        pins.compactMap { id in available.first { $0.id == id } }
    }

    static func failureMessage(name: String) -> String {
        "“" + name + "” didn’t finish"
    }
}
