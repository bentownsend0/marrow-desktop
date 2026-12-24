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
- Decide what the Dock shows for a window that was opened for an agent. Today it believes what a window says about itself ([0010](../adr/0010-the-dock-learns-about-windows-from-the-compositor.md)).
- Offer both to agents as `screen.read` and `screen.shot`.

## Done when

- [ ] Claude Code and Codex can both open a test window and read it.
- [ ] An agent cannot read the tree, title or picture of a window that is not its own, even when windows overlap.
- [ ] A window that moves to a file or folder outside the agent's grants disappears from its view at once. Test this with a made-up grant until ticket 020 adds real ones.
- [ ] A window that shows granted and other files together, such as search results, counts as not granted. A tree or picture made before the window changed is never sent afterwards.
- [ ] The agent lane, the approval prompt, the activity view and old versions of a folder cannot be opened, shared or read.
- [ ] An agent account cannot connect to the windows' socket.
