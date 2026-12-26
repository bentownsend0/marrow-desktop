#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# It takes the place of the control service, and asks the person questions through the real approval prompt (docs/adr/0012).
# It answers them with a keyboard on the desktop, and tries from an agent account to see, answer and cover them.
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
sudo test -e /var/lib/marrow/agents/allowed || fail "agents are stopped. Run 'sudo marrow-agent allow' in the machine first"
# As in check-agents.sh: a machine that is set aside for tests, and one test at a time.
tests=/etc/marrow/only-for-tests
{ exec 5< $tests; } 2>/dev/null || fail "this test makes and removes agents. In a machine that you use only for tests, run 'sudo touch $tests' first"
flock -n 5 || fail "another test runs in this machine"
[ -z "$(getent passwd | grep ^agent-)" ] || fail "this machine has agents. Run this test in a machine that has none"
for app in gallery prompt; do [ -x /opt/marrow/bin/$app ] || fail "$app is not installed. Run 'make run APP=apps/$app ARGS=install' first"; done
tmp=$(mktemp -d); name=prompt$$ made=
clean() {
  trap - ERR; set +e
  on-desktop systemctl --user stop check-own.service 'marrow-prompt@*.service' 2>/dev/null
  [ -z "$made" ] || sudo marrow-agent remove $name
  sudo rm -rf "${tmp:?}"
}
trap clean EXIT
sudo marrow-agent add $name 64M; made=1; sudo marrow-agent apps $name add gallery > /dev/null
[ "$(on-desktop systemctl --user is-active marrow-prompt.socket)" = active ] || fail "the desktop has no socket for the approval prompt"

cat > "$tmp/check.py" <<'P'
import json, os, pwd, re, select, socket, struct, subprocess, sys, time
name, = sys.argv[1:]; agent = pwd.getpwnam("agent-" + name)
SESSION = f"/run/user/{pwd.getpwnam('person').pw_uid}"; PROMPT, KEYS, SCREEN = (f"{SESSION}/{s}" for s in ("marrow-prompt.sock", "marrow-prompt-keys", "wayland-0"))
def ok(what): print("ok:", what, flush=True)
def fail(what): sys.exit(f"FAILED: {what}")
def same(got, want, what):
    if got != want: fail(f"{what}: {str(got)[:300]} and not {str(want)[:300]}")
def until(true, what, seconds=10):
    end = time.monotonic() + seconds
    while not true():
        if time.monotonic() > end: fail(f"this did not happen in {seconds} seconds: {what}")
        time.sleep(.05)
def on_screen(*command, text=True): return subprocess.run(["on-desktop", "env", "WAYLAND_DISPLAY=wayland-0", *command], check=True, stdin=subprocess.DEVNULL, capture_output=True, text=text).stdout
def running(): return on_screen("systemctl", "--user", "list-units", "--plain", "--no-legend", "marrow-prompt@*").strip()
def journal(*which): return subprocess.run(["journalctl", *which, "-o", "cat", "--since", began], check=True, capture_output=True, text=True).stdout
def heard(event): return len(re.findall(rf"wl_keyboard[@#]\d+\.{event}\(", journal("_SYSTEMD_USER_UNIT=check-own.service")))
def types(*keys): on_screen("wtype", *keys)
def area(x, y, w, h): return on_screen("grim", "-t", "ppm", "-g", f"{x},{y} {w}x{h}", "-", text=False)
# Where the notice is, which moves down for the menu bar, and a part of the prompt that every question fills.
BAR = 50 if subprocess.run(["on-desktop", "systemctl", "--user", "--quiet", "is-active", "marrow-session@menu_bar.service"], stdin=subprocess.DEVNULL).returncode == 0 else 0
def notice(): return area(950, BAR + 6, 310, 50)
def card(): return area(950, 60, 310, 170)
OPEN = "-M", "ctrl", "-k", "F4", "-m", "ctrl"

def message(kind, id, *texts):
    body = struct.pack("<BI", kind, id) + b"".join(struct.pack("<I", len(t.encode())) + t.encode() for t in texts)
    return struct.pack("<I", len(body)) + body
class Service:
    """The control service's end of the connection."""
    def __init__(self): self.s = socket.socket(socket.AF_UNIX); self.s.settimeout(10); self.s.connect(PROMPT)
    def asks(self, id, title="Move 1 file to the Bin?", reason="It is old.", paths=("/home/person/notes.txt",)):
        self.s.sendall(message(1, id, name, title, "Move to the Bin", "Keep it", reason, *paths))
    def forgets(self, id): self.s.sendall(message(2, id))
    def silent(self, seconds=1): return not select.select([self.s], [], [], seconds)[0]
    def answer(self):
        got = b""
        while len(got) < 5:
            more = self.s.recv(5 - len(got))
            if not more: fail("the prompt closed the connection")
            got += more
        return struct.unpack("<IB", got)
    def ended(self):
        try: return self.s.recv(1) == b""
        except ConnectionResetError: return True
    def close(self): self.s.close()

def as_agent(do):
    os.setgroups([]); os.setegid(agent.pw_gid); os.seteuid(agent.pw_uid)
    try: return do()
    finally: os.seteuid(0); os.setegid(0)
def connect(path): s = socket.socket(socket.AF_UNIX); s.connect(path); s.close()
def closed_to_agents(path, what):
    try: as_agent(lambda: connect(path))
    except PermissionError: ok(f"refused: an agent account that connects to {what}")
    else: fail(f"an agent account connected to {what}")

began = time.strftime("%Y-%m-%d %H:%M:%S"); types("-k", "Shift_L")
on_screen("systemd-run", "--user", "--quiet", "--collect", "--unit=check-own", "--setenv=WAYLAND_DISPLAY=wayland-0", "--setenv=WAYLAND_DEBUG=1", "/opt/marrow/bin/gallery")
def in_front(): return "marrow.gallery: Gallery" in on_screen("wlrctl", "toplevel", "list", "state:active").splitlines()
until(in_front, "the person's own window comes to the front", 15); types("-k", "Shift_L")
until(lambda: heard("enter") > 0, "the person's own window gets the keyboard"); time.sleep(1); bare, lost = notice(), heard("leave")
def back(): return heard("enter") > heard("leave")

# The notice.
same(running(), "", "prompts before the first question"); closed_to_agents(PROMPT, "the approval prompt")
service = Service(); service.asks(1); until(lambda: notice() != bare, "the notice shows"); time.sleep(.5); shown = notice()
connect(SCREEN); closed_to_agents(KEYS, "the socket that opens the prompt"); closed_to_agents(SCREEN, "the person's screen")
typing = ["env", f"WAYLAND_DISPLAY={SCREEN}", "wtype", "-k", "Shift_L"]; subprocess.run(typing, check=True)
said = subprocess.run(["setpriv", f"--reuid={agent.pw_uid}", f"--regid={agent.pw_gid}", "--clear-groups", *typing], capture_output=True, text=True)
same((said.returncode, said.stderr.strip()), (1, "Wayland connection failed"), "an agent account that makes a keyboard"); ok("refused: an agent account that makes a keyboard on the person's screen")
os.close(os.open("/dev/uinput", os.O_WRONLY))
try: as_agent(lambda: os.open("/dev/uinput", os.O_WRONLY))
except PermissionError: ok("refused: an agent account that makes an input device")
else: fail("an agent account opened /dev/uinput")
types("-k", "Tab", "-k", "Return"); same(service.silent(), True, "that keys for the person's own window answer nothing")
connect(KEYS); time.sleep(.3)   # nobody has pressed the key, and yet a program of the person may do what the key does
until(lambda: heard("leave") > lost, "the prompt takes the keyboard"); types("-k", "Escape"); until(back, "Escape gives the keyboard back")
until(lambda: notice() == shown, "the notice is there again"); lost = heard("leave")
service.asks(2, title="Move 2 files to the Bin?"); until(lambda: notice() != shown, "the notice counts the questions"); time.sleep(1)
same(heard("leave"), lost, "how often a notice took the keyboard"); ok("a notice never takes the keyboard")

# The prompt. Tab goes to the list of files first, and then to the two answers.
def opens(): types(*OPEN); until(lambda: not back(), "the key opens the prompt")
opens(); types("-k", "Tab", "-k", "Tab", "-k", "Return"); same(service.silent(), True, "that keys typed early answer nothing")
types("-k", "Escape"); until(back, "Escape closes the prompt"); ok("keys typed before the prompt was visible answer nothing")
opens(); types("-P", "Return", "-s", "1000", "-k", "Tab", "-k", "Tab", "-s", "1000", "-p", "Return"); same(service.silent(), True, "that a held key answers nothing")
types("-k", "Escape"); until(back, "Escape closes the prompt again"); ok("a key held down answers nothing")
# Each Escape put its question behind the other, so the first one is on show again.
opens(); time.sleep(1); types("-k", "Tab", "-k", "Tab", "-k", "Tab", "-k", "Return"); one = service.answer()
until(back, "an answer closes the prompt"); opens(); time.sleep(1); types("-k", "Tab", "-k", "Tab", "-k", "Return"); two = service.answer()
same([one, two], [(1, 1), (2, 0)], "the answers"); ok("each of two questions gets its own answer from the keyboard")
until(back, "the last answer closes the prompt"); until(lambda: notice() == bare, "nothing is left on the screen")

# One that ends while it is on show, and another that comes at that moment.
service.asks(3); until(lambda: notice() != bare, "the third notice shows"); opens(); time.sleep(1); types("-k", "Tab", "-k", "Tab"); time.sleep(.5); seen = card()
service.s.sendall(message(2, 3) + message(1, 4, name, "Move 1 file to the Bin?", "Move to the Bin", "Keep it", "", "/home/person/other.txt"))
until(lambda: card() != seen, "the prompt says that its question has ended"); types("-k", "Return"); same(service.silent(), True, "that an answer to a question that has ended goes nowhere"); ok("an answer never goes to a question that was not on show")
types("-k", "Escape"); until(back, "Escape closes the prompt of the ended question")

# An agent has a window of its own, and sees nothing of the prompt while that is open.
door = socket.socket(socket.AF_UNIX); door.settimeout(30); as_agent(lambda: door.connect(f"/run/marrow/doors/{name}.sock")); lines = door.makefile("rw")
def do(tool, **given):
    meta = {"io.modelcontextprotocol/protocolVersion": "2026-07-28", "io.modelcontextprotocol/clientCapabilities": {}}
    lines.write(json.dumps({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"_meta": meta, "name": tool, "arguments": given}}) + "\n"); lines.flush()
    said = json.loads(lines.readline())["result"]; part = said["content"][0]; return not said["isError"], part.get("text") or part["data"]
same(do("screen.open", app="gallery"), (True, "Window 1 is open."), "an agent that opens Gallery")
windows = do("screen.read"); tree = do("screen.read", window=1); picture = do("screen.shot", window=1)
same((windows[0], tree[0], picture[0], "button" in tree[1], len(picture[1]) > 10000), (True,) * 5, "what the agent sees of its window")
desktop = sorted(on_screen("wlrctl", "toplevel", "list").splitlines()); same(len(desktop), 2, "the windows of the desktop before the prompt")
opens(); time.sleep(1); seen = card()
same(sorted(on_screen("wlrctl", "toplevel", "list").splitlines()), desktop, "the windows of the desktop with the prompt"); ok("the prompt is no window of the desktop")
same([do("screen.read"), do("screen.read", window=1), do("screen.shot", window=1)] == [windows, tree, picture], True, "that an agent sees the same as before the prompt")
said = do("screen.open", app="prompt"); same((said[0], "prompt" in do("screen.read")[1]), (False, False), "an agent that opens the prompt")
same(do("screen.close", window=1)[0], True, "an agent that closes its window"); same((card() == seen, back()), (True, False), "that the prompt stays, with the keyboard"); door.close()
ok("an agent with a window sees nothing of the prompt, and cannot open it")

# Nothing covers it.
on_screen("wlrctl", "toplevel", "fullscreen", "app_id:marrow.gallery")
until(lambda: "marrow.gallery: Gallery" in on_screen("wlrctl", "toplevel", "list", "state:fullscreen").splitlines(), "the window fills the screen"); time.sleep(1); same(card() == seen, True, "that a window over the whole screen leaves the prompt as it was")
types("-k", "Tab", "-k", "Tab", "-k", "Tab", "-k", "Return"); same(service.answer(), (4, 1), "the answer with a window over the whole screen"); ok("a window over the whole screen neither covers the prompt nor takes its keys")
until(lambda: card() != seen, "the prompt goes")

# The connection.
other = Service(); same(other.ended(), True, "that a second prompt does not start"); other.close(); same(len(running().splitlines()), 1, "the prompts that run"); ok("there is one prompt at a time")
service.close(); until(lambda: not running(), "the prompt ends with its connection"); types("-k", "Shift_L")
service = Service(); service.asks(1); until(lambda: running(), "another connection starts another prompt"); time.sleep(1); same(service.silent(.1), True, "that a new prompt says nothing")
service.s.sendall(message(9, 1)); same(service.ended(), True, "that the prompt ends when it is told nonsense"); until(lambda: not running(), "that prompt has gone")
same("the control service sent something that is no question" in journal("-t", "prompt"), True, "that the journal says why"); ok("the prompt ends with its connection, and when it is told nonsense")
P
sudo modprobe uinput
sudo python3 -I "$tmp/check.py" $name
