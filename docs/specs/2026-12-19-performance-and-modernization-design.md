# Performance and modernization

**Why:** the app runs all day, and other people will use it. It must cost close to nothing
while nobody looks at it, and the code must be easy to maintain with current Swift.

**Goals**
- Less CPU while the notch is closed, and no brightness or clipboard polling while the screens
  are asleep or locked.
- Memory that doesn't grow over a working day.
- Views that redraw only when something they show changes.
- Swift 6 language mode: data races are compile errors.
- No file mixes unrelated views, and no logic exists in three copies.

**Non-goals**
- New features, or any change to how the app looks.
- Signing and notarizing builds.
- New dependencies, splitting the package into modules, or an architecture framework.
- Push notifications for brightness. The private framework has a function for it, but its
  signature is undocumented and a wrong guess crashes on someone else's Mac. Reading the
  brightness took 17 of 215 busy samples, so polling stays.

**Anti-goal:** code that looks modern but behaves differently. A smaller change that keeps the
behaviour wins.

## Where we are

Measured on 2026-12-19 on one Mac with one display, notch closed, while a Claude session ran.

| | |
|---|---|
| Memory footprint | 41 MB, peak 44 MB |
| CPU | 0.29 s over 30 s, about 1 % of a core |
| Main thread busy | 2.5 % of a 10 s sample, mostly SwiftUI layout and Core Animation commits |
| Leaks | 15 KB |
| Tests | 552 pass |

These numbers are rough: music, builds and sessions were not controlled. PR 1 starts by
measuring again under fixed conditions, and that becomes the baseline.

Not confirmed: that image cards in the clipboard history hold full-size bitmaps in memory. Two
benchmarks outside the app didn't show it, and one of them may never have drawn the images.

## Approaches
- **Chosen: performance first, then modernize, in three pull requests.** Each can be reviewed,
  measured and reverted alone.
- Performance only: least risk, but broad redraws and unchecked threading stay.
- Rewrite the architecture: pure logic is already separate from system calls and tested, so
  this adds risk without solving a problem we have.

## PR 1: performance

**Measuring.** `scripts/measure.sh` takes a process ID and reports CPU time, footprint and idle
wakeups over 60 s. The old and new release builds are measured in turns, three rounds each, with
the notch closed, the pointer still, no music and no build running, and the same settings.

**The face.** Every blink, and every second of pointer movement, changes SwiftUI state, which
lays out three nested hosting views again.
- A small per-face object owns blinks, glances and the idle clock. The eye layers listen to it
  directly, the way they already follow the pointer.
- The view reads only which stage of rest the face is in: awake, resting (3 s) or asleep (60 s).
  A blink or a pointer move no longer evaluates it unless the stage changes.
- The stages are a plain type with tests. The idle clock uses real elapsed time; today it drops
  fractions of a second, so the face falls asleep a little after the 60 s it is meant to.

**Screens asleep or locked.** `CIService` already tracks this. That moves into one shared object
that `CIService`, the brightness poll and the clipboard poll use.
- Secrets in the clipboard history must still disappear after 60 s while the Mac is locked.
  Expiry gets its own one-shot timer for the next secret due, and runs again on wake, because
  timers don't count time spent asleep.
- On wake the clipboard is read once straight away, so a copy that arrived meanwhile isn't lost.
- On wake the brightness becomes the new reference silently, so unlocking never flashes the strip.

**Accessibility permission.** While it is missing the app checks every 2 s forever. It will check
every 2 s for the first minute, then every 30 s. Opening Settings starts the fast minute again.

**Work that changes nothing**
- `pinned.json` is written only when the pinned entries differ from what was last written.
- Cover art is decoded only when its data differs; an identical track isn't published again.
- Repositories, Bluetooth devices, power and system stats are published only when they change.
- Battery alerts must still be evaluated on *every* reading, not only on changed ones. Otherwise,
  raising the alert level would not warn about a headset whose battery hasn't moved. They move
  from observing the published value to an explicit callback.
- One pointer monitor serves all displays instead of one per display.
- The Settings window is released when it closes instead of being kept. With Settings open and a
  second display connected the footprint was 67 MB, steady, against 41 MB without them.

**Clipboard images.** Measured in the real app with 12 copied screenshots and the tab open. If the
footprint grows by more than 20 MB and stays there after closing, cards get thumbnails at card
size while copying keeps using the original file. Otherwise nothing changes.

## PR 2: `@Observable`

All 27 `ObservableObject` classes move to `@Observable`. A view then depends on the properties it
reads, not on the whole object: a Pomodoro tick stops re-evaluating the edge light and the
capture flash.

- Views hold plain references, or `@Bindable` where they need a binding.
- Both systems can coexist, so classes migrate in small groups and every commit builds and passes
  the tests.
- Nine files use Combine to react to settings or services. They move to one small helper around
  `withObservationTracking`, which calls back on the main actor after the value changed. The
  standard library's `Observations` sequence needs macOS 26.
- The helper merges changes that happen together. Anything that must see every event (battery
  readings, captures) uses a callback instead.
- `ShortcutsService` sends `objectWillChange` by hand because its pins live in the settings. With
  both classes observable that is tracked on its own, so the call goes away.
- Properties no view reads are marked `@ObservationIgnored`.

## PR 3: Swift 6 and structure

**Swift 6.** Tools version 6.0 with the Swift 6 language mode. A trial build reported about 28
errors before stopping; more may appear once those are fixed.
- Services, controllers and view models are `@MainActor`. Pure types stay free of isolation, so
  background queues can use them.
- Blocking work (`CommandRunner`, Apple Events) stays on its dispatch queues. It must never run on
  Swift's shared concurrency threads, which it would exhaust.
- Default main-actor isolation for the whole module is not used: it would also capture the pure
  types and needs a newer toolchain.
- Where a `deinit` can't touch isolated state, the service gets an explicit stop instead.
- `@unchecked Sendable` and `nonisolated(unsafe)` only with a comment saying why it is safe.

**Structure**
- `SnippetsView`, `DevTabView`, `IslandTabView` and `TrayTabView` are split into one file per card
  or section. These commits only move code.
- "Click again to confirm" has three copies of its state and timer (ports, CI re-runs, snippets).
  They become one type that owns its own expiry.
- The README's requirements, layout and design notes are updated.

## Tests
The existing 552 tests pass at every commit. New ones, only where there is logic:
- rest stages: awake, resting, asleep, and back after a pointer move;
- secrets expire while polling is paused, and on wake;
- brightness changed during sleep shows nothing on wake;
- a raised alert level warns about a device whose battery didn't change;
- `pinned.json` is not rewritten by an unpinned copy;
- the observation helper: repeated changes, merged changes, and no calls after it is released;
- the shared confirmation: confirm, expire, and switching rows.

## Risks
- **A view that no longer updates** after PR 2, with no compile error. Every tab, the closed notch
  and Settings are checked by hand in the running app.
- **Crashes from Swift 6 isolation checks.** A callback that arrives off the main thread traps at
  run time. Every service is exercised in a release build: audio, camera, media adapter, file
  watchers, Apple Events, and quitting.
- **Building needs Swift 6** (Xcode 16 or its Command Line Tools) instead of 5.10. Running the app
  still needs only macOS 14.

## Done when
- Idle CPU is below 0.5 % of a core and lower than the baseline, under the fixed conditions.
- The footprint after an hour is within 2 MB of its value after five minutes.
- The brightness and clipboard polls stop while the Mac is locked. Slow timers with a purpose of
  their own (meetings every 30 s, battery alerts every 5 minutes, a running Pomodoro) stay.
- Tests and the release build pass locally and on CI for each pull request.
- If a target is missed, the pull request says so with the numbers.

## Delivery
Each pull request starts from `main` after the previous one is merged. Merging is the owner's
decision.
