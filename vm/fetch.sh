#!/bin/bash
# Downloads one file and checks it. Leaves nothing behind if the checksum is wrong.
# usage: fetch.sh URL SHA256 FILE
set -euo pipefail
part=$(mktemp "$3.XXXXXX"); trap 'rm -f "$part"' EXIT
curl -fsSL --proto '=https,file' --retry 3 -o "$part" "$1"
if ! echo "$2  $part" | sha256sum --check --status; then
  echo "Wrong checksum for $1" >&2; echo "  expected $2" >&2; echo "  got      $(sha256sum < "$part" | cut -d' ' -f1)" >&2; exit 1
fi
mv "$part" "$3"
