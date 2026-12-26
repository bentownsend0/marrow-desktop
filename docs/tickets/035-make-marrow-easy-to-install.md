# 035: Make Marrow easy to install

Track: Desktop  
Needs: 007, 008  
Reviews: Code, security, UX, owner

## Why

Someone who only wants to try Marrow should not need its source, build tools or an hour. Files and Terminal come first, because without them there is little to use.

## Do

- Build the finished virtual machine once, as an image without agents, keys, logs or anything of the machine that built it. Each copy makes its own keys and machine name at its first start.
- Give one command that checks the Mac (Apple silicon, Lima 2.2 or later, enough memory and disk), says in plain words what is missing, fetches the image, checks its checksum, starts it and opens the desktop.
- Give commands to open the desktop again, stop it, update it without losing the person's files, and remove it.
- Write a page for people who have never seen the project: what Marrow is, what works, what does not yet, what it takes from the Mac, and how to report a problem. Put it before the part for developers in the README.
- Say what the machine protects and what it does not, from [ADR 0005](../adr/0005-agent-permissions.md), and that this is an early version.
- Say which versions of Claude Code and Codex work. The control service speaks only MCP 2026-07-28, which Codex 0.167.0 does not. Decide whether it should also speak the version before.
- Run `make vm-check` on a machine that was just built from nothing. One that is brought up to date can hide a fault, because files of older versions are still there.
- Load the firewall before the first restart. On a machine built from nothing, `vm/provision.sh` restarts for the new kernel before Marrow's rules are there, so the network is open to it until the second pass.
- Install the menu bar with everything else. Without it Ctrl+F2 does nothing.
- List the licences of everything in the image. The changed labwc is GPL-2.0-only, so its source and `vm/labwc.patch` have to be offered with it.
- Add a font for Chinese, Japanese and Korean, or say on the page that their characters show as boxes.
- Ask the owner for the licence of Marrow, the place to publish it, and whether the repository becomes public. Search the whole Git history for private data first.

## Done when

- [ ] On a Mac that has only Lima, one command leads to an open desktop. The page says how long that took.
- [ ] Two machines from the same image share no key, password or machine name.
- [ ] A Mac without enough memory, without Lima or with a damaged download gets a message that says what to do, and nothing is left half installed.
- [ ] An update keeps the files of the person and the agents.
- [ ] Removing it leaves nothing behind on the Mac but Lima itself.
- [ ] A person who did not build Marrow has followed the page, and what they stumbled over is fixed.
