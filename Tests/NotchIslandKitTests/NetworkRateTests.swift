import Testing
@testable import NotchIslandKit

struct NetworkRateTests {
    let before: [UInt16: NetworkCounters] = [
        4: NetworkCounters(received: 1_000_000, sent: 200_000),
        7: NetworkCounters(received: 50_000, sent: 10_000),
    ]

    @Test func addsUpEveryInterfacePerSecond() {
        let after: [UInt16: NetworkCounters] = [
            4: NetworkCounters(received: 3_000_000, sent: 260_000),
            7: NetworkCounters(received: 70_000, sent: 30_000),
        ]
        let rate = NetworkRate(from: before, to: after, seconds: 2)
        #expect(rate == NetworkRate(download: 1_010_000, upload: 40_000))
    }

    @Test func aResetCounterCountsAsNothing() {
        let after: [UInt16: NetworkCounters] = [
            4: NetworkCounters(received: 500, sent: 100),
            7: NetworkCounters(received: 60_000, sent: 10_000),
        ]
        #expect(NetworkRate(from: before, to: after, seconds: 1) == NetworkRate(download: 10_000, upload: 0))
    }

    @Test func aNewInterfaceStartsCountingNextTime() {
        var after = before
        after[9] = NetworkCounters(received: 9_000_000, sent: 9_000_000)
        #expect(NetworkRate(from: before, to: after, seconds: 2) == NetworkRate(download: 0, upload: 0))
    }

    @Test func noTimeMeansNoRate() {
        #expect(NetworkRate(from: before, to: before, seconds: 0) == NetworkRate(download: 0, upload: 0))
    }

    @Test func labelsReadLikeActivityMonitor() {
        #expect(NetworkRate.label(0) == "0 KB/s")
        #expect(NetworkRate.label(999) == "1 KB/s")
        #expect(NetworkRate.label(40_400) == "40 KB/s")
        #expect(NetworkRate.label(999_400) == "999 KB/s")
        #expect(NetworkRate.label(1_234_000) == "1.2 MB/s")
        #expect(NetworkRate.label(12_600_000) == "13 MB/s")
        #expect(NetworkRate.label(2_500_000_000) == "2.5 GB/s")
    }

    @Test func readsTheMacsCounters() {
        #expect(NetworkCounters.read() != nil)
    }
}
