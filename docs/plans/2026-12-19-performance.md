# Performance (PR 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Lower the app's idle CPU and stop needless work, without changing what it does.

**Architecture:** Two new small units: `FaceLife` (blinks, glances and rest of one face, observed by the eye layers instead of SwiftUI) and `ScreenActivity` (screens asleep or locked, shared by everything that polls). The rest are guards and timers inside existing services.

**Tech stack:** Swift 5.10 language mode, SwiftUI, AppKit, Core Animation, Observation, Swift Testing.

**Spec:** `docs/specs/2026-12-19-performance-and-modernization-design.md`, section "PR 1".

## Global constraints

- macOS 14 minimum. No new dependencies. No change to how the app looks.
- `ObservableObject` classes stay as they are; PR 2 migrates them. New classes use `@Observable` only where something observes them.
- Test files import `Testing` only. Foundation helpers go in `Tests/NotchIslandKitTests/TestSupport.swift`.
- Tests never touch the user's clipboard, preferences or support folder: use `privatePasteboard()`, `freshDefaults()`, `makeTemporaryDirectory()`.
- Code, comments and commits in English; comments in the style of the surrounding code.
- All tests: `./scripts/test.sh`. One suite: `./scripts/test.sh --filter <SuiteName>`. All tests pass at every commit.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review focus

1. The display wakes while the Mac is still locked: polling must not resume. (Task 3)
2. A secret's 60 s ran out while the Mac slept: it is gone on wake, before anything is read. (Task 4)
3. Something is copied while recording is paused and the Mac is locked: it isn't recorded after unlocking. (Task 4)
4. The next song has the same cover, or none: the cover stays, or goes away, and never shows the previous song's. (Task 7)
5. The low-battery level is raised above a headset's unchanged battery: it still warns. (Task 8)

---

### Task 1: Measuring script and baseline

**Files:** Create `scripts/measure.sh`.

- [ ] **Step 1:** Write `scripts/measure.sh <pid> [seconds]` (default 60). It prints one line: CPU seconds used and percent of a core (difference of `ps -o time=`), idle wakeups per second (difference of `idlew` between the first and last sample of `top -l 2 -s <seconds>`), and the physical footprint (`footprint -p`). Exit 64 with a usage line for a missing or non-numeric PID, 1 when the process is gone.
- [ ] **Step 2:** Run it without arguments, with `abc`, and with the PID of the running app for 5 s. Expected: usage and 64, usage and 64, one line of numbers.
- [ ] **Step 3:** Copy the release app built from `main` to the scratchpad as `baseline.app`. Quit the user's app with `NSRunningApplication.terminate()`, so it restores the microphone on quit. Remember its path.
- [ ] **Step 4:** Start `baseline.app` and wait 5 minutes. Conditions for every measurement: notch closed, Settings closed, pointer still, no music, no CI build, same number of displays. Record three runs of 60 s.
- [ ] **Step 5:** Open and close Settings, wait 30 s and record the footprint (used by Task 9).
- [ ] **Step 6:** Commit: `Add a script that measures idle cost`. The numbers go in the pull request.

### Task 2: The face stops redrawing for blinks and pointer moves

**Files:**
- Create: `Sources/NotchIslandKit/Eyes/FaceLife.swift`, `Tests/NotchIslandKitTests/FaceLifeTests.swift`
- Modify: `Eyes/FaceMood.swift`, `Eyes/IslandEyes.swift`, `Eyes/GazeHost.swift`, and the tests that call `FaceMood.resolve`

**Interfaces, produces:**

```swift
enum FaceRest: Equatable {
    case awake, resting, asleep
    static let restsAfter: TimeInterval = 3
    static let sleepsAfter: TimeInterval = 60
    init(idleFor seconds: TimeInterval)
}

@Observable final class FaceLife {
    private(set) var rest: FaceRest       // .awake at first
    private(set) var blinks: Int
    private(set) var glance: CGSize
    var ownLook: CGSize? { get }          // nil while awake, else `glance`
    @ObservationIgnored var mood: FaceMood
    init(clock: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime })
    func pointerMoved()                   // restarts the idle clock, wakes, glances ahead
    func updateRest()
    func run(following model: NotchViewModel) async  // the loop now in IslandEyes.life()
}

static func FaceMood.resolve(isOpen: Bool, activity: LiveActivity?, rest: FaceRest = .awake, reaction: FaceReaction? = nil) -> FaceMood
```

- [ ] **Step 1: Failing tests** in `FaceLifeTests`, with a clock the test moves:

```swift
@Test func restsThenSleeps()      // idleFor 2.9 .awake, 3 .resting, 59.9 .resting, 60 .asleep
@Test func aPointerMoveWakesIt()  // clock +60, updateRest() → .asleep; pointerMoved() → .awake, glance == .zero, ownLook == nil
@Test func countsFractionsOfASecond()  // 24 steps of 2.5 s, updateRest() after each → .asleep
@Test func movingWhileAwakeChangesNothing()  // observing rest, glance: pointerMoved() doesn't notify
```

  In the existing tests drop `idleSeconds:` arguments below 60 and turn 60 or more into `rest: .asleep`. Delete the `59` case, which `restsThenSleeps` covers.
- [ ] **Step 2:** `./scripts/test.sh --filter FaceLifeTests`. Expected: fails to compile, `FaceLife` not found.
- [ ] **Step 3:** Implement `FaceLife`. `run()` keeps today's rules: every 2.5–5 s; blink unless the mood is `.sleepy`, `.tired`, `.wink` or `.upset`; a second blink one time in four, 300 ms later; glance only while `.neutral` and not awake, with today's ranges.
- [ ] **Step 4:** `IslandEyes` owns one `@State private var life = FaceLife()`. Its body reads `life.rest` and nothing else of it. It sets `life.mood` with `.onChange(of: mood, initial: true)` and runs `.task { await life.run(following: model) }`. This also fixes the loop using the activity from when the face first appeared.
- [ ] **Step 5:** `GazeHost` takes `life: FaceLife` instead of `blinks`; `fixedLook` stays for the mood's and the reaction's look. `GazeView.follow()` tracks `model.gaze`, `life.ownLook` and `life.blinks`. Look order: `fixedLook ?? life.ownLook ?? gaze`; 0.18 s when following the pointer, 0.3 s otherwise. It blinks only when the count changed.
- [ ] **Step 6:** `FaceLife` hears the pointer without the body reading it: move the `pointerSecond` dependency out of `IslandEyes.body` into a `withObservationTracking` loop on the model, started by `run(following:)` and ended when its task is cancelled.
- [ ] **Step 7:** Run all tests. Expected: pass.
- [ ] **Step 8:** Build and look at the face, closed and open: follows the pointer, blinks, glances after 3 s, sleeps after about a minute, wakes on a move, looks toward a picked tab.
- [ ] **Step 9:** Commit: `Blink and glance without laying out the face`.

### Task 3: One place knows whether the screens are in use

**Files:**
- Create: `Sources/NotchIslandKit/Core/ScreenActivity.swift`, `Tests/NotchIslandKitTests/ScreenActivityTests.swift`
- Modify: `Dev/CIService.swift`, `App/AppEnvironment.swift`

**Interfaces, produces:**

```swift
final class ScreenActivity {
    enum Event { case slept, woke, locked, unlocked }
    private(set) var isActive: Bool       // awake and unlocked; true at first
    func start()                          // subscribes to the notifications CIService uses today
    func onChange(_ handler: @escaping (Bool) -> Void)
    func handle(_ event: Event)
}
```

- [ ] **Step 1: Failing tests:**

```swift
@Test func wakingWhileLockedStaysInactive()  // locked, slept, woke → false; unlocked → true
@Test func reportsOnlyChanges()              // slept, locked, woke, unlocked → handler got [false, true]
```
- [ ] **Step 2:** Run `--filter ScreenActivityTests`. Expected: fails to compile.
- [ ] **Step 3:** Implement. Session resign/become active count as `locked`/`unlocked`, as now. `start()` runs once, from `AppEnvironment.startServices()`, before the services that use it.
- [ ] **Step 4:** `CIService.init(settings:activities:screen:)` replaces its own flags and observers. `AppEnvironment` owns `let screen = ScreenActivity()`.
- [ ] **Step 5:** Run all tests, then commit: `Share whether the screens are asleep or locked`.

### Task 4: The clipboard rests while the Mac is locked

**Files:** Modify `Clipboard/ClipboardItem.swift`, `Clipboard/ClipboardService.swift`, `App/AppEnvironment.swift`. Create `Tests/NotchIslandKitTests/ClipboardPollingTests.swift`.

**Interfaces:** consumes `ScreenActivity`. Produces:

```swift
var ClipboardHistory.nextExpiry: Date?   // earliest date + sensitiveLifetime of unpinned secrets
ClipboardService.init(activities:settings:screen: ScreenActivity = ScreenActivity(), directory:pasteboard:)
var ClipboardService.isPolling: Bool     // internal, for tests
var ClipboardService.secretExpiry: Date? // when the one-shot timer is due; internal
func ClipboardService.expireSecrets(now: Date = Date())
```

- [ ] **Step 1: Failing tests:**

```swift
@Test func nextExpiryIsTheOldestLooseSecret()   // secrets at 10 and 5, pinned secret at 0, plain at 0 → 65; none → nil
@Test func aSecretExpiresExactlyOnTime()        // secret at 0: expire(now: 60) removes it
@Test func lockingStopsPollingButNotExpiry()    // start(), copyRecognized(ghp_ token), .locked → !isPolling, secretExpiry != nil
@Test func wakingRemovesSecretsThatExpired()    // expireSecrets(now: +61 s) while locked → items empty, secretExpiry == nil
@Test func aCopyMadeWhileLockedIsRecordedOnce() // write to the private pasteboard while locked, .unlocked → one item
@Test func aCopyMadeWhilePausedAndLockedIsNotRecorded()  // isRecording = false, same steps, then isRecording = true → no items
@Test func anUnpinnedCopyDoesNotRewriteThePins()
// pin A → pinned.json exists; delete the file; copy B → still absent; unpin A → written again
```
- [ ] **Step 2:** Run `--filter ClipboardPollingTests`. Expected: fails to compile.
- [ ] **Step 3:** Split `tick()` into expiry and reading the pasteboard. `expire` compares with `>=`, so a timer firing exactly on time removes the secret. `commit()` reschedules the one-shot timer, in `.common` mode.
- [ ] **Step 4:** On becoming inactive, invalidate the poll timer. On becoming active: expire, read the pasteboard, start the poll timer, in that order.
- [ ] **Step 5:** `savePinned()` returns early when the persistable entries equal those last written or loaded. A failed write leaves that record unchanged, so the next commit tries again.
- [ ] **Step 6:** Run all tests, then commit: `Rest the clipboard poll while the Mac is locked`.

### Task 5: The brightness poll rests too

**Files:** Modify `HUD/HUDService.swift`, `App/AppEnvironment.swift`. Create `Tests/NotchIslandKitTests/BrightnessPollTests.swift`.

**Interfaces:** consumes `ScreenActivity`. Produces `HUDService.init(settings:screen:readBrightness: @escaping () -> Float? = DisplayBrightness.builtInBrightness)`, `func setPolling(_ active: Bool)`, `func pollBrightness()` (internal).

- [ ] **Step 1: Failing test:**

```swift
@Test func aChangeWhileLockedShowsNothing()
// 0.2, setPolling(true), setPolling(false), 0.8, setPolling(true), pollBrightness() → visible == nil
// then 0.5, pollBrightness() → visible == .brightness(0.5)
```
- [ ] **Step 2:** Run `--filter BrightnessPollTests`. Expected: fails to compile.
- [ ] **Step 3:** Implement: `setPolling(true)` feeds the current level to the filter and ignores the answer, then starts the timer. `start()` uses it when brightness is available and follows `ScreenActivity`.
- [ ] **Step 4:** Run all tests, then commit: `Rest the brightness poll while the Mac is locked`.

### Task 6: Ask less often for a missing permission

**Files:** Modify `HUD/MediaKeyInterceptor.swift`, `Settings/SettingsView.swift`, `Tests/NotchIslandKitTests/MediaKeyTests.swift`.

**Interfaces, produces:** `enum PermissionPolling { static func interval(waitedFor seconds: TimeInterval) -> TimeInterval }` and `MediaKeyInterceptor.checkSoon()`.

- [ ] **Step 1: Failing test:** `interval(waitedFor:)` is 2 at 0 and 59, and 30 at 60 and 3600.
- [ ] **Step 2:** Run `--filter PermissionPollingTests`. Expected: fails to compile.
- [ ] **Step 3:** Replace the repeating timer with one-shot timers using that interval, tolerance a quarter of it. `checkSoon()` restarts the fast minute, and does nothing unless `state == .needsPermission`. Call it from `requestPermission()`, `openSystemSettings()` and `SettingsWindowController.show()`.
- [ ] **Step 4:** Run all tests, then commit: `Check for the Accessibility permission less often`.

### Task 7: Covers and tracks only when they change

**Files:** Modify `NowPlaying/NowPlaying.swift`, `NowPlaying/NowPlayingService.swift`, `Tests/NotchIslandKitTests/NowPlayingTests.swift`.

**Interfaces, produces:**

```swift
struct CoverFilter {
    enum Change: Equatable { case keep, clear, show(Data) }
    mutating func receive(key: String, data: Data?) -> Change
    mutating func reset()
}
```

- [ ] **Step 1: Failing tests:**

| Received, in order | Expected |
|---|---|
| song A with cover 1 | `.show(1)` |
| song A with cover 1 | `.keep` |
| song A without data | `.keep` |
| song B with cover 1 | `.keep` |
| song B with cover 2 | `.show(2)` |
| song C without data | `.clear` |
| song C with cover 2 | `.show(2)` |
| `reset()`, song C with cover 2 | `.show(2)` |

- [ ] **Step 2:** Run `--filter CoverFilterTests`. Expected: fails to compile.
- [ ] **Step 3:** Use it for media adapter updates; reset it on `.nothing` and when the adapter becomes unavailable. The Apple Events fallback keeps `artworkKey`. `publish` assigns `track` only when it differs.
- [ ] **Step 4:** Run all tests, then commit: `Decode a cover only when it changes`.

### Task 8: Publish readings only when they change

**Files:** Modify `Services/BluetoothService.swift`, `PowerService.swift`, `SystemStats.swift`, `BatteryAlerts.swift`, `Dev/DevService.swift`, `Tests/NotchIslandKitTests/BatteryAlertTests.swift`.

**Interfaces, produces:** `BluetoothService.init(read: @escaping () -> [BluetoothDevice] = BluetoothService.readDevices)`, `BluetoothService.apply(_ devices: [BluetoothDevice])`, `BluetoothService.onReading: (([BluetoothDevice]) -> Void)?`, `PowerService.onReading: ((PowerSnapshot) -> Void)?`.

- [ ] **Step 1: Failing test:**

```swift
@MainActor @Test func raisingTheLevelWarnsAboutAnUnchangedBattery()
// Buds at 25 %, level 20: apply → activities.current == nil
// level 30, apply the same devices → .batteryAlert(.deviceLow(name: "Buds", percent: 25))
@MainActor @Test func unchangedDevicesAreNotPublished()  // objectWillChange fires once for two equal apply calls;
// the counter goes in TestSupport.swift, which may import Combine
```

  The injected `read` returns the same devices, so the background read can't change the result.
- [ ] **Step 2:** Run `--filter BatteryReadingTests`. Expected: fails to compile.
- [ ] **Step 3:** `apply` calls `onReading` every time and assigns `devices` only when different. `PowerService.refresh` does the same. `BatteryAlertService` uses the callbacks, evaluates `power.snapshot` once at the start (as the subscription did), and sets them before turning on background polling.
- [ ] **Step 4:** Add the same `if new != old` guard to `DevService.repos` and `folderExists` and to the four `SystemStats` values.
- [ ] **Step 5:** Run all tests, then commit: `Publish readings only when they change`.

### Task 9: One pointer monitor, and no kept Settings window

**Files:** Modify `Core/NotchDisplayManager.swift`, `Core/NotchWindowController.swift`, `Settings/SettingsView.swift`.

- [ ] **Step 1:** `NotchDisplayManager` owns the `InputMonitor` and passes each event to every controller's `handle(_:)`, now internal. Controllers no longer create one.
- [ ] **Step 2:** `SettingsWindowController` drops its window when it closes, after giving the focus back, so the form doesn't stay in memory. Drop it on the next turn of the main queue, not inside `windowWillClose`, where AppKit still uses it. `show()` already builds a new one.
- [ ] **Step 3:** Run all tests and build. With two displays check hover, click outside, swipe and ⌃⌥N on each, and turning "Show the notch on every display" off and on. Open, close and reopen Settings; the previous app gets the focus back.
- [ ] **Step 4:** Compare the footprint after closing Settings with Task 1. If it isn't lower, revert step 2.
- [ ] **Step 5:** Commit: `Share one pointer monitor between displays`, and separately `Release the Settings window when it closes`.

### Task 10: Clipboard images, decided by measuring

**Files:** only if the limit is exceeded: `Clipboard/ClipboardImage.swift`, `ClipboardService.swift`, `ClipboardTabView.swift`, `Tests/NotchIslandKitTests/ClipboardPerformanceTests.swift`.

- [ ] **Step 1:** In the new build record the footprint, copy 12 different 3024 × 1964 pictures one second apart, open the Clipboard tab and scroll to the end, close the notch, wait 30 s, record again. This replaces the user's clipboard, so tell them first.
- [ ] **Step 2:** If the growth after closing is 20 MB or less, change nothing, put the numbers in the pull request and skip to Task 11.
- [ ] **Step 3: Otherwise, failing test:** `ClipboardImage.thumbnail(of: file, maxPixels: 320)` of an 800 × 400 PNG is 320 × 160; a file that isn't an image gives nil.
- [ ] **Step 4:** Implement `static func thumbnail(of file: URL, maxPixels: Int) -> CGImage?` with ImageIO. `ClipboardService.image(for:)` becomes `thumbnail(for:)` and caches those; copying reads the original file without caching it.
- [ ] **Step 5:** Run all tests, repeat step 1, then commit: `Show clipboard pictures as thumbnails`.

### Task 11: Measure, document, open the pull request

**Files:** Modify `README.md` ("Cheap when idle" in Design notes).

- [ ] **Step 1:** Update the README: which polls rest while the Mac is locked, that secrets still expire, and `scripts/measure.sh`.
- [ ] **Step 2:** `./scripts/test.sh` and `./scripts/bundle.sh release`. Expected: all pass, app built.
- [ ] **Step 3:** Run old and new in turns, three rounds of 60 s each, under the conditions of Task 1. Target: below 0.5 % of a core and lower than the baseline.
- [ ] **Step 4:** Leave the new build running; compare the footprint at 5 and 65 minutes. Target: within 2 MB.
- [ ] **Step 5:** With the new build: lock for a minute with a fake secret in the history, change the brightness, unlock. Expected: no strip, the secret gone, and the next copy recorded.
- [ ] **Step 6:** Start the user's own app again if they want to keep using it. Push the branch and open the pull request with both sets of numbers, including any missed target. Merging is the owner's decision.
