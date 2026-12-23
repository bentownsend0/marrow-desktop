#!/bin/bash
# Tests what a second Linux account can reach. Run inside a throwaway Debian VM with the full kernel
# (the cloud kernel has no virtual input device). It uses sudo, and creates and removes the account
# "probe-agent", one nftables table and one polkit rule. The person is the account that runs it, or the one named.
# Every refusal has a matching case that must work, and must fail for the expected reason. So a command that
# never ran, timed out or broke is not mistaken for a refusal.
# usage: probe.sh [PERSON]
set -Eeuo pipefail
A=probe-agent; me=${1:-$(id -un)}; home=$(getent passwd "$me" | cut -d: -f6); session=/run/user/$(id -u "$me"); rule=/etc/polkit-1/rules.d/10-probe-agent.rules
fail() { trap - ERR; echo "FAILED: $*" >&2; exit 1; }
trap 'fail "line $LINENO: $BASH_COMMAND"' ERR
sudo useradd -m -s /bin/bash $A; U=$(id -u $A)
clean() {
  trap - ERR; set +e; kill $(jobs -p) 2>/dev/null; sudo nft delete table inet probe 2>/dev/null
  sudo systemctl stop probeagents.slice 2>/dev/null; sudo rm -f $rule
  sudo loginctl disable-linger $A 2>/dev/null; sudo loginctl terminate-user $A 2>/dev/null; sleep .5; sudo userdel -r $A 2>/dev/null
}
trap clean EXIT
# try ACCOUNT COMMAND. Sets $got to "allowed", "refused", or what went wrong, and $why to the error message.
# The account's own shell reports the result, so that a problem getting that far is seen.
try() {
  local who=$1 out code; shift; why=
  out=$(sudo -u "$who" bash -c 'e=$(timeout 8 "$@" 2>&1 >/dev/null </dev/null); echo "ran $? $e"' - "$@") || true
  read -r _ code why <<< "$(tr '\n' ' ' <<< "$out")"
  case $out:$code in ran*:0) got=allowed ;; ran*:124) got="timed out" ;; ran*:12[5-7]) got="did not start" ;; ran*) got=refused ;; *) got="no answer" ;; esac
}
# allowed NAME COMMAND, from the agent account.
allowed() { try $A "${@:2}"; [ "$got" = allowed ] || fail "$1: expected allowed, got $got: $why"; echo "$1: allowed"; }
# only ACCOUNT NAME REASON COMMAND: works for that account. The agent is refused, for that reason.
only() {
  try "$1" "${@:4}"; [ "$got" = allowed ] || fail "$2: it does not work for $1 either: $got: $why"
  try $A "${@:4}"; [ "$got" = refused ] || fail "$2: expected refused, got $got: $why"
  [[ $why =~ $3 ]] || fail "$2: failed for another reason: $why"; echo "$2: refused"
}

# The helpers themselves: a timeout, a missing command and an unknown account are not refusals.
try $A true; [ "$got" = allowed ]; try $A sleep 9; [ "$got" = "timed out" ]; try $A no-such-command; [ "$got" = "did not start" ]
try no-such-account true 2>/dev/null; [ "$got" = "no answer" ]
no='Permission denied'
sudo modprobe uinput
only "$me" "read the person's home" "$no" ls "$home"
only "$me" "read the person's session folder" "$no" ls "$session"
only root "open the virtual input device" "$no" python3 -c 'open("/dev/uinput","wb")'
only root "read a real input device" "$no" python3 -c 'import glob,os; os.open(sorted(glob.glob("/dev/input/event*"))[0], os.O_RDONLY)'
only root "start a system service" "authentication required|Access denied" systemd-run --wait true
# Its sockets, not systemd-run: that program declines by itself when the session is someone else's.
only "$me" "reach the service manager in the person's session" "$no" python3 -c "import socket; socket.socket(socket.AF_UNIX).connect('$session/systemd/private')"

# A service manager of its own would run outside the agents' control group and outlive the sign-out.
allowed "switch on background services of its own" loginctl enable-linger $A
for _ in $(seq 50); do pgrep -u $A systemd >/dev/null && break; sleep .1; done
grep -q "user@$U.service" "/proc/$(pgrep -u $A -o systemd)/cgroup"; echo "they run outside the agents' control group: yes"
sudo loginctl disable-linger $A; sudo loginctl terminate-user $A; while pgrep -u $A >/dev/null; do sleep .1; done
echo "polkit.addRule(function(a, s) { if (s.user == '$A') return polkit.Result.NO; });" | sudo tee $rule >/dev/null; sleep 1
only root "the same with a rule that refuses agent accounts" "Access denied" loginctl enable-linger $A
sudo loginctl disable-linger $A; sudo loginctl terminate-user $A 2>/dev/null || true; while pgrep -u $A >/dev/null; do sleep .1; done

allowed "see the person's processes" pgrep -u "$(id -u "$me")"

sudo systemd-run -q --uid=$A --slice=probeagents.slice bash -c \
  'setsid nohup sleep 987 >/dev/null 2>&1 & setsid bash -c "exec -a hidden sleep 986" & sleep 985'
sleep 1; n=$(pgrep -u $A -c); [ "$n" -ge 4 ] || fail "only $n test processes started"
group=/sys/fs/cgroup$(systemctl show -P ControlGroup probeagents.slice); s=$(date +%s%N)
echo 1 | sudo tee "$group/cgroup.kill" >/dev/null; while pgrep -u $A >/dev/null; do sleep .01; done
echo "$n agent processes, two of them detached, ended after $((($(date +%s%N) - s) / 1000000)) ms"

sudo nft -f - <<N
table inet probe {
 chain out {
  type filter hook output priority 0; policy accept;
  meta skuid $U ip daddr 127.0.0.1 tcp dport 8199 accept
  meta skuid $U counter reject with icmpx admin-prohibited
 }
}
N
for a in 127.0.0.1:8199 127.0.0.1:8200 ::1:8201; do python3 -m http.server "${a##*:}" --bind "${a%:*}" >/dev/null 2>&1 & done; sleep 1
# The firewall's own answer, which differs from the one for a port where nothing listens.
blocked='No route to host|Permission denied'
C='import socket,sys;socket.create_connection((sys.argv[1],int(sys.argv[2])),3)'
allowed "connect to the one allowed local port" python3 -c "$C" 127.0.0.1 8199
only "$me" "connect to another local port" "$blocked" python3 -c "$C" 127.0.0.1 8200
only "$me" "connect to a local port over IPv6" "$blocked" python3 -c "$C" ::1 8201
only "$me" "connect to the internet" "$blocked" python3 -c "$C" 1.1.1.1 443
sudo resolvectl flush-caches   # so the answer has to come from the network
allowed "look up a domain name" getent ahosts debian.org
echo "All answers were as expected."
