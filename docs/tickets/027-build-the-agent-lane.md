# 027: Build the agent lane

Track: Desktop  
Needs: 013, 014, 025  
Reviews: Code, security, design, accessibility

## Why

It is where the person asks for things to be done and sees how they are going.

## Do

- Slide it in from the right over the windows, and out again, from the menu bar indicator or a shortcut. It does not move windows.
- List tasks, the current one first. Each task keeps its request, agent, windows and folder.
- Start a task from a text field with a choice of installed agent. An outside agent gets one task for each connection. The control service gives every request its task.
- Show the notice and the approval prompt from ticket 013 inside the lane when it is open, and under the menu bar when it is not. Opening or closing the lane closes an open prompt and leaves the notice.
- Let the person share a window with a task, see which are shared, and stop sharing.

## Done when

- [ ] The lane opens and closes within 200 ms, and without movement when reduced motion is on.
- [ ] Hiding the lane never hides that an agent is working or waiting.
- [ ] Every test from ticket 013 passes in both places, under labwc, before the lane shows a real request.
- [ ] A request started in the lane runs in Claude Code and in Codex.
- [ ] Tasks survive a restart.
- [ ] Agent-supplied text cannot look like Marrow's own.
- [ ] Everything works from the keyboard. Closing the lane returns the keyboard to where it was.
