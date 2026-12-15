import Foundation
import os

/// Now playing for every app (YouTube in a browser, Podcasts, Spotify…), through the vendored
/// mediaremote-adapter. `/usr/bin/perl` is allowed to read MediaRemote, so the adapter runs
/// inside a Perl child process that prints one JSON line per change. See
/// Vendor/mediaremote-adapter/VENDOR.md. It relies on private APIs: when it stops working,
/// `onUnavailable` fires and the caller falls back to Spotify and Music.
///
/// The stream runs under `adapter-guard.pl`, which stops it as soon as this app's end of its
/// stdin pipe closes, so a crashed or killed app never leaves the adapter running.
final class MediaRemoteSource {
    private let script: URL
    private let framework: URL
    private let guardScript: URL
    /// Held open for the stream's lifetime; when this process dies, the guard sees end-of-file.
    private var guardInput: Pipe?
    private let onUpdate: (MediaRemoteUpdate) -> Void
    private let onUnavailable: () -> Void

    private var process: Process?
    private var buffer = Data()
    private var stopping = false
    private var quickExits = 0
    /// Lines are parsed here, off the main thread (artwork arrives as base64).
    private let queue = DispatchQueue(label: "dev.notchisland.mediaremote")
    private let log = Logger(subsystem: "dev.notchisland.app", category: "mediaremote")

    /// Restarts after a crash; after this many exits within `quickExitWindow` it gives up.
    static let maxQuickExits = 3
    static let quickExitWindow: TimeInterval = 10
    static let perl = "/usr/bin/perl"

    /// nil when the adapter isn't in the app bundle (e.g. `swift run`).
    init?(bundle: Bundle = .main, onUpdate: @escaping (MediaRemoteUpdate) -> Void, onUnavailable: @escaping () -> Void) {
        guard let folder = bundle.resourceURL?.appendingPathComponent("MediaRemoteAdapter"),
              FileManager.default.fileExists(atPath: folder.appendingPathComponent("MediaRemoteAdapter.framework/MediaRemoteAdapter").path)
        else { return nil }
        script = folder.appendingPathComponent("mediaremote-adapter.pl")
        framework = folder.appendingPathComponent("MediaRemoteAdapter.framework")
        guardScript = folder.appendingPathComponent("adapter-guard.pl")
        self.onUpdate = onUpdate
        self.onUnavailable = onUnavailable
    }

    /// `perl <guard> <command…>`: the guard runs the command and stops it with the app.
    static func guardedArguments(guard: String, command: [String]) -> [String] {
        [`guard`] + command
    }

    static func arguments(sending command: MediaCommand) -> [String] {
        ["send", String(command.rawValue)]
    }

    static func arguments(seekingTo seconds: TimeInterval) -> [String] {
        ["seek", String(Int64((max(0, seconds) * 1_000_000).rounded()))]
    }

    func start() {
        stopping = false
        launch()
    }

    func stop() {
        stopping = true
        process?.terminate()
        process = nil
    }

    deinit {
        stopping = true
        process?.terminate()
    }

    func send(_ command: MediaCommand) {
        runOnce(Self.arguments(sending: command))
    }

    func seek(to seconds: TimeInterval) {
        runOnce(Self.arguments(seekingTo: seconds))
    }

    // MARK: - Stream

    private func launch() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.perl)
        process.arguments = Self.guardedArguments(
            guard: guardScript.path,
            command: [Self.perl, script.path, framework.path, "stream", "--no-diff", "--debounce=150"]
        )
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let started = Date()
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            self?.queue.async { self?.consume(chunk) }
        }
        process.terminationHandler = { [weak self] _ in
            output.fileHandleForReading.readabilityHandler = nil
            DispatchQueue.main.async { self?.exited(after: Date().timeIntervalSince(started)) }
        }
        do {
            try process.run()
            self.process = process
            guardInput = input
        } catch {
            log.error("Could not start the media adapter")
            onUnavailable()
        }
    }

    private func exited(after seconds: TimeInterval) {
        process = nil
        guardInput = nil
        guard !stopping else { return }
        quickExits = seconds < Self.quickExitWindow ? quickExits + 1 : 0
        guard quickExits < Self.maxQuickExits else {
            log.error("The media adapter keeps exiting; using Spotify and Music only")
            onUnavailable()
            return
        }
        launch()
    }

    /// Runs on `queue`.
    private func consume(_ chunk: Data) {
        buffer.append(chunk)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            guard let update = MediaRemoteParser.update(line: Data(line)) else { continue }
            DispatchQueue.main.async { [weak self] in self?.onUpdate(update) }
        }
    }

    private func runOnce(_ arguments: [String]) {
        let command = Command(executable: Self.perl, arguments: [script.path, framework.path] + arguments, timeout: 5, capturesOutput: false)
        DispatchQueue.global(qos: .userInitiated).async { _ = CommandRunner.run(command) }
    }
}
