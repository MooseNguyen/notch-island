import CoreGraphics
import Testing
@testable import NotchIslandKit

struct OpenLayoutTests {
    @Test func islandContentSize() {
        #expect(NotchMetrics.contentSize(for: .island, jsonExpanded: false, screenWidth: 1512) == CGSize(width: 1000, height: 310))
    }

    @Test func contentNarrowerThanScreen() {
        #expect(NotchMetrics.contentSize(for: .island, jsonExpanded: false, screenWidth: 900).width == 860)
    }

    @Test func jsonEditorIsLarger() {
        let compact = NotchMetrics.contentSize(for: .tools, jsonExpanded: false, screenWidth: 1512)
        let expanded = NotchMetrics.contentSize(for: .tools, jsonExpanded: true, screenWidth: 1512)
        #expect(expanded.width > compact.width && expanded.height > compact.height)
    }

    @Test func jsonFlagOnlyAffectsTools() {
        #expect(NotchMetrics.contentSize(for: .timer, jsonExpanded: true, screenWidth: 1512)
            == NotchMetrics.contentSize(for: .timer, jsonExpanded: false, screenWidth: 1512))
    }

    @Test func panelFitsEveryTab() {
        for tab in DockTab.allCases {
            for expanded in [false, true] {
                let size = NotchMetrics.contentSize(for: tab, jsonExpanded: expanded, screenWidth: 5000)
                #expect(size.width <= NotchMetrics.maxContentSize.width)
                #expect(size.height <= NotchMetrics.maxContentSize.height)
            }
        }
    }

    @Test func openHeightStacksHeaderEyesTabsAndContent() {
        let expected: CGFloat = 32 + 18 + 8 + 30 + 12 + 300
        #expect(NotchMetrics.openHeight(notchHeight: 32, contentHeight: 300, hudVisible: false) == expected)
        #expect(NotchMetrics.openHeight(notchHeight: 32, contentHeight: 300, hudVisible: true) == expected + 30)
    }

    @Test func closedHeightGrowsForEyesAndLevelStrip() {
        #expect(NotchMetrics.closedHeight(notchHeight: 32, eyesEnabled: true, hudVisible: false) == 50)
        #expect(NotchMetrics.closedHeight(notchHeight: 32, eyesEnabled: false, hudVisible: false) == 32)
        #expect(NotchMetrics.closedHeight(notchHeight: 32, eyesEnabled: true, hudVisible: true) == 80)
        #expect(NotchMetrics.closedHeight(notchHeight: 32, eyesEnabled: false, hudVisible: true) == 62)
    }

    @Test func idleWingsAreHiddenNowThatEyesSitBelow() {
        #expect(ClosedLayout.wingWidth(activity: nil) == 0)
    }
}

struct LockTests {
    @Test func lockedNotchNeverHoverCloses() {
        #expect(NotchInteraction.allowsHoverClose(enteredSinceOpen: true, isEditingText: false, mouseButtonDown: false, isLocked: true) == false)
    }
}

struct IslandRowsTests {
    @Test func twoEqualRowsOfFour() {
        #expect(IslandWidgetKind.rows == [
            [.battery, .worldClock, .nextMeeting, .mirror, .today],
            [.dev, .system, .nowPlaying],
        ])
    }

    @Test func rowsFillTheWidth() {
        let available = NotchMetrics.contentSize(for: .island, jsonExpanded: false, screenWidth: 1512).width - 2 * NotchMetrics.contentPadding
        for row in IslandWidgetKind.rows {
            let width = row.map(\.cardWidth).reduce(0, +) + IslandWidgetKind.spacing * CGFloat(row.count - 1)
            #expect(width == available)
        }
    }

    @Test func devCardIsTwoCardsWide() {
        #expect(IslandWidgetKind.dev.cardWidth == 2 * IslandWidgetKind.system.cardWidth + IslandWidgetKind.spacing)
        #expect(IslandWidgetKind.system.cardWidth == IslandWidgetKind.nowPlaying.cardWidth)
    }

    @Test func devCardShowsFourPorts() {
        #expect(IslandWidgetKind.devCardPortLimit == 4)
    }

    @Test func everyCardAppearsOnce() {
        let flat = IslandWidgetKind.rows.flatMap { $0 }
        #expect(flat.count == IslandWidgetKind.allCases.count)
        #expect(Set(flat) == Set(IslandWidgetKind.allCases))
    }

    @Test func rowsFitTheIslandContent() {
        let available = NotchMetrics.contentSize(for: .island, jsonExpanded: false, screenWidth: 1512).width - 2 * NotchMetrics.contentPadding
        for row in IslandWidgetKind.rows {
            let width = row.map(\.cardWidth).reduce(0, +) + IslandWidgetKind.spacing * CGFloat(row.count - 1)
            #expect(width <= available)
        }
    }
}

struct ClipboardSearchTests {
    let items = [
        ClipboardItem(content: .text("npm run dev"), date: date(0)),
        ClipboardItem(content: .text("Hello World"), date: date(0)),
        ClipboardItem(content: .text("hello-token"), date: date(0), sensitive: true),
        ClipboardItem(content: .image(fileName: "a.png"), date: date(0)),
    ]

    @Test func emptyQueryKeepsEverything() {
        #expect(ClipboardHistory.filter(items, query: "  ") == items)
    }

    @Test func matchesTextIgnoringCase() {
        #expect(ClipboardHistory.filter(items, query: "HELLO").map(\.preview) == ["Hello World"])
    }

    @Test func searchNeverRevealsSensitiveItems() {
        #expect(ClipboardHistory.filter(items, query: "token").isEmpty)
    }

    @Test func clearKeepsPinnedItems() {
        var history = ClipboardHistory(items: [
            ClipboardItem(content: .text("a"), date: date(0), pinned: true),
            ClipboardItem(content: .text("b"), date: date(0)),
        ])
        let removed = history.clearUnpinned()
        #expect(removed.map(\.preview) == ["b"])
        #expect(history.items.map(\.preview) == ["a"])
    }
}

struct BatteryHealthTests {
    @Test func healthIsMaxOverDesign() {
        #expect(BatteryHealth.percent(maxCapacity: 4500, designCapacity: 5000) == 90)
    }

    @Test func unknownDesignCapacity() {
        #expect(BatteryHealth.percent(maxCapacity: 4500, designCapacity: 0) == nil)
    }

    @Test func newBatteryCapsAtHundred() {
        #expect(BatteryHealth.percent(maxCapacity: 5200, designCapacity: 5000) == 100)
    }
}

struct ThermalLevelTests {
    @Test func labels() {
        #expect(allThermalStates.map { ThermalLevel($0).label } == ["Normal", "Fair", "Serious", "Critical"])
    }
}

struct WorldClockSplitTests {
    // 20:55 in Ho Chi Minh City is 00:55 the next day in Sydney (daylight time).
    let now = utc(2026, 12, 13, 13, 55)

    @Test func dayLabelAcrossMidnight() {
        #expect(WorldClock.dayLabel(in: zone("Australia/Sydney"), relativeTo: zone("Asia/Ho_Chi_Minh"), at: now) == "Tomorrow")
        #expect(WorldClock.dayLabel(in: zone("America/New_York"), relativeTo: zone("Asia/Ho_Chi_Minh"), at: now) == "Today")
        #expect(WorldClock.dayLabel(in: zone("America/Los_Angeles"), relativeTo: zone("Asia/Tokyo"), at: utc(2026, 12, 13, 16, 0)) == "Yesterday")
    }

    @Test func offsetLabels() {
        #expect(WorldClock.offsetLabel(zone("Australia/Sydney"), relativeTo: zone("Asia/Ho_Chi_Minh"), at: now) == "+4h")
        #expect(WorldClock.offsetLabel(zone("Asia/Kolkata"), relativeTo: zone("Asia/Ho_Chi_Minh"), at: now) == "-1h30m")
        #expect(WorldClock.offsetLabel(zone("Asia/Bangkok"), relativeTo: zone("Asia/Ho_Chi_Minh"), at: now) == "Same time")
    }
}

struct PomodoroModeTests {
    @Test func startBreakDirectly() {
        var pomodoro = Pomodoro(focusMinutes: 25, breakMinutes: 5)
        pomodoro.startBreak(now: date(0))
        #expect(pomodoro.phase == .rest)
        #expect(pomodoro.remaining(now: date(0)) == 300)
    }

    @Test func progressThroughPhase() {
        var pomodoro = Pomodoro(focusMinutes: 10, breakMinutes: 5)
        pomodoro.start(now: date(0))
        #expect(pomodoro.progress(now: date(300)) == 0.5)
        #expect(Pomodoro(focusMinutes: 10, breakMinutes: 5).progress(now: date(0)) == 0)
    }

    @Test func resetClearsTimerAndSessions() {
        var pomodoro = Pomodoro(focusMinutes: 1, breakMinutes: 1)
        pomodoro.start(now: date(0))
        _ = pomodoro.tick(now: date(60))
        pomodoro.reset()
        #expect(pomodoro.phase == .idle)
        #expect(pomodoro.completedFocusSessions == 0)
    }

    @Test func sessionDotsCycleThroughFour() {
        #expect([0, 1, 3, 4, 5, 8].map(Pomodoro.filledDots) == [0, 1, 3, 4, 1, 4])
    }
}

struct MeetingCountdownTests {
    let start = date(100_000)

    @Test func hoursAndMinutes() {
        #expect(CalendarAgenda.countdown(to: start, now: start.addingTimeInterval(-(12 * 3600 + 35 * 60))) == "in 12h 35m")
    }

    @Test func minutesOnly() {
        #expect(CalendarAgenda.countdown(to: start, now: start.addingTimeInterval(-300)) == "in 5m")
        #expect(CalendarAgenda.countdown(to: start, now: start.addingTimeInterval(-20)) == "in 1m")
    }

    @Test func startedMeetingIsNow() {
        #expect(CalendarAgenda.countdown(to: start, now: start.addingTimeInterval(60)) == "Now")
    }
}

struct TodaySummaryTests {
    @Test func countsOnlyTodaysCopies() {
        let now = utc(2026, 12, 13, 12, 0)
        let items = [
            ClipboardItem(content: .text("a"), date: utc(2026, 12, 13, 1, 0)),
            ClipboardItem(content: .text("b"), date: utc(2026, 12, 12, 23, 0)),
        ]
        #expect(TodaySummary.copies(in: items, now: now, calendar: calendar(in: "UTC")) == 1)
    }
}
