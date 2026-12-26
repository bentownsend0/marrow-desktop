#!/bin/bash
# Runs tools/check.sh in the virtual machine, on a copy of the working tree that
# is deleted afterwards.
# usage: tools/in-vm.sh VM [--fast], in the top folder of the repository
#
# `make check` and the Claude Code hook in .claude/settings.json call this. The
# hook ends every failure with 2, because the agent sees the output only then. It
# runs this file as it is on main at GitHub, never as it is in the working tree. So
# an edit in the working tree changes what runs on the Mac only if it is to
# .claude/settings.json. A program that can write in .git is not held back by this:
# Git's own settings there run what they name, on the next `git status` for example.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
vm=$1
shift

if [ "$(limactl list --format '{{.Status}}' "$vm")" != Running ]; then
  echo "Checks skipped: the $vm virtual machine is not running. Start it with: limactl start $vm" >&2
  exit 1
fi

# Packs the files that git has or would add, as they are now. Git only names them,
# so no filter or other program from its settings runs. Each folder and file is
# opened from the one above it and never through a link, because an agent could make
# one that leads to a file it may not read, and the checks would show it that file.
unset $(git rev-parse --local-env-vars) # in a Git hook, these name another index
files() {
  GIT_NO_LAZY_FETCH=1 git -c core.fsmonitor=false ls-files -z --cached --others --exclude-standard --deduplicate |
    python3 -I -c '
import os, stat, sys, tarfile
out = tarfile.open(fileobj=sys.stdout.buffer, mode="w|")
for path in sys.stdin.buffer.read().split(b"\0")[:-1]:
    entry = tarfile.TarInfo(os.fsdecode(path))
    *folders, name = entry.name.split("/")
    if ".." in folders: sys.exit("The index names a file outside the repository: " + entry.name)
    at = os.open(".", os.O_RDONLY)
    try:
        for folder in folders:
            above, at = at, os.open(folder, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=at)
            os.close(above)
        mode = os.stat(name, dir_fd=at, follow_symlinks=False).st_mode
        if stat.S_ISLNK(mode):
            entry.type, entry.linkname = tarfile.SYMTYPE, os.readlink(name, dir_fd=at)
            out.addfile(entry)
        elif stat.S_ISREG(mode):
            with open(os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=at), "rb") as file:
                entry.size, entry.mode = os.fstat(file.fileno()).st_size, 0o755 if mode & 0o100 else 0o644
                out.addfile(entry, file)
    except (FileNotFoundError, NotADirectoryError): continue  # deleted, but still in the index
    finally: os.close(at)
out.close()'
}

# The checks run as an account that exists only for them, with no network. They
# cannot reach the development account, which can become root there. /run holds the
# sockets of services that would look up outside names for them. PrivateNetwork does not
# cover sockets to the Mac's side of the machine, so RestrictAddressFamilies refuses
# them, and io_uring is off because it opens sockets which that filter does not see. The
# checks may use most of the memory, and if it runs out they are stopped first. The copy
# is in their own /var/tmp, because Blood keeps over 100 MB for each package beside it,
# and in memory that would count too. PrivateTmp=yes puts that folder on disk.
# DynamicUser=yes would give an account without the first line, but it also refuses openat2,
# which pkg/folders needs. The four settings from NoNewPrivileges on are the others that it brings.
limactl shell --workdir / "$vm" sudo systemd-sysusers --inline 'u marrow-check - "Runs the checks"' < /dev/null >&2
files |
  limactl shell --workdir / "$vm" sudo systemd-run --quiet --wait --pipe --collect \
    -p User=marrow-check -p PrivateNetwork=yes -p PrivateTmp=yes -p RuntimeMaxSec=600 \
    -p RestrictAddressFamilies='AF_UNIX AF_INET AF_INET6 AF_NETLINK' \
    -p SystemCallFilter='~io_uring_setup io_uring_enter io_uring_register' -p SystemCallErrorNumber=ENOSYS \
    -p MemoryMax=75% -p OOMScoreAdjust=1000 -p OOMPolicy=continue \
    -p NoNewPrivileges=yes -p ProtectSystem=strict -p ProtectHome=read-only -p RemoveIPC=yes \
    -p CacheDirectory=marrow-check -p CacheDirectoryMode=0700 -p TemporaryFileSystem='/run:ro /mnt:mode=1777,size=2g' \
    -p BindReadOnlyPaths=/var/lib/dev/blood:/mnt/blood -E BLOOD_SOURCE=/mnt/blood \
    -E HOME=/var/cache/marrow-check -E GIT_CONFIG_GLOBAL=/tmp/gitconfig \
    bash -ec 'git config --global safe.directory /mnt/blood/.git
      mkdir /var/tmp/repo; tar -x -C /var/tmp/repo; exec bash /var/tmp/repo/tools/check.sh "$@" /var/tmp/repo' check "$@" >&2
