# Terminal command done: implementation plan

**Spec:** `docs/specs/2026-12-19-terminal-command-done-design.md`

1. `Dev/CommandWatch.swift` (pure): `follow(_:now:)` returns the commands not followed yet,
   `finished(_:now:)` returns a `FinishedCommand` for one that ran 30 s or more. Duration and
   program name labels. Tests: `CommandWatchTests`.
2. `LiveActivity.commandDone(name:duration:count:)`: priority after `agentsDone`, wide, wink.
3. `Dev/ForegroundProcesses.swift`: the cheap question that decides whether to run `ps`.
   `Dev/CommandWatchService.swift`: the 10 s look, a kernel exit source per command, the
   front-app check, sleep and lock, the setting. Tests use a real short-lived process: announced,
   terminal in front, locked, switched off, two at once.
4. `AppSettings.commandAlerts`, the Settings switch, `Wings`, `AppEnvironment`.
5. `scripts/test.sh`, a bundled build with a real command, `scripts/measure.sh`, README.
