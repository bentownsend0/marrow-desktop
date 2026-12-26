# Marrow

A small Linux distribution with a desktop of its own, which people and AI agents can both use, each with their own rights. It builds on Debian 13. The desktop and its apps are written in [Blood](https://github.com/anomalyco/blood). It runs in a virtual machine on a Mac.

![The Marrow desktop with a window of Files open, the menu bar at the top and the Dock at the bottom](docs/desktop.png)

"Marrow" is a working name.

- [Glossary](docs/glossary.md)
- [Decisions](docs/adr/)
- [First milestone](docs/spec/first-milestone.md)
- [Tickets](docs/tickets/README.md)

## Try it

[Try Marrow on your Mac](docs/try.md) says what works, what does not yet, and how to install it with one command.

## Build it

You need a Mac with Apple silicon, Apple's Command Line Tools (for `make` and `python3`) and [Lima](https://lima-vm.io) 2.2 or later. Everything else is installed inside the virtual machine, which shares no folders or keys with the Mac.

```bash
make vm        # build and start the virtual machine, or bring it up to date. Do that after each update of Marrow, before make desktop. It takes about 5 GB of disk, 30 GB at most
make desktop   # build Files, Terminal, Settings, the wallpaper, the menu bar and the Dock, and start the last three. From then on they start with the desktop
make run       # build the test program and start it on the desktop as the person, so use it only for code you trust
make view      # open the desktop in Screen Sharing and use it with the Mac's mouse and keyboard, until Control-C
make shot      # save a picture of the desktop to build/desktop.png
make vm-check  # check that the machine and its agent accounts are closed off as intended. It says how to set a machine aside for this
```

`make run APP=apps/gallery ARGS=light` (or `dark`) shows the gallery: the shared controls in every state. Only the list for thousands of files is missing there, so look at that one in Files. The controls, colours and sizes are in [apps/marrow_ui](apps/marrow_ui). The library that reads folders for Files is in [pkg/folders](pkg/folders). `make run` and `make check` copy both packages beside each program, so a program only names them in its `deps`.

Ctrl+F2 opens the menus of the built-in app in front, and Ctrl+F3 moves the keyboard to the Dock. When an agent waits for an approval, a notice shows under the menu bar, and Ctrl+F4 opens its question. The Dock shows a built-in app once its program is in `/opt/marrow/bin`. Files, Terminal and Settings are there after `make desktop`. Files shows folders as a list or as icons, and previews texts and pictures. It makes folders, renames and moves files, and moves them to the Bin. It never runs one. Terminal runs your shell in tabs. Ctrl+Shift+C copies, Ctrl+Shift+V pastes, and its menus show the other shortcuts. Settings changes the look of the whole desktop, light or dark, and its wallpaper.

`make release FROM=https://...` builds everything from the last commit and makes the two files that others install Marrow with: an archive, and the `install.sh` that fetches it from that address. `make release-check` then installs, updates and removes that release in a home folder of its own.

`make kernel` builds the experimental kernel and boots it in QEMU inside the virtual machine. `make speed` times Files with 10,000 files, and fails when it is too slow. `make isolation` and `make graphics` repeat the [isolation](docs/research/isolation.md) and [graphics](docs/research/graphics.md) tests.

## Checks

`make check` runs every check in the virtual machine in about seven minutes: `blood check`, `blood lint` and `blood test` for each Blood package, the kernel tests, `bash -n` for each shell script, and [tools/docs](tools/docs), which checks the links, dashes and ticket needs in the Markdown files. `make check-fast` leaves out the kernel tests and the packages that need Blood's own packages, and takes a few seconds. Claude Code runs it after each edit, using [tools/in-vm.sh](tools/in-vm.sh) from `main`. The command it runs on the Mac is in [.claude/settings.json](.claude/settings.json), so review a change to that file as code that runs on your Mac. Do not let an agent write in `.git` either, because Git runs programs that its settings there name. The checks run in the machine as an account of their own with no network. GitHub runs the full check on every pull request and push to `main` ([check.yml](.github/workflows/check.yml)). All three use [tools/check.sh](tools/check.sh).

Checking or building a program with an interface takes about 4 GB of memory, and the virtual machine has 6 GB. Run only one of `make run`, `make check`, `make pictures`, `make speed` and `make graphics` at a time.

`make fuzz` sends random input to the message reader and the control service, in the machine set aside for tests. Run `make vm` there first, and then `make fuzz` after a change to [vm/control](vm/control). It has two parts:

- Blood's own seeded tests call the code directly for 20 seconds each. A failure prints a token, and `blood test --replay TOKEN` in `vm/control` repeats it. `make check` runs the same tests for a moment each time.
- The live part talks to the running service for ten minutes, or for `FOR` seconds. A failure prints its seed, and `make fuzz FOR=60 SEED=77` makes the same random choices again. Timing can still change what is sent, so a failure may not come back. `make vm-check` runs it for 6 seconds.

`make pictures` compares pictures of the gallery, a glass panel, the menu bar, the Dock and the wallpaper with the colours in the mockup. It also checks that a maximised window covers neither the bar nor the Dock, and that both work from the keyboard under labwc. It needs the desktop's own compositor and theme, so it is not part of `make check`. Run it after a change to [apps/marrow_ui](apps/marrow_ui), [apps/menu_bar](apps/menu_bar), [apps/dock](apps/dock), [apps/wallpaper](apps/wallpaper), [vm/blood.patch](vm/blood.patch) or the window theme.

## Licence

Marrow is under the [MIT licence](LICENSE). [vm/labwc.patch](vm/labwc.patch) changes labwc and has its licence, GPL-2.0-only. A release brings the licences of everything that is in it.
