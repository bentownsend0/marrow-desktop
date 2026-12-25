# 036: Add agents' tabs to Terminal

Track: Desktop  
Needs: 008, 012, 024  
Reviews: Code, security, design, accessibility

## Why

The person can then watch an installed agent such as Claude Code at work, next to their own tabs.

## Do

- Support tabs that run under an agent account and inside the agents' control group, clearly marked. Only that agent can read or use them. Start one with `sudo marrow-agent start NAME NUMBER`, where NUMBER is the terminal's in `/dev/pts`. Open a new terminal for each tab, because systemd gives it to the agent for good. Let no program of the person's have it open: `marrow-agent` refuses a terminal that a program runs in, but cannot see one that a program only reads and writes.
- Show the tab as ready only when its shell has the terminal. `marrow-agent start` can return just before that.

## Done when

- [ ] An agent tab reports the agent account from `id`.
- [ ] An agent cannot read or type into the person's tabs or another agent's.
- [ ] Closing an agent's tab, and Stop, end everything that runs in it.
- [ ] The mark is there in light and dark, in the tree, and without colour.
