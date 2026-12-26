# 015: Run the milestone task

Track: Desktop  
Needs: 005 to 014, 019 to 031, 033, 036, 039 to 041  
Reviews: Code, security

## Why

This proves the milestone.

## Do

- Write a script that makes the 12 receipts from [receipts.csv](../spec/receipts.csv) and checks the result against it.
- Run the receipts task from the [spec](../spec/first-milestone.md) with an outside agent and an installed agent.
- Run the coding task from the spec with an installed agent and direct access.
- Record all three.

## Done when

- [ ] In both receipts runs the script finds the expected names, contents and totals, the copy in the Bin and the desktop in dark.
- [ ] In both logs there is a command run in the agent's own Terminal tab, a Settings change, and an approval that came before the move to the Bin. The logs match what happened.
- [ ] In the coding run the test passes, the timeline shows the changed files, and the folder goes back to how it was, `.git` included.
- [ ] Both ways of deleting have been run: through Marrow the file stays until the person approves, and with direct access it goes at once and comes back from a snapshot.
- [ ] A table lists every rule in [ADR 0005](../adr/0005-agent-permissions.md) with the test that attacks it, both from the agent account and over SSH.
- [ ] Every line under "What must be true" in the spec has evidence. For the keyboard, that is one run through every built-in app, the activity view, the approval prompt and Stop without a pointer.
