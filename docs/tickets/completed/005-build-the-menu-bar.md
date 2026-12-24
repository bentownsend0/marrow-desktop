# 005: Build the menu bar

Track: Desktop  
Needs: 004  
Reviews: Code, security, design, accessibility

## Why

It names the current app, holds its menus and shows agent activity.

## Do

- Draw it as a floating glass panel at the top, over a copy of the wallpaper that is blurred ahead of time.
- Show the current app, its menus, network, sound and time. Sound waits: nothing in the virtual machine plays any yet.
- Extend the shared menu with what the menu bar needs: titles without a border, separators, shortcuts, disabled rows, and Left and Right to move between open menus.
- Leave a place on the right for the agent indicator and Stop from tickets 014 and 026.

## Done when

- [x] Windows never cover it when maximised.
- [x] Every menu opens and runs from the keyboard.
