# 008: Build Terminal

Track: Desktop  
Needs: 012, 024  
Reviews: Code, security, design, accessibility

## Why

Blood's `bterm` already solves the hard parts.

## Do

- Embed Blood's `ui.terminal` package in our window and theme.
- Add tabs, copy, paste and font size.
- Support tabs that run under an agent account and inside the agents' control group, clearly marked. Only that agent can read or use them.

## Done when

- [ ] `vim`, `htop` and a colour test display correctly.
- [ ] An agent tab reports the agent account from `id`.
- [ ] An agent cannot read or type into the person's tabs or another agent's.
- [ ] Each window sends its tree, and the tree names every control.
- [ ] Everything works from the keyboard, with a visible focus ring.
