#!/bin/bash
# Creates and starts the virtual machine, then runs provision.sh inside it. Runs on the Mac. `make vm` calls it.
# usage: build.sh NAME
set -euo pipefail
cd "$(dirname "$0")"
inside() { limactl shell --workdir / "$vm" "$@"; }
vm=$1
provision() {
  COPYFILE_DISABLE=1 tar -c --no-xattrs --uid 0 --gid 0 --uname root --gname root -C .. vm pkg/folders workspace.blood docs/design/mockups/wallpaper-{light,dark}.jpg |
    inside sudo sh -c "mkdir -p /var/lib/marrow && cd /var/lib/marrow && rm -rf vm pkg docs workspace.blood && tar -x"
  inside sudo /var/lib/marrow/vm/provision.sh
}
./settings.sh   # before the machine exists, because Lima copies its settings to the machine's disk
grep -qx "$vm" <<< "$(limactl list -q)" || limactl create --tty=false --name="$vm" marrow.yaml
# A machine that was made from another file may share folders with the Mac.
if ! cmp -s marrow.yaml "$(limactl list --format '{{.Dir}}' "$vm")/lima.yaml"; then
  echo "The machine '$vm' was not made from this version of vm/marrow.yaml, so it stays as it is." >&2
  echo "Use another name (make vm VM=name), or save what you need from it, run 'limactl delete $vm' and try again." >&2; exit 1
fi
limactl start --tty=false "$vm"
provision
# The machine answers in words. A call that fails says nothing, and stops the script here.
restart=$(inside sh -c 'if test -e /run/marrow-restart; then echo yes; else echo no; fi')
if [ "$restart" = yes ]; then
  echo "== Restarting with the full kernel"
  limactl stop "$vm"; limactl start --tty=false "$vm"; provision
fi
