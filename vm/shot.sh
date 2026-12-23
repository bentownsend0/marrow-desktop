#!/bin/bash
# Saves a picture of the desktop. Runs on the Mac. `make shot` calls it.
# Only this Mac account can read the picture. If anything goes wrong, a picture that was there before stays.
# usage: shot.sh NAME FILE
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); vm=$1; file=$2; most=50000000   # bytes, more than ten times what a full screen needs
umask 077; mkdir -p "$(dirname "$file")"
part=$(mktemp "$(dirname "$file")/.shot.XXXXXX"); trap 'rm -f "${part:?}"' EXIT
limactl shell --workdir / "$vm" on-desktop grim - | head -c $((most + 1)) > "$part"
[ "$(stat -f %z "$part")" -le $most ] || { echo "The picture is too large" >&2; exit 1; }
python3 -I "$here/picture.py" "$part" >/dev/null
[ ! -d "$file" ] || { echo "$file is a folder" >&2; exit 1; }
mv -f "$part" "$file"; trap - EXIT
echo "Saved $file"
