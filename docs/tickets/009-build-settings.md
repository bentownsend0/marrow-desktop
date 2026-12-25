# 009: Build Settings

Track: Desktop  
Needs: 024  
Reviews: Code, security, design, accessibility

## Why

People need to change how the desktop looks. Ticket 025 adds the pages that control agents.

## Do

- Add Appearance and Wallpaper pages.
- Apply a change to every open app at once, and to the title bars, which the compositor draws. They stay light today.

## Done when

- [ ] Changing light, dark and wallpaper works, and survives a restart.
- [ ] Each window sends its tree, and the tree names every control.
- [ ] Everything works from the keyboard, with a visible focus ring.
