# 041: Let agents see their windows of Files

Track: Desktop  
Needs: 020  
Reviews: Code, security, owner

## Why

An agent sees a window only while every file and folder in it is granted to it ([ADR 0011](../adr/0011-agents-see-windows-through-the-control-service.md)). Files does not say yet what it shows, so agents cannot open it.

## Do

- Let Files tell the control service every path it shows, also the folders in the sidebar, and leave out of an agent's sidebar what it was not granted. Only then put Files in the list of apps that an agent can open.

## Done when

- [ ] An agent sees its own window of Files while that shows only its grants, also in the sidebar, and not while the window shows anything else. The sidebar that a person sees always has Home, which no agent is ever granted.
