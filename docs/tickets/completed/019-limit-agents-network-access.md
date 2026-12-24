# 019: Limit agents' network access

Track: Desktop  
Needs: 012  
Reviews: Code, security, owner

## Why

An agent that has read something private must not be able to send it anywhere it likes.

## Do

- Block all network traffic from agent accounts except to a local proxy.
- Allow only the listed addresses in the proxy, each with its port. Use an existing proxy, not our own.
- Tie each connection to the agent account it comes from in a way the agent cannot change, such as a port of its own that only that account can reach.
- Check the address and port before looking up the name. Refuse results that point to this computer or its local network, and connect to the result that was checked.
- Close open connections when an address is removed.
- Add a ready-made list for coding (code hosts and package sites) and an "any website" choice. Both are off by default.
- Record refused addresses for the activity log.

## Done when

`vm/check-network.sh` tests all of this on every `make vm-check`, with servers and names of its own. [ADR 0009](../../adr/0009-one-proxy-for-each-agent.md) explains the design.

- [x] By default, Claude Code and Codex can each reach their model provider and nothing else. An outside agent's account reaches nothing. Claude Code 2.1.357 and Codex 0.180.0 were also run once by hand as installed agents, with a made-up key. Each got an authentication error from its provider. The proxy refused what else they asked for: downloads.claude.ai and a Datadog address for Claude Code, and ab.chatgpt.com, files.openai.com, github.com and api.github.com for Codex.
- [x] Tests from the agent account fail to reach an unlisted address over IPv4 and IPv6, other local ports, and a name that points to a local address. The last two fail even with "any website" on.
- [x] Looking up a name outside the proxy fails, and a refused address causes no lookup.
- [x] A name whose answer changes between lookups, over IPv4 or IPv6, never leads to a local address.
- [x] One agent cannot use another agent's list.
- [x] Removing an address ends a connection that is already open.
