# 0012: A program of the session draws the approval prompt

Status: Accepted, 26 December 2026. It adds to [0005](0005-agent-permissions.md).

## Context

[0005](0005-agent-permissions.md) says that the control service draws the approval prompt. The control service has an account of its own, and the screen belongs to the person's session. To draw there itself, the service would need the person's screen, their keyboard and Blood's whole interface library. A bug in any of these would then be a bug in the program that guards the agents.

## Decision

**Who draws.** The program `prompt` draws the notice and the prompt. It runs as the person. The control service decides which questions there are, writes their text and carries out what was approved. The prompt shows a question and sends the answer back. It decides nothing else, and forgets its questions when it ends.

**How they meet.** systemd listens on a socket in the folder of the person's session, which agent accounts cannot open. The service connects when a question waits. systemd then starts `prompt` with that connection, and `prompt` ends with it. There is one prompt at a time. A second connection is closed at once, and the service tries again.

**What they say.** The service sends each question with a number that is higher than every one before it in the connection: the agent's name, the title, the words of the two answers, the agent's reason and the full path of everything affected. It also says when a question no longer waits. The prompt sends the number and yes or no. If it hears anything else, it ends, and nothing is answered. It takes at most 100 questions at once, each of at most 1 MiB, and paths only in full. Every text is UTF-8. A file name in Linux need not be, and the prompt could not show such a path in full, so the service refuses that request without asking. A service that stops halfway through a question leaves the prompt as it is, because the prompt trusts the service. `apps/prompt/waiting.blood` describes the bytes. The service must take an answer only for a question that still waits ([ticket 022](../tickets/022-carry-out-approved-actions.md)).

**What counts as an answer.** Only a press on one of the two answers, or Enter or Space on it, and only after the prompt has been on the screen with the keyboard for half a second. When something else takes the keyboard, that time begins again, however short it was. A key that is held down never counts, and neither does a press that began earlier. The keyboard starts on no button. If the question ends while it is on show, the prompt stays and its answers stop working, so that a press on its way lands on nothing else. The Review button opens only the question that its notice showed, also when that changes during the press. A question that was closed without an answer goes behind the others that wait.

**Names.** A path shows in full, over as many lines as it needs. A character that is invisible, turns the direction of the text, breaks a line or has no shape in our fonts shows as its code, such as `‹U+202E›`. So does a letter that looks like a letter of another alphabet used beside it. So does a space where a line ends. With several paths each has a number, so a name cannot pretend to be two. When the list is longer than the prompt, a line below it says how many files there are and that the list scrolls. The person can still answer without scrolling: a yes to 100 files would otherwise take a long scroll each time, and that teaches people to scroll without reading.

**The keyboard.** Ctrl+F4 opens the prompt. The key runs `prompt keys`, which connects to a second socket in the same folder. That can only open the prompt, not answer it. It opens the question that waits first when the key arrives. If the one on the notice ended a moment before, that is another one. The prompt shows all of it before it takes an answer.

**Above everything.** Both are panels on the highest layer that labwc has. A window over the whole screen does not cover them. labwc gives the prompt the keyboard for as long as it is open. The control service has no socket for windows of `prompt`, so no agent can open, read or photograph it ([0011](0011-agents-see-windows-through-the-control-service.md)).

## Consequences

- An agent account can neither reach the prompt nor the person's screen. `vm/check-prompt.sh` and `vm/check-agents.sh` try both, with a case beside each that works.
- A program that runs as the person can imitate the prompt, press its buttons with a virtual keyboard, or take its place at the socket. [0005](0005-agent-permissions.md) accepts this. It would be the same if the service drew the prompt, because labwc gives every program of the person a virtual keyboard.
- labwc is enough for this, so [ticket 018](../tickets/018-test-a-compositor-written-in-blood.md) can wait.
- If the prompt cannot start, no question can be answered and nothing sensitive happens.
- A word that is written only with Cyrillic letters which all look Latin shows as codes. So do Chinese, Japanese, Korean, Thai and Hindi names and emoji, because Marrow has no font for them yet. Hebrew and Arabic names do too, because Marrow draws them in the wrong order until [ticket 038](../tickets/038-draw-right-to-left-text.md).
- Blood's Linux host does not announce anything to a screen reader yet. The notice asks for it, and nothing is heard until Blood can do it.
