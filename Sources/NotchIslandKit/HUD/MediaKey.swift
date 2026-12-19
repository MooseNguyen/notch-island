import AppKit

/// The keys that make macOS show its volume or brightness overlay.
enum MediaKey: Equatable {
    case volumeUp, volumeDown, mute, brightnessUp, brightnessDown

    /// `NX_KEYTYPE_*` codes from IOKit's `ev_keymap.h`.
    init?(code: Int) {
        switch code {
        case 0: self = .volumeUp
        case 1: self = .volumeDown
        case 2: self = .brightnessUp
        case 3: self = .brightnessDown
        case 7: self = .mute
        default: return nil
        }
    }
}

/// One press (or auto-repeat) or release of a media key.
struct MediaKeyEvent: Equatable {
    let key: MediaKey
    let isDown: Bool
    let isRepeat: Bool
    let modifiers: NSEvent.ModifierFlags

    /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS`: the system-defined events that carry media keys.
    private static let mediaKeySubtype: Int16 = 8

    /// Unpacks a system-defined event: the key code is in the high half of `data1`, the state
    /// (0xA down, 0xB up) in the next byte, and the repeat flag in the lowest bit.
    init?(subtype: Int16, data1: Int, modifiers: NSEvent.ModifierFlags) {
        guard subtype == Self.mediaKeySubtype, let key = MediaKey(code: (data1 >> 16) & 0xFFFF) else { return nil }
        switch (data1 >> 8) & 0xFF {
        case 0xA: isDown = true
        case 0xB: isDown = false
        default: return nil
        }
        self.key = key
        self.modifiers = modifiers
        isRepeat = data1 & 1 != 0
    }

    /// ⇧⌥ moves the level a quarter step.
    var isFine: Bool { modifiers.contains([.shift, .option]) }

    /// Combinations with another meaning in macOS: ⌥ opens System Settings, ⌘ and ⌃ act on displays.
    var belongsToSystem: Bool {
        modifiers.contains(.command) || modifiers.contains(.control)
            || (modifiers.contains(.option) && !modifiers.contains(.shift))
    }
}

/// Decides which media key events macOS doesn't get to see.
struct MediaKeyFilter {
    private var swallowed: [MediaKey] = []

    /// - Parameter handle: applies a press; false when the level can't be changed here.
    /// - Returns: whether to swallow the event. A release follows its press, so macOS never
    ///   sees half of one.
    mutating func swallows(_ event: MediaKeyEvent, handle: (MediaKeyEvent) -> Bool) -> Bool {
        guard event.isDown else {
            guard let index = swallowed.firstIndex(of: event.key) else { return false }
            swallowed.remove(at: index)
            return true
        }
        guard !event.belongsToSystem, handle(event) else { return false }
        if !swallowed.contains(event.key) { swallowed.append(event.key) }
        return true
    }
}

/// The levels the keys stop at: 16 steps, or 64 with ⇧⌥, like macOS.
enum LevelStep {
    static let count = 16
    private static let finePerStep = 4
    /// Devices round the level a little; this far from a stop counts as being on it.
    private static let tolerance: Float = 0.05

    static func next(from level: Float, up: Bool, fine: Bool) -> Float {
        let stops = Float(fine ? count * finePerStep : count)
        let position = level * stops
        let target = up ? (position + tolerance).rounded(.down) + 1 : (position - tolerance).rounded(.up) - 1
        return min(max(target / stops, 0), 1)
    }
}
