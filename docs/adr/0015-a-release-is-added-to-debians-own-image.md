# 0015: A release is added to Debian's own image

Status: Accepted, 26 December 2026

## Context

Whoever wants to try Marrow should need neither its source nor its build tools ([ticket 035](../tickets/035-make-marrow-easy-to-install.md)). The first plan was to publish the finished disk of a virtual machine. Such a disk holds the keys, the machine name and the logs of the machine that made it, unless each of them is found and removed. We would have to publish all of Debian with it, about 1 GB for each version, with the source of every GPL program in it. And a new disk would replace the old one with the person's files on it.

## Decision

**What a release is.** Two files: an archive with Marrow's own programs, the files of `vm/` and the licences, and an `install.sh` that knows the address and the checksum of that archive. The archive has labwc in it, which is GPL-2.0-only and changed by us, so its source and our patch are in it too.

**What the installer does.** It puts the archive in `~/.marrow`. Lima makes the virtual machine `marrow-desktop` from Debian's own image, which it gets from Debian and checks against a checksum in the archive. Then the same `vm/provision.sh` that builds a machine for developers installs the finished programs. The packages come from Debian's snapshot of one day, so everybody gets the same versions.

**Updates.** The person runs the install command again. It replaces `~/.marrow`, and the next start brings the machine up to date from there. The machine and the files in it stay. Nothing updates by itself, and Marrow never looks for a new version.

## Consequences

- No machine is copied, so none can hold the keys of another. Each one makes its own at its first start, as every Debian machine does.
- There is one way to set up a machine, and `make vm-check` checks it for both.
- The first start takes longer than with a finished disk, because it installs Debian's packages. It also needs Debian's servers. If the snapshot of that day goes away, nobody can install that version any more.
- The checksum is in `install.sh`, so whoever can replace that file can replace everything. A signature needs a key and somebody who looks after it. That can come later.
- A version that changes how the person's files are kept has to convert them in `provision.sh`. Going back to an older version is not supported.
- `~/.marrow`, the name `marrow-desktop` and `/var/lib/marrow/release` in the machine are now used by other people's machines. A later version has to go on understanding them.
