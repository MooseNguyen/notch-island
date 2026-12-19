import Darwin
import Foundation

/// Reads the live sessions Claude Code keeps in `~/.claude/sessions`.
struct LiveSessionReader {
    struct Result: Equatable {
        var records: [LiveSessionRecord] = []
        /// There were session files, but none could be read: Claude Code changed their format.
        var isUnreadable = false
    }

    let folder: URL
    var isAlive: (LiveSessionRecord) -> Bool = AgentProcess.isAlive

    func read() -> Result {
        // The folder also holds key files; only the .json ones are opened.
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
        let records = files.compactMap { file in
            (try? Data(contentsOf: file)).flatMap(LiveSessionRecord.parse)
        }
        return Result(records: records.filter(isAlive), isUnreadable: !files.isEmpty && records.isEmpty)
    }
}

enum AgentProcess {
    /// False once the process is gone, or when its number now belongs to a later process.
    static func isAlive(_ record: LiveSessionRecord) -> Bool {
        guard let started = startTime(of: record.pid) else { return false }
        guard let recorded = record.startedAt else { return true }
        return started <= recorded / 1000 + 2
    }

    /// Seconds since 1970, or nil when there is no such process.
    static func startTime(of pid: Int32) -> TimeInterval? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return TimeInterval(info.pbi_start_tvsec)
    }
}

/// Reads the chats the Claude app stores, two folders deep. Each file is several hundred
/// kilobytes, so one is parsed again only after it changed.
final class StoredChatReader {
    /// Only the most recently written files are looked at.
    static let fileLimit = 40

    private let folder: URL
    private var cache: [URL: (modified: Date, record: StoredChatRecord?)] = [:]

    init(folder: URL) {
        self.folder = folder
    }

    func read() -> [StoredChatRecord] {
        let newest = chatFiles().sorted { $0.modified > $1.modified }.prefix(Self.fileLimit)
        var next: [URL: (modified: Date, record: StoredChatRecord?)] = [:]
        for file in newest {
            if let cached = cache[file.url], cached.modified == file.modified {
                next[file.url] = cached
            } else {
                let record = (try? Data(contentsOf: file.url)).flatMap(StoredChatRecord.parse)
                next[file.url] = (file.modified, record)
            }
        }
        cache = next
        return next.values.compactMap(\.record)
    }

    private func chatFiles() -> [(url: URL, modified: Date)] {
        contents(of: folder).flatMap(contents).flatMap(contents).compactMap { url in
            guard url.lastPathComponent.hasPrefix("local_"), url.pathExtension == "json",
                  let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            else { return nil }
            return (url, modified)
        }
    }

    private func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
    }
}

/// Calls back on the main thread when anything in a folder changes, including the contents of
/// its files. FSEvents does the waiting, so an unchanged folder costs nothing.
final class FolderWatcher {
    /// Changes this close together arrive as one.
    private static let latency: CFTimeInterval = 0.5

    private let onChange: () -> Void
    private var stream: FSEventStreamRef?

    init?(folder: URL, onChange: @escaping () -> Void) {
        self.onChange = onChange
        // Unretained is safe: `deinit` invalidates the stream, on the queue it calls back on.
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
        }
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, [folder.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), Self.latency, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)
        ) else { return nil }
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
