# 0008: Apps give their menus to the menu bar over a socket

Status: Accepted, 24 December 2026

## Context

The menu bar shows the menus of the app in front. labwc tells a panel which window is in front, with its title and the name it gives itself, but any program can give itself any name. No protocol in labwc 0.8.3 carries menus. An agent's programs will have windows too (ticket 024), so what a program says about itself cannot be trusted.

## Decision

The menu bar listens on a Unix socket, `marrow-menu-bar`, in the person's runtime folder. Only the person's account can open it, so agent accounts cannot.

**What an app sends.** One message holds whether its window has the keyboard, and all its menus in Blood's own menu format. The shared window code sends it when either changes. The bar sends back which line the person picked, with the number of the menus that they saw. An app ignores a pick from menus that it has changed since. If a line is off by the time the pick arrives, nothing happens. An open menu shuts when the app's menus change, so that a press cannot land on another line than the person aimed at.

**Who is asking.** The bar asks the kernel which program is at the other end, and lets in only programs from the folder it is in itself, `/opt/marrow/bin`. The name in the bar comes from the program's file, never from a message. An app checks the bar in the same way before it sends anything. Both sides also check that the other runs under the person's account, and that the file at that path is the one that runs. A lock file makes sure that only one bar runs.

**Limits.** A message has at most 16 KiB. The bar shows at most 8 menus of 40 lines, cuts long words, and cleans them as it does an agent's words. It lets in 16 programs at once, and keeps four more places for the key that opens the menus. It never waits for any of them. It hangs up on one that sends something wrong, says nothing for two seconds after it connects, or leaves a pick untaken for two seconds.

**Other programs.** An app without menus shows only its name. For a program that does not connect, such as a Linux app or an agent's own, the bar shows no name and no menus.

**Keyboard.** Ctrl+F2 opens the first menu. F10 is more usual, but programs in a terminal use it. The bar waits a tenth of a second before it opens the menu, so that an app that has just come to the front can say so. If the app before it hangs in that moment, its menus open instead, under its own name.

**Below the bar.** The bar's shadow falls on the windows under it, and clicks there belong to them. Blood has no setting for that, so `vm/blood.patch` adds one, `only_zone`: the panel takes clicks only in the strip that it reserves.

## Consequences

- An agent's program cannot pose as Marrow or as another app, and cannot reach the bar at all.
- A hostile program that already runs as the person can get round the check, for example by starting a Marrow program with code of its own loaded. It could then show menus under that app's name. It can already do more than that as the person. For the same reason we do not use the kernel's process handles (pidfd), which would close only one of the ways round.
- An app whose menus change all the time cannot keep a menu open.
- Apps need the right to call C, because Blood's own way to connect to a socket waits when the bar is busy. They use it for that one call.
- We carry `only_zone` in our copy of Blood until Blood has something like it.
- The person cannot see in the bar which Linux app is in front. Its title bar still says so.
- When the built-in apps connect to the control service ([0004](0004-one-control-service.md), ticket 024), that socket could carry the menus too. This one would then go.
