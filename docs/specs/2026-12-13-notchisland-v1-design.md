# NotchIsland v1 — Design (short)

## Intent
A personal macOS app that turns the MacBook notch into a "Dynamic Island" dock,
rebuilt from the NotchIsland AI handoff (seen only as phone videos, so this is a
re-implementation of its design, not a copy of its code). v1 = the shell plus a
handful of tabs that work on any personal Mac with no accounts.

## Goals (v1)
- Floating borderless non-activating `NSPanel` pinned top-centre of the notched
  display (fake 190pt notch on displays without one), all Spaces, above menu bar.
- Closed: black pill hugging the notch, with left/right "wings" for live
  activities; animated eyes; volume/brightness HUD; banners.
- Open on hover (0.12s delay, close 0.35s after leaving), click, two-finger swipe
  down, or global hotkey ⌃⌥N. Click outside closes. Swipe up closes; swipe
  left/right cycles tabs.
- Live-activity priority for wings: capture (copy/screenshot) > power plug/unplug
  > upcoming meeting > Pomodoro > download progress.
- Tabs: Island (widget cards: battery, system CPU/mem, world clock, next meeting,
  audio output), Clipboard (40-entry history, pin, sensitive auto-expire, JSON
  pretty/minify, URL/Base64 encode/decode), Tray (drag files in, drag out),
  Timer (Pomodoro 25/5), Calendar (EventKit day agenda + reminders), Tools
  (colour picker, keep-awake, JSON formatter, quick notes to Markdown).
- Menu-bar status item: open settings, quit. Settings window: general, tabs on/off.

## Non-goals (v1)
CI/Harness, Cursor agents, Terminals/ports/Docker/git, Outlook ICS, Teleprompter,
mirror (camera), pet tab, Liquid Glass theme, login item, notarized distribution.

## Anti-goals
- Must not steal focus from the frontmost app or block clicks around the notch
  while closed.
- No third-party dependencies; no idle CPU burn (poll only while visible).

## Approach
Swift 6 / SwiftPM only (no Xcode project), macOS 14+, SwiftUI + AppKit,
`@Observable` view model. Two targets: `NotchIslandKit` (all logic) and a thin
`NotchIsland` executable; XCTest target for pure logic (layout maths, activity
resolver, clipboard classifier, JSON tool, Pomodoro). `scripts/bundle.sh` wraps
the release binary into `build/NotchIsland.app` (LSUIElement, usage strings,
ad-hoc signed). Alternatives (Xcode project; Electron/Tauri) rejected: the
handoff's stack is SwiftPM and a web shell can't sit over the notch cleanly.

## Left to the builder
Exact sizes/animations (start from handoff: closed height = notch height, open
640×156 normal, 230 tall), private brightness API use (via dlopen, optional),
UI strings in English.
