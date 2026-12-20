import Foundation

/// Holds what was just removed for a few seconds. Only the latest removal is kept: a new one,
/// or the end of the time, makes the one before it final.
final class PendingUndo<Removed> {
    private let seconds: TimeInterval
    private let onFinal: (Removed) -> Void
    private var removed: Removed?
    private var end: DispatchWorkItem?

    /// - Parameter onFinal: called with what can no longer come back.
    init(seconds: TimeInterval = PendingUndoTime.seconds, onFinal: @escaping (Removed) -> Void) {
        self.seconds = seconds
        self.onFinal = onFinal
    }

    deinit {
        end?.cancel()
    }

    func hold(_ removed: Removed) {
        finish()
        self.removed = removed
        let end = DispatchWorkItem { [weak self] in self?.finish() }
        self.end = end
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: end)
    }

    /// Hands back what was removed; nil when the time is up.
    func take() -> Removed? {
        end?.cancel()
        end = nil
        defer { removed = nil }
        return removed
    }

    func finish() {
        if let final = take() { onFinal(final) }
    }
}

enum PendingUndoTime {
    /// Long enough to notice that "Clear History" took too much.
    static let seconds: TimeInterval = 8
}
