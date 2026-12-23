# Marrow

A desktop operating system written in [Blood](https://github.com/anomalyco/blood) that people and agents can both drive. It runs on Linux, in a virtual machine first.

"Marrow" is a working name.

- [Glossary](docs/glossary.md)
- [Decisions](docs/adr/)
- [First milestone](docs/spec/first-milestone.md)
- [Tickets](docs/tickets/README.md)

## Run it

You need a Mac with Apple silicon, Apple's Command Line Tools (for `make` and `python3`) and [Lima](https://lima-vm.io) 2.2 or later. Everything else is installed inside the virtual machine, which shares no folders or keys with the Mac.

```bash
make vm        # build and start the virtual machine. It takes about 5 GB of disk, 30 GB at most
make run       # build the test program and start it on the desktop as the person, so use it only for code you trust
make shot      # save a picture of the desktop to build/desktop.png
make vm-check  # check that the machine and its agent accounts are closed off as intended. It says how to set a machine aside for this
```

`make kernel` builds the experimental kernel and boots it in QEMU inside the virtual machine. `make isolation` and `make graphics` repeat the [isolation](docs/research/isolation.md) and [graphics](docs/research/graphics.md) tests.

## Checks

`make check` runs every check in the virtual machine in about a minute and a half: `blood check`, `blood lint` and `blood test` for each Blood package, the kernel tests, `bash -n` for each shell script, and [tools/docs](tools/docs), which checks the links, dashes and ticket needs in the Markdown files. `make check-fast` leaves out the kernel tests and the packages that need Blood's own packages, and takes a few seconds. Claude Code runs it after each edit, using [tools/in-vm.sh](tools/in-vm.sh) from `main`. The command it runs on the Mac is in [.claude/settings.json](.claude/settings.json), so review a change to that file as code that runs on your Mac. Do not let an agent write in `.git` either, because Git runs programs that its settings there name. The checks run in the machine as an account of their own with no network. GitHub runs the full check on every pull request and push to `main` ([check.yml](.github/workflows/check.yml)). All three use [tools/check.sh](tools/check.sh).
