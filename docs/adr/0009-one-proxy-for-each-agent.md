# 0009: One Squid for each agent

Status: Accepted, 24 December 2026

## Context

[ADR 0005](0005-agent-permissions.md) lets an agent reach only a local proxy with a list that the person controls. The proxy must know which agent a connection comes from, decide before it looks a name up, refuse answers that point to this computer or its local network, and connect to the answer it checked. [Ticket 019](../tickets/completed/019-limit-agents-network-access.md) asks for an existing proxy. An agent's sandbox has a network of its own without a way out.

## Decision

Use Squid from Debian. It covers both the list and the check of the answer. These do not:

| Proxy | Why not |
| --- | --- |
| tinyproxy | One list of ports for all names, and no check of the answer |
| nginx, HAProxy | They do not open tunnels (`CONNECT`) for clients in the versions Debian has |

Give each agent three parts:

- **A port in its own network.** systemd opens 127.0.0.1:3128 inside the agent's private network and keeps the other end outside. No program of ours runs in the sandbox, and the agent has nothing to choose or change. The port itself says which agent it is.
- **A relay.** `systemd-socket-proxyd` passes connections from that port to the agent's proxy, because Squid cannot use a port that systemd opened. It runs under an account of its own that can connect to nothing else.
- **A proxy.** Each agent has its own Squid with only its own list. So there is no rule about who may use which list that could go wrong, and ending one Squid closes one agent's connections. All of them run in `agents.slice`, so Stop ends them without asking.

Allow only `CONNECT`. Programs find the proxy through `HTTPS_PROXY`, which Claude Code and Codex follow.

Let the firewall have the last word. Squid refuses local answers, but it does not know this computer's own public addresses, and we do not want to depend on it using the same answer twice. So nftables refuses every local address to the proxy's account at the moment it connects. It also refuses an agent's proxy to everybody except the relay.

`marrow-agent` checks each address and writes the list as Squid settings that only root can change. A list with a mistake keeps Squid from starting, and then the agent reaches nothing.

## Consequences

- Each agent that uses the network costs about 12 MB of memory for Squid. It starts in under 0.1 seconds, at the first connection.
- Removing an address closes all open connections of that agent, not only those to the address. Squid cannot close them one by one. Programs connect again by themselves or show an error.
- An agent can use only programs that know `HTTPS_PROXY`. Git over SSH, plain HTTP and anything over UDP do not work.
- IPv6 stays closed, as it is for the whole machine. Before it opens, the firewall needs a rule for the local network, where IPv6 addresses are usually public ones.
- A local network that uses public IPv4 addresses, as some universities do, does not look local. "Any website" reaches it on port 443. This needs an answer before Marrow runs outside a virtual machine.
- An address can have any port, so the firewall lets the proxy's account connect to every port on public addresses. The rest of the machine keeps to HTTPS.
- All programs of one agent now share one private network, so they can reach each other's local ports. They run under one account and could already read each other's files.
- Refused addresses are in the system journal under the name of the agent's unit, which the agent cannot forge. The journal limits how many it keeps. An answer that only the firewall refuses is not among them, because Squid cannot tell it from a server that is down.
- A list says which server an agent may connect to, not what it asks that server for. The connection is encrypted, and the proxy does not look inside. So a server on the list that also serves other names, or passes requests on, can lead further than the list says. This is common for large hosting services.
- All relays share one account, and so do all proxies. A relay that an agent managed to take over could use the proxies of other agents that run at that moment. It only copies bytes and never reads them, so that is unlikely.
- A security fix for Squid has to reach the machine quickly. It reads what agents send and what name servers answer.
