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
make vm-check  # check that the machine is set up and closed off as intended
```

`make kernel` builds the experimental kernel and boots it in QEMU inside the virtual machine. `make isolation` and `make graphics` repeat the [isolation](docs/research/isolation.md) and [graphics](docs/research/graphics.md) tests.
