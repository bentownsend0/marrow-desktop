# 0004: Every agent goes through one control service

Status: Accepted, 23 December 2026

## Context

Both outside agents and installed agents, such as Claude Code and Codex, should be able to use Marrow. They already speak MCP. Agents that work from screenshots and pointer coordinates are slow and make mistakes, and it is hard to tell what a click will do before it happens.

Blood's `pkg/ui` already builds a tree of roles, labels, values and positions for accessibility.

Blood is pre-alpha, so we expect bugs in code that reads hostile input.

## Decision

One control service owns agent access to the desktop. It offers:

- the screen tree, for reading what is on screen
- named actions, such as `files.move` or `settings.set`
- a screenshot of one window, for when the tree is not enough

**Bridge.** Agents reach the service through the bridge, a small Blood program that speaks MCP over standard input and output and forwards to a local Unix socket. It runs as the agent and is not trusted.

**Two programs.** The *message reader* parses what agents send. It has no access to files, the desktop or the network. It passes well-formed requests to the *control service*, which runs as the person and accepts them from message readers only. The control service checks grants and approvals itself and never relies on a check made by a message reader. It has no administrator rights. The base has a few narrow rules that let it start and stop agents and prepare folders for direct access, and nothing more.

**Identity.** Each agent connection gets its own message reader process. Before that process reads a byte, the control service takes the caller's account from the kernel and ties the process to it, with a private channel for requests and replies. Nothing the agent or the message reader says later can change whose connection it is. Message readers cannot touch each other.

**Outside agents.** An outside agent signs in over SSH with a key the person added. That key can start the bridge and nothing else: no shell, file transfer or forwarding. If the person grants it Terminal, it can run commands in a visible tab under its agent account, like an installed agent. Marrow opens no other network port.

The one way round the service is a folder the person has given an agent direct access to ([0005](0005-agent-permissions.md)).

**Windows.** The control service connects to a built-in app over a socket in the person's session, which agent accounts cannot open. The app sends the window's title, screen tree and screenshot, and the file or folder on show. [0011](0011-agents-see-windows-through-the-control-service.md) has the details.

An agent sees only its own windows: those it opened and those the person shares with it. A window leaves the agent's view as soon as it shows something the agent has no grant for. Each built-in app draws the screenshot of its own window, so overlapping windows cannot leak in. If a built-in app cannot do that, screenshots stay off.

The agent lane, the approval prompt, the activity view and the timeline's view of an old folder are never sent and cannot be shared.

Raw pointer and keyboard input is not offered.

## Consequences

- There is one place to check permissions, write the activity log and stop agents.
- A bug in the message reader gives an attacker no files, no desktop and no other agent's grants. It could still send requests as the agent it serves, which that agent can do anyway. It stays small and gets malformed-input tests.
- SSH handles sign-in for outside agents, so we write no authentication code.
- Agents cannot see Linux apps that we did not write until we add their accessibility interface.
- Blood has no MCP package. We write the small part we need.
