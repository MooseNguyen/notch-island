// Foundation helpers live in their own file: importing Foundation next to Testing needs a
// cross-import overlay that the Command Line Tools toolchain does not ship.
import AppKit
import Combine
import Foundation
@testable import NotchIslandKit

func makeTemporaryDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@discardableResult
func makeFile(named name: String, in directory: URL) -> URL {
    let url = directory.appendingPathComponent(name)
    FileManager.default.createFile(atPath: url.path, contents: Data("x".utf8))
    return url
}

func deleteFile(_ url: URL) {
    try? FileManager.default.removeItem(at: url)
}

func date(_ seconds: Double) -> Date {
    Date(timeIntervalSinceReferenceDate: seconds)
}

func zone(_ identifier: String) -> TimeZone {
    TimeZone(identifier: identifier)!
}

/// A Gregorian calendar fixed to `identifier`, so day boundaries don't depend on the machine.
func calendar(in identifier: String) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone(identifier)
    calendar.locale = Locale(identifier: "en_US_POSIX")
    return calendar
}

func utc(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
    calendar(in: "UTC").date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

let allThermalStates: [ProcessInfo.ThermalState] = [.nominal, .fair, .serious, .critical]

/// Empty, throwaway defaults so settings tests never touch the real app's preferences.
func freshDefaults() -> UserDefaults {
    let name = "test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

/// Marks a file the way macOS marks screenshots.
func markAsScreenCapture(_ url: URL) {
    let value = try! PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0)
    _ = value.withUnsafeBytes { buffer in
        setxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", buffer.baseAddress, buffer.count, 0, 0)
    }
}

func homePath() -> String {
    NSHomeDirectory()
}

func calendar(in identifier: String, firstWeekday: Int) -> Calendar {
    var calendar = calendar(in: identifier)
    calendar.firstWeekday = firstWeekday
    return calendar
}

func dayNumber(_ date: Date?, in calendar: Calendar) -> Int? {
    date.map { calendar.component(.day, from: $0) }
}

func url(_ string: String) -> URL {
    URL(string: string)!
}

func optionalURL(_ string: String) -> URL? {
    URL(string: string)
}

/// TIFF data of a solid square image, as a copied picture would arrive on the pasteboard.
func tiffImage(side: Int) -> Data {
    let image = NSImage(size: NSSize(width: side, height: side))
    image.lockFocus()
    NSColor.red.setFill()
    NSRect(x: 0, y: 0, width: side, height: side).fill()
    image.unlockFocus()
    return image.tiffRepresentation!
}

func isPNG(_ data: Data?) -> Bool {
    guard let data else { return false }
    return data.starts(with: [0x89, 0x50, 0x4E, 0x47])
}

func longText(_ count: Int) -> String {
    String(repeating: "a", count: count)
}

/// A folder that looks like a git repository, last touched `secondsAgo` before now.
@discardableResult
func makeRepo(named name: String, in directory: URL, touchedSecondsAgo secondsAgo: Double) -> URL {
    let repo = directory.appendingPathComponent(name, isDirectory: true)
    let git = repo.appendingPathComponent(".git", isDirectory: true)
    try! FileManager.default.createDirectory(at: git, withIntermediateDirectories: true)
    let index = git.appendingPathComponent("index")
    FileManager.default.createFile(atPath: index.path, contents: Data())
    try! FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-secondsAgo)], ofItemAtPath: index.path)
    return repo
}

func makeFolder(named name: String, in directory: URL) {
    try! FileManager.default.createDirectory(at: directory.appendingPathComponent(name), withIntermediateDirectories: true)
}

func currentUserID() -> UInt32 {
    getuid()
}

func ownProcessID() -> Int32 {
    getpid()
}

func environmentValue(_ key: String, in command: Command) -> String? {
    command.environment?[key]
}

func unixDate(_ seconds: Double) -> Date {
    Date(timeIntervalSince1970: seconds)
}

/// The Info.plist Safari keeps inside a `.download` bundle.
func safariDownloadInfo(soFar: Int64?, total: Int64?) -> Data {
    var info: [String: Any] = ["DownloadEntryURL": "https://example.com/a.zip"]
    if let soFar { info["DownloadEntryProgressBytesSoFar"] = soFar }
    if let total { info["DownloadEntryProgressTotalToLoad"] = total }
    return try! PropertyListSerialization.data(fromPropertyList: info, format: .binary, options: 0)
}

func garbageData() -> Data {
    Data("not a plist".utf8)
}

func utf8(_ text: String) -> Data {
    Data(text.utf8)
}

/// A running `Resources/adapter-guard.pl` whose child prints its own PID, then waits.
struct GuardRun {
    let process: Process
    let stdin: Pipe
    let childPID: Int32

    var childIsAlive: Bool { kill(childPID, 0) == 0 }

    /// Waits up to `seconds` for the guard to exit; its exit status, or nil if it didn't.
    func exitStatus(within seconds: Double) -> Int32? {
        let deadline = Date().addingTimeInterval(seconds)
        while process.isRunning, Date() < deadline { usleep(20_000) }
        return process.isRunning ? nil : process.terminationStatus
    }

    func waitForChildToExit(within seconds: Double) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while childIsAlive, Date() < deadline { usleep(20_000) }
        return !childIsAlive
    }
}

/// Starts the guard around `/bin/sh -c "echo $$; <then>"`; nil if it can't.
func startGuard(then childScript: String = "exec sleep 30") -> GuardRun? {
    let guardScript = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources/adapter-guard.pl")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
    process.arguments = MediaRemoteSource.guardedArguments(guard: guardScript.path, command: ["/bin/sh", "-c", "echo $$; " + childScript])
    let stdin = Pipe()
    let stdout = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    guard (try? process.run()) != nil else { return nil }
    var line = Data()
    while true {
        let byte = stdout.fileHandleForReading.readData(ofLength: 1)
        if byte.isEmpty || byte == Data([0x0A]) { break }
        line.append(byte)
    }
    guard let pid = Int32(String(decoding: line, as: UTF8.self)) else { return nil }
    return GuardRun(process: process, stdin: stdin, childPID: pid)
}

func makeImage() -> NSImage {
    NSImage(size: NSSize(width: 4, height: 4))
}

func writeText(_ text: String, to url: URL) {
    try? text.write(to: url, atomically: true, encoding: .utf8)
}

func readText(_ url: URL) -> String? {
    try? String(contentsOf: url, encoding: .utf8)
}

func secondsFromNow(_ seconds: Double) -> Date {
    Date().addingTimeInterval(seconds)
}

/// `days` from today at `hour:minute`, in the machine's calendar (NSDataDetector reads
/// "tomorrow" against the real clock).
func localDate(daysFromToday days: Int, hour: Int, minute: Int) -> Date {
    let calendar = Calendar.current
    let day = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: Date()))!
    return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
}

func weekday(of date: Date) -> Int {
    Calendar.current.component(.weekday, from: date)
}

func isStartOfDay(_ date: Date) -> Bool {
    Calendar.current.startOfDay(for: date) == date
}

func minutesBetween(_ start: Date, _ end: Date) -> Int {
    Int(end.timeIntervalSince(start) / 60)
}

func locale(_ identifier: String) -> Locale {
    Locale(identifier: identifier)
}

/// Runs `work` `count` times at once on the shared global queue (as busy test runs and
/// background services do) and returns the results in order.
func runConcurrently(_ count: Int, _ work: @escaping (Int) -> String?) -> [String?] {
    var results = [String?](repeating: nil, count: count)
    let lock = NSLock()
    let group = DispatchGroup()
    for index in 0..<count {
        DispatchQueue.global(qos: .utility).async(group: group) {
            let value = work(index)
            lock.lock()
            results[index] = value
            lock.unlock()
        }
    }
    group.wait()
    return results
}

/// Hands out a canned answer and counts the requests.
final class FakeReleases {
    var answer: String? = #"{"tag_name":"v1.1.0","draft":false,"prerelease":false}"#
    private(set) var requests = 0

    func fetch(_ completion: @escaping (Data?) -> Void) {
        requests += 1
        completion(answer.map(utf8))
    }
}

/// Black text on white, large enough for Vision to read reliably.
func renderText(_ text: String) -> CGImage {
    let size = NSSize(width: 900, height: 160)
    let image = NSImage(size: size, flipped: false) { rect in
        NSColor.white.setFill()
        rect.fill()
        (text as NSString).draw(at: NSPoint(x: 30, y: 50), withAttributes: [
            .font: NSFont.systemFont(ofSize: 56, weight: .regular),
            .foregroundColor: NSColor.black,
        ])
        return true
    }
    var rect = NSRect(origin: .zero, size: size)
    return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
}

func solidImage(width: Int, height: Int) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(NSColor.red.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

func writePNG(_ image: CGImage, named name: String, in directory: URL) -> URL {
    let url = directory.appendingPathComponent(name)
    let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
    try! png.write(to: url)
    return url
}

/// A pasteboard of its own, so tests never touch the user's clipboard.
func privatePasteboard() -> NSPasteboard {
    NSPasteboard(name: NSPasteboard.Name("dev.notchisland.tests." + UUID().uuidString))
}

func pasteboardString(_ pasteboard: NSPasteboard) -> String? {
    pasteboard.string(forType: .string)
}

/// Writes `text` with the given extra types (empty data), as a rich-text copy would.
func writeText(_ text: String, extraTypes: [String], to pasteboard: NSPasteboard) {
    pasteboard.clearContents()
    for type in extraTypes { pasteboard.setData(Data(), forType: NSPasteboard.PasteboardType(type)) }
    pasteboard.setString(text, forType: .string)
}

func pasteboardTypes(_ pasteboard: NSPasteboard) -> [String] {
    (pasteboard.types ?? []).map(\.rawValue)
}

func githubURL(_ run: Int) -> URL {
    URL(string: "https://github.com/o/r/actions/runs/\(run)")!
}

/// How many times `object` announces a change while `work` runs.
func countChanges<Object: ObservableObject>(of object: Object, during work: () -> Void) -> Int {
    var count = 0
    let observer = object.objectWillChange.sink { _ in count += 1 }
    work()
    observer.cancel()
    return count
}

/// A clock the test sets.
final class TestClock {
    var now = Date()
}

/// Opens a folder only once `answer()` is called, as macOS does while its permission prompt is
/// up. Gives up waiting after two seconds, so code that blocks the main thread fails the test
/// and doesn't hang it.
final class PromptedFolder {
    private let answered = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var opened = false

    var hasOpened: Bool { lock.withLock { opened } }

    func open(_ folder: URL) throws -> Int32 {
        _ = answered.wait(timeout: .now() + 2)
        lock.withLock { opened = true }
        return try FolderAccess.open(folder)
    }

    func answer() {
        answered.signal()
    }
}

/// Makes `folder` unreadable, or readable again so it can be deleted.
func setReadable(_ readable: Bool, _ folder: URL) {
    try! FileManager.default.setAttributes([.posixPermissions: readable ? 0o700 : 0], ofItemAtPath: folder.path)
}

/// Gives background work up to five seconds to make `condition` true.
@MainActor
func eventually(_ condition: () -> Bool) async throws -> Bool {
    for _ in 0..<100 where !condition() {
        try await Task.sleep(for: .milliseconds(50))
    }
    return condition()
}

/// Starts a process that runs until it is terminated.
func startSleeper() throws -> Process {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sleep")
    process.arguments = ["60"]
    try process.run()
    return process
}

/// Runs git in `directory`, without the user's own configuration.
func runGit(_ arguments: [String], in directory: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    process.arguments = ["-c", "user.name=Test", "-c", "user.email=test@example.com"] + arguments
    process.currentDirectoryURL = directory
    process.environment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1"]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
}

/// Commits `file.txt` holding `text`.
func commitFile(_ text: String, in repo: URL) throws {
    writeText(text, to: repo.appendingPathComponent("file.txt"))
    try runGit(["add", "."], in: repo)
    try runGit(["commit", "--quiet", "-m", text], in: repo)
}

/// Writes the status of one session, as Claude Code would.
func sessionWriter(in home: URL) -> (String) -> Void {
    makeFolder(named: ".claude", in: home)
    let claude = home.appendingPathComponent(".claude")
    makeFolder(named: "sessions", in: claude)
    let file = claude.appendingPathComponent("sessions").appendingPathComponent("1.json")
    return { writeText(#"{"pid":\#(ownProcessID()),"sessionId":"a","status":"\#($0)"}"#, to: file) }
}

func fileExists(_ url: URL) -> Bool {
    FileManager.default.fileExists(atPath: url.path)
}

/// Stores a pinned image the way an earlier run would have, and returns its file.
func pinImage(inClipboard directory: URL) -> URL {
    makeFolder(named: "images", in: directory)
    let file = writePNG(solidImage(width: 4, height: 4), named: "pinned.png", in: directory.appendingPathComponent("images"))
    let item = ClipboardItem(content: .image(fileName: file.lastPathComponent), date: Date(), pinned: true)
    try? JSONEncoder().encode([item]).write(to: directory.appendingPathComponent("pinned.json"))
    return file
}

/// Lets everything already waiting on the main queue run.
@MainActor
func mainQueueTurn() async {
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
}
