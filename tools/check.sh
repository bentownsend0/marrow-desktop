#!/bin/bash
# Runs the repository's checks on Linux. tools/in-vm.sh and tools/ci.sh both call
# this, so `make check`, the Claude Code hook and GitHub agree.
# usage: tools/check.sh [--fast] ROOT
#
# Every check runs at the same time, each with its own log. The script prints
# a line for each, then the log of each that failed, and exits 1 if any failed.
# --fast leaves out the kernel tests and Blood packages that need Blood's own
# packages, which are too slow to run after every edit.
set -euo pipefail

fast=0
if [ "${1-}" = --fast ]; then fast=1; shift; fi
if [ $# -ne 1 ]; then echo "usage: tools/check.sh [--fast] ROOT" >&2; exit 2; fi
root=$(cd -- "$1" && pwd)
# shellcheck source=../vm/pins.env
. "$root/vm/pins.env"
export BLOOD_CC="${BLOOD_CC:-clang-19}"
logs=$(mktemp -d)
trap 'rm -rf -- "$logs"' EXIT

# $( ) drops a line break at the end of a name, so a check could read the wrong file.
odd=$(find "$root" -name $'*\n*' -print -quit)
if [ -n "$odd" ]; then printf 'a name contains a line break: %q\n' "$odd" >&2; exit 1; fi

names=() pids=()
job() {
  local i=${#names[@]}
  names+=("$1"); shift
  ( s=${EPOCHREALTIME/./}; r=0; "$@" || r=$?
    t=$(( ${EPOCHREALTIME/./} - s ))
    echo "$((t / 1000000)).$((t / 100000 % 10))" > "$logs/$i.time"; exit "$r" ) > "$logs/$i.log" 2>&1 &
  pids+=($!)
}

# Folders that hold build output or other people's code, not ours.
prune=( \( -name .git -o -name .blood -o -name build -o -name target \) -prune -o )

# Lists the files that match, with a 0 after each. It writes to a file, because
# bash does not notice when a command inside <( ) fails. Taken before any check
# starts, so that a check does not see the files another one is writing.
list() { find "$root" "${prune[@]}" "${@:2}" -type f -print0 > "$logs/$1" && sort -z -o "$logs/$1" "$logs/$1"; }
list files
list manifests -name package.blood

shell_syntax() {
  local f n=0 bad=0
  while IFS= read -r -d '' f; do
    case $f in
      *.sh) ;;
      *) head -n 1 -- "$f" | grep -qE '^#!.*[/[:space:]](ba|da)?sh([[:space:]]|$)' || continue ;;
    esac
    n=$((n + 1))
    bash -n -- "$f" || bad=1
  done < "$logs/files"
  echo "$n scripts read"
  return "$bad"
}

# Blood says which tests there are. It refuses to run none and exits 2, which is
# not a failure here.
blood_test() {
  local out r=0
  out=$(blood test "$@" 2>&1) || r=$?
  echo "$out"
  if [ "$r" -eq 2 ] && [ "${out##*$'\n'}" = "listed=0 picked=0 executed=0 passed=0 failed=0 skipped=0 refused=1" ]; then r=0; fi
  return "$r"
}

# Runs each step and reports every failure, not only the first. Returns 137 if a
# step was killed. Steps are fixed strings from this script; set -e does not reach
# into functions run by job, so every other command below checks its own status.
steps() {
  local bad=0 r
  for step in "$@"; do
    echo "\$ $step"
    r=0
    eval "$step" || r=$?
    [ "$r" -eq 0 ] || echo "failed: $step"
    [ "$r" -eq 0 ] || [ "$bad" -eq 137 ] || bad=$r
  done
  return "$bad"
}

# A package that needs only std: check, lint and test it where it is.
own_package() {
  cd -- "$1" || return 1
  steps "blood check" "blood lint" "blood_test"
}

# A package that uses Blood's own packages is checked inside a copy of the
# pinned Blood source as apps/NAME, the way vm/files/marrow-run builds it.
source_package() {
  local dir=$1 name src from
  name=$(sed -n 's/^ *name: "\([a-z][a-z0-9_]*\)"$/\1/p' "$dir/package.blood")
  if [ -z "$name" ]; then echo "no plain package name in $dir/package.blood"; return 1; fi
  src=${XDG_CACHE_HOME:-$HOME/.cache}/marrow-check/blood
  from=${BLOOD_SOURCE:-$BLOOD_SOURCE_URL}
  mkdir -p -- "$src" && exec 9> "$src.lock" && flock 9 && cd -- "$src" || return 1
  [ -d .git ] || git init -q || return 1
  git cat-file -e "$BLOOD_SOURCE_COMMIT^{commit}" 2>/dev/null ||
    git fetch -q --depth 1 -- "$from" "$BLOOD_SOURCE_COMMIT" || return 1
  git -c advice.detachedHead=false checkout -q --force "$BLOOD_SOURCE_COMMIT" || return 1
  [ "$(git rev-parse HEAD)" = "$BLOOD_SOURCE_COMMIT" ] || { echo "Blood source is not at the pinned commit"; return 1; }
  if git cat-file -e "HEAD:apps/$name" 2>/dev/null; then echo "Blood already has apps/$name"; return 1; fi
  rm -rf -- "apps/$name"
  trap "rm -rf -- $(printf %q "$src/apps/$name")" EXIT
  cp -R -- "$dir" "apps/$name" || return 1
  steps "blood check apps/$name" "blood lint apps/$name" "blood_test apps/$name"
}

documents() { cd -- "$root/tools/docs" && blood run docs.main -- "$root"; }

# The packages that use Blood's own packages. One that is not named here fails,
# because Blood cannot find what it depends on.
in_source=(docs/research/graphics)
for dir in "${in_source[@]}"; do
  if [ ! -f "$root/$dir/package.blood" ]; then echo "no package in $dir" >&2; exit 1; fi
done

job "shell syntax" shell_syntax
job "documents" documents
while IFS= read -r -d '' manifest; do
  dir=$(dirname -- "$manifest")
  label=${dir#"$root"/}
  label=${label//[[:cntrl:]]/?}
  if [[ " ${in_source[*]} " != *" $label "* ]]; then
    job "blood: $label" own_package "$dir"
  elif [ "$fast" = 0 ]; then
    job "blood: $label (in Blood's source)" source_package "$dir"
  fi
done < "$logs/manifests"
if [ "$fast" = 0 ]; then job "kernel tests" make -s -C "$root/kernel" test; fi

failed=0
for i in "${!names[@]}"; do
  r=0
  wait "${pids[$i]}" || r=$?
  if [ "$r" -eq 0 ]; then
    echo "ok: ${names[$i]} ($(cat "$logs/$i.time")s): $(tail -n 1 "$logs/$i.log")"
  else
    failed=1
    echo "FAILED: ${names[$i]} ($(cat "$logs/$i.time" 2>/dev/null || echo ?)s)"
    sed 's/^/    /' "$logs/$i.log"
    [ "$r" -ne 137 ] || echo "    The system stopped it, most likely because memory ran out. Run the checks again when no other Blood build is running."
  fi
done
exit "$failed"
