#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# It lets agents ask, flood, forge and crash, and reads what the activity log says about it (docs/adr/0014).
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
sudo test -e /var/lib/marrow/agents/allowed || fail "agents are stopped. Run 'sudo marrow-agent allow' in the machine first"
# As in check-agents.sh: a machine that is set aside for tests, and one test at a time.
tests=/etc/marrow/only-for-tests
{ exec 5< $tests; } 2>/dev/null || fail "this test makes and removes agents. In a machine that you use only for tests, run 'sudo touch $tests' first"
flock -n 5 || fail "another test runs in this machine"
[ -z "$(getent passwd | grep ^agent-)" ] || fail "this machine has agents. Run this test in a machine that has none"
tmp=$(mktemp -d); chmod 755 "$tmp"; made=()
in=login$$ ssh=logssh$$ log=/var/lib/marrow/log base="/home/person/marrow log check $$" limits=/run/systemd/system/marrow-control.service.d
clean() {
  trap - ERR; set +e
  sudo rm -rf "${limits:?}" "/run/systemd/system/marrow-proxy@$in.service.d"; sudo systemctl daemon-reload
  # An agent that connects would start the service again through its socket. The volume may be full, so it goes before the agents.
  sudo systemctl stop marrow-control.socket marrow-control.service marrow-journal.service
  sudo umount $log; sudo systemctl reset-failed marrow-control.service marrow-journal.service 2>/dev/null; sudo systemctl start marrow-control.socket marrow-control.service
  for name in "${made[@]}"; do sudo marrow-agent remove $name; done
  sudo rm -rf --one-file-system "${base:?}" "${tmp:?}"
}
trap clean EXIT
# The log gets a small volume of its own for this test, which can be filled.
truncate -s 120M "$tmp/volume"; sudo mkfs.ext4 -q -m 0 "$tmp/volume"; sudo mount -o loop "$tmp/volume" $log; sudo chown root:person $log; sudo chmod 750 $log
sudo systemctl restart marrow-control.service

ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
sudo marrow-agent add $in 64M; made+=($in); sudo marrow-agent add $ssh 64M "$(cat "$tmp/key.pub")"; made+=($ssh)
# The journal counts what the proxy says for a minute, which is long for a test.
sudo mkdir "/run/systemd/system/marrow-proxy@$in.service.d"; printf '[Service]\nLogRateLimitIntervalSec=2s\n' | sudo tee "/run/systemd/system/marrow-proxy@$in.service.d/check.conf" >/dev/null; sudo systemctl daemon-reload
sudo install -d -o person -g person "$base" "$base/work"; echo "some words" | sudo -u person tee "$base/work/notes.txt" >/dev/null
for name in $in $ssh; do sudo marrow-agent folders $name add "$base/work"; done

cat > "$tmp/check.py" <<'P'
import json, os, pwd, re, shutil, signal, socket, subprocess, sys, time
tmp, base, a, b, limits = sys.argv[1:]
LOG, notes = "/var/lib/marrow/log/activity", f"{base}/work/notes.txt"
def ok(what): print("ok:", what, flush=True)
def fail(what): sys.exit(f"FAILED: {what}")
def same(got, want, what):
    if got != want: fail(f"{what}: {str(got)[:900]} and not {str(want)[:900]}")
def run(*command): return subprocess.run(command, check=True, capture_output=True, text=True).stdout
def until(true, what, seconds=15):
    end = time.monotonic() + seconds
    while not (got := true()):
        if time.monotonic() > end: fail(f"this did not happen in {seconds} seconds: {what}")
        time.sleep(.05)
    return got
def main_pid(unit): return int(run("systemctl", "show", "-P", "MainPID", unit))
CONTROL = "marrow-control.service"

def lines(start=0):
    """The whole lines of the log from a place in it. Every line that is there is one object, or empty."""
    with open(LOG, "rb") as f: f.seek(start); text = f.read()
    return [json.loads(line) for line in text[:text.rfind(b"\n") + 1].split(b"\n") if line]
def size(): return os.stat(LOG).st_size
def of(name, start=0): return [x for x in lines(start) if x.get("agent") == name]
def without(entry, *keys): return {k: v for k, v in entry.items() if k not in keys}

number = 0
def question(tool, **given):
    global number; number += 1
    meta = {"io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": {}}
    return json.dumps({"jsonrpc": "2.0", "id": number, "method": "tools/call", "params": {"_meta": meta, "name": tool, "arguments": given}}).encode() + b"\n"
class Agent:
    """A connection that comes from an agent's account, but from none of its units."""
    def __init__(self, name):
        self.s = socket.socket(socket.AF_UNIX); self.s.settimeout(20); self.rest = b""
        who = pwd.getpwnam("agent-" + name); os.setegid(who.pw_gid); os.seteuid(who.pw_uid)
        try: self.s.connect(f"/run/marrow/doors/{name}.sock")
        finally: os.seteuid(0); os.setegid(0)
    def said(self):
        """The next answer, or None when the connection has ended."""
        while b"\n" not in self.rest:
            try: got = self.s.recv(1 << 20)
            except ConnectionResetError: got = b""
            if not got: return None
            self.rest += got
        line, self.rest = self.rest.split(b"\n", 1); return json.loads(line)
    def do(self, tool, **given):
        try: self.s.sendall(question(tool, **given))
        except BrokenPipeError: return None
        return self.said()

def begin(text, *asked):
    home = f"/var/lib/agents/{a}/home"
    with open(f"{home}/ask", "wb") as f: f.write(b"".join(asked))
    with open(f"{home}/start", "w") as f: f.write("#!/bin/sh\n" + text)
    os.chmod(f"{home}/ask", 0o644); os.chmod(f"{home}/start", 0o755)
    # systemd lets a program start only a few times in ten seconds.
    subprocess.run(["systemctl", "reset-failed", f"marrow-agent-run-{a}.service"], capture_output=True)
    run("sudo", "-u", "person", "sudo", "-n", "marrow-agent", "start", a)
def program(text, *asked):
    """Runs a program of the installed agent until it ends, and gives the task that it had."""
    start = size(); begin(text, *asked)
    until(lambda: any(x["kind"] == "ended" for x in of(a, start)), "a program ends")
    return start, next(x["task"] for x in of(a, start) if x["kind"] == "started")

def entries():
    fake = '","task":"0","ok":true}\n{"at":1,"kind":"request","agent":"person","what":"whoami"}\n\u2028{"at":1}'
    start, task = program("marrow-bridge < ask > answers", question("whoami"), question("files.read", path=notes), question("files.read", path="/home/person/" + fake),
        question("files.list", path=f"{base}/work", task="0" * 32), question(fake))
    same(re.fullmatch("[0-9a-f]{32}", task) is None, False, "a task")
    got = [without(x, "at") for x in lines(start) if x["kind"] in ("request", "result")]
    first = got[0]["n"]
    ask = lambda n, **more: {"kind": "request", "n": first + n, "agent": a, "task": task, **more}
    want = [ask(0, what="whoami"), {"kind": "result", "n": first, "ok": True}, ask(1, what="files.read", path=notes), {"kind": "result", "n": first + 1, "ok": True},
        ask(2, what="files.read", path="/home/person/" + fake), {"kind": "result", "n": first + 2, "ok": False, "why": "You have not been granted this path."}]
    same(got[:6], want, "the first requests")
    same([(x.get("what"), x.get("task"), x.get("more")) for x in got[6:] if x["kind"] == "request"], [("unknown", task, "files.list"), ("unknown", task, fake)], "requests that are no good")
    same([x["ok"] for x in got[6:] if x["kind"] == "result"], [False, False], "their results")
    same([(x["kind"], x["program"], x.get("ok")) for x in of(a, start) if x["kind"] in ("started", "ended")], [("started", "run", None), ("ended", "run", True)], "its start and end")
    ok("each request is in the log with its task, before its result, and an agent's words cannot make an entry or name a task")
    if program("true")[1] == task: fail("two programs had one task")

def outside():
    """Two connections over SSH, at the same time."""
    start = size(); key = ["ssh", "-F", "none", "-i", f"{tmp}/key", "-o", "IdentitiesOnly=yes", "-o", "StrictHostKeyChecking=no", "-o", "UserKnownHostsFile=/dev/null", "-o", "LogLevel=ERROR", "-o", "BatchMode=yes", f"agent-{b}@127.0.0.1"]
    two = [subprocess.Popen(key, stdin=subprocess.PIPE, stdout=subprocess.PIPE) for _ in range(2)]
    for one in two: one.stdin.write(question("files.read", path=notes)); one.stdin.flush()
    for one in two:
        if json.loads(one.stdout.readline())["result"]["isError"]: fail("an outside agent cannot read")
    for one in two: one.stdin.close(); one.wait(20)
    until(lambda: len([x for x in of(b, start) if x["kind"] == "ended"]) == 2, "both connections end")
    tasks = [x["task"] for x in of(b, start) if x["kind"] == "request"]
    same(len(set(tasks)), 2, "the tasks of two connections"); same(sorted(tasks), sorted(x["task"] for x in of(b, start) if x["kind"] == "started"), "tasks and starts")
    ok("each connection of an outside agent has a task of its own")

def refusals():
    get = "curl -s -m 5 https://%s/ -o /dev/null; "
    # The journal takes more than the unit's number when the disk has much room.
    start, _ = program(get % "one.example" + get % "many[1-400].example" + "sleep 2.5; " + get % "last.example")
    until(lambda: any(x.get("host") == "last.example" for x in of(a, start)), "the last refusal is in the log")
    got = [x for x in lines(start) if x["kind"] == "refused" or x.get("what") == "refused"]
    same([x for x in got if x["kind"] == "missed" and "agent" in x], [], "entries that say whose the missing ones were")
    same(without(got[0], "at"), {"kind": "refused", "agent": a, "host": "one.example", "port": "443"}, "a refused address")
    missed = sum(x["count"] for x in got if x["kind"] == "missed")
    if not missed: fail("the journal left nothing out")
    same(missed + sum(x["kind"] == "refused" for x in got), 402, "all refusals")
    start = size()
    run("sudo", "-u", "person", "sh", "-c", "echo refused forged.example 443 | systemd-cat -t squid"); program(get % "after.example")
    until(lambda: any(x.get("host") == "after.example" for x in of(a, start)), "a refusal after the forged one")
    if "forged" in str(lines(start)): fail("the person's program made an entry about the network")
    ok("the log has the refused addresses, and how many of them the journal left out")

def closed():
    def refused(name, *command):
        if subprocess.run(["sudo", "-u", name, *command], capture_output=True).returncode == 0: fail(f"{name} can do this: {command}")
    run("sudo", "-u", "person", "head", "-c", "1", LOG)
    refused(f"agent-{a}", "head", "-c", "1", LOG)
    for command in ("echo x >> $0", ": > $0", 'rm -f "$0"', 'mv "$0" "$0.was"', 'echo x > "$0.new"'): refused("person", "sh", "-c", command, LOG)
    for how in ("r+b", "wb"):
        try: open(LOG, how); fail("root can write over the log")
        except PermissionError: pass
    ok("the person can read the log and not change it, and agents cannot read it")

def flood():
    start, begun = size(), time.monotonic(); one, other = Agent(a), Agent(b); asked = question("whoami") * 100; one.s.setblocking(False); slowest = 0
    while (now := time.monotonic()) < begun + 6:
        try: one.s.send(asked)   # half a line at the end does no harm here
        except BlockingIOError: pass
        try: one.s.recv(1 << 20)
        except BlockingIOError: pass
        if other.do("whoami") is None: fail("the other agent lost its connection")
        slowest = max(slowest, time.monotonic() - now)
    got = lines(start); others = {x["n"] for x in got if x["kind"] == "request" and x["agent"] == b}
    grown = sum(len(json.dumps(x, separators=(",", ":"))) + 2 for x in got if x.get("n") not in others); most = (1 << 20) + 4096 * 7 + (64 << 10)
    if not 1 << 20 < grown < most: fail(f"a flood added {grown} bytes")
    if slowest > 1: fail(f"another agent waited {slowest:.1f} seconds")
    ok(f"a flood of requests adds {grown >> 10} KiB in 6 seconds, and another agent waits {slowest * 1000:.0f} ms at most")

def crash():
    one = Agent(b); same(one.do("files.read", path=notes)["result"]["isError"], False, "a file")
    workers = run("systemctl", "list-units", "--plain", "--no-legend", f"marrow-files-{b}@*").split(); worker = main_pid(workers[0])
    os.kill(worker, signal.SIGSTOP); start = size(); one.s.sendall(question("files.read", path=notes))
    until(lambda: of(b, start), "the request is in the log"); was = main_pid(CONTROL); os.kill(was, signal.SIGKILL)
    same(one.said(), None, "the answer of a service that was killed")
    until(lambda: any(x["kind"] == "service" for x in lines(start)), "the next one says that it has started")
    same([x["kind"] for x in lines(start) if x["kind"] != "ended"][:2], ["request", "service"], "a request that was cut off")
    until(lambda: main_pid("marrow-journal.service"), "the journal's part runs again")
    same(Agent(b).do("whoami")["result"]["isError"], False, "a request after that")
    if [x for x in lines(start) if x["kind"] == "missed"]: fail("the journal's part lost its place")
    ok("when the control service is killed, the log shows which request had no result, and the service comes back")

def reused():
    """A process connects and ends, and another gets its number before the control service looks."""
    was = main_pid(CONTROL); os.kill(was, signal.SIGSTOP); s = socket.socket(socket.AF_UNIX); s.settimeout(20); who = pwd.getpwnam("agent-" + b)
    try:
        for _ in range(20):
            first = os.fork()
            if not first:
                os.setgid(who.pw_gid); os.setuid(who.pw_uid)
                s.connect(f"/run/marrow/doors/{b}.sock"); os._exit(0)
            os.waitpid(first, 0)
            with open("/proc/sys/kernel/ns_last_pid", "w") as f: f.write(str(first - 1))
            second = subprocess.Popen(["sleep", "60"])
            if second.pid == first: break
            second.kill(); second.wait(); s.close(); s = socket.socket(socket.AF_UNIX); s.settimeout(20)
        else: fail("no process got the number of another")
    finally: os.kill(was, signal.SIGCONT)
    try: s.sendall(question("whoami")); got = s.recv(1 << 16)
    except (BrokenPipeError, ConnectionResetError): got = b""
    second.kill(); second.wait(); same(got, b"", "the answer to a connection whose process has gone")
    ok("a process that has the number of the one that connected does not count as that one")

def removed():
    """An agent goes while the control service has a question of it that it has not looked at yet, and another gets its name."""
    name = f"bye{os.getpid()}"; add = ("marrow-agent", "add", name, "64M"); run(*add)
    try:
        start = size(); one = Agent(name); same(one.do("whoami")["result"]["isError"], False, "a request"); was = main_pid(CONTROL); os.kill(was, signal.SIGSTOP)
        try:
            one.s.sendall(question("whoami")); time.sleep(.5); going = subprocess.Popen(["marrow-agent", "remove", name]); time.sleep(6)
            if going.poll() is not None: fail("an agent was removed while the control service held its connection")
            pwd.getpwnam("agent-" + name)
        finally: os.kill(was, signal.SIGCONT)
        same(going.wait(20), 0, "the removal"); run(*add); same(Agent(name).do("whoami")["result"]["isError"], False, "a request of the next one")
        same([x["kind"] for x in of(name, start) if x["kind"] in ("request", "removed", "added")], ["request", "removed", "added", "request"], "the entries about both")
    finally: subprocess.run(["marrow-agent", "remove", name])
    ok("a question that waits when its agent is removed never counts as the next agent's")

def place():
    """The journal's part cannot write down where it is, or finds nonsense there, a place that the journal does not have, or one in the future."""
    unit, kept = "marrow-journal.service", "/var/lib/private/marrow-journal/cursor"
    # The journal still has what earlier runs of this test refused.
    name = lambda what: f"{what}{os.getpid()}.example"
    def ask(host):
        begin(f"curl -s -m 5 https://{host}/ -o /dev/null"); until(lambda: main_pid(f"marrow-agent-run-{a}.service") == 0, "the program ends")
    def refusal(host, start): ask(host); until(lambda: any(x.get("host") == host for x in lines(start)), f"the refusal of {host}")
    was = main_pid(unit); start = size(); run("chattr", "+i", kept)
    stuck = [name("stuck1"), name("stuck2")]
    try: refusal(stuck[0], start); refusal(stuck[1], start)
    finally: run("chattr", "-i", kept)
    same((main_pid(unit), [x["host"] for x in lines(start) if x["kind"] == "refused"]), (was, stuck), "the refusals, once each")
    refusal(name("moved"), start)
    with open(kept) as f: gone = re.sub("s=[0-9a-f]*", "s=" + "0" * 31 + "1", f.read())
    for what, text in ("nonsense", "nonsense"), ("gone", gone), ("future", "t=7fffffffffffff"):
        run("systemctl", "stop", unit)
        with open(kept, "r+") as f: f.write(text.ljust(256))
        ask(name(what + "0")); start = size(); begun = time.time() * 1000 - 1; run("systemctl", "start", unit); refusal(name(what + "1"), start)
        same([x["host"] for x in lines(start) if x.get("host", "").startswith(what) and str(os.getpid()) in x["host"]], [name(what + "0"), name(what + "1")], "what was refused meanwhile and after that")
        same(sum(x["kind"] == "missed" and "count" not in x and x["at"] >= begun for x in lines(start)), 1, "new lines that say that something can be missing")
        start = size(); run("systemctl", "restart", unit); refusal(name(what + "2"), start)
        same([x["kind"] for x in lines(start) if x["kind"] == "missed"], [], "such lines when nothing is missing")
    start = size(); run("systemctl", "kill", "-s", "KILL", "systemd-journald.service"); until(lambda: any(x["kind"] == "missed" for x in lines(start)), "a line that the journal could forget something")
    refusal(name("forgot"), start); same([x for x in lines(start) if x["kind"] == "missed" and "count" in x], [], "numbers that nobody knows")
    # The entry can go between the look at it and the start of the stream. The stream then begins with a later one, or with none for now.
    for first, want in ("there", []), ("later", ["missed"]):
        did = subprocess.run(["/usr/local/libexec/marrow-control", "journal", tmp, "there"], input=json.dumps({"__CURSOR": first}) + "\n", capture_output=True, text=True)
        same([json.loads(x)["kind"] for x in did.stdout.split("\n") if x], want, "what a stream that begins with " + first + " adds")
    quiet = subprocess.Popen(["timeout", "20", "/usr/local/libexec/marrow-control", "journal", tmp, "there"], stdin=subprocess.PIPE, stdout=subprocess.PIPE); begun = time.monotonic()
    quiet.stdout.readline(); same(b'"missed"' in quiet.stdout.readline(), True, "a stream without an entry says that something can be missing"); quiet.terminate(); quiet.wait()
    if time.monotonic() - begun < 9: fail("the first entry had too little time")
    ok("the journal's part goes on without a place to keep its place, and says when something can be missing")

def torn():
    half = b'{"at":1,"ki'; start = size()
    with open(LOG, "ab") as f: f.write(half)
    same(Agent(a).do("whoami")["result"]["isError"], False, "a request after half a line")
    with open(LOG, "rb") as f: f.seek(start); text = f.read().split(b"\n")
    same((text[0], [json.loads(x)["kind"] for x in text[1:] if x]), (half, ["request", "result"]), "half a line and the entries after it")
    ok("half a line that another program left does not spoil the next one")

def accepted(name): return int(run("systemctl", "show", "-P", "NAccepted", f"marrow-files-{name}.socket"))
def drop_in(text):
    os.makedirs(limits, exist_ok=True)
    with open(f"{limits}/check.conf", "w") as f: f.write("[Service]\n" + text)
    run("systemctl", "daemon-reload"); run("systemctl", "restart", CONTROL)
def no_room():
    """The service can start, and has no room for a whole request."""
    before = accepted(a); start = size(); drop_in(f"LimitFSIZE={start + 200}\n")
    same(Agent(a).do("files.read", path=notes + "x" * 300), None, "an answer to a request that is not in the log")
    os.unlink(f"{limits}/check.conf"); run("systemctl", "daemon-reload"); run("systemctl", "restart", CONTROL)
    same(accepted(a), before, "what the files worker was asked")
    with open(LOG, "rb") as f: f.seek(start); text = f.read()
    if b'"kind":"request"' not in text: fail("there was room for nothing at all")
    whole = [line for line in text.split(b"\n") if line and not line.endswith(b"}")]; same(len(whole), 1, "lines that were cut off")
    try: json.loads(whole[0]); fail("a cut line is whole")
    except ValueError: pass
    # From here on `lines` starts after the cut one.
    start = size(); same(Agent(a).do("files.read", path=notes)["result"]["isError"], False, "a request when there is room again")
    same([x["kind"] for x in lines(start)], ["request", "result"], "its entries")
    ok("a request that does not fit in the log is not done, and the line that was cut stays apart from the next")

def grow(to):
    run("chattr", "-a", LOG)
    with open(LOG, "ab") as f:
        line = b'{"at":1,"kind":"check"}\n'; f.write(line * ((to - size()) // len(line) + 1))
    run("chattr", "+a", LOG)
def fill():
    folder = os.path.dirname(LOG); junk = f"{folder}/junk"
    with open(junk, "ab") as f:
        try:
            while True: f.write(bytes(1 << 16)); f.flush()
        except OSError: pass
    # ext4 keeps some for itself, which f_bfree counts, and can leave a block or two.
    if (left := os.statvfs(folder).f_bavail) > 8: fail(f"the disk has {left} free blocks")
    return junk
def full():
    junk = fill(); start = size(); one = Agent(a)
    for _ in range(200): same(one.do("files.read", path=notes)["result"]["isError"], False, "a request on a full disk")
    same(sum(x["kind"] == "result" for x in lines(start)), 200, "results on a full disk")
    ok("the log has room of its own on a full disk")
    since = f"@{time.time():.3f}"; grow(16 << 20); one.do("whoami"); one.s.close()
    until(lambda: "No space left" in run("journalctl", "-u", CONTROL, "--since", since, "-o", "cat"), "there is no room for a new file")
    try: same(Agent(a).do("whoami"), None, "an answer without a log")
    except TimeoutError: pass
    tries = run("journalctl", "-u", CONTROL, "--since", since, "-o", "cat").count("No space left"); took = time.time() - float(since[1:])
    if tries > took + 2: fail(f"the service tried to start {tries} times in {took:.0f} seconds")
    os.unlink(junk); until(lambda: os.path.exists(LOG + ".000001") and size() < 1 << 20, "the log gets a new file")
    same(Agent(a).do("whoami")["result"]["isError"], False, "a request in the new file")
    ok("without room for the next file no agent is served, and with room again it goes on by itself")

def cut_off():
    """marrow-log ended after it had given the old file its next name, and before the new one was in its place. Then the disk filled up."""
    folder = os.path.dirname(LOG); grow(16 << 20); run("systemctl", "stop", CONTROL, "marrow-journal.service"); run("chattr", "-a", LOG); os.link(LOG, LOG + ".000002")
    new = folder + "/new"; open(new, "w").close(); run("fallocate", "-n", "-l", "32M", new); os.mkdir(folder + "/small"); open(folder + "/junk", "w").close()
    try:
        for n in range(1 << 20): os.mknod(f"{folder}/small/{n}")
    except OSError: pass
    if os.statvfs(folder).f_ffree: fail("the disk has room for another file")
    junk = fill()
    run("systemctl", "reset-failed", CONTROL); subprocess.run(["systemctl", "start", CONTROL], capture_output=True)
    same(Agent(a).do("whoami")["result"]["isError"], False, "a request after that"); os.unlink(junk); shutil.rmtree(folder + "/small")
    same((sorted(x for x in os.listdir(folder) if x.startswith("activity.")), os.stat(LOG + ".000002").st_nlink), (["activity.000001", "activity.000002"], 1), "old files")
    ok("a change of files that was cut off is finished, also when the disk has no room for another file")

def files():
    folder = os.path.dirname(LOG); same(oct(os.stat(LOG + ".000001").st_mode)[-3:], "440", "the mode of an old file")
    if os.stat(LOG + ".000001").st_blocks * 512 > (18 << 20): fail("an old file keeps room that it does not use")
    # The numbers get longer on the way. The oldest file goes, so it is not the one with the entries that are read at the end.
    first = 999991; os.rename(LOG + ".000001", f"{LOG}.{first + 1}"); os.unlink(LOG + ".000002"); there = {f"activity.{n}" for n in range(first + 1, first + 17)}
    for n in (first, *range(first + 2, first + 16)): open(f"{LOG}.{n}", "w").close()
    one = Agent(a); was = main_pid(CONTROL); grow(16 << 20); same(one.do("whoami")["result"]["isError"], False, "a request in a long file")
    time.sleep(1.5); same(main_pid(CONTROL), was, "the service while an agent is connected"); one.s.close()
    until(lambda: main_pid(CONTROL) not in (0, was) and size() < 1 << 20, "the log gets a new file when the last agent has gone")
    same({x for x in os.listdir(folder) if x.startswith("activity.")}, there, "old files")
    open(LOG + ".000001", "w").close(); run("systemctl", "restart", CONTROL)
    same({x for x in os.listdir(folder) if x.startswith("activity.")}, there, "old files after a start that finds one too many")
    if "a" not in run("lsattr", LOG).split()[0]: fail("the new file can be changed")
    until(lambda: main_pid("marrow-journal.service"), "the journal's part runs again"); start = size()
    program("curl -s -m 5 https://new.example/ -o /dev/null"); until(lambda: any(x.get("host") == "new.example" for x in lines(start)), "a refusal in the new file")
    ok("a long log goes on in a new file, and the 16 before it stay")

for part in (entries, outside, refusals, closed, flood, crash, reused, removed, place, no_room, torn, full, cut_off, files): part()
P
sudo python3 -I "$tmp/check.py" "$tmp" "$base" $in $ssh $limits

# The next agent with this name must not get what this one was refused, nor the other way round.
opened=$(date -d "$(systemctl show --timestamp=us -P ActiveEnterTimestamp "marrow-door@$in.socket")" +%s%3N)
printf '#!/bin/sh\nwhile :; do curl -s -m 5 https://%s.example/ -o /dev/null; sleep .03; done\n' "end$$" | sudo tee "/var/lib/agents/$in/home/start" >/dev/null
sudo -u person sudo -n marrow-agent start $in; sleep 1
for name in "${made[@]}"; do sudo marrow-agent remove $name; done; made=()
sleep 2   # the journal's part can be a moment late, and its entries have the time at which things happened
sudo sh -c "cat $log/activity*" | python3 -c '
import json, sys
name, host, opened = sys.argv[1:]; got = []
for line in sys.stdin:
    try: got.append(json.loads(line))
    except ValueError: pass   # empty, or one that this test cut off
got = [x for x in got if x.get("agent") == name]
at = lambda kind: [x["at"] for x in got if x["kind"] == kind]; mine = [x["at"] for x in got if x.get("host") == host]
if not mine or max(mine) >= at("removed")[0] or max(at("ended")) >= at("removed")[0]: sys.exit(f"FAILED: something of {name} is as late as its removal")
if at("added")[0] > int(opened): sys.exit(f"FAILED: {name} could ask before the log said that it was added")
' $in "end$$.example" "$opened"
[ "$(sudo grep '"kind":"removed"' $log/activity | tail -n 2 | sed 's/"at":[0-9]*/"at":0/')" = '{"at":0,"kind":"removed","agent":"'$in'"}
{"at":0,"kind":"removed","agent":"'$ssh'"}' ] || fail "the log says: $(sudo tail -n 4 $log/activity)"
echo "ok: the log says when an agent was added and removed"
