# 012: Isolate agent accounts

Track: Desktop  
Needs: 001  
Reviews: Code, security, owner

## Why

The rules mean nothing if an agent can go round them.

## Do

- Add a command that creates and removes an agent account with its own workspace. Give each workspace a size limit. Btrfs limits turned out to be [easy to pass](../../research/isolation.md#a-size-limit-on-a-workspace), so each workspace is a file system of a fixed size.
- Start every installed agent through systemd, inside one control group for all agents, with other accounts' processes and the system's name lookup hidden.
- Refuse every request from an agent account to a system service, and hide the system message bus. Without this an agent can start background services that Stop would miss, as the [isolation test](../../research/isolation.md) shows.
- Start every agent program so that it cannot gain rights, on each way in: installed, over SSH and in a Terminal tab.
- Let the person's account start agents and end that control group through one narrow rule, without administrator rights.
- Let an outside agent's SSH key start the bridge and nothing else. Use a launcher that only the administrator can change, a clean environment and no start-up files from the account. Turn off terminals, forwarding and subsystems. Keep the keys where agents cannot change them.
- Refuse a sign-in before the launcher starts if agents are stopped, and move it into the agents' control group before it runs anything from the account.
- Turn the first isolation script into tests that run on every change, each with a matching case that works.

## Done when

- [x] Tests run from the agent account and fail to read the person's home or session, use input devices, see other accounts' processes, look up a name, start a service or scheduled job, stay after sign-out, switch on background services of their own, or gain administrator rights.
- [x] The same tests pass from an installed agent, over SSH and in a tab that Terminal will use.
- [x] Over SSH, a shell, another command, a terminal, file transfer, every kind of forwarding and changed environment settings are refused.
- [x] One command ends every process of every agent account, including detached ones, those started over SSH and any outside the control group.
- [x] An agent that fills its workspace stops only itself. The person can still save files, and another agent can still work.
- [x] The rule for the person allows starting and stopping agents and refuses anything else.
