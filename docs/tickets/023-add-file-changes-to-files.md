# 023: Add file changes to Files

Track: Desktop  
Needs: 007  
Reviews: Code, security, design, accessibility

## Why

People need to change files as well as look at them.

## Do

- Create, edit, rename, move, bin and restore. An edit keeps the version from before.
- Keep these operations in a library that ticket 020 can call. Files itself needs no editor.

## Done when

- [ ] No operation overwrites or removes a file without a way back.
- [ ] Tests cover odd names, name clashes, links that leave the folder, a full disk and missing permissions.
- [ ] Everything works from the keyboard, with a visible focus ring.
