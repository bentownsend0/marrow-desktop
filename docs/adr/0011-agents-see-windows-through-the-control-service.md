# 0011: Agents see windows through the control service

Status: Accepted, 25 December 2026

## Context

[0004](0004-one-control-service.md) says that an agent sees only its own windows, and that each built-in app gives the control service its title, screen tree, screenshot and the file or folder on show. It does not say who starts such a window, how the service knows whose it is, or how a picture from before a change is kept from the agent afterwards.

A trial showed that a Blood app can draw its own window a second time, out of sight, and read the pixels back. The first picture takes about 0.2 seconds and later ones about 0.05. The person's screen is never read.

## Decision

**Opening a window.** An agent asks for an app by name with `screen.open`. The control service connects to a socket for that app in the person's session. systemd starts the app with this connection. One connection stands for one window, and whose window it is follows from the connection the service made, not from anything the app or the agent says. The window ends with the connection. First systemd tells the service which unit it started, so the service can end everything in that unit. Then the app says that it runs, and only now does the service give it the agent's name for the title. An app that gets no name opens no window. So a window that was closed, or that Stop closed, before that moment never appears. If systemd starts the app just then, the app finds its connection closed and ends. A window that closes in the instant after the app got the name can appear, minimised, until the service has ended the app.

**Which apps.** Each agent has a list of the apps that it may open, and the list of a new agent is empty. Changing it takes administrator rights: `sudo marrow-agent apps NAME add APP`. So no program of the person can widen it. The command refuses an app that agents cannot open. Ticket 025 adds this to Settings. Taking an app away also hides the windows of it that are open. The service has a fixed list of apps that can be opened at all, whatever an agent's own list says. It reads the agent's list each time.

The sockets are in the folder of the person's session, which agent accounts cannot open. The person's own windows do not connect to the service at all, so no agent can see one. Sharing one is left to ticket 027.

The agent lane, the approval prompt, the activity view and the view of an old folder version have no such socket and are not in the fixed list. An app that shows such a thing inside a window of an agent says that the window is private.

An agent has at most 4 windows, and all agents together 12. A window keeps its place for at least two seconds, so an agent cannot start apps without a pause. One that closes before its app runs keeps it until ten seconds after it was opened, because systemd may still be starting the app. An agent's windows close when its last connection to Marrow ends, so also when it is removed. Stop closes the windows of all agents at once, and no new one opens until agents are allowed again, also after a restart. Closing a window ends every process that its app started.

**Asking.** The service asks the app when the agent asks, and forgets a tree or a picture as soon as the agent has it. `screen.read` without a window lists the agent's windows. With one it gives the tree as text: role, name, value, state and position. `screen.shot` gives a PNG picture. `screen.close` closes a window, whatever it shows. A window answers one question at a time.

**What a window shows.** The app says which files and folders the window shows, with a number that goes up by one each time this changes. An answer carries the number of the state that it was made from. The service reads all that the app has sent before it passes an answer on, and does not pass it on if the agent has no grant for everything on show. If only the number is not the latest, it throws the answer away and asks again, within the same five seconds. When it has an answer, it asks the app once more whether the window still shows the same. The state in that reply is what the grants are checked against. So a window with granted and other files together counts as not granted. So does one that has not said yet what it shows, one that is private, and one that shows more than the service keeps.

An agent that asks for such a window gets the same words as for one that does not exist. It can still work out that one of its own windows is hidden, because it knows which numbers it got and its limit of four counts hidden ones. It can close a hidden window. The window comes back when it shows only granted things again. Another agent's windows never show in the answers, except that the total of 12 can be reached.

**When an answer counts as given.** The service passes an answer to the agent's message reader, which gives the agent nothing until it has all of it. A change that the service hears of before it has handed over the last byte still counts. If the window then shows something else, or the agent may not see it any more, an answer that has not started to go out is thrown away and the agent hears so. One that is partly out ends the agent's connection, and the agent gets none of it. The list of windows follows the same rule, because titles can be as private as contents. A list that is still right after the change stays. A list is also wrong when a title, or whether the agent may see a window, changed and then changed back, because it no longer shows what happened. A change counts when all of the app's message about it has arrived. Right before each step the service reads what the agent's windows have sent. If they send more than it can read, the answer waits for five seconds at most. Then the agent hears that it has to ask again, or loses its connection if the answer is partly out. A reader that takes nothing more loses its connection after ten seconds. After the last byte the agent has the answer, whatever the window shows next.

**Grants.** Until ticket 041, the service does not compare windows with what the agent was granted. An agent then sees only windows that show no file or folder.

**Limits.** A tree has at most 256 KiB and a picture at most 2 MiB. The service never waits for an app. It does not check on one that nobody asks about, so a window whose app hangs keeps its place like any other, until its agent closes it or goes. An app that has not started in ten seconds, takes longer than five for an answer or for the rest of a message, or sends something wrong loses its connection, and the agent hears that the window is gone. The service checks the length of a picture and nothing else in it. The message reader turns it into text for the agent.

**On the desktop.** A window for an agent opens minimised, so it never takes the keyboard from the person. labwc gives a new window the keyboard before it minimises it, so `vm/labwc.patch` makes it leave out windows that ask to be minimised first. Its title names the agent. Its app id ends in `.agent`, and the Dock shows these windows as an item of their own, with the agent colour, next to the person's own windows of that app. As in [0010](0010-the-dock-learns-about-windows-from-the-compositor.md), this is what the window says about itself, and nothing about permissions depends on it.

## Consequences

- A bug in an app can show an agent too much of that app, but not another app or another agent's window.
- Any program of the person can take the place of an app's socket and answer an agent in its name. [0005](0005-agent-permissions.md) already accepts that such a program can imitate the person.
- The control service now reads what built-in apps send. The names of files in a window can come from anywhere, so the service treats titles and trees as text without meaning.
- An agent can read text in a window that somebody else wrote to mislead it. `screen.read` marks everything in a tree as contents of the window.
- An answer that the service has handed over completely before it hears of a change stays with the agent, even if the agent has not read it yet. The service and the app are two programs, so a window can change in the instant between the last look and the handing over. The agent then has what the window showed just before, which it was allowed to see.
- A picture has no images that the app loaded, such as a wallpaper or a preview, because those belong to the real window. The app that shows them first has to load them for the second drawing too.
- An app draws the window a second time for a picture. An agent that asks all the time costs the person's app time, and only in the windows of that agent.
- `screen.read` and `screen.shot` do not work for Linux apps.
- The menus stay with the menu bar ([0008](0008-apps-give-their-menus-to-the-menu-bar.md)), because it should work when the control service does not.
