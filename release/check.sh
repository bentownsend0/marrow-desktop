#!/bin/bash
# Checks the release in build/release on the Mac, in a home folder of its own, so that Lima starts from nothing there too.
# It makes a real virtual machine, updates it and removes it. That downloads about 700 MB and takes about ten minutes.
# usage: check.sh [messages]   with `messages` it checks only what the installer says when something is missing
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
cd "$(dirname "$0")/.."; release=$PWD/build/release
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
home=$(mktemp -d /tmp/marrow.XXXXXX); bin=$home/bin; mkdir "$bin"   # a short path, because Lima makes sockets in it
export LIMA_HOME=$home/.lima   # a value from outside would lead to the machines of whoever runs this
clean() { trap - ERR; set +e; [ -z "${view-}" ] || kill "$view"; HOME=$home limactl delete --force marrow-desktop >/dev/null 2>&1; rm -rf "${home:?}"; }
trap clean EXIT
stub() { printf '#!/bin/sh\n%s\n' "$2" > "$bin/$1"; chmod +x "$bin/$1"; }
sed "s|^from=[^ ]*|from=file://$(ls "$release"/marrow-*.tar.gz | sed 's/ /%20/g')|" "$release/install.sh" > "$home/install.sh"
install() { HOME=$home PATH="$bin:$PATH" bash "$@"; }
# The installer must stop with this message and leave nothing.
says() { # WHAT MESSAGE [SCRIPT]
  local out before; before=$(ls -A "$home")
  if out=$(trap - ERR; install "${3-$home/install.sh}" 2>&1); then fail "it went on: $1"; fi
  [[ $out == *"$2"* ]] || fail "$1: $out"
  [ "$(ls -A "$home")" = "$before" ] || fail "$1: there was $before, and now there is $(ls -A "$home")"
  ok "$1: \"$2\""
}
sed 's/sum=[0-9a-f]*/sum=0/' "$home/install.sh" > "$home/other.sh"; says "a damaged download" "The download is damaged" "$home/other.sh"
sed 's|from=[^ ]*|from=file:///nowhere|' "$home/install.sh" > "$home/other.sh"; says "no download" "could not be downloaded" "$home/other.sh"
stub limactl 'exit 127'; says "no Lima" "brew install lima"
stub limactl 'echo limactl version 2.1.9'; says "an old Lima" "This is 2.1.9"; rm "$bin/limactl"
stub sysctl '[ "$2" != hw.memsize ] && echo 1 || echo 6442450944'; says "too little memory" "at least 8 GB of memory"
stub sysctl 'exit 1'; says "a Mac without Apple silicon" "needs a Mac with Apple silicon"; rm "$bin/sysctl"
stub xcode-select 'exit 2'; says "no Command Line Tools" "xcode-select --install"; rm "$bin/xcode-select"
stub df 'echo x x x 5242880 x'; says "a full disk" "This Mac has 5 GB free"; rm "$bin/df"
mkdir -p "$home/.lima/marrow-desktop"; echo 'cpus: 1' > "$home/.lima/marrow-desktop/lima.yaml"; says "a machine of somebody else with that name" "Marrow did not make it"
[ -e "$home/.lima/marrow-desktop/lima.yaml" ]; rm -r "${home:?}/.lima"
mkdir "$home/.marrow"; echo 1 > "$home/.marrow/VERSION"; says "another folder with that name" ".marrow is something else"; [ -e "$home/.marrow/VERSION" ]; rm -r "${home:?}/.marrow"
python3 -Ic 'import fcntl, os, sys, time; fcntl.flock(os.open(sys.argv[1], 0), fcntl.LOCK_EX); print("held", flush=True); time.sleep(600)' "$home" > "$home/held" & holder=$!
until [ -s "$home/held" ]; do sleep .1; done; says "two installers at once" "Marrow is busy in another window"; kill $holder; wait $holder 2>/dev/null || true; rm "$home/held"
# Control-C in the middle of the download, for the installer and what it runs, like in Terminal.
stub curl 'echo > "$HOME/loading"; exec sleep 600'; before=$(ls -A "$home")
HOME=$home PATH="$bin:$PATH" python3 -I - "$home/install.sh" "$home/loading" <<'P'
import os, signal, subprocess, sys, time
run = subprocess.Popen(["/bin/bash", sys.argv[1]], start_new_session=True, stderr=subprocess.DEVNULL,
                       preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL))   # a shell in the background ignores it
while not os.path.exists(sys.argv[2]): time.sleep(.05)
os.killpg(run.pid, signal.SIGINT); assert run.wait(20) == 130
P
rm "$home/loading" "$bin/curl"; [ "$(ls -A "$home")" = "$before" ] || fail "Control-C left something: $(ls -A "$home")"; ok "Control-C while it downloads leaves nothing"
[ "${1-}" != messages ] || exit 0

stub open 'echo "$@" > "'"$home"'/opened"'   # in place of Screen Sharing
# Starts the installer or Marrow, waits until the desktop is there, signs in as Screen Sharing would, and ends it with Control-C.
opens() {
  local address start=$SECONDS
  rm -f "$home/opened"; ( HOME=$home PATH="$bin:$PATH" exec bash "$@" ) & view=$!   # exec, so that the signals below reach the program itself
  until [ -s "$home/opened" ]; do kill -0 $view || fail "it ended without a desktop"; sleep .2; done
  address=$(cat "$home/opened"); [[ $address == vnc://:????????@127.0.0.1:* ]] || fail "it opened $address"
  sleep 1; [ "$(head -c 12 < "/dev/tcp/127.0.0.1/${address##*:}")" = "RFB 003.003" ] || fail "there is no desktop at $address"
  kill -INT $view 2>/dev/null; kill -TERM $view; wait $view || fail "it did not end well"; view=
  ok "the desktop opened after $((SECONDS - start)) seconds"
}
inside() { HOME=$home limactl shell --workdir / marrow-desktop "$@"; }
opens "$home/install.sh"
[ ! -e "$home/Library/Caches/lima/download/by-url-sha256" ] || [ -z "$(ls "$home/Library/Caches/lima/download/by-url-sha256")" ] || fail "the downloaded image is still there"
for app in files terminal settings prompt wallpaper menu_bar dock; do inside test -x /opt/marrow/bin/$app; missing=$(inside ldd /opt/marrow/bin/$app /usr/local/bin/labwc | grep 'not found' || true); [ -z "$missing" ] || fail "$app: $missing"; done
last=$((SECONDS + 10)); for part in wallpaper menu_bar dock; do
  until [ "$(inside on-desktop systemctl --user is-active marrow-session@$part)" = active ]; do [ $SECONDS -lt $last ] || fail "$part does not run"; sleep .5; done
  [ "$(inside on-desktop systemctl --user show -P NRestarts marrow-session@$part)" = 0 ] || fail "$part had to be started again"
done; ok "the wallpaper, the menu bar and the Dock run"
[ "$(inside date +%Z)" = "$(date +%Z)" ]; ok "it has the Mac's time zone"
inside sudo -u person sh -c 'echo mine > ~/note'; inside sudo marrow-agent add check 64M </dev/null >/dev/null; inside sudo sh -c 'echo theirs > /var/lib/agents/check/home/note && echo older > /var/lib/marrow/release'
HOME=$home "$home/.marrow/marrow" stop
printf 'plain: false\nmounts:\n- location: "~"\n  writable: true\n' > "$home/.lima/_config/override.yaml"
if out=$(trap - ERR; HOME=$home PATH="$bin:$PATH" "$home/.marrow/marrow" 2>&1); then fail "it started with a folder of the Mac in it"; fi
[[ $out == *"would change this machine"* ]] || fail "$out"; rm "$home/.lima/_config/override.yaml"; ok "it does not start when Lima's settings would share the home folder with it"
opens "$home/install.sh"   # an update, of a machine that is off
inside sudo systemctl start var-lib-agents-check.mount   # as the first program of the agent would
[ "$(inside sudo cat /home/person/note /var/lib/agents/check/home/note | xargs)" = "mine theirs" ]; [ "$(inside cat /var/lib/marrow/release)" = "$(cat "$home/.marrow/VERSION")" ]
ok "an update keeps the files of the person and of an agent"
opens "$home/.marrow/marrow"   # nothing to install this time
python3 -I - "$home/.marrow/marrow" "$home" <<'P'
import os, pty, sys
script, home = sys.argv[1:]
def answer(word):
    child, end = pty.fork()
    if not child:
        os.execve(script, [script, "remove"], {**os.environ, "HOME": home})
    seen = b""
    while b"Type yes" not in seen: seen += os.read(end, 1000)
    os.write(end, word + b"\n")
    try:
        while os.read(end, 1000): pass
    except OSError: pass
    return os.waitpid(child, 0)[1]
assert answer(b"no") and os.path.exists(script), "it did not take no for an answer"
assert not answer(b"yes") and not os.path.exists(script), "it is still there"
P
left=$(cd "$home"; find . -mindepth 1 \( -path ./bin -o -path ./.lima/_config \) -prune -o -type f ! -name '*install.sh' ! -name other.sh ! -name opened -print)
[ -z "$left" ] || fail "this is still there: $left"; ok "removing it leaves nothing but Lima's own settings"
