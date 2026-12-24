# 014: Add the activity log and indicator

Track: Desktop  
Needs: 005, 020  
Reviews: Code, security, design, accessibility

## Why

People need to know which agents are active and what they did.

## Do

- Record every request and its result, refused addresses, and when each agent starts and ends.
- Read the refused addresses from the system journal, where `_SYSTEMD_UNIT` is `marrow-proxy@NAME.service` and each entry is `refused HOST PORT`. An agent can cause more than the journal keeps. At the next refusal the journal then says how many it left out, in an entry of its own with `OBJECT_SYSTEMD_UNIT` for the proxy and `N_DROPPED` for the number. The log must show that too. A new agent can have the name of one that was removed, so leave out what is older than the agent.
- Give each entry its task. The control service sets it, never the agent. An outside agent gets one task per connection, and an installed agent one per run until ticket 027 starts tasks from the lane.
- For a change, also record the kind of change, the old and new path, the file's identity, its version before and after, and which kept version holds the file from before. Ticket 029 takes a task's changes back from this alone.
- After a crash, compare each entry that has no result with the files. Record that it happened, that it did not, or that Marrow cannot tell.
- Log a change before making it. Limit the rate of requests and reserve space for the log.
- Show each agent in the menu bar while any of its processes or connections exist, with its current action. This is the button that will open the agent lane.

## Done when

- [ ] A full disk or a flood of requests cannot cause a change that is missing from the log.
- [ ] Refused requests appear in the log.
- [ ] The entry for a change is enough to tell whether the file now at that path is the one the agent left there.
- [ ] Two agents working in one folder get separate tasks, and an agent that names another's task in a request changes nothing.
- [ ] Ending the control service between the entry and the change, and between the change and its result, leaves a log that says what happened.
- [ ] An agent working without a connection still shows in the menu bar.
- [ ] Agent-supplied text cannot fake a log entry or a menu bar message.
- [ ] The indicator can be reached and read from the keyboard.
