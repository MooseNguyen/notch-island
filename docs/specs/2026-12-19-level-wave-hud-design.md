# Volume and brightness wave under the face

**Why:** the level sits in the wings, where it hides live activities, and the macOS overlay
still appears next to it.

**Goals**
- A strip under the face (directly under the notch when the face is off) shows the level as 32
  bars, two per key step, across the notch's full width and clear of the face. Lit bars are white for volume and yellow for brightness.
- Each change sends a wave through the bars; they settle and the strip hides after 1.6 s.
  With Reduce Motion the bars only change height.
- It also shows while the notch is open. The wings stay free for live activities.
- Optional, off by default: hide the macOS overlay.

**Non-goals:** external-display brightness (DDC), the volume feedback sound, a fixed signing
identity for builds.

## Approaches to hiding the overlay
- **Chosen: take the media keys with an event tap** and set the level ourselves. Needs the
  Accessibility permission, but we know which key presses were handled and can return the rest.
- Suspending the process that draws the overlay: no permission, but undocumented and it
  depends on the macOS version.

## Rules
- A key goes back to macOS when the level can't be changed (HDMI volume, no built-in display),
  with ⌘ or ⌃ held, or with ⌥ alone (which opens System Settings).
- ⇧⌥ moves a quarter step. Changing the volume unmutes.
- A key release is swallowed only if its press was.
- The tap subscribes to system-defined events only, never to typed keys, and logs nothing.
- The permission is requested only when the user turns the switch on.
