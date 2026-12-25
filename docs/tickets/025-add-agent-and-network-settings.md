# 025: Add agent and network settings

Track: Desktop  
Needs: 009, 019, 020  
Reviews: Code, security, design, accessibility, owner

## Why

The person decides which agents exist and what each one can reach.

## Do

- Add or remove an agent, and add an outside agent's key. Ask which program an installed agent runs, and write it to `start` in its workspace, which `marrow-agent-run-NAME.service` runs.
- Create, change and remove grants for apps and folders.
- Give Settings a narrow way to call `marrow-agent add`, `remove`, `addresses` and `apps`, which only an administrator may call now, so that no other program of the person can use it to widen a list.
- Add and remove network addresses for each agent, one at a time or as the ready-made list for coding, or allow any website. Say that the code hosts in the list accept uploads, so an agent could publish what it has read. Warn that any website removes the limit altogether, and say that removing an address closes all of the agent's open connections.
- Ask for the administrator password before an agent can reach more: another app, another address, the list for coding, or any website. Taking one away needs no password.
- State on the grant screen where granted content goes and that the agent uses the person's plan with its provider.

## Done when

- [ ] Using only Settings, the person can add an agent, grant it an app and a folder, and allow an address. A request that was refused before then works.
- [ ] No app or address is added without the administrator password, whichever program of the person asks.
- [ ] Changing or removing a grant or an address takes effect on the next request.
- [ ] All of it survives a restart.
- [ ] Settings refuses a folder that [ADR 0005](../adr/0005-agent-permissions.md) does not allow, and says why.
- [ ] Everything works from the keyboard, with a visible focus ring.
