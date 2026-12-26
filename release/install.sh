#!/bin/bash
# Installs Marrow in ~/.marrow on a Mac, or brings it up to date, and opens the desktop. release/build.sh fills in the first line.
from=@FROM@ sum=@SUM@
set -euo pipefail
clean() { # when it ends half-way, the version that was there comes back
  if [ -e "$1/old" ] && [ ! -e "$HOME/.marrow" ]; then mv "$1/old" "$HOME/.marrow" || { echo "The version that you had is in $1/old" >&2; return; }; fi
  rm -rf "${1:?}"
}
main() {
  new=$(mktemp -d "$HOME/.marrow-new.XXXXXX"); trap 'clean "$new"' EXIT; trap 'exit 130' HUP INT TERM
  echo "Downloading Marrow." >&2
  curl -fSL --progress-bar --retry 3 -o "$new/marrow.tar.gz" "$from" || { echo "Marrow could not be downloaded. Nothing was installed." >&2; exit 1; }
  if [ "$(shasum -a 256 < "$new/marrow.tar.gz")" != "$sum  -" ]; then
    echo "The download is damaged, or it is not the one that this installer belongs to. Nothing was installed. Try again." >&2; exit 1
  fi
  mkdir "$new/marrow"; tar -xzf "$new/marrow.tar.gz" -C "$new/marrow"
  "$new/marrow/marrow" check
  exec 9< "$HOME"   # release/marrow takes the same lock
  python3 -Ic 'import fcntl; fcntl.flock(9, fcntl.LOCK_EX | fcntl.LOCK_NB)' 2>/dev/null || { echo "Marrow is busy in another window. Nothing was installed. Wait until that is done, and try again." >&2; exit 1; }
  trap '' HUP INT TERM   # Control-C has to wait until the folders have changed places
  if [ -e "$HOME/.marrow" ]; then
    grep -qsx '# Marrow on a Mac.*' "$HOME/.marrow/marrow" || { echo "$HOME/.marrow is something else. Nothing was installed." >&2; exit 1; }
    mv "$HOME/.marrow" "$new/old"
  fi
  mv "$new/marrow" "$HOME/.marrow"; clean "$new"; trap - EXIT HUP INT TERM
  exec "$HOME/.marrow/marrow"
}
main   # at the end, so that half a file does nothing
