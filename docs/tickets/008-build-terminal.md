# 008: Build Terminal

Track: Desktop  
Needs: 012, 024  
Reviews: Code, security, design, accessibility

## Why

Blood's `bterm` already solves the hard parts.

## Do

- Embed Blood's `ui.terminal` package in our window and theme.
- Add tabs, copy, paste and font size. Extend the shared tabs with a button for a new tab and one that closes a tab.
- Support tabs that run under an agent account and inside the agents' control group, clearly marked. Only that agent can read or use them. Start one with `sudo marrow-agent start NAME NUMBER`, where NUMBER is the terminal's in `/dev/pts`. Open a new terminal for each tab, because systemd gives it to the agent for good. Let no program of the person's have it open: `marrow-agent` refuses a terminal that a program runs in, but cannot see one that a program only reads and writes.
- Show the tab as ready only when its shell has the terminal. `marrow-agent start` can return just before that.

## Done when

- [ ] `vim`, `htop` and a colour test display correctly.
- [ ] An agent tab reports the agent account from `id`.
- [ ] An agent cannot read or type into the person's tabs or another agent's.
- [ ] Each window sends its tree, and the tree names every control.
- [ ] Everything works from the keyboard, with a visible focus ring.
