# 007: Build the Files browser

Track: Desktop  
Needs: 024  
Reviews: Code, security, design, accessibility

## Why

The test task happens mostly here. This ticket covers looking at files. Ticket 023 covers changing them.

## Do

- Show a sidebar, a list view and an icon view.
- Open files and folders, and preview text and images. A file marked as written by an agent opens only as a preview and never runs.
- Open with Enter or a double click, scroll the shared list so that it can hold 10,000 files, and add a folder icon to the shared icons.
- When a line of the menus works on one file, the menus must count as new as soon as it works on another, also when both files have the same name. Today they count as new only when a word in them changes ([0008](../adr/0008-apps-give-their-menus-to-the-menu-bar.md)).
- Build it as the program `files`. The Dock shows Files and the Bin once that program is installed, and starts `files bin` for the Bin. The Bin runs beside Files, so the Dock must also learn which window is the Bin ([0010](../adr/0010-the-dock-learns-about-windows-from-the-compositor.md)).
- Keep list, read and search in a library that ticket 020 can call.
- Write a script that makes a folder of 10,000 empty files, with names from 1 to 200 characters long.

## Done when

- [ ] At 1280x800 and 1x in the virtual machine, that folder shows its first rows within 500 ms. While it scrolls, the median frame is 20 ms or less and the 95th percentile is 33 ms or less. These are targets, set a little above what the [graphics test](../research/graphics.md) measured for 24 rows.
- [ ] Tests cover odd names, links that leave the folder and missing permissions.
- [ ] Devices, pipes and sockets are listed but never opened. Tests on a pipe show that Files does not hang.
- [ ] Each window sends its tree, and the tree names every control.
- [ ] Everything works from the keyboard, with a visible focus ring.
