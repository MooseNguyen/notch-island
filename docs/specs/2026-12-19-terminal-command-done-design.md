# Tell when a long terminal command finishes

**Why:** a test run or build takes minutes; you switch to another app and then keep checking
the terminal to see whether it ended.

**Goals**
- When a command that ran 30 s or more ends, the closed notch says which program and how long
  it took ("npm · 2:10") for 5 s, and the face winks. Several within those 5 s: "2 done".
- Nothing to click or install beforehand.

**Non-goals:** whether it passed (macOS doesn't tell one app how another's process ended), a
mark that stays, commands inside tmux or screen (they belong to no app's window).

## Approaches
- **Chosen: look for commands every 10 s and follow each one's end through the kernel.**
  Automatic, and the end is known at once. Running `ps` on every look, as first built, took the
  app from 0.25 % to 0.9 % of a core. So a look only asks the kernel which processes are in a
  terminal's foreground, and runs `ps` when one of them is new and at least 10 s old.
- A bell to click on each command: nothing in the background, but easy to forget.
- A zsh hook: would know the exit status, but means editing the user's shell configuration.

## Rules
- Nothing is said when the command's terminal app is in front: you can see it. That also covers
  stopping a server or leaving an editor by hand. Nor when that app was quit, which ends
  everything in it.
- Only the program's name is shown. Arguments can hold a token; nothing is stored or logged.
- Looks stop while the screens sleep or are locked, and nothing is announced then.
- Priority: below everything about CI and Claude sessions, above battery notices.
- One switch in Settings, on by default.
