# 009: Build Settings

Track: Desktop  
Needs: 024  
Reviews: Code, security, design, accessibility

## Why

People need to change how the desktop looks. Ticket 025 adds the pages that control agents.

## Do

- Add Appearance and Wallpaper pages.
- Apply a change to every open app at once, and to the title bars, which the compositor draws. They stay light today.

## What was built

- `apps/settings` has two pages, Appearance and Wallpaper. A choice counts at once, without a button to confirm it.
- The choice is in `~/.config/marrow`: `look`, with the look and the path of the wallpaper, and a copy of the picture. There are two places for the copy, `wallpaper-1.jpg` and `wallpaper-2.jpg`, which take turns. So a full disk leaves the old choice whole. Two windows of Settings do not undo each other: each saves only what was picked in it. Files, Terminal, the menu bar, the Dock and the wallpaper look at `look` about 60 times a second and change when it does. No service has to run for that.
- The apps read a copy, so the wallpaper stays when its file is moved, renamed or on a disk that is gone. The longer side of the copy is at most 2560 pixels.
- labwc draws the title bars and takes their colours from a theme. For dark, `vm/files/marrow-title-bars` links `~/.local/share/themes/Marrow` to the dark theme and has labwc read its files again. The wallpaper program runs it, because it is part of the session. An app may not call labwc ([ADR 0002](../../adr/0002-linux-base-existing-compositor.md)). A theme that the person put there themselves stays.
- Terminal also tells the programs in its tabs that light has become dark, if they asked to hear about that, as `vim` can.
- The list of wallpapers has the pictures that are directly in `~/Pictures`, without its subfolders. It looks at the first 2,000 files there, and says so when there are more.
- A photo that a phone stored on its side is shown on its side. Files does the same, because Blood does not read that part of a photo.
- An open menu, and the Dock while the keyboard is in it, keep the old look until they close.
- Agents see that Settings is open but nothing in it, because it shows the names of the person's pictures. It is not on the list of apps that they can open.

## Done when

- [x] Changing light, dark and wallpaper works, and survives a restart.
- [x] The tree of each window names every control.
- [x] Everything works from the keyboard, with a visible focus ring.
