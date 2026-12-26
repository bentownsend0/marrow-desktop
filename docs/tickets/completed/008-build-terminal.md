# 008: Build Terminal

Track: Desktop  
Needs: 004  
Reviews: Code, security, design, accessibility

## Why

Blood's `bterm` already solves the hard parts.

## Do

- Embed Blood's `ui.terminal` package in our window and theme.
- Add tabs, copy, paste and font size. Extend the shared tabs with a button for a new tab and one that closes a tab.
- Text that a program prints must never reach the clipboard or open anything by itself. Only the person's own Copy, Paste and Ctrl+click do that.
- Never let an agent open Terminal: it stays off the list of apps for agents. Tabs of agents are [ticket 036](../036-add-agents-tabs-to-terminal.md).

## What was built

- `apps/terminal` runs the person's shell, one in each tab, with up to 12 tabs. It has copy, paste, search, clear and sizes of text, each with a menu line and a shortcut.
- Blood asks about a paste as well. Its own terminal program hands the keys for that card to its pane. In Marrow the keys go through the shared window, where the card covers the text and gets none, so Terminal asks its own question. It asks when a paste has more than one line, hidden characters, or a tab that the program would take for the Tab key. It shows the first four lines as the program will get them: spaces stay, keys have their name, such as `[Tab]`, and hidden characters have their number, such as `[U+200B]`. When the program changes how it takes a paste meanwhile, or has no room for it, Terminal pastes nothing and says so.
- A paste of one line without hidden characters does not ask, as in other terminals. It runs nothing in a shell, but a program that acts on single keys, such as `less`, takes each letter for a key.
- The question is above everything that a program draws, pictures included. Until there is an answer, no key, click or other paste reaches the program in that tab.
- A paste goes to the tab where the person asked for it. If that tab has closed, it goes nowhere. A paste asked for in Find goes only to Find, never to the program.
- Nothing a program prints reaches the clipboard, whatever it asks for.
- Ctrl+Q goes to the shell, where it continues the output that Ctrl+S stopped. Blood's windows on Linux quit at Ctrl+Q, so [vm/blood.patch](../../../vm/blood.patch) adds an option, `ctrl_q`, that only Terminal sets. Other apps still quit.
- A click on a link only says that Marrow cannot open links yet, because it has no browser.
- The cursor does not blink. Each blink drew the whole window again, which took 12% of a processor core while nothing happened. Now it takes about 1%.
- A million lines of `seq` take 1.2 seconds.
- The machine has no font for Chinese, Japanese and Korean, so their characters show as boxes. [Ticket 035](../035-make-marrow-easy-to-install.md) adds one.

## What ends with a tab

When a tab closes, or its shell ends, every program in the shell's session is told that the terminal has gone. What still runs two seconds later is stopped. The other tabs go on meanwhile. A program that Terminal may not stop, such as after `exec sudo`, only hears from Linux that its terminal has gone.

- `nohup` and `disown` do not keep a program. Terminal cannot tell one that was started with `nohup` from one that ignores the message by itself, and those must not stay behind unseen. Most other terminals do keep them.
- `setsid` gives a program a session of its own, so it outlives its tab. It ends with the window, because systemd then ends everything that Terminal started.
- `systemd-run --user` starts a program that outlives the window as well.

## Done when

- [x] `vim`, `htop` and a colour test display correctly.
- [x] A program that asks for the clipboard changes nothing in it, and a paste that could run commands asks first.
- [x] Closing a tab or the window ends the programs in it. Only one with a session of its own outlives its tab.
- [x] The tree of each window names every control. [Ticket 024](024-let-agents-see-their-own-windows.md) sends it to agents.
- [x] Everything works from the keyboard, with a visible focus ring.
