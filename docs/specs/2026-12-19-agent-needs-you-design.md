# Tell when a Claude Code session needs you

**Why:** a session that stops to ask a question or for a permission waits until someone
notices. The closed notch only said when a session finished.

**Goals**
- When a session starts waiting, the closed notch says "Needs you" ("2 need you" for several at
  once) in yellow for 5 s, and the face looks alert.
- While any session waits, a yellow mark with the count stays beside the face. Hovering or
  opening the notch doesn't clear it; only the wait ending does.
- In the Agents tab waiting sessions come first, the longest waiting on top, with "Needs you"
  and how long they have waited. Clicking one opens it, as for any other session.

**Non-goals:** answering from the notch, showing the question, a separate setting, knowing
whether the session is already on screen.

## Approaches
- **Chosen: the `status` in `~/.claude/sessions/*.json`**, which the app already follows. It is
  `waiting` while a question is open and goes back to `busy` on the answer (checked with Claude
  Code 2.1.353). Nothing to install and nothing polled, but the format is undocumented.
- Claude Code hooks: documented, but they mean editing the user's configuration and adding a
  channel into the app.

## Rules
- A wait is announced once. One already going on at the first look gets the mark only.
- If the wait ends within the 5 s, the announcement goes too.
- Priority: below a failed build, above review requests, passed builds and "Done".
- Room beside the face is short: while sessions both work and wait, the "done" check mark is
  held back, and returns afterwards if the notch hasn't been looked at.
- The Agents switch in Settings turns all of it off. With the face off there is no band, so
  only the announcement shows.
- Only the status is read. `waitingFor` and the conversation are not.
