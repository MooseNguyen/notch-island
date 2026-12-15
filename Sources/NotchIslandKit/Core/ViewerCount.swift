/// How many notches show a view that drives a shared service (camera, polling). With a notch
/// on each display the same tab can be open twice, and closing one must not stop the other.
struct ViewerCount {
    enum Change: Equatable { case started, stopped, unchanged }

    private var count = 0

    var isActive: Bool { count > 0 }

    mutating func set(_ visible: Bool) -> Change {
        if visible {
            count += 1
            return count == 1 ? .started : .unchanged
        }
        guard count > 0 else { return .unchanged }
        count -= 1
        return count == 0 ? .stopped : .unchanged
    }
}
