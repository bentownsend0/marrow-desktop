#!/bin/bash
# Tests replacing a file or folder without losing a change made at the last moment.
# Run inside a throwaway Debian VM as the person, in a folder of theirs on Btrfs. It needs no administrator rights.
# usage: swap.sh FOLDER
set -Eeuo pipefail
fail() { trap - ERR; echo "FAILED: $*" >&2; exit 1; }
trap 'fail "line $LINENO: ${BASH_COMMAND%%$'"'\n'"'*}"' ERR
folder=$(realpath -e "$1"); T=$(mktemp -d "$folder/swap.XXXXXX")
trap 'systemctl --user -q stop swaptest.slice 2>/dev/null || true; rm -rf "${T:?}"' EXIT; cd "$T"
[ "$(findmnt -no FSTYPE -T .)" = btrfs ]; btrfs -q subvolume create other

python3 - <<'P'
import ctypes, errno, fcntl, glob, os, resource, signal, subprocess, time
signal.signal(signal.SIGIO, lambda *_: None)
resource.setrlimit(resource.RLIMIT_NOFILE, (resource.getrlimit(resource.RLIMIT_NOFILE)[1],) * 2)   # it can hold many saves
libc = ctypes.CDLL(None, use_errno=True)
def write(name, text): open(name, "w").write(text)
def read(name): return open(name).read()
def ino(name):
    try: return os.lstat(name).st_ino
    except FileNotFoundError: pass
def save(text, name="file"): write("save", text); os.rename("save", name)   # how most editors save
def swap(a, b):   # both names change places in one step
    if libc.renameat2(-100, a.encode(), -100, b.encode(), 2): raise OSError(ctypes.get_errno(), "swap")
def link(fd, path):   # gives it a name, or one more, if that is free
    if libc.linkat(-100, b"/proc/self/fd/%d" % fd, -100, path.encode(), 0x400): raise OSError(ctypes.get_errno(), "link")
def lease(name=None, also=None):   # Without a name: a new file that has none, on the same volume, so nothing else can open it
    fd = os.open(name or ".", os.O_RDONLY | os.O_NOFOLLOW if name else os.O_RDWR | os.O_TMPFILE)
    try:
        if also: link(fd, also)   # fails if the file has been replaced since it was opened
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_WRLCK); return fd
    except (BlockingIOError, FileNotFoundError): os.close(fd)
def agent(text="agent"): global new; new = text   # what the agent wants in the file
def waiting(fd): return fcntl.fcntl(fd, fcntl.F_GETLEASE) != fcntl.F_WRLCK   # another program wants to open it
def look():   # what the service reads before it decides
    with open("file") as f: return os.fstat(f.fileno()).st_ino, f.read()

LIMIT = .1; nothing = lambda: None; rounds = 0; events = set()
def replace(checked, before=nothing, between=nothing, each=nothing, after=nothing, approval=False):
    """Puts the agent's text in place of "file" and says whether it stayed. The functions let a test act at the worst
    moment. approval means the change needs one, so nobody may see it if it is taken back.
    Every file gets a second name before it is put at the path, so none can vanish: "old", "mine" for the agent's, and
    "back1" and so on for a save that is put back. "new" is what came out.
    Sets events. The person has to be told of each: "late" if a program has or wants a file of theirs that is no longer
    at the path, "opened" if one wants the agent's version that was taken back, "gave up" if saves kept coming, "gone" if
    somebody took the file away from the path."""
    global rounds
    for name in {"old", "mine", "new", *glob.glob("back*")}:
        if ino(name): os.unlink(name)
    events.clear(); done = False; back = []; mine = lease(); os.write(mine, new.encode()); held = [mine]
    try:
        fd = lease("file", "old")                         # 1. claim
        if fd is None: return False
        held.append(fd)
        if (os.fstat(fd).st_ino, os.pread(fd, 1 << 20, 0).decode()) != checked: return False   # 2. check
        link(mine, "mine"); link(mine, "new"); before()
        try:
            swap("new", "file")                           # 3. swap
            put, out = os.fstat(mine).st_ino, ino("new")  # 4. check what came out, and that nobody is waiting for it
            done = out == checked[0] and not waiting(fd)
            if not done:
                between(); end = time.monotonic() + LIMIT
                while True:   # Put back what came out, until what comes out is what we put there last. The newest save wins.
                    each(); back.append(f"back{len(back) + 1}"); os.link("new", back[-1])
                    swap("new", "file"); rounds += 1; expected, put, out = put, out, ino("new")
                    if out == expected: break
                    if time.monotonic() > end: events.add("gave up"); break   # only the person's own saves are moving by now
        except FileNotFoundError: events.add("gone")      # then the path stays free, because that is what they did last
        # 5. A program that found a file at the path just before we moved it shows up now. So hold on to every file that
        # was there and is not any more. The real service holds on for a second. The one at the path is free at once.
        if approval and not done: os.ftruncate(mine, 0)
        here = ino("file")
        for claim in [c for c in held if os.fstat(c).st_ino == here]: held.remove(claim); os.close(claim)
        seen = {here, checked[0], os.fstat(mine).st_ino if mine in held else None}
        for name in "new", *back:   # saves of theirs that a newer one replaced
            if ino(name) in seen: continue
            seen.add(ino(name)); theirs = lease(name)   # None if a program has it open
            held.append(theirs) if theirs else events.add("late")
        after(); events.update("opened" if c == mine else "late" for c in held if waiting(c)); return done
    finally:
        if approval and not done and mine in held: os.ftruncate(mine, 0)
        for claim in held: os.close(claim)

editors = []
def opener(name="file"):   # a program that opens a claimed file, has to wait, and then adds a line to it
    editors.append(subprocess.Popen(["bash", "-c", f"exec 3<>{name}; cat <&3 > seen; echo late >&3"])); time.sleep(.3); assert editors[-1].poll() is None
def closed():
    while editors: assert editors.pop().wait(5) == 0
def case(says, change, file, told=(), kept={}, **moments):
    write("file", "checked"); agent(); assert replace(look(), **moments) == change; closed()
    assert events == set(told), (says, events)
    for name, text in {"file": file, **kept}.items(): assert (read(name) if ino(name) else None) == text, (says, name, read(name))
    print(f"{says}: yes")
def both(*steps): return lambda: [step() for step in steps]
renamed = lambda: save("saved")

write("file", "checked"); agent(); other = open("file")
assert not replace(look()); other.close(); assert replace(look()) and read("file") == "agent" and read("old") == "checked"
print("a file another program has open is left alone, and a closed one is replaced: yes")
write("file", "checked"); agent(); seen = look(); write("file", "changed"); assert ino("file") == seen[0]
assert not replace(seen) and read("file") == "changed"; assert replace(look()) and not events
print("a save into the same file after the service read it is noticed: yes")
case("a program that opens the file meanwhile waits, the change is taken back, and its save is in the file",
     False, "checkedlate\n", before=opener)
case("a save by renaming is put back", False, "saved", before=renamed)
case("so is a second one while that happens", False, "saved again", before=renamed, between=lambda: save("saved again"))
case("a program waits for the old file while another saves by renaming: the old file is kept with what was written into it",
     False, "saved", ["late"], {"old": "checkedlate\n"}, before=both(opener, renamed))
case("a program that had already found the old file is noticed after the swap, and its save is in the kept version",
     True, "agent", ["late"], {"old": "checkedlate\n"}, after=lambda: opener("old"))
case("a save into the agent's file just before it is taken back is noticed, so that file can be kept",
     False, "saved", ["opened"], {"mine": "agentlate\n"}, before=renamed, between=opener)
for when, moment in {"before": {"between": opener}, "just after": {"after": lambda: opener("mine")}}.items():
    case(f"if the change needed an approval, a program that opens it {when} it is taken back finds nothing in it",
         False, "saved", ["opened"], {"mine": "late\n", "seen": ""}, before=renamed, approval=True, **moment)
case("nor does it if somebody deletes the file at that moment, and nothing is put at the free path",
     False, None, ["gone", "opened"], {"mine": "late\n", "seen": "", "old": "checked", "new": "saved"},
     before=renamed, between=both(opener, lambda: os.unlink("file")), approval=True)
case("if the file is deleted before the swap, nothing is put there either", False, None, ["gone"], {"old": "checked"},
     before=lambda: os.unlink("file"))

# Two saves, and a program that opens the first one in the moment it is back at the path.
def stale(then=nothing):
    if read("file") != "saved": return
    editors.append(subprocess.Popen(["bash", "-c", "exec 3>>file; : > ready; sleep .5; echo late >&3"]))
    while not ino("ready"): time.sleep(.001)
    os.unlink("ready"); then()
case("a program that has an older save open when a newer one takes its place is noticed, and both are kept",
     False, "saved again", ["late"], {"new": "savedlate\n"}, before=renamed, between=lambda: save("saved again"), each=stale)
case("the same if a third save takes the place of the one it has open",
     False, "saved last", ["late"], {"back1": "savedlate\n"}, before=renamed, between=lambda: save("saved again"),
     each=lambda: stale(lambda: save("saved last")))

saves = theirs = 0
def another():
    global saves, theirs
    if saves == 1: theirs = ino("file")   # the agent's version is there now, and must never be again
    assert saves < 2 or ino("file") != theirs; saves += 1; save(f"save {saves}")
write("file", "checked"); agent(); start = time.monotonic(); assert not replace(look(), before=another, each=another)
took = time.monotonic() - start; assert events == {"gave up"} and saves > 10 and LIMIT < took < LIMIT + .1, (events, saves, took)
assert {read("file"), read("new")} == {f"save {saves - 1}", f"save {saves}"}, (read("file"), read("new"), saves)
print("when a save lands before every single swap, it stops after a tenth of a second with the last two saves in hand: yes")

# The same by chance: one program saves as fast as it can while another keeps replacing the file.
kept = undone = rounds = 0; end = time.time() + 5
while time.time() < end:
    save("0"); saver = os.fork()
    if not saver:
        for n in range(1, 21): write("save", str(n)); os.rename("save", "file"); time.sleep(.0002)
        os._exit(0)
    while not os.waitpid(saver, os.WNOHANG)[0]:
        checked = look(); agent(checked[1].split()[0] + " and the agent's change")
        if replace(checked): kept += 1
        else: undone += 1
        assert not events, events
    assert read("file").split()[0] == "20", "a save was lost: " + read("file")
assert kept > 100 and undone > 100 and rounds > 100, (kept, undone, rounds)
print(f"the last save survives when both keep going for 5 seconds ({kept} changes made, {undone} refused, {rounds} swapped back): yes")

# A new file, or one that was deleted: prepare it without a name on the same volume, then give it one if the name is free.
mine = lease(); os.write(mine, b"back"); link(mine, "deleted"); os.close(mine); assert read("deleted") == "back"
mine = lease(); os.write(mine, b"back")
try: link(mine, "file"); raise SystemExit("FAILED: it overwrote a file")
except FileExistsError: os.close(mine)
print("a file with no name can be put at a free path, and never over another file: yes")
write("other/new", "agent")
try: swap("other/new", "file"); raise SystemExit("FAILED: the swap crossed volumes")
except OSError as e: assert e.errno == errno.EXDEV, e
print("a file from another volume cannot be swapped in, so it has to be prepared on the same one: yes")
P

# A whole folder: pause the person's other programs, look again, swap, and let them go on. All of that is one unit that
# the service manager watches. If it dies or takes too long, it is ended first and only then is the pause. The unit becomes
# the program that swaps, and the manager waits for that program however long it takes. direct.sh tests that with a stuck disk.
start() { systemd-run --user -q --collect --unit="swaptest-$1" --slice=swaptest.slice -p WorkingDirectory="$2" bash -ec "$3"; }
cat > step <<'B'
set -e; T=$PWD
inside() { # Processes with a file or folder in "old" open, mapped, or as their current folder
  local p; for p in /proc/[0-9]*; do
    { readlink "$p"/cwd "$p"/root "$p"/fd/*; sed 's/^[^/]*//' "$p/maps"; } 2>/dev/null | grep -E "^$T/old(/|\$)" >/dev/null && cat "$p/comm"; done || true; }
paused() { local a; a=$(cat old/f); sleep .2; [ "$(cat old/f)" = "$a" ]; }
[ "$1" != late ] || sleep .8
systemctl --user freeze swaptest.slice; paused; cat old/f > at
inside > found; if [ -s found ]; then exit 3; fi
if diff -rq old copy >/dev/null; then exit 4; fi   # the test saves all the time, so there must be a late save
rm -rf copy; cp -a old copy; diff -r old copy
[ "$1" = go ] || sleep 60
exec mv -T --exchange copy old
B
old() { stat -c %i old; }   # Which folder is at the path. The way the unit ended does not say, because it can be ended just after the swap.
step() { # HOW. Sets $code to how the unit ended. The person's programs must go on afterwards in every case.
  rm -f at found; code=0
  systemd-run --user -q --collect --wait --unit=swapstep -p WorkingDirectory="$T" -p RuntimeMaxSec=1 -p KillSignal=SIGKILL \
    -p TimeoutStopSec=infinity -p "ExecStopPost=systemctl --user thaw swaptest.slice" bash step "$1" 2>/dev/null || code=$?
  sleep .3; [ "$(cat old/f)" -gt "$(cat at)" ] || fail "$1: the person's programs did not go on"
}
rm -f old; mkdir old; echo 0 > old/f; echo held > old/held; cp -a old copy; first=$(old)
# It writes beside the folder and not in it, because it can be paused while it writes and would then be found itself.
start saver "$T" 'i=0; while :; do i=$((i+1)); echo $i > next; mv next old/f; done'
for how in "in the folder:$T/old:exec sleep 60" "with a file of it open:/:exec sleep 60 3<'$T/old/held'"; do
  start inside "$(cut -d: -f2 <<< "$how")" "$(cut -d: -f3 <<< "$how")"; sleep .3; step go
  [ "$code" = 3 ] || fail "a program ${how%%:*}: the unit ended with $code"
  [ "$(cat found)" = sleep ] || fail "a program ${how%%:*}: found $(xargs < found)"
  [ "$(old)" = "$first" ] || fail "it swapped with a program ${how%%:*}"
  systemctl --user stop swaptest-inside; echo "a program ${how%%:*} is found, and the folder is left alone: yes"
done
for how in "takes too long:hang" "pauses them late:late"; do
  step "${how#*:}"; [ "$code" != 0 ] || fail "nothing ended the unit although it ${how%:*}"
  [ "$(old)" = "$first" ] || fail "it swapped although it ${how%:*}"
  echo "if the unit ${how%:*}, it ends without a swap and the person's programs go on: yes"
done
rm -f at; (until [ -s at ]; do sleep .05; done; systemctl --user kill -s KILL swapstep) & s=$(date +%s%N); step hang; wait
[ "$code" != 0 ] || fail "the unit was not killed"; [ $((($(date +%s%N) - s) / 1000000)) -lt 1200 ] || fail "it ran out of time before it was killed"
[ "$(old)" = "$first" ] || fail "it swapped although it was killed"; echo "the same if it is killed during the pause: yes"
step go; [ "$code" = 0 ] || fail "the swap ended with $code"; [ "$(old)" != "$first" ] || fail "nothing was swapped"
[ "$(cat copy/f)" = "$(cat at)" ] || fail "the old folder changed after the last look"
echo "a late save is found while they are paused, and none is lost in the swap: yes"
echo "All answers were as expected."
