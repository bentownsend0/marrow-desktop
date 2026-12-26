# 041: Let agents see their windows of Files

Track: Desktop  
Needs: 020  
Reviews: Code, security, owner

## Why

An agent sees a window only while every file and folder in it is granted to it ([ADR 0011](../../adr/0011-agents-see-windows-through-the-control-service.md)). Files does not say yet what it shows, so agents cannot open it.

## Do

- Let Files tell the control service every path it shows, also the folders in the sidebar, and leave out of an agent's sidebar what it was not granted. Only then put Files in the list of apps that an agent can open.

## What was built

- An administrator gives an agent the app with `sudo marrow-agent apps NAME add files`, and folders as before. The agent's window opens at the first granted folder that is still there.
- In that window the sidebar has the granted folders in place of the person's.
- Files names each path on show together with the granted folder that it went in from, and the control service compares both with what is granted at that moment. How it works is in [ADR 0011](../../adr/0011-agents-see-windows-through-the-control-service.md).
- The rules for granted folders moved to `pkg/folders`, so that Files and the files worker use the same ones.
- When a grant is added or taken back, the window follows within a second. The control service checks the grants itself for every answer, so an agent never sees more in that second.
- A picture that Files previews is missing in what `screen.shot` returns. Ticket 011 adds it.
- The sidebar does not scroll, so with more than about 14 granted folders the last ones are out of sight.

## Done when

- [x] An agent sees its own window of Files while that shows only its grants, also in the sidebar, and not while the window shows anything else. The sidebar that a person sees always has Home, which no agent is ever granted.
