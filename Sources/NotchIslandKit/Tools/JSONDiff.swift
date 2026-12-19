import Foundation

/// Two JSON texts compared line by line after pretty-printing both with sorted keys, so key
/// order, spacing and number style (1.0 and 1) don't count as differences.
struct JSONDiff: Equatable {
    struct Line: Equatable {
        /// Position in the pretty-printed text, from 1.
        let number: Int
        let text: String
    }

    /// One row of the side-by-side view; a side is nil where the other has an extra line.
    struct Row: Equatable {
        let left: Line?
        let right: Line?
        let differs: Bool
    }

    let rows: [Row]
    /// Index of the first row of each run of differing rows.
    let differences: [Int]

    /// Comparing takes time in the square of the lines that differ: this many takes about 2 s.
    static let lineLimit = 10_000
    static let byteLimit = 5_000_000

    /// Blocking for large input: call it off the main thread.
    static func compare(_ left: String, _ right: String) -> Result<JSONDiff, JSONToolError> {
        guard left.utf8.count <= byteLimit, right.utf8.count <= byteLimit else {
            return .failure(JSONToolError(message: "Too large to compare: the limit is 5 MB a side."))
        }
        return lines(of: left, side: "A").flatMap { left in
            lines(of: right, side: "B").flatMap { right in compare(left, right) }
        }
    }

    private static func lines(of text: String, side: String) -> Result<[String], JSONToolError> {
        JSONTool.format(text, mode: .pretty)
            .map { $0.components(separatedBy: "\n") }
            .mapError { JSONToolError(message: side + ": " + $0.message) }
    }

    private static func compare(_ left: [String], _ right: [String]) -> Result<JSONDiff, JSONToolError> {
        // A comma only says that something follows, which would mark the line before an added one.
        let leftKeys = left.map(withoutComma), rightKeys = right.map(withoutComma)
        let shorter = min(left.count, right.count)
        var head = 0
        while head < shorter, leftKeys[head] == rightKeys[head] { head += 1 }
        var tail = 0
        while tail < shorter - head, leftKeys[left.count - 1 - tail] == rightKeys[right.count - 1 - tail] { tail += 1 }
        let leftEnd = left.count - tail, rightEnd = right.count - tail
        guard leftEnd - head <= lineLimit, rightEnd - head <= lineLimit else {
            return .failure(JSONToolError(message: "Too many different lines to compare."))
        }

        var removed = Set<Int>(), inserted = Set<Int>()
        for change in Array(rightKeys[head..<rightEnd]).difference(from: Array(leftKeys[head..<leftEnd])) {
            switch change {
            case .remove(let offset, _, _): removed.insert(head + offset)
            case .insert(let offset, _, _): inserted.insert(head + offset)
            }
        }

        var rows: [Row] = []
        var differences: [Int] = []
        var l = 0, r = 0
        while l < left.count || r < right.count {
            let leftStart = l, rightStart = r
            while removed.contains(l) { l += 1 }
            while inserted.contains(r) { r += 1 }
            let count = max(l - leftStart, r - rightStart)
            if count > 0 {
                differences.append(rows.count)
                for offset in 0..<count {
                    let a = leftStart + offset, b = rightStart + offset
                    rows.append(Row(
                        left: a < l ? Line(number: a + 1, text: left[a]) : nil,
                        right: b < r ? Line(number: b + 1, text: right[b]) : nil,
                        differs: true
                    ))
                }
            }
            // Lines in neither set are common, so both sides still have one here.
            if l < left.count, r < right.count {
                rows.append(Row(left: Line(number: l + 1, text: left[l]), right: Line(number: r + 1, text: right[r]), differs: false))
                l += 1
                r += 1
            }
        }
        return .success(JSONDiff(rows: rows, differences: differences))
    }

    private static func withoutComma(_ line: String) -> Substring {
        line.hasSuffix(",") ? line.dropLast() : Substring(line)
    }
}
