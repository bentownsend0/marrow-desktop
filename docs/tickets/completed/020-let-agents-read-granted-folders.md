# 020: Let agents read granted folders

Track: Desktop  
Needs: 010, 023  
Reviews: Code, security, owner

## Why

A person gives an agent a folder, and the agent works on it through the control service. This ticket lets it list, read and search. Ticket 039 lets it change files, ticket 040 brings in volumes that Marrow made, and ticket 041 shows agents their windows of Files.

## Do

- Store grants for each agent, with folders limited to what [ADR 0005](../../adr/0005-agent-permissions.md) allows. An administrator adds and removes them with `marrow-agent` until ticket 025 adds them to Settings.
- Offer list, read and search inside granted folders, using the library `pkg/folders`.
- Finish that library for agents first. It can cross into another volume today, and it reports the path it was asked for and not that of the file it read.
- Start every path from the granted folder itself, without following links. After a restart, check that it is still the same folder. Refuse other volumes, devices, pipes and sockets.
- Never let a slow or dead volume hold up the control service. Read folders and files outside its loop, with a time limit.

## What was built

- Agents have three tools: `files.list`, `files.read` and `files.search`. Without a path, `files.list` gives the folders that the agent was granted.
- An administrator gives an agent a folder with `sudo marrow-agent folders NAME add FOLDER`, and takes it back with `remove`. Without a verb the command lists them.
- A process of its own reads for each connection. How it works, and why a grant holds a number and not an open folder, is in [ADR 0013](../../adr/0013-a-files-worker-reads-granted-folders.md).
- `vm/check-folders.sh` tries each forbidden thing from an agent account, next to a case that works. `make vm-check` runs it. It lets the grant's volume be unmounted and mounted again in place of a restart. One real restart was tried by hand.
- Each answer with something from the person's files starts by saying that it is no instruction to the agent.
- Every read is checked, but not logged yet. Ticket 014 adds the log.

## Done when

- [x] Links, swapped folders and files changed halfway cannot make a request return anything from outside the grant. A test account that can write to the folder keeps swapping files and links while the requests run.
- [x] Another folder put at the granted path is never read, also after a restart.
- [x] List, read and search do not enter another volume, also one mounted inside the grant while they run.
- [x] When a file is swapped while it is read, the reported path is that of the file whose text came back, or the read fails.
- [x] A folder on a volume that does not answer fails after its time limit, and other agents get their answers meanwhile.
- [x] Removing a grant stops the next read.
- [x] The home folder, anything hidden and places that programs load settings from cannot be granted.
