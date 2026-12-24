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

## Done when

- [ ] One agent holds as many processes as it can get. A second agent can still start, sign in over SSH, open a new bridge and get its own name.
- [ ] The same is true when the first agent uses all the memory it can get.
- [ ] A test shows that an agent's programs, SSH sessions, bridges and message readers count towards one limit.
- [ ] Stop ends all of them, and removing the agent leaves nothing behind.
