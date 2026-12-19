import Testing
@testable import NotchIslandKit

struct JSONDiffTests {
    func diff(_ a: String, _ b: String) throws -> JSONDiff {
        try JSONDiff.compare(a, b).get()
    }

    func message(_ a: String, _ b: String) -> String? {
        guard case .failure(let error) = JSONDiff.compare(a, b) else { return nil }
        return error.message
    }

    @Test func keyOrderAndSpacingAreNotDifferences() throws {
        let diff = try diff(#"{"a":1,"b":[1,2]}"#, "{ \"b\": [1, 2],\n \"a\": 1.0 }")
        #expect(diff.differences.isEmpty)
        #expect(diff.rows.allSatisfy { !$0.differs && $0.left == $0.right })
    }

    @Test func aChangedValueSitsSideBySideWithItsLineNumbers() throws {
        let diff = try diff(#"{"a":1,"b":2,"c":3}"#, #"{"a":1,"b":5,"c":3}"#)
        #expect(diff.differences == [2])
        #expect(diff.rows[2] == JSONDiff.Row(
            left: JSONDiff.Line(number: 3, text: "  \"b\" : 2,"),
            right: JSONDiff.Line(number: 3, text: "  \"b\" : 5,"),
            differs: true
        ))
        #expect(diff.rows.count == 5)
    }

    /// The line before gains a comma, which isn't a difference in the JSON.
    @Test func anAddedLastKeyMarksOnlyItself() throws {
        let diff = try diff(#"{"a":1}"#, #"{"a":1,"b":2}"#)
        let marked = diff.rows.filter(\.differs)
        #expect(marked == [JSONDiff.Row(left: nil, right: JSONDiff.Line(number: 3, text: "  \"b\" : 2"), differs: true)])
        #expect(diff.rows.last?.left?.number == 3)
        #expect(diff.rows.last?.right?.number == 4)
    }

    @Test func eachRunOfChangesCountsOnce() throws {
        let diff = try diff(#"{"a":1,"b":2,"c":3,"d":4}"#, #"{"a":9,"c":3,"d":5,"e":6}"#)
        #expect(diff.differences.count == 2)
        for start in diff.differences { #expect(diff.rows[start].differs) }
    }

    @Test func everyLineOfBothSidesShowsOnceInOrder() throws {
        let diff = try diff(#"[1,2,3,4,5,6]"#, #"[0,2,4,4,6,7,8]"#)
        #expect(diff.rows.compactMap { $0.left?.number } == Array(1...8))
        #expect(diff.rows.compactMap { $0.right?.number } == Array(1...9))
    }

    @Test func saysWhichSideIsWrong() {
        #expect(message("{", "{}")?.hasPrefix("A: Invalid JSON") == true)
        #expect(message("{}", "{\"a\":}")?.hasPrefix("B: Invalid JSON") == true)
    }

    @Test func refusesWhatWouldTakeTooLong() {
        let left = "[" + (0...JSONDiff.lineLimit).map { "\"a\($0)\"" }.joined(separator: ",") + "]"
        let right = "[" + (0...JSONDiff.lineLimit).map { "\"b\($0)\"" }.joined(separator: ",") + "]"
        #expect(message(left, right) == "Too many different lines to compare.")
        #expect(message(left, left) == nil)
    }
}
