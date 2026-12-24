# 033: Limit each agent

Track: Desktop  
Needs: 010  
Reviews: Code, security, owner

## Why

`agents.slice` limits all agents together to 2000 processes and half of the memory. Nothing limits one agent, so one can take everything and shut out the others.

Measured on 2026-12-23 in a machine with 3 GiB of memory. One agent held 1997 sleeping processes, which used 187 MiB, and the slice was at its limit. A second agent then asked for its name:

| How it asked | Answer |
| --- | --- |
| On a connection that was open already | Its own name, at once |
| On a new connection | Closed without an answer, because systemd could not start a message reader |
| Through a new bridge | The bridge could not start |

The control service kept running, the person could still start programs, and Stop took 0.25 seconds. The limit on memory was not tested.

## Do

- Give each agent a limit on processes, memory and processor time. It covers everything of that agent together: its programs, SSH sessions, bridges and message readers.
- The likely way is a slice for each agent below `agents.slice`, called `agents-NAME.slice`. Names have no dash today. If that changes, a dash in a name would make another level.
- Choose limits that leave room for the other agents, also when several agents use all of theirs.
- systemd starts a message reader for the control service, so the reader's unit does not know which agent it serves. Find a way to put it in that agent's slice. The control service must still be able to end it, and must get no right to start anything else.
- Move an SSH connection straight into its agent's slice when it signs in.
- All agents wait in one queue for the control service, and its limit of 8 connections counts only after the queue. A test with 4 threads that connect without a pause did not keep a second agent waiting. Try it with as many as the limit allows, and give each agent its own queue if it does.
- Keep Stop as it is. Its `cgroup.kill` on `agents.slice` must still reach everything, and `marrow-agent remove` must leave no slice behind.

## What was built

- `agents-NAME.slice` holds everything of one agent, with at most 15% of the machine's memory and 500 processes, and the same share of processor time as each other agent. Three agents that use all of theirs leave room for a fourth. All agents together keep their limit of half of the memory, and may now have 4000 processes.
- Each agent has its own socket for message readers, so systemd knows whose limit a reader counts towards.
- Each agent has a door: a small program that takes the agent's connections and hands them to the control service. With one queue for all, three agents that connected without a pause with 500 processes each made a fourth wait for 9 to 15 seconds. With doors it waits for 1 or 2. There is still one control service, as [ADR 0004](../../adr/0004-one-control-service.md) says.
- When an agent has used up its memory, the kernel ends one of its programs and the others go on. If that is the agent's main program, the agent ends.

An agent that was added before this change must be removed and added again.

## Done when

- [x] One agent holds as many processes as it can get. A second agent can still start, sign in over SSH, open a new bridge and get its own name.
- [x] The same is true when the first agent uses all the memory it can get.
- [x] A test shows that an agent's programs, SSH sessions, bridges and message readers count towards one limit.
- [x] The same is true when three agents connect without a pause.
- [x] Stop ends all of them, and removing the agent leaves nothing behind.
