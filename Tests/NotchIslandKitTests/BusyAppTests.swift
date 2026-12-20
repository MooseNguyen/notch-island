import Testing
@testable import NotchIslandKit

struct BusyAppNameTests {
    @Test func helpersBelongToTheirApp() {
        let helper = "/Applications/Microsoft Edge.app/Contents/Frameworks/Edge.framework/Helpers/Edge Helper.app/Contents/MacOS/Edge Helper"
        #expect(BusyApp(executable: helper) == BusyApp(name: "Microsoft Edge", bundle: "/Applications/Microsoft Edge.app"))
    }

    @Test func otherProgramsGoByTheirOwnName() {
        #expect(BusyApp(executable: "/opt/homebrew/bin/node") == BusyApp(name: "node", bundle: nil))
        #expect(BusyApp(executable: "/System/WebKit.framework/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent").name == "WebContent")
    }
}

struct BusyAppWatchTests {
    private let edge = BusyApp(name: "Edge", bundle: "/Applications/Edge.app")
    private let node = BusyApp(name: "node", bundle: nil)

    @Test func threeMinutesOnBatteryAndTenOnPower() {
        for (onBattery, minutes) in [(true, 3), (false, 10)] {
            var watch = BusyAppWatch()
            for minute in 1..<minutes {
                #expect(watch.look([edge: 1.5], seconds: 60, onBattery: onBattery, now: Double(minute) * 60) == nil)
            }
            #expect(watch.look([edge: 1.5], seconds: 60, onBattery: onBattery, now: Double(minutes) * 60) == BusyAppAlert(app: edge, percent: 150))
        }
    }

    /// A program stuck in a loop on one core is measured at 98 to 100 %.
    @Test func oneStuckCoreCounts() {
        var watch = BusyAppWatch()
        #expect(watch.look([node: 0.98], seconds: 180, onBattery: true, now: 180) == BusyAppAlert(app: node, percent: 98))
    }

    @Test func aCalmMinuteStartsOver() {
        var watch = BusyAppWatch()
        for (minute, share) in [2.0, 2.0, 0.5, 2.0, 2.0].enumerated() {
            #expect(watch.look([edge: share], seconds: 60, onBattery: true, now: Double(minute) * 60) == nil)
        }
    }

    @Test func atMostOnceAnHourPerAppBusiestFirst() {
        var watch = BusyAppWatch()
        var alerts: [String] = []
        for minute in 1...70 {
            if let alert = watch.look([edge: 1.2, node: 3], seconds: 60, onBattery: true, now: Double(minute) * 60) {
                alerts.append("\(minute) \(alert.app.name)")
            }
        }
        #expect(alerts == ["3 node", "4 Edge", "63 node", "64 Edge"])
    }
}

struct BusyAppServiceTests {
    private let settings = AppSettings(defaults: freshDefaults())
    private let activities = LiveActivityCenter()
    private let screen = ScreenActivity()

    /// Two processes of one app, each using 0.6 of a core.
    private func makeService(clock: TestUptime) -> BusyAppService {
        BusyAppService(
            settings: settings, activities: activities, screen: screen, onBattery: { true },
            readTimes: { [1: clock.seconds * 0.6, 2: clock.seconds * 0.6, 3: clock.seconds * 0.1] },
            executable: { $0 == 3 ? "/usr/bin/other" : "/Applications/Edge.app/Contents/\($0)" }, uptime: { clock.seconds }
        )
    }

    @Test func processesOfOneAppAddUp() {
        let clock = TestUptime()
        let service = makeService(clock: clock)
        service.start()
        for _ in 1...3 {
            #expect(activities.current == nil)
            clock.seconds += 60
            service.look()
        }
        #expect(activities.current == .busyApp(BusyAppAlert(app: BusyApp(name: "Edge", bundle: "/Applications/Edge.app"), percent: 120)))
    }

    @Test func lockingOrSwitchingOffStartsOver() {
        let clock = TestUptime()
        let service = makeService(clock: clock)
        service.start()
        clock.seconds += 60; service.look()
        clock.seconds += 60; service.look()
        screen.handle(.locked)
        clock.seconds += 600
        screen.handle(.unlocked)
        clock.seconds += 60; service.look()
        #expect(activities.current == nil)
    }

    @Test func readsTheTimeOfItsOwnProcess() {
        let first = ProcessTimes.read()[ownProcessID()] ?? -1
        var sum = 0.0
        for i in 0..<3_000_000 { sum += Double(i).squareRoot() }
        let second = ProcessTimes.read()[ownProcessID()] ?? -1
        #expect(sum > 0 && first > 0 && second > first && second < 3600)
        #expect(ProcessTimes.executable(of: ownProcessID()) != nil)
    }
}

private final class TestUptime {
    var seconds = 1000.0
}
