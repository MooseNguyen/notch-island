import AppKit
import Carbon

/// Why another app couldn't be controlled with Apple Events.
enum AutomationProblem: Error, Equatable {
    /// The user said no in System Settings → Privacy & Security → Automation.
    case denied
    case notRunning
    /// No answer in time. What was asked for may still have happened.
    case timedOut
    case failed

    init(errorCode: Int) {
        switch errorCode {
        case -1743: self = .denied
        case -600: self = .notRunning
        case -1712: self = .timedOut
        default: self = .failed
        }
    }
}

/// Controlling other apps with AppleScript. The calls block, so make them off the main thread.
enum Automation {
    /// noErr when allowed. With `ask`, macOS shows its prompt the first time. The app must be running.
    static func permission(for bundleID: String, ask: Bool) -> OSStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let address = target.aeDesc else { return OSStatus(procNotFound) }
        return AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, ask)
    }

    /// Calls `handler` of the AppleScript `source`. The arguments are handed over as values and
    /// never become part of the script, so text that looks like AppleScript can't run.
    @discardableResult
    static func call(_ handler: String, in source: String, with arguments: [String]) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kASAppleScriptSuite), eventID: AEEventID(kASSubroutineEvent),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        // AppleScript keeps handler names in lowercase.
        event.setDescriptor(NSAppleEventDescriptor(string: handler.lowercased()), forKeyword: AEKeyword(keyASSubroutineName))
        let list = NSAppleEventDescriptor.list()
        for (index, argument) in arguments.enumerated() {
            list.insert(NSAppleEventDescriptor(string: argument), at: index + 1)
        }
        event.setDescriptor(list, forKeyword: AEKeyword(keyDirectObject))

        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { throw AutomationProblem.failed }
        let result = script.executeAppleEvent(event, error: &error)
        if let error {
            throw AutomationProblem(errorCode: error[NSAppleScript.errorNumber] as? Int ?? 0)
        }
        return result
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
        NSWorkspace.shared.open(url)
    }
}
