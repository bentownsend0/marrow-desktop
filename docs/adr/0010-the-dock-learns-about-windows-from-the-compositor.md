# 0010: The Dock learns about windows from the compositor

Status: Accepted, 24 December 2026

## Context

The Dock shows which apps run and brings them to the front. It needs a list of the windows, also those of Linux apps, which do not connect to anything of ours. It also starts apps, and somebody has to start the Dock itself, the wallpaper and the menu bar.

## Decision

**The list of windows** comes from labwc, over the protocol `wlr-foreign-toplevel-management` that it already offers to panels. Blood has no support for it, so the Dock speaks the few messages it needs itself, on a second connection to the compositor.

**Which app a window belongs to** is what the window says about itself, its app id. Blood gives every window the same one, so `vm/blood.patch` makes it `marrow.` and the name of the program's file. The Bin is a second Files beside the first, so the Dock starts it with a variable that adds `.bin`. Any program can claim any app id. The menu bar does not have to trust such a claim ([0008](0008-apps-give-their-menus-to-the-menu-bar.md)), because built-in apps connect to it. The Dock does, because labwc 0.8.3 does not tell a panel which program a window belongs to. Two windows belong to the same app only when their ids match to the letter.

**What the Dock shows.** Files, Terminal and Settings first, then the other apps that run, then a line with Activity and the Bin after it. A built-in app is there once its program is in the Dock's own folder, `/opt/marrow/bin`. An app that is not built in shows the first letter of its name and never the picture of a built-in app, unless it claims that app's id. The Dock keeps track of 256 windows at most, and ignores any beyond that.

**Starting an app.** A press on a built-in app that does not run starts it with `systemd-run` as a service of the person's session, such as `marrow-files`. It goes on when the Dock stops, its messages are in the journal under that name, and the name lets only one run. The Dock starts only the programs in its fixed list, and never something that a window named.

**The session.** The wallpaper, the menu bar and the Dock are services of the person's session, and systemd starts each again a second after it stops. labwc starts them when it starts.

**Keyboard.** Ctrl+F3 gives the keyboard to the Dock, and Escape gives it back to the window that had it. The key runs `dock keys`, which connects to a socket in the person's runtime folder. The connection itself is the message, and the Dock reads nothing from it. As with the menu bar, a second panel over the whole screen takes the keyboard while the person chooses.

## Consequences

- A program that runs as the person can claim to be Files. The dot under Files then shows although Files does not run, and a press brings that program's window to the front. It cannot make the Dock start anything. The menu bar shows no name for such a window, and the approval prompt (ticket 013) must not rely on the Dock.
- Agent accounts cannot reach the compositor of the person's desktop, so they cannot open such a window themselves. Ticket 024 must decide what the Dock shows for the windows it opens for agents.
- A Linux app cannot be started from the Dock, only brought to the front. There is no way to pin apps yet.
- A Linux app's name comes from its app id, so "org.example.text-editor" shows as "Text editor". The name is the app's own claim, cut to a fixed length, so two different apps can show the same name.
- We carry the change of the app id in our copy of Blood, next to `only_zone`, until Blood lets a program choose its own.
- With another compositor (ticket 018), the Dock needs the same protocol or a new source for its list.
