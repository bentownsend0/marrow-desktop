#!/bin/bash
# .github/workflows/check.yml runs this on a fresh arm64 Linux machine. It
# fetches the Blood release pinned in vm/pins.env for this run only, then runs
# every check. It needs the packages the workflow installs. It also puts the renderer in /usr/local with sudo,
# so do not run it on a machine that you want to keep.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../vm/pins.env
. "$root/vm/pins.env"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

bash "$root/vm/fetch.sh" "$BLOOD_URL" "$BLOOD_SHA256" "$tmp/blood.tar.gz"
mkdir -- "$tmp/blood"
tar -xzf "$tmp/blood.tar.gz" -C "$tmp/blood" --no-same-owner
export PATH="$tmp/blood:$PATH"
version=$(blood --version)
case $version in "blood $BLOOD_VERSION "*) echo "$version" ;; *) echo "unexpected $version" >&2; exit 1 ;; esac
# Blood builds a window only with the renderer. It drops CPATH, so the headers must stand where the compiler looks by itself.
bash "$root/vm/fetch.sh" "$WGPU_URL" "$WGPU_SHA256" "$tmp/wgpu.zip"
unzip -q "$tmp/wgpu.zip" -d "$tmp/wgpu"
sudo install -m 644 "$tmp/wgpu/lib/libwgpu_native.so" /usr/local/lib/
sudo install -D -m 644 -t /usr/local/include/webgpu "$tmp"/wgpu/include/webgpu/*.h
sudo ldconfig
# The test of a full disk mounts one in a user namespace of its own, which Ubuntu forbids to ordinary programs.
sudo sysctl -q kernel.apparmor_restrict_unprivileged_userns=0

bash "$root/tools/check.sh" "$root"
