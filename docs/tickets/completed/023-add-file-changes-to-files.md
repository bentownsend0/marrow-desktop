# 023: Add file changes to Files

Track: Desktop  
Needs: 007  
Reviews: Code, security, design, accessibility

## Why

People need to change files as well as look at them.

## Do

- Create, edit, rename, move, bin and restore. An edit keeps the version from before.
- Keep these operations in a library that ticket 020 can call. Files itself needs no editor.

## What was built

- The library `pkg/folders` makes folders and files, renames, moves, edits, bins and puts back. None can overwrite a file. If a name is in use the operation fails, except that the Bin and the kept versions take the next free name. Ticket 020 can call it.
- An edit puts the new file in place in one step. The version from before goes to a folder that the caller chooses, and the caller gets its name there. Nothing calls it yet. Before agents may, ticket 020 has to add the steps of ADR 0005, and the old file's group, list of rights and attributes.
- The Bin is the one that other Linux desktops use (`Trash` in `XDG_DATA_HOME`, or else in `~/.local/share`), so they show the same files. It shows where each file came from, and hidden files too. A Bin that has a link on its path or belongs to somebody else is not used. Put Back goes only to the place on show: if another program has changed the note meanwhile, nothing moves. Files does not change the notes themselves.
- Files makes new folders, renames, moves, bins and puts back, from its File menu and with keys. To move a file, choose Move, go to the folder and choose Move Here. An edit is only in the library, because Files has no editor.
- Files cannot empty the Bin, copy, undo or move to another disk yet. On a full disk nothing can go to the Bin, because the note that says where it came from does not fit. The file then stays where it is, and Files says so.
- A change waits for the disk, and the window stands still meanwhile. That matters on a slow disk only. Network disks need it to run beside the window, and Marrow has none yet.

## Done when

- [x] No operation overwrites or removes a file without a way back.
- [x] Tests cover odd names, name clashes, links that leave the folder, a full disk and missing permissions.
- [x] Everything works from the keyboard, with a visible focus ring.
