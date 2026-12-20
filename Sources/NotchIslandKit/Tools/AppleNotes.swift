import AppKit
import os

/// Adds notes to Apple Notes, which can only be done with Apple Events: macOS asks about it once.
enum AppleNotes {
    static let bundleID = "com.apple.Notes"
    /// Made in the default account when it isn't there yet.
    static let folder = "NotchIsland"

    /// NSAppleScript and the permission check block; they run here, one at a time.
    private static let queue = DispatchQueue(label: "dev.notchisland.notes")
    private static let log = Logger(subsystem: "dev.notchisland.app", category: "notes")

    private static let script = """
    on addNote(noteBody, folderName)
        tell application id "\(bundleID)"
            with timeout of 30 seconds
                set noteAccount to default account
                if not (exists folder folderName of noteAccount) then
                    make new folder at noteAccount with properties {name:folderName}
                end if
                make new note at folder folderName of noteAccount with properties {body:noteBody}
            end timeout
        end tell
        return true
    end addNote
    """

    /// Makes a new note with `text`, its first line as the title. Opens Notes in the background
    /// if needed and calls back on the main thread.
    static func add(_ text: String, completion: @escaping (Result<Void, AutomationProblem>) -> Void) {
        launch { launched in
            queue.async {
                let result: Result<Void, AutomationProblem> = launched ? send(html(for: text)) : .failure(.notRunning)
                if case .failure(let problem) = result {
                    log.error("Adding a note failed: \(String(describing: problem), privacy: .public)")
                }
                DispatchQueue.main.async { completion(result) }
            }
        }
    }

    static func open() {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The HTML that Notes takes as a note's content: one block per line, with the typed text
    /// shown as it is, indentation included.
    static func html(for text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { line in
                let escaped = line
                    .replacingOccurrences(of: "&", with: "&amp;")
                    .replacingOccurrences(of: "<", with: "&lt;")
                    .replacingOccurrences(of: ">", with: "&gt;")
                return "<div>" + (escaped.isEmpty ? "<br>" : keepingSpaces(escaped)) + "</div>"
            }
            .joined()
    }

    /// HTML drops spaces at the start of a line and after another space.
    private static func keepingSpaces(_ line: String) -> String {
        var result = ""
        var afterSpace = true
        for character in line.replacingOccurrences(of: "\t", with: "    ") {
            result += character == " " && afterSpace ? "&nbsp;" : String(character)
            afterSpace = character == " "
        }
        return result
    }

    private static func send(_ html: String) -> Result<Void, AutomationProblem> {
        let permission = Automation.permission(for: bundleID, ask: true)
        guard permission == noErr else { return .failure(AutomationProblem(errorCode: Int(permission))) }
        do {
            try Automation.call("addNote", in: script, with: [html, folder])
            return .success(())
        } catch {
            return .failure(error as? AutomationProblem ?? .failed)
        }
    }

    /// The permission can only be asked for while Notes is running.
    private static func launch(then: @escaping (Bool) -> Void) {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else { return then(true) }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return then(false) }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { running, _ in then(running != nil) }
    }
}
