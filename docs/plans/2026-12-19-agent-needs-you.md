# Agent needs you: implementation plan

**Spec:** `docs/specs/2026-12-19-agent-needs-you-design.md`

1. `Agents/AgentSessions.swift` (pure): `AgentSession.state` (`idle`, `running`, `waiting`)
   in place of the stored `isRunning`; `AgentLists.live` puts waiting sessions first;
   `AgentWatch.newlyWaiting(in:)`. Tests: `AgentSessionTests` (order, announced once, already
   waiting at the first look, closed while waiting, waiting again).
2. `LiveActivity.agentsWaiting(count:)`: priority after `ciFailed`, wide wings, alert face.
   Tests: the priority and the mood.
3. `AgentService`: `waitingCount`, the announcement, and clearing it when the wait ends.
   Test: a session file going busy, waiting, busy.
4. `UI/Wings.swift`, `UI/RunningBand.swift`, `AgentsTabView`, the Settings caption.
   Test: which marks fit beside the face.
5. `scripts/test.sh`, a bundled build watched with a real waiting session, README.
