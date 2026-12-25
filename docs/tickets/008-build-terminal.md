# 008: Build Terminal

Track: Desktop  
Needs: 004  
Reviews: Code, security, design, accessibility

## Why

Blood's `bterm` already solves the hard parts.

## Do

- Embed Blood's `ui.terminal` package in our window and theme.
- Add tabs, copy, paste and font size. Extend the shared tabs with a button for a new tab and one that closes a tab.
- Text that a program prints must never reach the clipboard or open anything by itself. Only the person's own Copy, Paste and Ctrl+click do that.
- Never let an agent open Terminal: it stays off the list of apps for agents. Tabs of agents are [ticket 036](036-add-agents-tabs-to-terminal.md).

## Done when

- [ ] `vim`, `htop` and a colour test display correctly.
- [ ] A program that asks for the clipboard changes nothing in it, and a paste that could run commands asks first.
- [ ] Closing a tab or the window ends the programs in it.
- [ ] Each window sends its tree, and the tree names every control.
- [ ] Everything works from the keyboard, with a visible focus ring.
