import Foundation

/// Appends timestamped notes to a Markdown file in the support folder.
struct QuickNoteStore {
    enum NoteError: Error, Equatable { case empty }

    let file: URL

    init(directory: URL = SupportDirectory.root) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("QuickNotes.md")
    }

    /// `- [yyyy-MM-dd HH:mm] text`, with continuation lines indented under the bullet.
    static func entry(for text: String, at date: Date, timeZoneIdentifier: String? = nil) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        if let timeZoneIdentifier { formatter.timeZone = TimeZone(identifier: timeZoneIdentifier) }
        let lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines)
        let body = lines.joined(separator: "\n  ")
        return "- [\(formatter.string(from: date))] \(body)\n"
    }

    func append(_ text: String, at date: Date = Date()) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw NoteError.empty }
        let data = Data(Self.entry(for: text, at: date).utf8)
        if FileManager.default.fileExists(atPath: file.path) {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } else {
            try data.write(to: file, options: .atomic)
        }
    }

    func contents() -> String? {
        try? String(contentsOf: file, encoding: .utf8)
    }
}
