# Glossary

One line per term. Use these names in code, tickets, specs and interface text.

| Term | Meaning | Avoid |
| --- | --- | --- |
| Marrow | This operating system. A working name. | the distro, the shell |
| Desktop | Everything a person sees and uses: menu bar, Dock, windows and the built-in apps. | shell, DE, GUI |
| Base | The Linux system under the desktop: kernel, drivers, services and packages. | host, backend |
| Compositor | The program that puts windows on the screen and routes keyboard and pointer input. | window manager, display server |
| Panel | A desktop surface fixed to a screen edge, such as the menu bar or the Dock. | widget, bar |
| Menu bar | The panel at the top. It shows Marrow's logo, the front app and its menus, the agents that work, the network and the time. | top bar, status bar |
| Dock | The panel at the bottom. It starts apps, shows which ones run and brings them to the front. | taskbar, launcher |
| Front app | The app whose window has the keyboard. The menu bar shows its name and menus. | active app, focused window |
| Built-in app | An app that ships with Marrow and is written in Blood: Files, Terminal or Settings. | system app, core app |
| Look | The colours of the whole desktop, light or dark. Every shared control takes them from one place. | theme, skin, palette |
| Gallery | The program that shows every shared control in every state. It is for testing and does not ship. | storybook, demo, kitchen sink |
| Glass | A panel you can partly see the wallpaper through, such as the menu bar and the Dock. | blur, acrylic, frosted |
| Agent lane | The panel that slides in from the right and lists tasks. It hides when not needed. | sidebar, notification center, drawer |
| Task | Something the person wants done, with its windows, files and timeline kept together. The control service files every request under one. An outside agent gets one task per connection. | job, project, session |
| Timeline | The steps of one task, which the person can drag through to see the folder as it was. | history, scrubber |
| Snapshot | A read-only copy of a folder at one moment, used by the timeline and to put files back. | backup, checkpoint |
| Volume | A folder with storage of its own, so that Marrow can take a snapshot of it. Every folder with direct access is one. | subvolume, partition, disk |
| Bin | The folder that holds what the person removed, until they put it back. | trash, recycle bin, wastebasket |
| Kept version | The copy of a file from before an agent changed it through Marrow. | backup, revision |
| Mark | The sign on a file that an agent wrote or could have written. Files previews a marked file and never runs it. | tag, quarantine, taint |
| Person | The human using the computer. Interface text says "you". | user, operator, human |
| Agent | A program that uses Marrow on a person's behalf, such as Claude Code or Codex. | assistant, bot, AI |
| Outside agent | An agent running on another machine and connecting in. | remote agent, external client |
| Installed agent | An agent running on the Marrow machine. | local agent, built-in agent |
| Agent account | The separate, unprivileged system account that one agent runs under. | sandbox user, service user |
| Workspace | The private folder of an agent account, where that agent can work freely. | sandbox, scratch folder |
| Control service | The program that checks and carries out everything an agent asks for. It runs as the person. | bridge, daemon, MCP server |
| Message reader | The program that parses what one agent connection sends and passes it to the control service. It can touch nothing else. | parser, front end |
| Files worker | The program that reads granted folders for one agent connection and gives the answers to the control service. It runs as the person and can change nothing. | file server, file broker |
| Bridge | The small program that carries MCP messages from an agent to the message reader. It makes no decisions. | proxy, gateway |
| Door | The small program that takes the connections of one agent and hands them to the control service. Each agent has its own, and it reads nothing. | gate, listener, entry point |
| Address list | The names and ports on the internet that one agent may reach. The person controls it. | allowlist, whitelist, firewall rules |
| Ready-made list | A group of addresses that comes with Marrow and is added as one: for coding, for Claude Code or for Codex. | preset, bundle |
| Any website | The choice that lets an agent reach every public name on the port for HTTPS. | full access, unrestricted |
| Proxy | The program outside the sandbox that connects an agent to the addresses on its list, and refuses the rest. Each agent has its own. | gateway, filter |
| Relay | The small program that passes connections from an agent's private network to its proxy. It makes no decisions. | forwarder, tunnel |
| Screen tree | The structured description of what is on screen: windows, controls, labels, values and positions. | a11y tree, DOM, snapshot |
| Action | A named thing an agent can ask the control service to do, such as `files.move`. | command, tool, intent |
| Grant | A person's permission for one agent to use one app or folder. | scope, capability, allow rule |
| Direct access | A folder grant that lets an agent use its own tools on the folder. Without it, the agent goes through Marrow. | full access, raw access, bypass |
| Approval | A person's answer to one request for a sensitive action. It covers that request only. | consent, confirmation |
| Notice | The one line that says an agent is waiting for an answer. Its Review button opens the approval prompt. | toast, alert, banner |
| Approval prompt | The window that asks for an approval. Agents cannot see into it or answer it. | dialog, permission popup |
| Sensitive action | An action through Marrow that needs an approval because of what it would do: delete, send, install, spend or change permissions. In a folder with direct access, deleting does not ask. | dangerous action, privileged action |
| Activity log | The record of every request an agent made and what happened. | audit trail, history |
| Activity view | The window that shows the activity log to the person. | log viewer, monitor |
| Stop | The one shortcut and button that halts all agents at once. | kill switch, pause |
| Kernel track | The research work on a kernel written in Blood. It is separate from the desktop. | MarrowOS, phase 2 |
| Kernel half | The upper half of the address space, which only the kernel uses. | higher half, kernel space |
| User half | The lower half of the address space, for programs in user mode. | lower half, user space |
| Guard | The unmapped memory under the kernel's stack, so that a stack that grows too far is stopped. | canary, red zone |
| Tick | One regular timer interrupt. | jiffy, heartbeat |
| Program's memory | The 16 MiB of RAM that a program in user mode can use. The kernel sees the same bytes in the kernel half. | user space, arena |
| Refused program | A program the kernel does not start, because its file is damaged or asks for something unsupported. | rejected, invalid binary |
| Stopped program | A program the kernel ended because it did something it may not do or ran for too long. The kernel goes on. | killed, crashed |
