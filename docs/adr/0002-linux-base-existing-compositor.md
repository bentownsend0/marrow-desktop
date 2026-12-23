# 0002: Linux base with an existing compositor, Blood for everything else you see

Status: Accepted, 23 December 2026

## Context

We want as much Blood as possible. Blood's `pkg/ui` can already draw panels fixed to a screen edge, app windows and text on Linux. The [graphics test](../research/graphics.md) confirmed this under labwc. I found nothing in it for writing a compositor: no display mode setting, input devices or Wayland server.

Three visible things belong to the compositor when Blood runs on Linux:

- Title bars. Blood's Linux windows ask the compositor to draw them.
- Blur behind a translucent surface. An app cannot read the pixels of the windows behind it, labwc does not blur, and Blood's own blur works only on macOS.
- Window movement, stacking and animation.

## Decision

Use Debian 13 on arm64 as the base and labwc as the compositor for the first milestone. labwc is a small stacking compositor built on wlroots, supports panels, and lets us theme its title bars.

Put the person's home on Btrfs. Its snapshots let the person undo what an agent did ([0005](0005-agent-permissions.md)).

Write these in Blood: menu bar, Dock, wallpaper, agent lane, Files, Terminal, Settings, approval prompt, activity view, control service and bridge.

After the first milestone, build a compositor in Blood on top of the wlroots C library. Ticket 018 tests whether that works. It normally comes after the milestone. Bring it forward if ticket 003 finds that labwc cannot draw the chosen direction, or ticket 013 finds that it cannot protect the approval prompt.

## Consequences

- We get a working desktop without first solving graphics drivers and input.
- Until we own the compositor, title bars are limited to what labwc's theme allows, and panels cannot blur the windows behind them. A panel can draw a copy of the wallpaper that was blurred ahead of time.
- labwc and its configuration are replaceable. Apps must use standard Wayland protocols and never call labwc directly.
