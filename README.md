# NotchIsland

A macOS menu-bar-less app that turns the MacBook notch into a "Dynamic Island" style dock.

- **Closed:** a black pill around the notch. A volume or brightness change shows for a moment
  in place of the face, as bars with a wave running through them and the level in percent. The wings show a live
  activity (copy/screenshot, files sent with AirDrop, download in progress or done,
  Pomodoro, low battery or fully charged, an app that keeps the processor busy, a new version out, microphone muted, camera or
  microphone in use by another app, charger plugged, meeting soon, a long terminal command done, GitHub Actions builds
  running, just failed or just passed, music playing with its cover). Downloads show a percentage for Safari and the size so far for other browsers.
  A small face that follows the pointer sits in a band under the notch and reacts to these
  events: a green smile on a copy, surprised by a screenshot, a wink when files are sent, a download or a long terminal command finishes, a hop
  when focus ends, a squint when the break ends, droopy when a battery is low, green while
  charging, wide eyes a couple of minutes before a meeting, a nod while music plays, a
  sideways look while the timer is paused, a red head shake when a CI build fails and a hop
  when one passes. Beside the face, level with it so the notch stays narrow, sit the working
  Claude Code sessions (a turning orange star, on the left) and the running builds (turning
  yellow arrows, on the right), each with how many there are. Sessions waiting for your answer
  get a yellow speech bubble next to the star. The sessions can be turned off
  in Settings ("Show agents beside the eyes"). With the face turned off, builds use
  the wings and sessions only show the moment they need you or finish.
  Copying runs a green light around the edge of the notch; a screenshot flashes it and runs
  a blue one (with Reduce Motion on, the edge only lights up).
  The bottom edge bulges like a drop as the notch opens and closes, and the tab bar swells up
  around the selected tab, a hump that flows along to the next one (with Reduce Motion on, the
  edge stays flat and the hump jumps).
- **Open** (hover, click, two-finger swipe down, or **⌃⌥N**): the tab title and a lock
  (keeps the notch open until you unlock or close it) level with the notch, the eyes, a
  centred tab bar, then the tab. The face smiles for a moment on opening, then answers what
  you do: a glance toward the tab you pick, a wink on a save, a head shake on a delete or
  stop, a bite when files land in the Tray, a sad look when something fails. Two-finger swipe left/right anywhere switches tabs
  (choose which tabs show, and their order, in Settings → Tabs):
  - Island (five small cards on top; a wide Dev card and two more below): battery and battery health with up to three connected
    Bluetooth devices and their batteries (left/right/case for earbuds), a mirror (your
    camera, flipped; it turns on only when you click Show Camera and off when you click it
    or the notch closes), a Dev summary (the first four listening ports and the most
    recently changed repository), Clock & Weather (the weather where you are: icon,
    temperature, condition and today's high/low; below it the local time and one other city), today's
    counts, Now Playing (cover, play/pause/skip and the sound output as a menu; click the
    song to open the Music tab), CPU/RAM, thermal level and network speed, next meeting countdown with a Join button for video calls.
  - Clipboard: searchable history cards; recording can be paused. Pinned cards stay at the
    top in the order you pinned them and are never pushed out by new copies. A removed card or a
    cleared history can be brought back with **Undo** for 8 seconds, except passwords, which are
    gone at once. A search marks the matching words and shows the part of the text they are in.
    Clicking a card
    copies it as plain text. **⌃⌥V** anywhere strips the fonts, colours and links from the
    text you just copied (the notch says "Plain text"); then paste with ⌘V. A password keeps
    its "don't record" marker, and the copy isn't added to the history again. Image cards have
    **Copy Text** (hover button or right-click), and so do images in the Tray (right-click):
    Apple's Vision reads the text on this Mac (Vietnamese and English preferred, other
    languages detected), copies it, and it joins the history as a new entry. No image
    leaves the Mac. **Snippets**, next to History, keeps text for good in folders: click a card
    to copy it, hover to edit or delete it (a second click confirms), right-click to move it.
    Right-click a text entry in History and choose **Save as Snippet** to keep it. Search covers
    names and text in the open folder; deleting a folder leaves its snippets under All.
  - Tray: parked files with Quick Look previews; new screenshots are added automatically
    (can be turned off in Settings). An AirDrop box sits on the right: drag files over it to
    see what will be sent, drop them to send them without keeping them (once sent, the box
    and the notch show the file with "Sent" for a moment), or click it to send everything in the Tray; each file
    also has its own AirDrop button. The box shows the first files as a pile that fans out under
    the pointer. Drag a file to another place in the Tray to reorder it; dragged out to an app, it
    keeps its place. Files taken out of the Tray can be put back with **Undo**
    for 8 seconds. On the other tabs, dragging files over the open notch
    splits it in two: drop on the left to keep them in the Tray, on the right to AirDrop them.
  - Music: what is playing in any app (Music, Spotify, YouTube in a browser, Podcasts…):
    a large cover, the app, a timeline you can drag to jump (when the player allows it),
    previous / play-pause / next / stop, and the sound output. Buttons a player doesn't
    accept are dimmed.
  - Timer: Pomodoro with Focus/Break, Pause/Resume and a session counter. When a phase runs out the notch
    shows "Break time" / "Back to focus" and plays a sound (the sound can be turned off).
    While a focus runs, news that can wait (builds, review requests, finished sessions and
    commands, downloads, updates) is kept back and summed up once when it ends, is paused or
    stopped: ✕ failed, ✓ done, a bell for the rest. Claude needing an answer, meetings and low
    batteries still show. "Keep news back while you focus" in Settings turns this off.
    A chart shows the focus minutes of the last seven days and today's total; only focus
    sessions that run their full length count.
  - Calendar: a month view (pick any day to see its events; dots mark days with events)
    and the day's agenda, with reminders for today. Above the agenda, type an event in one
    English sentence ("Lunch tomorrow 12:30", "Team sync 3-4pm", "Dentist Friday"); a preview
    shows how it was read, Return adds it to your default calendar, and Undo is offered for
    a few seconds. Events last an hour unless a range is typed; a day without a time is all day.
  - Tools: colour picker, keep awake, microphone mute (also **⌃⌥M** anywhere; the notch
    shows "Mic off" while muted and the app unmutes on quit what it muted), quick notes (⌘↩ saves a new note in the
    "NotchIsland" folder of Apple Notes), a full-size JSON editor
    (format, minify, or compare two texts: lines that differ show in red with their line
    numbers), and your
    shortcuts from the Shortcuts app: pin up to four as buttons (click to run) and run, pin or
    unpin any of them from the **All Shortcuts** menu.
  - Dev: on the right, dev servers (listening TCP ports: click to open `localhost:PORT`; Stop
    asks for a second click, then sends SIGTERM to your own processes; ports of macOS and
    installed apps are listed below, and can be folded away) and running Docker containers. On the left, the commands
    running in your terminals (folder, app and how long; click to show the app) and the git repositories in one or more
    folders (default `~/Dev`; add or remove folders in Settings): branch (green, yellow with commits to
    pull as of the last fetch or pull, red with files in conflict), changed files, commits to push/pull, last
    commit, with Pull, terminal (iTerm2, or Terminal if it isn't installed) and Finder buttons. **CI & PRs** switches the left side to a card that lists the GitHub Actions runs
    of those repositories: every queued or running run, then each repository's latest result
    (click to open it on GitHub; failed or cancelled runs get a re-run button that asks for a
    second click, then re-runs the failed jobs). A running build shows how long it has run
    and a bar against the last pass of the same workflow (`2:10 / ~3:13`). The card's PRs
    section lists your open pull requests and those waiting for your review, in any
    repository on GitHub (checks, review state, Draft; click to open). It needs the
    [GitHub CLI](https://cli.github.com) installed and signed in (`gh auth login`). Everything in
    the tab only refreshes while the tab is open. The Island's Dev card also shows the
    latest CI run.
  - Long commands ("Tell when a terminal command finishes" in Settings, on by default): when a
    command that ran 30 seconds or more ends while its terminal app isn't in front, the closed
    notch shows the program and how long it took (`npm · 2:10`), and the face winks.
  - CI in the background ("Watch CI in the background" in Settings, on by default): the
    closed notch shows how many builds are running (with the face turned off, about how many
    minutes a single one has left: `~2m`), warns when one fails, cheers briefly when one passes (a
    failure at the same moment wins), keeps a green check mark with the number of passed builds
    beside the face until you hover or open the notch, and tells you when someone asks for your review. Pull
    requests are read with every full look (one extra `gh` call). It asks GitHub
    every 2 minutes, every 20 s for repositories with a build going, every 30 s while a CI
    card is open, and never while the screens sleep or are locked. Results and review
    requests that were already there at launch, or in a repository just added, are not
    announced.
  - Agents: the Claude Code sessions open on this Mac, from the Claude app or a terminal
    (those waiting for you first, then running ones, with how long they have been at it), and the Claude app's 20 most
    recent chats that aren't archived. Click one to open it in the Claude app; sessions started in a
    terminal are only listed. Chats on claude.ai and cloud sessions are not shown.
    When a session stops to ask a question or for a permission, the closed notch says
    "Needs you" for a moment with a sound (can be turned off in Settings), again after 2 minutes
    without an answer, and keeps a yellow mark until you answer (looking at the notch
    doesn't clear it). Opening the notch while it says so goes straight to this tab. When a session stops working the closed notch says "Done", with a green light, and keeps a
    check mark until you hover or open it. Claude Code doesn't tell whether the work succeeded.
- Every display gets its own notch (turn off "Show the notch on every display" in Settings
  to keep only the notched or primary one). Each opens on its own; ⌃⌥N opens the one under
  the pointer.
- Displays without a hardware notch get a 190 pt fake notch.

## Requirements

- macOS 14 or later. Built from source it runs on Apple silicon or Intel; release builds are
  for Apple silicon (every Mac with a notch).
- Swift 5.10+ toolchain. Command Line Tools are enough; Xcode is not required.
- One vendored dependency, built from source:
  [mediaremote-adapter](Vendor/mediaremote-adapter/VENDOR.md) (BSD 3-Clause).

## Install

Download `NotchIsland-x.y.z.zip` from the repository's **Releases** page and check it
against the `.sha256` file next to it (`shasum -a 256 NotchIsland-x.y.z.zip`). The app is not
signed or notarized by Apple: after unzipping, right-click **NotchIsland.app** and choose
**Open** the first time.

Release builds check GitHub once a day for a newer version (Settings → Updates; the switch
turns it off). When one is out, the notch shows "Update x.y.z" once and Settings links to
its Releases page; the app never downloads or installs anything itself. Builds from source
check only when you press **Check Now**.

## Build, test, run

```bash
scripts/test.sh                 # unit tests (Swift Testing)
scripts/bundle.sh release       # builds build/NotchIsland.app
scripts/make-icon.sh            # only after changing the icon (scripts/AppIcon.swift)
open build/NotchIsland.app
```

`scripts/test.sh` passes the Swift Testing framework path explicitly, because with only
Command Line Tools installed it is not on the default search path.

`scripts/bundle.sh` also compiles the vendored media adapter with clang into
`Contents/Resources/MediaRemoteAdapter/`; `swift run` alone has no Music support beyond
Spotify and Music.

## CI and releases

GitHub Actions (`.github/workflows/`) runs the tests and builds the app on every push to
`main` and every pull request, on a `macos-26` runner. To publish a release, tag a commit
with its version and push the tag:

```bash
git tag v1.0.0
git push origin v1.0.0
```

The release workflow tests, builds with that version in `Info.plist`, zips the app with a
SHA-256 checksum and creates the GitHub release. Only that job can write to the repository;
actions are pinned to commit hashes. Locally, `VERSION=1.0.0 scripts/bundle.sh release`
builds the same versioned app.

Quit from the menu-bar capsule icon → **Quit NotchIsland**.

## Permissions

| Permission | Asked when | Used for |
|---|---|---|
| Calendars / Reminders | You press **Allow Access** in the Calendar tab | Today's agenda, meeting wing |
| Desktop folder, or the folder you save screenshots to if macOS protects it | First launch (screenshot watcher) | Screenshot animation, new screenshots in the Tray |
| Downloads folder | First launch (download watcher) | Download-in-progress wing |
| Automation (Spotify, Music) | Only if the media adapter is unavailable: the first time you use the play buttons, or the card or Music tab shows while a player is open | Play/pause/skip and cover art |
| Automation (Notes) | First time you save a quick note | Adding the note to Apple Notes, which syncs it if your account does (iCloud) |
| Camera | You press **Show Camera** on the Mirror card | Mirror card on the Island tab |
| Accessibility | You turn on **Hide the macOS volume and brightness overlay** in Settings (off by default) | Taking the volume and brightness keys |
| Location | The Clock & Weather card first shows (Island tab) | The weather where you are |

Weather: while the Clock & Weather card is on screen, and at most every 30 minutes, the app
asks for an approximate location (about 1 km), rounds it to two decimals and sends only
that to [Open-Meteo](https://open-meteo.com) over https (no key, no cookies). This is the
only request the app makes with your data; nothing about it is stored on disk.

Updates: release builds ask `api.github.com` for this repository's latest release once a
day, without credentials or cookies; GitHub sees the request's IP address and nothing else.

"Camera on" / "Mic on": the notch shows a green or orange notice while another app uses
the camera or records sound (CoreMediaIO and CoreAudio report this without any permission;
the Mirror card's own camera is left out). Nothing is recorded or stored.

Shortcuts run through Apple's `/usr/bin/shortcuts`, by identifier, so a shortcut's name can
never be read as an option. A shortcut may ask for its own permissions when it runs.

Accessibility is only used to hide the macOS volume and brightness overlay: the app then
takes those keys with an event tap and sets the level itself. The tap receives system-defined
events (media keys) only, never typed keys, and nothing is logged. Everything else works
without it: pointer tracking uses NSEvent global monitors and the hotkey uses Carbon
`RegisterEventHotKey`. Screen Recording is never needed.

## Data on disk

Everything lives in `~/Library/Application Support/NotchIsland/`:

- `clipboard/pinned.json`, `clipboard/images/` — only **pinned** clipboard entries persist;
  the rest of the history is in memory only. Entries masked as sensitive are never written
  to disk, even when pinned: a pinned secret lasts until you quit.
- `snippets.json` — snippets and their folders, as plain text. Entries masked as sensitive
  can't be saved as snippets, and the editor warns when the text looks like a secret. A file
  that can't be read is renamed to `snippets-unreadable-….json`, never overwritten.
- `tray/tray.json` — file bookmarks for the Tray.
- `QuickNotes.md` — quick notes from earlier versions. New ones go to Apple Notes.
- `focus-history.json` — completed focus sessions and minutes per day, last 30 days.

Settings, including the identifiers of pinned shortcuts, are in `UserDefaults` (`dev.notchisland.app`). "Open at login" is stored by macOS
(System Settings → General → Login Items), not by the app.

## Layout

```
Sources/NotchIsland/main.swift        calls runNotchIslandApp()
Sources/NotchIslandKit/
  App/          launch, AppEnvironment (owns and wires all services)
  Core/         panel, window controller, geometry, pointer/swipe logic, hotkey
  UI/           notch shape, open/closed content, wings, shared components
  LiveActivity/ activity model, priority resolver, publishing center
  HUD/          volume (CoreAudio), brightness (private DisplayServices), HUD service, media keys
  Eyes/         eye maths and view
  Clipboard/    history, secret detection, transforms, service, tab
  Snippets/     snippet library, its file, the Snippets side of the Clipboard tab
  Tray/ Timer/ Calendar/ Island/ Tools/ Settings/
Tests/NotchIslandKitTests/            pure-logic tests
```

## Design notes

- **Pure logic is separate from side effects.** Geometry, hover/swipe decisions, the
  activity resolver, clipboard classification, Pomodoro, agenda rules and formatters are
  plain types with tests; services hold the system calls.
- **One fixed-size transparent panel.** The panel never resizes; the notch shape animates
  inside it. While closed it ignores mouse events so the menu bar underneath stays
  clickable; pointer tracking runs through global event monitors.
- **Cheap when idle.** Brightness is polled every 0.3 s (one private call) and the clipboard's
  change count every 0.6 s; both rest while the screens sleep or are locked (`ScreenActivity`),
  as CI does. Downloads use a file-system event source and only poll while a partial file
  exists; every 10 s the kernel is asked which commands are in a terminal's foreground, and `ps` runs only for a new one; CPU, memory and network sampling runs only while the Island tab is visible; a missing
  Accessibility permission is looked for every 2 s for a minute, then every 30 s. Readings are
  published only when they change, so an unchanged one redraws nothing. The eyes follow the
  pointer (in quarter-point steps), glance and blink with Core Animation, without redrawing the
  face (`FaceLife`). Looping motions (the sleeping face, the nod to music, the Now Playing bars,
  the volume/brightness wave, the icon of a running build) run in Core Animation at 15–60 frames
  a second, so they cost the app nothing per frame; a SwiftUI `repeatForever` animation re-laid
  out the whole notch on every frame (about 7 % CPU, and much more in WindowServer, while the
  face slept). `scripts/measure.sh <pid>` reports CPU, idle wakeups and memory of a running copy;
  use it before and after a change that adds a timer or a redraw.
- **Secrets.** Pasteboard entries marked concealed/transient (password managers) are never
  read. Text that looks like a token, key, JWT or card number is masked in the list and
  deleted after 60 s unless pinned, also while the Mac is locked.

## Known limitations

- Brightness uses a private framework; if Apple removes the symbol the brightness HUD
  turns itself off. The macOS overlay appears alongside ours unless it is hidden in Settings.
- Hiding the macOS overlay: keys the app can't act on go back to macOS, which then shows its
  overlay (HDMI outputs without a volume, brightness with the lid closed, ⌘/⌃/⌥ combinations).
  The volume feedback sound is not played. Builds are ad-hoc signed, so after a new build or
  an update macOS may need the permission again: remove NotchIsland from the Accessibility
  list, then turn the switch off and on.
- On displays without a hardware notch the fake notch is as tall as the menu bar.
- Bluetooth batteries come from `system_profiler` (no Bluetooth permission needed), read
  once a minute while the Island tab is showing. Devices that don't report a battery show
  their name only.
- Battery alerts: the Mac warns at the level set in Settings (20 % by default) and at 10 %,
  and once when it finishes charging; Bluetooth devices warn at the same level. Each warns
  once until the battery is 5 % above the level again. While alerts are on, Bluetooth
  batteries are read every 5 minutes in the background.
- Busy apps: the notch names an app that uses about a whole processor core or more for 3 minutes on
  battery, or 10 when plugged in, at most once an hour. Helper processes count for their app.
  macOS offers no public energy figures, so processor use stands in for them. It is read once a
  minute, not while the screen is locked. Processes of the system (WindowServer, Spotlight) can't be
  read, short-lived ones (a compiler run per file) aren't counted, Safari's pages show as
  "WebContent", and long builds are reported too. Can be turned off in Settings.
- Now Playing for every app uses the vendored
  [mediaremote-adapter](Vendor/mediaremote-adapter/VENDOR.md) (BSD 3-Clause): since macOS 15.4
  only Apple-entitled processes may read the system's "now playing" information, so the
  adapter runs inside `/usr/bin/perl`, which is. It relies on private APIs; if a macOS update
  breaks it, the app falls back to Spotify and Music only, described next.
- In that fallback, Now Playing knows the song from Spotify's and Music's own notifications, which need no
  permission. Buttons and covers use Apple Events, which macOS asks about once per player;
  they only go to a player that is already open, so the app never launches one. Spotify
  covers are downloaded from Spotify's image servers (`*.scdn.co`, https, at most 2 MB).
- The face can't react to other apps' notifications (Messages, Slack…): reading them would
  need Full Disk Access and an undocumented database.
- Download percentages need the expected size, which only Safari records (in the
  `.download` bundle's Info.plist). Chrome, Arc, Edge and Firefox show the size so far.
- If another app already uses ⌃⌥N, Settings says so; the notch still opens by hover, click
  and swipe.
- ⌃⌥V only changes the clipboard; it can't paste for you, which would need Accessibility
  access. If another app already uses ⌃⌥V, Settings says so.
- Outlook/ICS calendars are not supported.
- The Dev tab runs `lsof`, `ps`, `docker ps` and `git` directly (no shell). git runs with
  `core.fsmonitor=false` so a repository's config can't make a status check run a program,
  and with `GIT_TERMINAL_PROMPT=0` so it never waits for a password. Pull still uses the
  repository's own remote, SSH, credential settings and hooks, like running `git pull` yourself.
  It only moves forward (`--ff-only`): when both sides have new commits the row says "Diverged"
  and nothing is merged.
- Terminal commands come from `ps`. A command line can hold a token typed as an argument: it
  is shown as it is in the terminal, never stored or logged. Whether a command passed or
  failed isn't shown, because macOS doesn't tell one app how another's process ended.
- The notice about a finished command shows only the program's name. It isn't given for commands
  inside tmux or screen, which belong to no app's window, nor in an editor's own terminal while
  the editor is in front.
- Containers need the `docker` command (looked up where Docker Desktop, Homebrew, OrbStack and
  Rancher Desktop put it).
- Only repositories directly inside the Dev folders are listed: the 8 most recently changed
  across all of them, so adding folders doesn't add `git` or `gh` calls. Two repositories
  with the same name show their parent folder ("api · Work").
- The Agents tab reads files Claude keeps for itself: `~/.claude/sessions/*.json` (one per
  open session: process, folder, title, and whether it is busy, idle or waiting for you) and the chat list in
  `~/Library/Application Support/Claude/claude-code-sessions`. Only titles, folders, times and
  status are kept; conversations and the key files next to the sessions are never opened. The
  format is undocumented, so a Claude update can break it; the tab then says it couldn't read
  the sessions. Nothing is polled: FSEvents reports changed sessions and the kernel reports a
  session whose process ended. The chat files are large, so they are read only while the tab
  is open, and again only when one changed.
- The CI card reads runs through `gh` (looked up in `/opt/homebrew/bin` and `/usr/local/bin`),
  so the app never stores a GitHub token. Only repositories whose `origin` is on github.com
  are shown. If every request fails it can't tell being offline from being signed out, so it
  says to check both. Each request is one `gh` process (about 0.1 s of CPU); the app itself
  stays near idle between them.
- A build that starts and finishes between two looks is still announced, but up to 2 minutes
  late in the background.
- The Join button only appears for https links to Zoom, Google Meet, Microsoft Teams or
  Webex (taken from the event's URL, location or notes). Other links are ignored on purpose:
  invitations can come from anyone.
- "Open at login" remembers where the app is. After moving the app (for example into
  /Applications), turn it on again.
- The JSON formatter sorts object keys and goes through `JSONSerialization`, so numbers
  beyond `Double` precision (very long IDs) lose digits.
- JSON Compare works on the formatted text, so its line numbers are those of **Pretty**, not of
  the original file, and key order is ignored. Up to 5 MB and 10,000 differing lines a side.
- Thermal state is a level (Normal/Fair/Serious/Critical), not a temperature: degrees need
  private SMC access.
- Clipboard search never matches entries masked as sensitive.
- Not code-signed for distribution; build it locally.
