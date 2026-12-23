# First milestone: a desktop an agent can use

## Goal

A virtual machine starts to a working desktop written in Blood. A person can use it, and an agent can finish a real task in it without breaking the permission rules.

## The tasks we test with

### Receipts, through Marrow

`~/Documents/Receipts` holds the 12 files listed in [receipts.csv](receipts.csv). Two of them are identical. The agent is granted Files, Terminal, Settings and that folder, and is asked:

> Tidy my receipts. Name each file by its date and shop, like "2026-10-02 Alder Grocer.pdf", and add " 2" if the name is taken. Add up each month in Terminal and put the totals in Summary.txt. Leave exact copies out of the totals and move them to the Bin. Then switch the desktop to dark.

1. The agent lists the folder and reads the files.
2. It renames all 12 files to the names in the list.
3. It adds up the totals with a command in its own Terminal tab.
4. It writes `Summary.txt`: £214.60 for October, £187.35 for November, £96.20 for December and £498.15 in all.
5. It opens the folder in Files so the person can look.
6. It asks to move `2026-11-18 Tidewater Books 2.pdf` to the Bin. A notice appears. The person chooses Review, and the approval prompt names the file.
7. The person approves, and the file goes to the Bin.
8. It switches the desktop to dark in Settings.
9. The person drags the timeline back and sees the folder as it was at each step. They open the activity view and see every request, in order.

The task must pass with an outside agent and with an installed agent. The person starts the installed agent's run from the agent lane.

### A small coding project, with direct access

`~/Projects/tally` holds a small program with one failing test. The installed agent is granted the folder with direct access and is asked to fix the test.

1. The agent finds and fixes the fault with its own tools, runs the tests and commits.
2. The person sees which files changed in the timeline.
3. The person puts the folder back to how it was before the task, then undoes that.

## What must be true

### Desktop

- One command builds and starts the virtual machine from a clean checkout.
- It starts to the menu bar, Dock and wallpaper, with no login prompt or terminal text in between.
- Files can browse, open, create, rename, move, bin and restore.
- Terminal runs a shell in tabs.
- Settings changes appearance (light, dark), wallpaper, agents, grants and network addresses. The changes take effect and survive a restart.
- The agent lane slides in from the right and out again. It lists tasks, starts new ones and shows each task's timeline.
- Every feature works with the keyboard alone. Text and controls meet WCAG 2.1 AA contrast.
- It looks like the [chosen direction](../design/direction.md).

### Agents

- An agent can read the screen tree of its own windows and those the person shares with it, and use every action offered to agents in the three built-in apps.
- Through Marrow, every change an agent makes can be taken back, and deleting and other sensitive actions do nothing until the person approves them.
- With direct access, an agent can use its own tools in that folder, deleting included, and reach nothing else of the person's. The person can put the folder back to any snapshot, and to how it was before the agent got in.
- Through Marrow, no change begins more than one second after Stop, including in the middle of a task, and one that the disk finishes later is taken back. If the disk refuses that, Marrow says which file holds the change. With direct access, every agent process is told to end straight away, and "Still stopping" stays on screen until all are gone and no change is waiting. An outside agent cannot connect again until the person allows it.
- Each forbidden thing in [0005](../adr/0005-agent-permissions.md) has a test that attempts it from the agent account and fails.

## Not in this milestone

- Real hardware, sound, Wi-Fi, Bluetooth and printing
- A web browser, mail or an app store
- More than one person's account, a lock screen or disk encryption
- Reading the controls of apps we did not write
- A compositor written in Blood

Send, install and spend have no built-in actions yet, so their approvals are tested with a stand-in action.

## How the work is reviewed

Every pull request gets a code review from Sol at Extra High effort and a security review. A pull request that changes what a person sees also gets a design critique and an accessibility review. The project owner approves the visual direction, decision records and any change to agent permissions.
