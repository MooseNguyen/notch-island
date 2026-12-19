import CoreGraphics
import Testing
@testable import NotchIslandKit

struct LevelWaveTests {
    @Test func oneBarPerKeyStep() {
        let lit = (0..<LevelWave.count).filter { LevelWave.fill(bar: $0, level: 0.5) == 1 }
        #expect(lit == Array(0..<8))
        #expect(LevelWave.fill(bar: 8, level: 0.5) == 0)
    }

    @Test func aFineStepLightsPartOfABar() {
        #expect(LevelWave.fill(bar: 8, level: 0.53125) == 0.5)
    }

    @Test func emptyAndFull() {
        #expect((0..<LevelWave.count).allSatisfy { LevelWave.fill(bar: $0, level: 0) == 0 })
        #expect((0..<LevelWave.count).allSatisfy { LevelWave.fill(bar: $0, level: 1) == 1 })
    }

    @Test func crestsFitTheStrip() {
        for index in 0..<LevelWave.count {
            let rest = LevelWave.restHeight(bar: index, level: 1)
            #expect(rest * LevelWave.crest(restHeight: rest) <= LevelWave.height)
        }
        #expect(LevelWave.height <= NotchMetrics.eyeBandHeight)
    }

    @Test func theLastLitBarStandsOut() {
        #expect(LevelWave.head(level: 0) == nil)
        #expect(LevelWave.head(level: 0.5) == 7)
        #expect(LevelWave.head(level: 1) == 15)
        let heights = (0..<LevelWave.count).map { LevelWave.restHeight(bar: $0, level: 0.5) }
        #expect(heights.max() == heights[7])
    }

    @Test func barsFillTheWidthWithoutTouching() {
        for width: CGFloat in [140, 250] {
            let first = LevelWave.barFrame(0, width: width), second = LevelWave.barFrame(1, width: width)
            let last = LevelWave.barFrame(LevelWave.count - 1, width: width)
            #expect(first.center - first.width / 2 == 0)
            #expect(abs(last.center + last.width / 2 - width) < 0.001)
            #expect(second.center - first.center > first.width + 1)
        }
    }

    @Test func mutedVolumeShowsNoLevel() {
        #expect(HUDKind.volume(0.6, muted: true).level == 0)
        #expect(HUDKind.volume(0.6, muted: false).level == 0.6)
    }
}
