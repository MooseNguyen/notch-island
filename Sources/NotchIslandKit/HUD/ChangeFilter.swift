/// Decides whether a newly sampled level is a real user change.
/// It compares each sample with the previous one, so slow drifts never trigger.
struct ChangeFilter {
    let threshold: Float
    private var last: Float?

    init(threshold: Float) {
        self.threshold = threshold
    }

    mutating func feed(_ value: Float) -> Bool {
        defer { last = value }
        guard let last else { return false }
        return abs(value - last) >= threshold
    }
}
