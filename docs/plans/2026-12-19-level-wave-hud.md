# Level wave HUD: implementation plan

**Spec:** `docs/specs/2026-12-19-level-wave-hud-design.md`

1. `HUD/MediaKey.swift` (pure): decode system-defined events, `MediaKeyFilter`, `LevelStep`.
   Tests: `MediaKeyTests`.
2. `SystemAudio` / `DisplayBrightness`: setters that report whether the level could change.
3. `HUDService.handle(_:)`: apply a key press, show the result, return false to pass it on.
4. `HUD/MediaKeyInterceptor.swift`: the event tap, its permission state and recovery.
5. `UI/LevelWave.swift`, `UI/HUDBand.swift`: the strip; remove `HUDWings`. `NotchMetrics` and
   `NotchViewModel` add the strip's height, open and closed. Tests: `LevelWaveTests`, `RestyleTests`.
6. Settings switch with the permission hint; README.
