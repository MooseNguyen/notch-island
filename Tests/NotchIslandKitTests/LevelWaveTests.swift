import CoreGraphics
import Testing
@testable import NotchIslandKit

struct LevelWaveTests {
    @Test func twoBarsPerKeyStep() {
        let lit = (0..<LevelWave.count).filter { LevelWave.fill(bar: $0, level: 0.5) == 1 }
        #expect(lit == Array(0..<16))
        #expect(LevelWave.fill(bar: 16, level: 0.5) == 0)
    }

    @Test func aFineStepLightsPartOfABar() {
        #expect(LevelWave.fill(bar: 16, level: 0.515625) == 0.5)
    }

    @Test func emptyAndFull() {
        #expect((0..<LevelWave.count).allSatisfy { LevelWave.fill(bar: $0, level: 0) == 0 })
        #expect((0..<LevelWave.count).allSatisfy { LevelWave.fill(bar: $0, level: 1) == 1 })
    }

    @Test func crestsFitTheStrip() {
        for index in 0..<LevelWave.count {
            let rest = LevelWave.restHeight(bar: index, fill: 1)
            #expect(rest > LevelWave.restHeight(bar: index, fill: 0))
            #expect(rest * LevelWave.crest <= LevelWave.height)
        }
        #expect(LevelWave.height + NotchMetrics.hudBandGap <= NotchMetrics.hudBandHeight)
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
