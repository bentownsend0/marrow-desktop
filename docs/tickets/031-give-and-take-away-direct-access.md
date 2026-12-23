# 031: Give and take away direct access

Track: Desktop  
Needs: 019, 025, 026, 030  
Reviews: Code, security, design, accessibility, owner

## Why

Agents do their best work, coding above all, with their own tools. Giving and taking away come together, so that there is never a version that can only give.

## Do

- Add a "Direct access" choice to a folder grant in Settings, off by default. Say what changes: reads are not logged, deletes do not ask, and only what a snapshot caught can be put back.
- Warn in the same place that tools the person runs in that folder, such as Git, build scripts and editors, can run what the agent wrote with the person's own rights, even after Stop.
- Prepare the folder (ticket 028) and take the first snapshot (ticket 030). Then show the folder in the agent's account and nothing else, as the [isolation test](../research/isolation.md) does.
- Set the mount up in a place only the system can open. Before the agent starts, check that it ignores set-ID programs and device files and maps only the person and this agent.
- Take direct access away when the person removes it, on Stop, when a snapshot fails and when the agent makes a volume in the folder. Use the steps from ticket 026, then take the folder away. "Still stopping" stays until that is done.
- Count every file in the folder as marked until the person clears it, and never run one from Marrow.

## Done when

- [ ] Claude Code and Codex can each search, edit, test and commit in a granted project with their own tools.
- [ ] Tests from the agent account fail to reach anything outside the folder, reach a snapshot, use a device file, or leave a program that runs with another account's rights. A third account cannot reach the mount.
- [ ] A mount with a wrong setting, a failed snapshot or a volume inside the folder each prevent direct access.
- [ ] Taking it away ends agents that are starting, working, detached or holding a file open. The folder is gone from the account before Settings says so.
- [ ] After Stop, a write that the disk had already begun may finish, and nothing after it does. Until then "Still stopping" stays, and agents cannot be allowed until the process is gone and the folder has been taken away. The test puts the folder on a disk that delays writes (the kernel's `dm-delay`). The agent writes with direct I/O into a file that Btrfs overwrites in place, so the test knows where on the disk the data goes. The test presses Stop once the kernel reports a write to exactly that place (its `block_bio_queue` event) and the agent's process is waiting for it, and then waits for the disk.
- [ ] After a restart, an agent gets back only the folders it is still granted.
- [ ] Files opens a marked file as a preview, and opening the folder in Files, the Dock or the timeline runs nothing in it, Git hooks included.
