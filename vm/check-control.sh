#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# It makes agents and connects them to the control service: over SSH, installed and in a tab. Then it sends hostile
# input and takes over a message reader. Each refused attempt also runs as the administrator outside, where it must work.
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
until_true() { for _ in $(seq 100); do ! "$@" >/dev/null 2>&1 || return 0; sleep .1; done; fail "this did not happen in 10 seconds: $*"; }
in=controlin$$ ssh=controlssh$$ tab=controltab$$ gone=controlgone$$ stopped= made=()
dropin=/run/systemd/system/marrow-reader@.service.d
sudo test -e /var/lib/marrow/agents/allowed || fail "agents are stopped. Run 'sudo marrow-agent allow' in the machine first"
# As in check-agents.sh: this test stops all agents, so it needs a machine that is set aside for tests, and one test at a time.
tests=/etc/marrow/only-for-tests
{ exec 5< $tests; } 2>/dev/null || fail "this test stops every agent. In a machine that you use only for tests, run 'sudo touch $tests' first"
flock -n 5 || fail "another test runs in this machine"
[ -z "$(getent passwd | grep ^agent-)" ] || fail "this machine has agents. Run this test in a machine that has none"
tmp=$(mktemp -d); chmod 755 "$tmp"
clean() {
  trap - ERR; set +e
  jobs -p | xargs -r kill 2>/dev/null
  sudo rm -f "$dropin/check.conf"; sudo rmdir "$dropin" 2>/dev/null; sudo systemctl daemon-reload
  [ -z "$stopped" ] || sudo marrow-agent allow
  for name in "${made[@]}"; do sudo marrow-agent remove $name; done
  sudo rm -f "/home/person/.control$$" "/dev/shm/.control$$"; sudo rm -rf "${tmp:?}"
}
trap clean EXIT
readers() { systemctl list-units --all --plain --no-legend 'marrow-reader@*' | awk '{ print $1 }'; }
no_readers() { [ -z "$(readers)" ]; }

meta='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}'
whoami='{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{'$meta',"name":"whoami","arguments":{}}}'
named() { grep -qF "\"content\":[{\"type\":\"text\",\"text\":\"$2\"}]" <<< "$1" || fail "$3: $2 did not get its own name: $1"; ok "$3 gets its own name"; }

# Each way in, through the bridge.
ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
sudo marrow-agent add $in 64M; made+=($in); sudo marrow-agent add $tab 64M; made+=($tab); sudo marrow-agent add $gone 64M; made+=($gone); sudo marrow-agent add $ssh 64M "$(cat "$tmp/key.pub")"; made+=($ssh)
key=(-F none -i "$tmp/key" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o "UserKnownHostsFile=$tmp/hosts" -o BatchMode=yes -o "User=agent-$ssh")
named "$(ssh "${key[@]}" 127.0.0.1 <<< "$whoami" 2>/dev/null)" $ssh "an outside agent"
printf '#!/bin/sh\necho '"'%s'"' | marrow-bridge > "$HOME/answer"\n' "$whoami" > "$tmp/ask"
for name in $in $tab; do sudo install -m 755 "$tmp/ask" /var/lib/agents/$name/home/start; done
answered() { sudo grep -q . "/var/lib/agents/$1/home/answer"; }
sudo -u person sudo -n marrow-agent start $in; until_true answered $in
named "$(sudo cat /var/lib/agents/$in/home/answer)" $in "an installed agent"
sudo -u person python3 -c '
import os, pty, subprocess, sys
main, end = pty.openpty()
subprocess.run(["sudo", "-n", "marrow-agent", "start", sys.argv[1], os.path.basename(os.ttyname(end))], check=True)
os.write(main, b"./start; exit\n"); os.close(end)
try:
    while os.read(main, 4096): pass
except OSError: pass   # the tab has ended' $tab
named "$(sudo cat /var/lib/agents/$tab/home/answer)" $tab "an agent in a tab"
until_true no_readers; ok "a reader ends when its agent has gone"

# What a message reader could do if an agent took it over. This takes the reader's place, with the reader's own settings,
# and does what the agent tells it. "outside" is for the administrator: it does the same with standard input and output.
cat > "$tmp/attack.c" <<'C'
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ptrace.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

static int out = 1;
static void say(const char *text) { if (write(out, text, strlen(text)) < 0 || write(out, "\n", 1) < 0) _exit(1); }
static void result(long r) { say(r < 0 ? strerror(errno) : "worked"); }

static int take_agent(void) {
  char byte, room[CMSG_SPACE(sizeof(int))];
  struct iovec part = {&byte, 1};
  struct msghdr m = {.msg_iov = &part, .msg_iovlen = 1, .msg_control = room, .msg_controllen = sizeof room};
  int fd;
  if (recvmsg(0, &m, 0) != 1 || !CMSG_FIRSTHDR(&m)) _exit(2);
  memcpy(&fd, CMSG_DATA(CMSG_FIRSTHDR(&m)), sizeof fd);
  return fd;
}

int main(int n, char **args) {
  char line[256], *what, *to;
  int outside = n > 1 && !strcmp(args[1], "outside"), from = 0;
  signal(SIGPIPE, SIG_IGN);
  if (!outside) { dprintf(0, "%s\n", args[1]); from = out = take_agent(); }
  for (;;) {
    size_t at = 0;
    while (at < sizeof line - 1 && read(from, line + at, 1) == 1 && line[at] != '\n') at++;
    if (!at) { if (outside) return 0; for (;;) poll(0, 0, -1); }  // stays when the agent has gone
    line[at] = 0; what = strtok(line, " "); to = strtok(0, "");
    if (!strcmp(what, "open")) result(open(to, O_RDONLY));
    else if (!strcmp(what, "create")) result(open(to, O_CREAT | O_WRONLY, 0600));
    else if (!strcmp(what, "unix")) {
      struct sockaddr_un a = {.sun_family = AF_UNIX}; strcpy(a.sun_path, to);
      int s = socket(AF_UNIX, SOCK_STREAM, 0); result(s < 0 ? s : connect(s, (void *)&a, sizeof a));
    } else if (!strcmp(what, "inet")) {
      struct sockaddr_in a = {.sin_family = AF_INET, .sin_port = htons(443)}; inet_pton(AF_INET, to, &a.sin_addr);
      int s = socket(AF_INET, SOCK_STREAM, 0); result(s < 0 ? s : connect(s, (void *)&a, sizeof a));
    } else if (!strcmp(what, "signal")) result(kill(atoi(to), 0));
    else if (!strcmp(what, "killall") && !outside) result(kill(-1, SIGKILL));
    else if (!strcmp(what, "pidfd")) result(syscall(SYS_pidfd_open, atoi(to), 0));
    else if (!strcmp(what, "trace")) {
      long r = ptrace(PTRACE_SEIZE, atoi(to), 0, 0); result(r);
      if (!r) { kill(atoi(to), SIGSTOP); waitpid(atoi(to), 0, __WALL); ptrace(PTRACE_DETACH, atoi(to), 0, 0); kill(atoi(to), SIGCONT); }
    } else if (!strcmp(what, "processes")) {
      char seen[4096] = ""; DIR *d = opendir("/proc"); struct dirent *e;
      while (d && (e = readdir(d))) if (atoi(e->d_name) && strlen(seen) < 4000) { strcat(seen, e->d_name); strcat(seen, " "); }
      say(d ? seen : strerror(errno));
    } else if (!strcmp(what, "forks")) {
      int made = 0, one; char count[16];
      while (made < 100 && (one = fork()) >= 0) { if (!one) for (;;) pause(); made++; }
      snprintf(count, sizeof count, "%d", made); say(count);
    } else if (!strcmp(what, "fill") && !outside) {
      volatile char *all = malloc(200 << 20); for (int i = 0; all && i < 200 << 20; i += 4096) all[i] = 1; say(all ? "worked" : "no memory");
    } else if (!strcmp(what, "ask")) {  // the control service, over the private channel
      char reply[256]; ssize_t got;
      dprintf(0, "%s\n", to);
      got = read(0, reply, sizeof reply - 1); if (got < 0) got = 0;
      reply[got] = 0; say(got ? strtok(reply, "\n") : "closed");
    } else say("no such attempt");
  }
}
C
clang-19 -O1 -static -o "$tmp/attack" "$tmp/attack.c"
echo hello | sudo -u person tee "/home/person/.control$$" >/dev/null

cat > "$tmp/check.py" <<'P'
import json, os, pwd, socket, subprocess, sys, threading, time
tmp, whoami, a, b, gone, saved, private = sys.argv[1:]
whoami += "\n"
CONTROL, READER = "/run/marrow/control.sock", "/run/marrow/reader.sock"

def ok(what): print("ok:", what, flush=True)
def fail(what): sys.exit(f"FAILED: {what}")
def run(*command): return subprocess.run(command, check=True, capture_output=True, text=True).stdout
def until(true, what, seconds=10):
    end = time.monotonic() + seconds
    while not true():
        if time.monotonic() > end: fail(f"this did not happen in {seconds} seconds: {what}")
        time.sleep(.05)
def readers(): return [line.split()[0] for line in run("systemctl", "list-units", "--all", "--plain", "--no-legend", "marrow-reader@*").splitlines()]
def pid(unit): return int(run("systemctl", "show", "-P", "MainPID", unit))
def none_left(): until(lambda: not readers(), "every reader ends")

class Agent:
    """A connection of one account. The kernel notes the account at the moment of connecting."""
    lock = threading.Lock()
    def __init__(self, account, path=CONTROL):
        who = pwd.getpwnam(account); self.s = socket.socket(socket.AF_UNIX); self.s.settimeout(10); self.rest = b""
        with Agent.lock:
            os.setegid(who.pw_gid); os.seteuid(who.pw_uid)
            try: self.s.connect(path)
            finally: os.seteuid(0); os.setegid(0)
    def send(self, data):
        try: self.s.sendall(data.encode() if isinstance(data, str) else data)
        except (BrokenPipeError, ConnectionResetError): pass   # line() then says that the connection is closed
        return self
    def line(self, seconds=10):
        """The next line, or None when the connection is closed."""
        self.s.settimeout(seconds)
        while b"\n" not in self.rest:
            try: got = self.s.recv(65536)
            except ConnectionResetError: got = b""
            if not got: return None
            self.rest += got
        line, self.rest = self.rest.split(b"\n", 1); return line.decode()
    def name(self):
        said = self.send(whoami).line(); return said and json.loads(said)["result"]["content"][0]["text"]
    def do(self, attempt): return self.send(attempt + "\n").line(20)
    def close(self): self.s.close()

def agent(name): return Agent("agent-" + name)
def named(name, when):
    c = agent(name); start = time.monotonic(); got = c.name(); c.close()
    if got != name: fail(f"{when}: {name} got {got}")
    if time.monotonic() - start > 3: fail(f"{when}: {name} waited {time.monotonic() - start:.1f} seconds")
def code(line): return line and json.loads(line)["error"]["code"]

# A message that never ends. The rest of the tests run beside it. The pause shows that its time counts from its first bytes, not
# from the answer before it.
slow = agent(b)
if slow.name() != b: fail("the slow agent got another name")
time.sleep(4); slow_since = time.monotonic(); slow.send(whoami[:40])
def drip():
    # One byte at a time, so that a limit on silence would not be enough.
    try:
        while True: time.sleep(2); slow.s.send(b" ")
    except OSError: pass
threading.Thread(target=drip, daemon=True).start()
slow_end = []
def wait_slow(): slow_end.extend([slow.line(60), time.monotonic() - slow_since, slow.line()])
slow_wait = threading.Thread(target=wait_slow, daemon=True); slow_wait.start()

# Who may connect.
named(a, "alone")
if Agent("root").send(whoami).line() is not None: fail("the control service answered an account that is not an agent's")
ok("refused: an account that is not an agent's")
for who, path, why in ("person", CONTROL, "connect to the control service as the person"), ("agent-" + a, READER, "connect to a reader's socket as an agent"):
    try: Agent(who, path)
    except PermissionError: ok("refused: " + why)
    else: fail("this worked: " + why)
Agent("person", READER).close()   # the control service's own way
c = agent(a)
for text in "whoami", "1-2-3", b: 
    if code(c.send(text + "\n").line()) != -32700: fail(f"an agent spoke to the control service itself with {text}")
if c.name() != a: fail("the connection does not work any more")
c.close(); ok("refused: a request to the control service that goes round the message reader")

# Malformed input. The same connection must still work after each.
c = agent(a)
for text, want in (b"{", -32700), (b"\xff\xfe\n", -32700), (b"\0" * 100, -32700), (b"[" * 60000, -32700), (b'{"a":' * 10000, -32700), (b"", -32700), (b"[]", -32600), (b"1" * 60000, -32600), (b'{"jsonrpc":"2.0","id":1,"method":"' + b"x" * 60000 + b'"}', -32602):
    got = code(c.send(text.rstrip(b"\n") + b"\n").line())
    if got != want: fail(f"{text[:30]}: {got} and not {want}")
    if c.name() != a: fail(f"the connection does not work after {text[:30]}")
if [json.loads(line)["id"] for line in (c.send(whoami * 50) and [c.line() for _ in range(50)])] != [1] * 50: fail("many requests at once")
c.close(); ok("malformed messages get an error, and the connection still works")
c = agent(a); full = whoami.rstrip("\n").ljust(65536) + "\n"
if json.loads(c.send(full).line())["result"]["content"][0]["text"] != a: fail("a message of the full size does not work")
c.close(); c = agent(a)
if code(c.send(b"x" * 65537).line()) != -32600 or c.line() is not None: fail("a message above the limit was not refused")
c.close(); ok("refused: a message above the limit")
c = agent(a).send(whoami); c.s.shutdown(socket.SHUT_WR)
if a not in c.line() or c.line() is not None: fail("an agent that has finished sending does not get its answer")
c.close(); c = agent(a).send(whoami[:40]); c.s.shutdown(socket.SHUT_WR)
if c.line() is not None: fail("half a message was answered")
c.close(); ok("a connection that is closed on one side gets its answer and ends")

# An agent that never reads its answers, and one that opens connections without a pause.
def free_places(): time.sleep(1.5)   # a connection counts for at least a second, so that opening and closing fast does not go round the limit
free_places(); deaf = agent(a); deaf.s.settimeout(.5)
try:
    while True: deaf.s.send(whoami.encode() * 100)
except TimeoutError: pass
named(b, "beside an agent that does not read"); deaf.close()
stop = False; tries = 0
def flood():
    global tries
    while not stop:
        try: Agent("agent-" + a).close(); tries += 1
        except OSError: pass
threads = [threading.Thread(target=flood, daemon=True) for _ in range(4)]
for t in threads: t.start()
for _ in range(5): named(b, "beside an agent that opens connections without a pause"); time.sleep(.5)
stop = True
for t in threads: t.join()
if tries < 200: fail(f"only {tries} connections, which is not a flood")
ok(f"{tries} connections of one agent do not keep another waiting")
free_places(); many = [agent(a) for _ in range(8)]
if [c.name() for c in many] != [a] * 8: fail("8 connections at once do not work")
if agent(a).send(whoami).line() is not None: fail("a ninth connection of one agent was answered")
named(b, "beside an agent with all its connections")
for c in many: c.close()
free_places(); named(a, "after its connections closed"); ok("refused: a ninth connection of one agent")

# The connection and its reader end together.
def only_reader(besides=()):
    found = []
    until(lambda: len(found.clear() or [found.append(u) for u in readers() if u not in besides and pid(u)]) == 1, "one new reader")
    return found[0]
slow_wait.join(60)
if len(slow_end) != 3 or code(slow_end[0]) != -32600 or slow_end[2] is not None: fail(f"a message that takes too long was not refused: {slow_end}")
if not 29 < slow_end[1] < 34: fail(f"the slow message ended after {slow_end[1]:.1f} seconds and not 30")
slow.close(); ok("refused: a message that takes too long"); none_left()
c = agent(a); c.name(); run("systemctl", "kill", "-sKILL", only_reader())
if c.line() is not None: fail("a connection outlived its reader")
c.close(); none_left(); ok("a connection ends with its reader")
c = agent(a); c.name(); before = readers(); run("systemctl", "restart", "marrow-control.service")
if c.line() is not None: fail("a connection outlived the control service")
c.close(); until(lambda: not set(before) & set(readers()), "the readers end"); named(a, "after a restart of the control service"); none_left()
ok("connections and readers end with the control service")
# The test holds this connection, so it outlives every process of the agent.
c = agent(gone)
if c.name() != gone: fail("the agent that is removed next does not work")
run("marrow-agent", "remove", gone)
if c.send(whoami).line() is not None: fail("a removed agent still got an answer")
c.close(); none_left(); ok("refused: a request on a connection of a removed agent")

# A reader that the test has taken over, beside another agent with the reader that ships. First with every setting, then
# without the ones that refuse a system call before the others can be seen to work.
wayland = f"/run/user/{pwd.getpwnam('person').pw_uid}/wayland-0"
def take_over(more):
    os.makedirs(os.path.dirname(saved), exist_ok=True)
    with open(saved, "w") as f: f.write(f"[Service]\nBindReadOnlyPaths={tmp}/attack:/attack\nExecStart=\nExecStart=/attack %i\n{more}")
    run("systemctl", "daemon-reload")
no, gone, none, family = "Operation not permitted", "No such process", "No such file or directory", "Address family not supported by protocol"
for layer, more, process, path, net, forks in (
    ("with every setting", "", no, no, no, "0"),
    ("without the list of system calls", "SystemCallFilter=\n", gone, family, family, "3"),
    ("without the lists of system calls and sockets", "SystemCallFilter=\nRestrictAddressFamilies=\n", gone, none, "Network is unreachable", "3")):
    if os.path.exists(saved): os.remove(saved); run("systemctl", "daemon-reload")
    free_places()
    other = agent(b); other.name(); victim = only_reader(); target = pid(victim)
    take_over(more); c = agent(a); taken = only_reader([victim])
    if c.do("ask whoami") != a: fail("the reader that the test has taken over does not work")
    attempts = [("the person's files", "open " + private, none), ("the list of accounts", "open /etc/passwd", none),
        ("a folder that all programs share", f"create /dev/shm/{os.path.basename(private)}", "Permission denied"),
        ("the compositor", "unix " + wayland, path), ("the control service as another caller", "unix " + CONTROL, path), ("the network", "inet 1.1.1.1", net),
        ("a signal to the other reader", f"signal {target}", process), ("the other reader's memory", f"trace {target}", process), ("a handle on the other reader, which copying its connections needs", f"pidfd {target}", process)]
    outside = subprocess.run([tmp + "/attack", "outside"], input="".join(t[1] + "\n" for t in attempts), capture_output=True, text=True, timeout=60).stdout.splitlines()
    for (what, attempt, want), out in zip(attempts, outside, strict=True):
        if out != "worked": fail(f"this does not work outside either: {what}: {out}")
        if attempt.startswith("create"): os.remove(attempt.split()[1])   # or the reader is refused only because the file is not its own
        got = c.do(attempt)
        if got != want: fail(f"a reader that was taken over, {layer}: {what}: {got} and not {want}")
        ok(f"refused, {layer}: {what}")
    if (got := c.do("killall")) != process: fail(f"a signal to every process: {got}")
    if more and (got := c.do("processes")) != "1 ": fail(f"a reader sees these processes: {got}")
    if (got := c.do("forks")) != forks: fail(f"a reader that was taken over started {got} programs")
    status = dict(line.split(":\t", 1) for line in open(f"/proc/{target}/status").read().splitlines())
    if (status["NoNewPrivs"], status["Seccomp"], int(status["CapBnd"], 16), status["Groups"].split()) != ("1", "2", 0, [status["Gid"].split()[0]]): fail(f"a reader can gain rights: {status}")
    uids = {os.stat(f"/proc/{pid(u)}").st_uid for u in (victim, taken)}
    if len(uids) != 2 or uids & {0, pwd.getpwnam("person").pw_uid, *(pwd.getpwnam("agent-" + n).pw_uid for n in (a, b))}: fail(f"the readers' accounts are {uids}")
    if other.name() != b or pid(victim) != target or other.rest: fail("the other agent's reader was disturbed")
    if got := c.send("fill\n").line(): fail(f"a reader can use all memory: {got}")
    c.close(); until(lambda: readers() == [victim], "the reader that used too much memory ends")
    if other.name() != b: fail("a reader that uses too much memory disturbs another")
    ok(f"the other agent still gets its own name, {layer}"); c = agent(a); only_reader([victim])
    for request in f"whoami {b}", b, victim[len("marrow-reader@"):-len(".service")]:
        said = c.send(f"ask {request}\n").line()
        if said not in (None, "closed") or c.line() is not None: fail(f"the control service answered {request}: {said}")
        c.close(); until(lambda: readers() == [victim], "the reader that was taken over ends")
        c = agent(a); only_reader([victim])
    if other.name() != b: fail("a request as the other agent disturbed it")
    ok(f"refused: requests as the other agent, {layer}")
    # It does not end by itself, so only the control service can have ended it.
    c.close(); until(lambda: readers() == [victim], "a reader that wants to stay ends")
    ok("a reader that wants to stay ends with its connection")
    if other.name() != b: fail("the other agent's connection has ended")
    other.close(); none_left()
os.remove(saved); run("systemctl", "daemon-reload"); named(a, "at the end"); none_left()
P
sudo python3 -I "$tmp/check.py" "$tmp" "$whoami" $in $ssh $gone $dropin/check.conf "/home/person/.control$$"

[ "$(ps -o user= -C marrow-control | sort -u)" = person ] && ! grep -h '^Cap.*:.*[1-9a-f]' "/proc/$(systemctl show -P MainPID marrow-control)/status" || fail "the control service has more rights than the person"
ok "the control service has no administrator rights"

# Stop, with the bridge of an outside agent and one of an installed agent open.
mkfifo "$tmp/input"; exec 6<> "$tmp/input"; ssh "${key[@]}" 127.0.0.1 < "$tmp/input" > "$tmp/over-ssh" 2>/dev/null & open=$!
printf '#!/bin/sh\nsleep 60 | marrow-bridge\n' | sudo install -m 755 /dev/stdin /var/lib/agents/$in/home/start; sudo -u person sudo -n marrow-agent start $in
two() { [ "$(readers | wc -l)" = 2 ] && [ "$(pgrep -c -G agents -f '^/usr/local/libexec/marrow-control bridge$')" = 2 ]; }; until_true two
stopped=yes; sudo -u person sudo -n marrow-agent stop
! pgrep -a -G agents && ! pgrep -af '^/usr/local/libexec/marrow-control reader' || fail "Stop left this"; ok "Stop ends bridges and message readers"
wait $open || true
# An agent account that something started outside its sandbox: no reader starts for it now. It has all its connections free.
# Marrow must close the connection. Silence until the time is up would prove nothing.
said=$(sudo -u agent-$tab python3 -Ic '
import socket, sys
s = socket.socket(socket.AF_UNIX); s.settimeout(15); s.connect("/run/marrow/control.sock"); print("connected")
try: s.sendall(sys.argv[1].encode() + b"\n"); print(s.recv(65536) or "closed")
except (BrokenPipeError, ConnectionResetError): print("closed")
except TimeoutError: print("still open")' "$whoami" 2>&1) || true
[ "$said" = $'connected\nclosed' ] || fail "after Stop, a new connection was not closed: $said"; ok "refused: a new connection after Stop"
sudo marrow-agent allow; stopped=
named "$(sudo -u agent-$tab socat -t 5 - UNIX-CONNECT:/run/marrow/control.sock <<< "$whoami")" $tab "after Stop and allow, an agent"

for name in $in $ssh $tab; do sudo marrow-agent remove $name; done; made=()
until_true no_readers; ! pgrep -af '^/usr/local/libexec/marrow-control (reader|bridge)' || fail "removing the agents left this"; ok "no bridge or message reader of a removed agent stays"
