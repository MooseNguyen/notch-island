# NotchIsland v1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A menu-bar-less macOS app that turns the notch into a Dynamic-Island dock with a closed pill (wings, eyes, HUD) and an open tabbed dashboard (Island, Clipboard, Tray, Timer, Calendar, Tools).

**Architecture:** SwiftPM package. `NotchIslandKit` holds everything; `NotchIsland` executable calls `runNotchIslandApp()`. Pure decision types (layout, resolvers, classifiers, formatters) are separated from services that touch the system and are unit-tested; services pause while not visible.

**Tech Stack:** Swift 6.2 toolchain (language mode 5), macOS 14+, SwiftUI + AppKit, Combine, Observation, EventKit, CoreAudio, IOKit, Carbon hotkeys. No third-party packages.

**Spec:** `docs/specs/2026-12-13-notchisland-v1-design.md`

## Global Constraints
- macOS 14 minimum; `swift-tools-version: 5.10`; Swift language mode 5 (avoids strict-concurrency churn).
- No third-party dependencies.
- All UI strings in English.
- Bundle id `dev.notchisland.app`, `LSUIElement = true`, version 0.1.0.
- Panel never takes key focus while closed; ignores mouse events while closed except the notch hot zone.
- Hover open delay 0.12s, close delay 0.35s. Hotkey ⌃⌥N toggles.
- Fake notch width 190pt on displays without a hardware notch.
- Open sizes: width 640, body height 156 (normal) / 230 (tall: Calendar). Width capped at `screenWidth - 40`.
- Clipboard: 40 entries, poll 0.6s, sensitive entries expire after 60s unless pinned, text cap 200 KB, image cap 8 MB.
- Pomodoro default 25 min focus / 5 min break.
- Do not re-sign the binary with `codesign --sign -` after `swift build`; test from the bundled release app.

## Review Focus
1. Display without a notch (external monitor / clamshell): fake 190pt notch, panel still centred → `NotchMetricsTests.testFakeNotchWhenNoSafeArea`.
2. Screen change (plug/unplug monitor) while open: panel repositions, doesn't stay off-screen → `ScreenManager` rebuilds on `didChangeScreenParametersNotification`; covered by `NotchMetricsTests.testFrameCentredOnScreen` for the math.
3. Copying a password-manager / concealed item: never stored → `ClipboardClassifierTests.testConcealedTypeIgnored`.
4. Invalid JSON in formatter: shows error, doesn't crash → `JSONToolTests.testInvalidReportsError`.
5. Calendar permission denied: tab shows a "Grant access" message instead of empty list → `CalendarAgendaTests.testDeniedStateMessage`.

---

### Task 1: Package skeleton, layout math, bundling

**Files:**
- Create: `Package.swift`, `Sources/NotchIsland/main.swift`, `Sources/NotchIslandKit/App/RunApp.swift`, `Sources/NotchIslandKit/Core/NotchMetrics.swift`, `Resources/Info.plist`, `scripts/bundle.sh`, `.gitignore`
- Test: `Tests/NotchIslandKitTests/NotchMetricsTests.swift`

**Interfaces:**
- Produces: `public func runNotchIslandApp()`; `struct NotchMetrics { static func notchSize(screenFrame: CGRect, safeAreaTop: CGFloat, auxLeft: CGRect?, auxRight: CGRect?) -> CGSize; static func panelFrame(screenFrame: CGRect, contentSize: CGSize) -> CGRect; static func openSize(screenWidth: CGFloat, tall: Bool) -> CGSize; static let fakeNotchWidth: CGFloat = 190; static let openWidth: CGFloat = 640; static let bodyHeight: CGFloat = 156; static let tallBodyHeight: CGFloat = 230 }`

- [ ] Step 1: `git init`; write tests: `testFakeNotchWhenNoSafeArea` (safeAreaTop 0 → width 190, height 32), `testHardwareNotchFromAuxAreas` (width = gap between aux rects, height = safeAreaTop), `testFrameCentredOnScreen` (midX equal, maxY == screen maxY), `testOpenWidthCapped` (screenWidth 600 → 560).
- [ ] Step 2: `swift test` → fails (missing types).
- [ ] Step 3: Implement. `bundle.sh release` builds `-c release`, assembles `build/NotchIsland.app` with Info.plist (usage strings: Calendars, Reminders), copies binary.
- [ ] Step 4: `swift test` → pass; `./scripts/bundle.sh release` → `build/NotchIsland.app` exists.
- [ ] Step 5: Commit.

### Task 2: Panel, view model, open/close interaction

**Files:**
- Create: `Core/NotchPanel.swift`, `Core/NotchWindowController.swift`, `Core/ScreenManager.swift`, `Core/NotchViewModel.swift`, `Core/NotchInteraction.swift`, `Core/InputMonitor.swift`, `Core/HotKey.swift`, `UI/NotchRootView.swift`, `UI/NotchShape.swift`, `UI/OpenNotchContent.swift`, `UI/ClosedNotchContent.swift`, `Settings/DockTab.swift`, `Settings/AppSettings.swift`
- Test: `NotchInteractionTests.swift`, `DockTabTests.swift`

**Interfaces:**
- Produces: `@Observable final class NotchViewModel { var isOpen: Bool; var selectedTab: DockTab; var enabledTabs: [DockTab]; var notchSize: CGSize; func open(); func close(); func cycleTab(by: Int) }`
- `enum DockTab: String, CaseIterable, Codable { case island, clipboard, tray, timer, calendar, tools; var title: String; var symbol: String; var isTall: Bool }`
- `enum NotchInteraction { enum HoverAction: Equatable { case none, scheduleOpen(TimeInterval), scheduleClose(TimeInterval), cancel }; static func hoverAction(inside: Bool, isOpen: Bool) -> HoverAction }`
- `final class AppSettings: ObservableObject` (UserDefaults-backed: `enabledTabs`, `openOnHover`, `eyesEnabled`, `focusMinutes`, `breakMinutes`, `worldClocks: [String]`).

- [ ] Step 1: Tests: `hoverAction(inside: true, isOpen: false) == .scheduleOpen(0.12)`, `(false, true) == .scheduleClose(0.35)`, `(true, true) == .cancel`; `cycleTab(by: 1)` wraps from last enabled to first; only `.calendar.isTall`.
- [ ] Step 2: Run → fail.
- [ ] Step 3: Implement. Panel: `.borderless, .nonactivatingPanel`, level `.mainMenu + 3`, `.canJoinAllSpaces, .stationary, .fullScreenAuxiliary`, transparent, `ignoresMouseEvents = !isOpen` with a global mouse monitor testing the notch hot zone. Swipe via scroll-wheel phase accumulator (threshold 22). Click outside → close. Carbon `RegisterEventHotKey` for ⌃⌥N. `NotchShape` with animatable corner radii; spring animation.
- [ ] Step 4: `swift test` pass; bundle, launch, verify hover opens/closes, hotkey toggles, other app keeps focus.
- [ ] Step 5: Commit.

### Task 3: Live activities (wings)

**Files:**
- Create: `LiveActivity/LiveActivity.swift`, `LiveActivity/LiveActivityResolver.swift`, `LiveActivity/LiveActivityCenter.swift`, `Services/PowerService.swift`, `Services/ScreenshotWatcher.swift`, `Services/DownloadWatcher.swift`, `UI/Wings.swift`
- Test: `LiveActivityResolverTests.swift`

**Interfaces:**
- Produces: `enum LiveActivity: Equatable { case capture(CaptureKind), power(charging: Bool, percent: Int), meeting(title: String, startsIn: TimeInterval), pomodoro(phase: String, remaining: TimeInterval), download(name: String, progress: Double) }`; `enum CaptureKind { case text, image, screenshot; var displaySeconds: TimeInterval }` (2.4 copy, 3.2 screenshot); `enum LiveActivityResolver { static func resolve(_ candidates: [LiveActivity]) -> LiveActivity? }`; `final class LiveActivityCenter: ObservableObject { @Published var current: LiveActivity?; func post(_:) }`.
- Consumes: clipboard copy events from Task 5 later (center exposes `post`).

- [ ] Step 1: Tests: capture beats power beats meeting beats pomodoro beats download; empty → nil; `wide` only for capture.
- [ ] Step 2–4: Implement (power via `IOPSNotificationCreateRunLoopSource`, clear after 3.5s; screenshots via `NSMetadataQuery kMDItemIsScreenCapture == 1`, only files <20s old; downloads: poll `~/Downloads` for `.crdownload`/`.download` every 1s only while one exists). Verify tests + visual.
- [ ] Step 5: Commit.

### Task 4: HUD and eyes

**Files:**
- Create: `HUD/HUDService.swift`, `HUD/SystemAudio.swift`, `HUD/DisplayBrightness.swift`, `HUD/ChangeFilter.swift`, `UI/HUDStrip.swift`, `Eyes/IslandEyes.swift`, `Eyes/EyeMath.swift`
- Test: `ChangeFilterTests.swift`, `EyeMathTests.swift`

**Interfaces:**
- Produces: `enum HUDKind { case volume(Float, muted: Bool), brightness(Float) }`; `final class HUDService: ObservableObject { @Published var visible: HUDKind? }` (shows 1.6s); `struct ChangeFilter { mutating func feed(_ v: Float, at: Date) -> Bool }` (ignores |Δ| < 0.002); `enum EyeMath { static func pupilOffset(eye: CGPoint, pointer: CGPoint, maxRadius: CGFloat) -> CGVector }`.

- [ ] Step 1: Tests: filter ignores 0.001 change, accepts 0.05; pupil offset clamped to maxRadius and points toward pointer.
- [ ] Step 2–4: Volume via CoreAudio property listener on default output (re-attach on default-device change). Brightness via `dlopen` of DisplayServices `DisplayServicesGetBrightness`, polled every 0.06s only for 0.6s after a brightness key event; silently disabled if symbol missing. Eyes in closed notch at 10 fps idle, 60 fps while pointer moves; blink every ~4s. Verify.
- [ ] Step 5: Commit.

### Task 5: Clipboard tab

**Files:**
- Create: `Clipboard/ClipboardItem.swift`, `Clipboard/ClipboardClassifier.swift`, `Clipboard/TextTransforms.swift`, `Clipboard/ClipboardService.swift`, `Clipboard/ClipboardTabView.swift`
- Test: `ClipboardClassifierTests.swift`, `TextTransformsTests.swift`

**Interfaces:**
- Produces: `enum ClipboardClassifier { static func shouldIgnore(types: [String]) -> Bool; static func isSensitive(_ text: String) -> Bool }`; `enum TextTransform: CaseIterable { case prettyJSON, minifyJSON, urlEncode, urlDecode, base64Encode, base64Decode; func apply(_: String) -> String? }`; `ClipboardService` (poll `changeCount` 0.6s, max 40, pin, persists pinned to `~/Library/Application Support/NotchIsland/clipboard/pinned.json`, posts `.capture(.text/.image)` to `LiveActivityCenter`).
- [ ] Step 1: Tests: `org.nspasteboard.ConcealedType` and `TransientType` ignored (`testConcealedTypeIgnored`); sensitive: JWT `eyJ…`, `ghp_…`, `AKIA…`, `sk-…`, Luhn-valid 16-digit card; non-sensitive: plain sentence; transforms round-trip.
- [ ] Step 2–4: Implement + list view with pin, copy-back, transforms menu. Verify.
- [ ] Step 5: Commit.

### Task 6: Tray and Timer tabs

**Files:**
- Create: `Tray/TrayStore.swift`, `Tray/TrayTabView.swift`, `Timer/Pomodoro.swift`, `Timer/TimerTabView.swift`
- Test: `PomodoroTests.swift`, `TrayStoreTests.swift`

**Interfaces:**
- Produces: `struct Pomodoro { enum Phase { case idle, focus, rest }; var phase: Phase; mutating func start(now: Date); mutating func tick(now: Date) -> Bool /* true on phase change */; func remaining(now: Date) -> TimeInterval }` with focus/break minutes injected; `final class TrayStore: ObservableObject { func add(_ urls: [URL]); func remove(_:) }` (security-scoped bookmarks, persisted, dedup by path).
- [ ] Step 1: Tests: focus 25 min → after 25 min tick returns true and phase is rest; rest 5 → idle; adding same URL twice keeps one.
- [ ] Step 2–4: Implement; open notch is a drop target that adds to Tray; tray tiles draggable out (`NSItemProvider`); Pomodoro posts `.pomodoro` live activity. Verify.
- [ ] Step 5: Commit.

### Task 7: Calendar tab and Island widgets

**Files:**
- Create: `Calendar/CalendarService.swift`, `Calendar/CalendarAgenda.swift`, `Calendar/CalendarTabView.swift`, `Island/IslandWidgetKind.swift`, `Island/IslandTabView.swift`, `Island/Cards/*.swift`, `Services/SystemStats.swift`, `Services/BatteryService.swift`, `Services/AudioOutputService.swift`
- Test: `CalendarAgendaTests.swift`, `IslandWidgetKindTests.swift`

**Interfaces:**
- Produces: `enum CalendarAuth { case notDetermined, denied, granted }`; `struct CalendarAgenda { static func message(for: CalendarAuth) -> String?; static func nextMeeting(events: [EventSnapshot], now: Date) -> EventSnapshot? }`; `enum IslandWidgetKind: String, CaseIterable, Codable { case battery, system, worldClock, nextMeeting, audioOutput; var cardWidth: CGFloat }` (200, 140, 180, 160, 180).
- [ ] Step 1: Tests: denied → "Grant calendar access in System Settings › Privacy" (`testDeniedStateMessage`); nextMeeting skips ended and all-day events; widths as above.
- [ ] Step 2–4: EventKit fetch today + reminders due today, reload on `EKEventStoreChanged`; meeting within 10 min posts `.meeting`. System CPU/mem via `host_statistics`, refreshed 2s only while Island tab visible. Audio output list + switch via CoreAudio. Verify.
- [ ] Step 5: Commit.

### Task 8: Tools tab, settings, status item

**Files:**
- Create: `Tools/JSONTool.swift`, `Tools/QuickNoteStore.swift`, `Tools/KeepAwake.swift`, `Tools/ToolsTabView.swift`, `Settings/SettingsView.swift`, `Settings/StatusItemController.swift`
- Test: `JSONToolTests.swift`, `QuickNoteStoreTests.swift`

**Interfaces:**
- Produces: `enum JSONTool { enum Mode { case pretty, minify }; static func format(_ s: String, mode: Mode) -> Result<String, JSONToolError> }`; `struct QuickNoteStore { static func entry(for text: String, at: Date) -> String }` → `"- [yyyy-MM-dd HH:mm] text\n"`.
- [ ] Step 1: Tests: pretty sorts nothing, preserves keys; `testInvalidReportsError` returns `.failure`; note entry format exact.
- [ ] Step 2–4: Colour picker `NSColorSampler` copies hex; keep-awake via `IOPMAssertionCreateWithName`; notes appended to `~/Library/Application Support/NotchIsland/QuickNotes.md` with ⌘↩. Status item menu: Settings…, Quit. Settings window: toggles for tabs, open on hover, eyes, focus/break minutes, world clocks. Verify all tests, bundle, launch.
- [ ] Step 5: Commit.
