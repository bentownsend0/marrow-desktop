# 021: Build the activity view

Track: Desktop  
Needs: 014  
Reviews: Code, security, design, accessibility

## Why

The person needs to see what an agent did without reading a log file.

## Do

- Show the activity log in order, with the time, agent, action, what it affected and the result.
- Filter by agent.
- Open it from the Dock, the menu bar indicator and a shortcut.

## Done when

- [ ] After a scripted run it shows every step in order, including a refused request.
- [ ] It stays usable with 10,000 entries.
- [ ] No agent can open it, read it or see it in a screen tree.
- [ ] Agent-supplied text cannot look like Marrow's own.
- [ ] Everything works from the keyboard, with a visible focus ring.
