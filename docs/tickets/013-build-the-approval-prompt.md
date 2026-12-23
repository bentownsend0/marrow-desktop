# 013: Build the approval prompt

Track: Desktop  
Needs: 024  
Reviews: Code, security, design, accessibility, owner

## Why

Sensitive actions wait here for the person. This ticket builds the prompt with a test request. Ticket 022 connects it to real actions.

## Do

- Show a waiting request as a one-line notice under the menu bar, with a Review button. It never takes the keyboard. Make it possible to place the notice and prompt in the agent lane, which ticket 027 does.
- Announce the notice when it appears with `ui.Window.a11y_announce`. The program that shows it has to, because a shared control never sees the window. Blood's Linux host ignores the call so far, so check it with a screen reader.
- When the person chooses Review, draw the prompt above everything from the control service, and hold the keyboard until it is answered or closed.
- Show the agent account, the action and the full path of everything affected. Show the agent's reason separately, as a quote.
- Put the keyboard on the prompt and not on a button. Escape closes it and leaves the notice.
- Leave both out of the screen tree and screenshots.

## Done when

- [ ] Tests show an agent cannot see, answer or cover it. They include inherited sockets, input devices and an app using a virtual keyboard from the agent account.
- [ ] If labwc cannot pass those tests, ticket 018 comes next ([ADR 0002](../adr/0002-linux-base-existing-compositor.md)).
- [ ] A new request never takes the keyboard. A key held down, a key typed early and a click made before the prompt was visible answer nothing.
- [ ] With two requests waiting, an answer goes only to the one on show, even if the other arrives or expires at that moment.
- [ ] Long names, look-alike names, line breaks and right-to-left characters cannot hide what is affected.
- [ ] Both answers can be reached and given from the keyboard, with a visible focus ring.
