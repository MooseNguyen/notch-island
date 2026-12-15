# mediaremote-adapter (vendored)

- Upstream: https://github.com/ungive/mediaremote-adapter
- Commit: 9e9dcbe4f05e322a35e818c256b3e960c3a74f28 (2026-11-27)
- License: BSD 3-Clause (`LICENSE`)

## Why

Since macOS 15.4 an app needs a private entitlement to read the system's
"now playing" information through MediaRemote. `/usr/bin/perl` has that
entitlement, so the adapter is loaded into a Perl process
(`bin/mediaremote-adapter.pl`) that prints now-playing updates as JSON lines and
forwards commands (play/pause, next, seek…). NotchIsland runs it as a child
process (`NowPlaying/MediaRemoteSource.swift`).

This relies on private Apple APIs. If a macOS update breaks it, NotchIsland falls
back to Spotify and Music only.

## Local changes

- Only what the framework needs is kept: `include/`, `src/adapter`,
  `src/private`, `src/utility`, the Perl script, and `src/test/NowPlayingTest.h`
  (included for one constant).
- `src/adapter/test.m` (the `test` command, which launches a helper process) is
  left out; NotchIsland never calls it.
- NotchIsland's own `Resources/adapter-guard.pl` (not part of upstream) wraps the
  stream, so the adapter stops when the app exits, even after a crash.
- Built by `scripts/bundle.sh` with clang (no CMake), into
  `NotchIsland.app/Contents/Resources/MediaRemoteAdapter/`.

To update: copy the same files from a newer upstream commit, review the diff, and
update the commit above.
