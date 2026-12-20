import Foundation
import Observation

/// Calls back on the main queue when a value read from `@Observable` objects changes, for code
/// that isn't a view. The callback comes after the change, so reading the object again gives the
/// new value. Changes made in one go count as one; use a callback where every event matters.
/// Stops when released. Create it and change what it reads on the main thread.
/// Unchecked because its state is only touched on the main queue.
final class ValueObserver<Value: Equatable>: @unchecked Sendable {
    private let read: () -> Value
    private let onChange: (Value) -> Void
    private var last: Value?

    init(_ read: @escaping () -> Value, onChange: @escaping (Value) -> Void) {
        self.read = read
        self.onChange = onChange
        last = track()
    }

    /// Reads the value and waits for the next change; tracking ends with the first one.
    private func track() -> Value {
        withObservationTracking(read) { [weak self] in
            // This runs just before the value changes.
            DispatchQueue.main.async { self?.changed() }
        }
    }

    private func changed() {
        let value = track()
        guard value != last else { return }
        last = value
        onChange(value)
    }
}
