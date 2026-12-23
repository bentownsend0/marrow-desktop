# 026: Add Stop

Track: Desktop  
Needs: 014, 022, 025  
Reviews: Code, security, design, accessibility, owner

## Why

The person must be able to end everything agents are doing at once.

## Do

- Add the Stop button and shortcut.
- Follow [ADR 0005](../adr/0005-agent-permissions.md). Refuse anything new first. Then save Stop, void approvals and cancel waiting changes, and end every process of every agent account and its connections, all at once. Then check that nothing is left.
- Give every change one last moment at which it can still be cancelled, and check for Stop there. Check once more when the disk has made the change, and take it back if Stop was pressed meanwhile. Stop never cancels that, because it only restores what the person saved. Ticket 020 limits how often it tries again, but not how long the disk takes.
- Make the same steps work for a single agent. Ticket 031 uses that to take away direct access.
- Say "Still stopping" until everything has ended and no change is waiting for the disk or to be taken back, and "Agents are stopped" after that.
- Add a way to allow agents again in Settings.

## Done when

- [ ] No change through Marrow begins more than one second after Stop, and by then every agent process that can end has ended, including detached ones, bridges started over SSH and anything outside the agents' control group.
- [ ] When saving Stop is made slow or fails in a test, agent processes end just as quickly.
- [ ] A test holds a change just before it takes effect, presses Stop and lets the change go on. The file stays as it was, and the log says the change was cancelled.
- [ ] The same holds for an edit, a new file and a move that the disk had already begun. A test puts the folder on a disk that delays its answers (the kernel's `dm-delay`), presses Stop while the change is waiting inside the kernel, and lets the disk answer more than a second later. "Still stopping" stays until then. Each change is taken back, a save that the person made meanwhile is kept, and the log says both. If the disk turns read-only instead, the person is told which file holds the change.
- [ ] The test holds the change and the step that takes it back at separate times. "Still stopping" stays on screen until the change has been taken back, or until Marrow has said which file it could not restore.
- [ ] Agents that start, sign in or connect at the same moment as Stop are refused or ended.
- [ ] An open connection through the proxy closes.
- [ ] An outside agent that connects again is refused until the person allows agents in Settings.
- [ ] Stop still holds after the control service or the machine restarts. If it cannot be saved, everything still stops and the person is told. If the saved state cannot be read, agents stay stopped.
- [ ] A process that cannot end yet keeps "Still stopping" on screen, and agents cannot be allowed until it is gone. A test holds one in place.
- [ ] The shortcut works while another app has the keyboard, and while the approval prompt is open.
