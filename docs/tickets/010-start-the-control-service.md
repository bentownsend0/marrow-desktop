# 010: Start the control service

Track: Desktop  
Needs: 012  
Reviews: Code, security

## Why

Every agent request goes through it, so it comes before any action.

## Do

- Write the bridge: MCP over standard input and output, forwarding to a Unix socket. Its settings are in `vm/files/agents/bridge-service.conf`. It must end when its connection does, or it stays behind after an outside agent has gone.
- Write the message reader. Each connection gets its own process, under an account that shares nothing with the others.
- Before a message reader reads anything, have the control service take the caller's account from the kernel and tie the process to it, with a private channel for requests and replies.
- Close the connection and end its message reader together.
- Write the control service with one harmless action that returns the caller's agent name.

## Done when

- [ ] Claude Code and Codex can both connect, and each gets its own name back.
- [ ] A message reader cannot open the person's files, the compositor or the network.
- [ ] The control service refuses a request that does not come from a message reader it tied to an agent.
- [ ] With two agents connected, a message reader that a test has taken over cannot send a request as the other agent, read its replies or disturb its process.
- [ ] Malformed, oversized and slow messages do not crash or block the service.
