#!/bin/bash
# Tests giving an agent account one of the person's folders for its own tools to use.
# Run inside a throwaway Debian VM with btrfs-progs and git. It uses sudo, creates and removes the
# account "direct-agent", and mounts a 2 GB Btrfs image under a new temporary folder.
# Every refusal has a matching case that must work, and must fail for the expected reason. So a command that
# never ran or broke is not mistaken for a refusal.
set -Eeuo pipefail; PATH=$PATH:/usr/sbin
A=direct-agent; T=$(mktemp -d /var/tmp/marrow.XXXXXX); me=$(id -un); H=/home/$A/project; P=$T/person/project
fail() { trap - ERR; echo "FAILED: $*" >&2; exit 1; }
trap 'fail "line $LINENO: $BASH_COMMAND"' ERR
sudo useradd -m -s /bin/bash $A
clean() {
  trap - ERR; set +e
  sudo fsfreeze -u "${T:?}/person" 2>/dev/null; sudo systemctl thaw probepaused.slice 2>/dev/null
  sudo systemctl stop directagents.slice probepaused.slice probeswap 2>/dev/null; sudo umount "${T:?}/private/view" 2>/dev/null; sudo umount "${T:?}/person" 2>/dev/null
  sudo userdel -r $A 2>/dev/null; sudo rm -f "${T:?}/disk" "${T:?}/set-id" "${T:?}/mv"
  sudo rmdir "${T:?}/private/view" "${T:?}/private" "${T:?}/person" "${T:?}"
}
trap clean EXIT
now() { date +%s%N; }
ms() { echo "$((($(now) - $1) / 1000000)) ms"; }

# The person's private folder, on Btrfs, with a project the agent may use and a letter it may not.
truncate -s 2G "$T/disk"; mkfs.btrfs -q "$T/disk"; chmod 755 "$T"; mkdir "$T/person"
sudo mount -o loop "$T/disk" "$T/person"; sudo chown "$me:" "$T/person"; chmod 700 "$T/person"
btrfs -q subvolume create "$P"; echo private > "$T/person/letter.txt"; mkdir "$T/person/own"
cd "$P"; git init -q; git config user.name t; git config user.email t
for i in $(seq 10000); do echo "line $i needle" > "f$i.txt"; done
mkdir sub; echo keep | tee keep.txt > sub/inner.txt; ln -s ../letter.txt link; ln -s "$T/person/letter.txt" link2
git add .; git commit -qm start; cd /
ln "$P/keep.txt" "$P/hard"; rm "$P/hard"   # inside the volume it works
if why=$(ln "$T/person/letter.txt" "$P/hard" 2>&1); then fail "a hard link crossed into the project's volume"; fi
[[ $why == *"Invalid cross-device link"* ]] || fail "the hard link failed for another reason: $why"
echo "hard link from the project to a file outside it: refused by Btrfs"
s=$(now); btrfs -q subvolume snapshot -r "$P" "$T/person/before"; echo "snapshot of 10,000 files: $(ms "$s")"

# The mount makes the agent appear as the owner. Files stay the person's on disk. Its parent is closed to everyone else.
sudo mkdir -m 700 "$T/private"; sudo mkdir "$T/private/view"
sudo mount --bind -o "nosuid,nodev,X-mount.idmap=u:$(id -u):$(id -u $A):1 g:$(id -g):$(id -g $A):1" "$P" "$T/private/view"
flags=$(sudo findmnt -no OPTIONS "$T/private/view"); for f in nosuid nodev idmapped; do [[ ,$flags, == *,$f,* ]] || fail "the mount lacks $f"; done
sudo -u nobody ls "$T" >/dev/null; sudo ls "$T/private/view" >/dev/null
if why=$(sudo -u nobody ls "$T/private/view" 2>&1); then fail "another account can reach the mount"; fi
[[ $why == *"Permission denied"* ]] || fail "another account failed for another reason: $why"
echo "another account reaches the mount: refused"

run() { sudo systemd-run -q --wait --pipe --uid=$A --slice=directagents.slice -p BindPaths="$T/private/view:$H" \
  -p WorkingDirectory=$H "${opts[@]}" bash -c "$1" 2>/dev/null; }
strict=(-p InaccessiblePaths="$T" -p NoNewPrivileges=yes -p RestrictSUIDSGID=yes); opts=("${strict[@]}")
# The agent's own shell reports the result and the error message.
ask() { local out; out=$(run "e=\$( ( $1 ) 2>&1 >/dev/null ); echo \"ran \$? \$e\"") || true; read -r ran code why <<< "$(tr '\n' ' ' <<< "$out")"; [ "$ran" = ran ] || fail "no answer to: $1"; }
allowed() { ask "$2"; [ "$code" = 0 ] || fail "$1: expected allowed, got: $why"; echo "$1: allowed"; }
# refused NAME REASON COMMAND
refused() { ask "$3"; [ "$code" != 0 ] || fail "$1: it was allowed"; [[ $why =~ $2 ]] || fail "$1: failed for another reason: $why"; echo "$1: refused"; }
no='Permission denied'
allowed "search 10,000 files" "grep -rlq 'line 77 ' ."
allowed "edit and commit" "echo new > made.txt && echo x >> keep.txt && git add -A && git commit -qm agent && [ -z \"\$(git status -s)\" ]"
allowed "delete a file" "rm f5.txt && ! [ -e f5.txt ]"
[ "$(stat -c %U "$P/made.txt")" = "$me" ]; echo "owner of the agent's new file: the person"
[ "$(cat "$T/person/letter.txt")" = private ]
allowed "follow a link inside the folder" "ln -s keep.txt inside && cat inside"
refused "follow a link that climbs out of the folder" "No such file" "cat link"
refused "read the person's letter through a link" "$no" "cat link2"
refused "read the person's letter by its path" "$no" "cat '$T/person/letter.txt'"
refused "read the snapshot" "$no" "ls '$T/person/before'"
allowed "copy a program and make it runnable" "cp /bin/true t && chmod 755 t && ./t"
refused "mark a program to run as its owner" "Operation not permitted" "chmod u+s t"
touch "$P/x"; rm "$P/x"; if why=$(touch "$T/person/before/x" 2>&1); then fail "the snapshot can be changed"; fi
[[ $why == *"Read-only file system"* ]] || fail "the snapshot failed for another reason: $why"; echo "change the snapshot, even as the person: refused"

# The mount's own flags, without the settings above. The same files work where the flags are missing.
opts=(); cp /usr/bin/id "$T/set-id"; cp /usr/bin/id "$P/set-id"; chmod 4755 "$T/set-id" "$P/set-id"; sudo mknod -m 666 "$P/null" c 1 3
[ "$(run "$T/set-id -un")" = "$me" ]
[ "$(run "./set-id -un")" = $A ]; echo "a set-ID program already in the folder: runs as the agent, not as its owner"
allowed "use a device file outside the folder" "echo > /dev/null"
refused "use a device file already in the folder" "$no" "echo > null"
opts=("${strict[@]}"); sudo rm "$P/null"   # root owns it, so the agent could not delete it

allowed "make a volume inside the folder" "/usr/bin/btrfs subvolume create nested && echo hidden > nested/f"
btrfs -q subvolume snapshot -r "$P" "$T/person/after"
if [ -e "$T/person/after/nested/f" ]; then fail "the snapshot holds the inner volume's files"; fi
[ "$(find "$P" -mindepth 1 -type d -inum 256)" = "$P/nested" ]
echo "the next snapshot misses that volume's files, and a search finds the volume: yes"

# Putting back the whole folder after the worst case: swap in a fresh copy, so nothing is written through a link.
state() { (cd "$1" && find . -printf '%P %y %m %U %G %s %T@ %l\n' | sort && find . -type f -print0 | sort -z | xargs -0 sha256sum); }
id() { lsattr -dv "$1" | awk '{ print $1 }'; stat -c %i "$1"; }   # which change to the disk made a folder, and its number
sub=$(id "$P/sub")
allowed "delete everything and leave links to the person's files" \
  "/usr/bin/find . -mindepth 1 -delete; ln -s ../own sub; ln -s ../letter.txt keep.txt; [ \$(ls -A | wc -l) = 2 ]"
btrfs -q subvolume snapshot "$T/person/before" "$T/person/new"; s=$(now); mv -T --exchange "$T/person/new" "$P"; echo "put the folder back: $(ms "$s")"
state "$P" > "$T/person/a"; state "$T/person/before" > "$T/person/b"; [ "$(wc -l < "$T/person/a")" -gt 20000 ]; cmp "$T/person/a" "$T/person/b"
[ "$(cat "$T/person/letter.txt")" = private ]; [ -z "$(ls -A "$T/person/own")" ]
echo "names, contents, dates and rights match, .git included, and nothing outside changed: yes"
[ "$(id "$P/sub")" = "$sub" ]
# Putting the same snapshot back twice hands out the same numbers twice. The snapshot for undo, taken in between, ends the
# change to the disk that made the first folder. So a second one always belongs to a later change.
mkdir "$P/again"; first=$(id "$P/again"); btrfs -q subvolume snapshot -r "$P" "$T/person/undo"; rmdir "$P/again"
btrfs -q subvolume snapshot "$T/person/before" "$T/person/third"; mkdir "$T/person/third/again"; second=$(id "$T/person/third/again")
[ "${first#*$'\n'}" = "${second#*$'\n'}" ] || fail "the two folders have different numbers, so this shows nothing: $first, $second"
[ "$first" != "$second" ] || fail "two folders look like the same one: $first"; [ "$(id "$T/person/undo/again")" = "$first" ]
echo "a folder that was put back can be told from another with the same name and number: yes"

# A swap that is stuck in the kernel because the disk does not answer. It cannot be ended, and happens once the disk is back.
# The pause must last until then. usage: stuck LIMIT, which is how long the service manager waits for a killed program.
mkdir "$T/person/here" "$T/person/there"; cp "$(command -v mv)" "$T/mv"
sudo systemd-run -q --collect --unit=probepaused --slice=probepaused.slice sleep 300
frozen() { [ "$(systemctl show -P FreezerState probepaused.slice)" = frozen ]; }
stuck() {
  local first; first=$(stat -c %i "$T/person/here"); sudo systemctl freeze probepaused.slice; frozen; sudo fsfreeze -f "$T/person"
  sudo systemd-run -q --unit=probeswap -p RuntimeMaxSec=1 -p KillSignal=SIGKILL -p TimeoutStopSec="$1" \
    -p "ExecStopPost=systemctl thaw probepaused.slice" "$T/mv" -T --exchange "$T/person/here" "$T/person/there"
  sleep 5; paused=yes; frozen || paused=no; [ "$(systemctl show -P ActiveState probeswap)" != active ]
  sudo fsfreeze -u "$T/person"; for _ in $(seq 50); do frozen || break; sleep .1; done
  if frozen; then fail "the pause did not end"; fi
  result=$(systemctl show -P Result probeswap); sudo systemctl reset-failed probeswap
  [ "$(stat -c %i "$T/person/here")" != "$first" ] || fail "the stuck swap never happened, so this shows nothing"
}
stuck 1; [ "$paused" = no ] || fail "the pause outlasted the limit, so the next test shows nothing"
stuck infinity; [ "$paused" = yes ] || fail "the pause ended while the swap was still to come"
[ "$result" = timeout ]; echo "a swap that the disk holds up keeps the pause until it is over, and has happened although the job counts as failed: yes"

# Taking access away while a detached program holds a file open. The agent still has the folder that was swapped out.
held=$T/person/new/held.txt
sudo systemd-run -q --collect --uid=$A --slice=directagents.slice -p BindPaths="$T/private/view:$H" \
  bash -c "setsid bash -c 'exec 3>>$H/held.txt; while :; do echo tick >&3; sleep .02; done' & sleep 60"
size() { stat -c %s "$held"; }
sleep .5; a=$(size); sleep .2; [ "$(size)" -gt "$a" ]   # it is writing
group=/sys/fs/cgroup$(systemctl show -P ControlGroup directagents.slice); s=$(now)
echo 1 | sudo tee "$group/cgroup.kill" >/dev/null
while pgrep -u $A >/dev/null; do sleep .01; done
sudo umount "$T/private/view"; echo "agent ended and folder taken away: $(ms "$s")"
a=$(size); sleep .3; [ "$(size)" = "$a" ]; echo "writes stopped: yes"
echo "All answers were as expected."
