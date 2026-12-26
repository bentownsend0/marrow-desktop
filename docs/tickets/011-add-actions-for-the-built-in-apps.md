# 011: Add actions for the built-in apps

Track: Desktop  
Needs: 008, 022, 025  
Reviews: Code, security, owner

## Why

This is how agents do work.

## Do

- Offer actions for windows, Terminal and Settings. File changes come from ticket 039.
- List every action in one table with the check that decides its effect.
- Offer only appearance and wallpaper in Settings, plus a way to ask for a grant or an address.
- Show agents the picture that Files previews. It is missing in what `screen.shot` returns today ([ADR 0011](../adr/0011-agents-see-windows-through-the-control-service.md)).

## Done when

- [ ] An action that is missing from the table is refused.
- [ ] Every action has a test for allowed and for not granted. Every sensitive action also has a test for approved, refused and expired.
- [ ] An agent that asks for a grant gets nothing until the person approves.
- [ ] No action can give direct access, allow any website, allow agents after Stop, add an agent or a key, or change the log.
