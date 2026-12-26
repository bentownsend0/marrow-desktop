# Try Marrow on your Mac

Marrow is an early version of a desktop that people and AI agents can both use, each with their own rights. It runs on Linux, in a virtual machine in a window on your Mac. You can look around and use it. Do not keep anything in it that you cannot lose.

## What you need

- A Mac with Apple silicon (M1 or later) and at least 8 GB of memory
- 10 GB of free disk space
- [Lima](https://lima-vm.io) 2.2 or later, which runs the virtual machine. With [Homebrew](https://brew.sh): `brew install lima`
- Apple's Command Line Tools. If you have Homebrew, you have them. Otherwise: `xcode-select --install`

Marrow says so when one of these is missing, before it installs anything.

## Install it

```
curl -fsSL https://github.com/bentownsend0/marrow-desktop/releases/latest/download/install.sh | bash
```

It downloads about 700 MB, most of it Debian Linux from Debian's own servers. On a Mac with an M1 Pro that took a little over three minutes, and it takes longer on a slow connection. Then the desktop opens in Screen Sharing, an app that every Mac has.

Press Control-C in Terminal on the Mac when you are done. The virtual machine goes on until you stop it.

| | |
| --- | --- |
| Open the desktop again | `~/.marrow/marrow` |
| Stop the virtual machine | `~/.marrow/marrow stop` |
| Update Marrow, and keep your files. This closes the apps in it | the same command as for installing it |
| Remove it, with every file in it | `~/.marrow/marrow remove` |

## What works

- **Files** shows folders as a list or as icons, and previews texts and pictures. It makes folders, renames and moves files, and moves them to the Bin.
- **Terminal** runs a shell in tabs. Ctrl+Shift+C copies and Ctrl+Shift+V pastes.
- **Settings** switches the desktop between light and dark, and changes the wallpaper.
- **The menu bar and the Dock.** Ctrl+F2 opens the menus of the app in front, and Ctrl+F3 moves the keyboard to the Dock.
- **Agents** can look at the folders you give them and open their own windows of Files. They cannot change your files. The menu bar shows which agents are at work, and Marrow keeps a log of what they ask for.

## What does not work yet

- There is no web browser, no text editor and no way to install more apps.
- There is no sound, and the desktop is always 1280 by 800.
- You cannot copy files between the Mac and Marrow. No folder is shared, on purpose.
- Adding an agent, giving it a folder and reading the log take commands meant for developers. There are no screens for that yet. Claude Code 2.1.357 and Codex 0.180.0 can connect. Codex 0.167.0 cannot, because it speaks an older version of the protocol (MCP).
- Screen readers cannot read the apps.
- Chinese, Japanese and Korean characters show as boxes.

## What it takes from your Mac

The virtual machine gets 4 processors and 4 GB of memory while it runs. It takes about 2.5 GB of disk at first, and can grow to 30 GB when you fill it. Marrow puts its own programs in `~/.marrow` and the machine in `~/.lima/marrow-desktop`, and changes nothing else.

## What it protects

- The virtual machine sees none of your Mac's files, keys or passwords. It cannot reach other devices on your network or private services on your Mac. It can reach the internet over HTTPS.
- Each agent has an account of its own in the machine. It cannot open your files there, see your screen or become administrator. [Decision 0005](adr/0005-agent-permissions.md) has the details.
- Whoever can use your account on the Mac can open the desktop and everything in it.
- Nobody outside the project has checked any of this yet. So do not give an agent in it anything secret.

## Tell us about a problem

[Open an issue](https://github.com/bentownsend0/marrow-desktop/issues). Say what you did, what happened, and the version, which is in `~/.marrow/VERSION`.
