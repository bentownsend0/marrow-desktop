# 014: Add the activity log and indicator

Track: Desktop  
Needs: 005, 020  
Reviews: Code, security, design, accessibility

## Why

People need to know which agents are active and what they did.

## Do

- Record every request and its result, refused addresses, and when each agent starts and ends.
- Read the refused addresses from the system journal, where `_SYSTEMD_UNIT` is `marrow-proxy@NAME.service` and each entry is `refused HOST PORT`. An agent can cause more than the journal keeps. At the next refusal the journal then says how many it left out, in an entry of its own with `OBJECT_SYSTEMD_UNIT` for the proxy and `N_DROPPED` for the number. The log must show that too. A new agent can have the name of one that was removed, so the time of the entry has to say which of the two it is about.
- Give each entry its task. The control service sets it, never the agent. An outside agent gets one task per connection, and an installed agent one per run until ticket 027 starts tasks from the lane.
- Log a request before doing it. Limit the rate of requests and reserve space for the log. Agents cannot change files yet, so what the log needs about a change is in ticket 039.
- Show each agent in the menu bar while any of its processes or connections exist, with its current action. This is the button that will open the agent lane.

## Done when

- [x] A full disk or a flood of requests cannot cause a request that is done and missing from the log.
- [x] Refused requests appear in the log.
- [x] Two agents working in one folder get separate tasks, and an agent that names another's task in a request changes nothing.
- [x] Ending the control service between a request and its result leaves a log that says so.
- [x] An agent working without a connection still shows in the menu bar.
- [x] Agent-supplied text cannot fake a log entry or a menu bar message.
- [x] The indicator can be reached and read from the keyboard.
