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

## What was built

- `apps/prompt` shows the notice and the prompt. The control service writes the questions and gets the answers over a socket ([ADR 0012](../../adr/0012-a-program-of-the-session-draws-the-approval-prompt.md)). Nothing connects to it yet, so nobody sees it on the desktop before ticket 022.
- Ctrl+F4 opens the prompt from the keyboard. Escape closes it, and the question waits behind the others.
- `notice` and `card` in `apps/prompt/ask.blood` draw the two, so ticket 027 can place them in the agent lane.
- The notice is announced, but Blood's Linux host does nothing with that yet. So it was not checked with a screen reader.
- `vm/check-prompt.sh` takes the place of the control service in a test machine and answers with a keyboard on the real desktop.
- labwc passed, so ticket 018 can wait.
- Hebrew and Arabic letters show as codes until [ticket 038](../038-draw-right-to-left-text.md).
- Two faults in shared controls are fixed here. In the Dock, Tab stopped on the invisible area beside the panel. In every list that scrolls, it stopped on the scroll bar.

## Done when

- [x] Tests show an agent cannot see, answer or cover it. They include inherited sockets, input devices and an app using a virtual keyboard from the agent account.
- [x] If labwc cannot pass those tests, ticket 018 comes next ([ADR 0002](../../adr/0002-linux-base-existing-compositor.md)).
- [x] A new request never takes the keyboard. A key held down, a key typed early and a click made before the prompt was visible answer nothing.
- [x] With two requests waiting, an answer goes only to the one on show, even if the other arrives or expires at that moment.
- [x] Long names, look-alike names, line breaks and right-to-left characters cannot hide what is affected.
- [x] Both answers can be reached and given from the keyboard, with a visible focus ring.
