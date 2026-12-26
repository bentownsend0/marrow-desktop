# 024: Let agents see their own windows

Track: Desktop  
Needs: 004, 010  
Reviews: Code, security

## Why

Agents need to see what they are working on, and nothing else.

## Do

- Connect the shared window code from ticket 004 to the control service, over a socket in the person's session that agent accounts cannot open.
- Have each window send its title, its screen tree, a screenshot it draws itself and the file or folder it shows. Leave screenshots off if drawing them does not work.
- Let the control service open a window for an agent, and keep a record of whose it is.
- Decide what the Dock shows for a window that was opened for an agent. Today it believes what a window says about itself ([0010](../../adr/0010-the-dock-learns-about-windows-from-the-compositor.md)).
- Offer both to agents as `screen.read` and `screen.shot`.

## What was built

- An agent can open an app, list its own windows, read what one shows, take its picture and close it. The tools are `screen.open`, `screen.read`, `screen.shot` and `screen.close`. How it works, and why, is in [ADR 0011](../../adr/0011-agents-see-windows-through-the-control-service.md).
- An administrator gives an agent an app with `sudo marrow-agent apps NAME add APP`. The gallery is the only app that can be given so far, and the command refuses any other. Files joins it with ticket 041. Terminal stays out, because a window of it runs programs as the person.
- Every file and folder counts as not granted until ticket 041 compares windows with the grants. So a window that shows one is hidden from its agent.
- On the desktop such a window starts minimised and does not take the keyboard, its title names the agent, and the Dock gives it an item of its own in the agent colour.
- Claude Code 2.1.357 and Codex 0.180.0 each opened the gallery over SSH, read it, took a picture and closed it. A small program stood in for the model, because the virtual machine has no account. The rest is in `vm/check-windows.sh`, which `make vm-check` runs.
- Codex 0.167.0 does not work. It speaks an older version of MCP than the control service.

## Done when

- [x] Claude Code and Codex can both open a test window and read it.
- [x] An agent cannot read the tree, title or picture of a window that is not its own, even when windows overlap. An app draws only its own window, so nothing in front of it can be in the picture.
- [x] A window that moves to a file or folder outside the agent's grants disappears from its view as soon as the control service hears of it. Test this with a made-up grant until ticket 020 adds real ones.
- [x] A window that shows granted and other files together, such as search results, counts as not granted. A tree or picture from before a change, or a list that the change made wrong, is never sent once the control service has heard of the change. An answer counts as sent when the service has handed all of it to the agent's message reader, and one that is only partly sent never reaches the agent.
- [x] The agent lane, the approval prompt, the activity view and old versions of a folder cannot be opened, shared or read. None of them exists yet, and an app that is not on the list is refused.
- [x] An agent account cannot connect to the windows' socket.
