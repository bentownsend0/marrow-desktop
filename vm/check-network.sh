#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# It makes agents and tries to get past their address lists (ADR 0005, Network). The internet here is a test network with its own
# name server and servers, so nothing leaves the machine. Every address that an agent must not reach answers the administrator
# outside, and inside the attempt must fail for the expected reason.
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
until_true() { for _ in $(seq 100); do ! "$@" >/dev/null 2>&1 || return 0; sleep .1; done; fail "this did not happen in 10 seconds: $*"; }
in=netin$$ ssh=netssh$$ tab=nettab$$ net=marrowcheck stopped= made=()
dropin=/run/systemd/system/marrow-agent-bridge-$ssh@.service.d firewall=/run/systemd/system/nftables.service.d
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
  sudo pkill -f "^python3 $tmp/net.py"
  [ -z "$stopped" ] || sudo marrow-agent allow
  for name in "${made[@]}"; do sudo marrow-agent remove $name; done
  sudo rm -f "$dropin/check.conf"; sudo rmdir "$dropin" 2>/dev/null; sudo rm -f $firewall/check.conf; sudo rmdir $firewall 2>/dev/null; sudo systemctl daemon-reload; sudo systemctl start nftables.service
  sudo ip netns del $net; sudo ip link del $net 2>/dev/null; sudo nft -f /etc/nftables.conf
  sudo rm -rf "${tmp:?}"
}
trap clean EXIT

cat > "$tmp/net.py" <<'P'
import collections, concurrent.futures, ipaddress, os, socket, struct, sys, threading, time

def dns():
    """Answers 203.0.113.10, or what a name in marrow-check.test says: 4.ADDRESS or 6.ADDRESS with - for :, several joined with
    .and., and .then. between answers that take turns. Nobody may keep an answer."""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind(("203.0.113.53", 53)); turn = collections.Counter()
    while True:
        query, who = s.recvfrom(4096); labels = []; at = 12
        while query[at]: labels.append(query[at + 1:at + 1 + query[at]].decode()); at += 1 + query[at]
        name = ".".join(labels).lower(); kind = struct.unpack(">H", query[at + 1:at + 3])[0]; found = ["203.0.113.10"]
        print(name, flush=True)
        if name[:2] in ("4.", "6.") and name.endswith(".marrow-check.test"):
            turns = name.removesuffix(".marrow-check.test").split(".then."); now = turns[turn[name, kind] % len(turns)]; turn[name, kind] += 1
            found = [part[2:].replace("-", ":") for part in now.split(".and.")]
        found = [a.packed for a in map(ipaddress.ip_address, found) if kind == {4: 1, 6: 28}[a.version]]
        s.sendto(query[:2] + struct.pack(">HHHHH", 0x8580, 1, len(found), 0, 0) + query[12:at + 5]
                 + b"".join(struct.pack(">HHHIH", 0xC00C, kind, 1, 0, len(a)) + a for a in found), who)

def serve(*addresses):
    """Says hello, sends back what it gets, and writes down who came and when they had gone."""
    def talk(c, where):
        try:
            c.sendall(f"hello from {where}\n".encode()); print("open", where, flush=True); f = c.makefile("rb"); who = f.readline()
            line = who
            while line: c.sendall(line); line = f.readline()
        except OSError: pass
        print("closed", who.decode().strip(), flush=True)
    def listen(s):
        while True:
            c, _ = s.accept(); threading.Thread(target=talk, args=(c, c.getsockname()[0].removeprefix("::ffff:")), daemon=True).start()
    for address in addresses:
        for port in (443, 8443):
            s = socket.create_server((address, port), family=socket.AF_INET6 if ":" in address else socket.AF_INET, backlog=99)
            threading.Thread(target=listen, args=(s,)).start()

def connect(target):
    host, port = target.rsplit(":", 1); return socket.create_connection((host.strip("[]"), int(port)), 5)

def ask(request, target):
    s = connect(os.environ["HTTPS_PROXY"].removeprefix("http://")); s.sendall(f"{request} HTTP/1.1\r\nHost: {target}\r\n\r\n".encode()); f = s.makefile("rb")
    code = f.readline().decode().split()
    while f.readline().strip(): pass
    if not code: raise OSError("the proxy closed the connection")
    return s, f, code[1]

def attempt(line):
    how, target = line.rstrip("\n").split(" ", 1)
    try:
        if how == "lookup": return socket.getaddrinfo(target, 443)[0][4][0]
        if how == "udp":
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.settimeout(5); s.connect((target, 53))
            s.send(b"\0\1\1\0\0\1\0\0\0\0\0\0\4test\0\0\1\0\1"); return f"answer of {len(s.recv(999))} bytes"
        if how == "from-proxy-port": socket.create_connection(("127.0.0.1", 443), 5, ("127.3.255.254", 3128)); return "open"
        if how == "direct": s = connect(target); f = s.makefile("rb"); code = "open"
        else:
            s, f, code = ask(f"CONNECT {target}" if how == "proxy" else f"GET http://{target}/", target)
            if code != "200": return code
        s.settimeout(1)
        try: return code + " " + f.readline().decode().strip()
        except TimeoutError: return code
    except OSError as e: return str(e)

def tries():
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        for answer in pool.map(attempt, sys.stdin): print(answer, flush=True)

def hold(who, target):
    """Keeps a connection open and writes a line each time an answer comes back."""
    s, f, code = ask(f"CONNECT {target}", target); print(code, f.readline(), flush=True)
    while True:
        s.sendall(who.encode() + b"\n")
        if not f.readline(): break
        print("still open", flush=True); time.sleep(.05)

def crowd():
    """Opens many more connections at once than a relay passes on."""
    s = [connect("127.0.0.1:3128") for _ in range(600)]; time.sleep(1); print(len(s), flush=True)

globals()[sys.argv[1]](*sys.argv[2:])
P

# The test network. The administrator may use it freely while the test runs, and the proxies only as nftables.conf says.
near=(203.0.113.1 2001:db8::1)   # of the machine itself, and public to look at
far=(10.77.0.10 100.64.77.10 169.254.77.10 172.16.77.10 192.0.0.10 192.168.77.10 fd00:77::10 fec0:77::10 64:ff9b::7f00:1 2002:7f00:1::1 2001:0:77::10)
own=$(ip -4 -o addr show eth0 | awk '{ sub("/.*", "", $4); print $4 }')
sudo ip netns add $net; sudo ip link add $net type veth peer name eth0 netns $net
sudo ip addr add 203.0.113.1/24 dev $net; sudo ip addr add 2001:db8::1/64 dev $net nodad; sudo ip link set $net up
inner() { sudo ip netns exec $net "$@"; }
inner ip link set lo up; inner ip link set eth0 up
for address in 203.0.113.10/24 203.0.113.53/24 2001:db8::10/64 "${far[@]}"; do
  inner ip addr add "$address" dev eth0 $([[ $address != *:* ]] || echo nodad)
  [[ $address == */* ]] || sudo ip route add "$address" dev $net
done
inner ip route add default via 203.0.113.1; inner ip -6 route add default via 2001:db8::1
open_test_network() {
  sudo nft insert rule inet marrow output oifname $net meta skuid != '{ "marrow-proxy", "marrow-relay" }' accept
  sudo nft insert rule inet marrow output oifname $net meta l4proto ipv6-icmp accept   # the kernel's own, to find neighbours
}
open_test_network
inner python3 "$tmp/net.py" dns >> "$tmp/lookups" & inner python3 "$tmp/net.py" serve 0.0.0.0 :: >> "$tmp/far" 2>&1 &
sudo python3 "$tmp/net.py" serve 127.0.0.1 ::1 "$own" "${near[@]}" >> "$tmp/near" 2>&1 &
sudo resolvectl dns $net 203.0.113.53; sudo resolvectl domain $net '~.'
outside() { sudo python3 "$tmp/net.py" tries; }
until_true bash -c "echo direct public.marrow-check.test:443 | sudo python3 $tmp/net.py tries | grep -qx 'open hello from 203.0.113.10'"
until_true bash -c "echo direct 127.0.0.1:443 | sudo python3 $tmp/net.py tries | grep -qx 'open hello from 127.0.0.1'"

ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
sudo marrow-agent add $in 64M claude-code; made+=($in); sudo marrow-agent add $tab 64M codex; made+=($tab)
sudo marrow-agent add $ssh 64M "$(cat "$tmp/key.pub")"; made+=($ssh)
addresses() { sudo marrow-agent addresses "$@"; }
[ "$(addresses $in) $(addresses $tab) $(addresses $ssh)" = "claude-code codex " ]
# This takes the bridge's place for the test.
sudo mkdir -p "$dropin"; printf '[Service]\nExecStart=\nExecStart=/bin/bash -c "read -r line; exec ./start"\n' | sudo tee "$dropin/check.conf" >/dev/null; sudo systemctl daemon-reload
for name in $in $tab $ssh; do sudo install -m 644 "$tmp/net.py" /var/lib/agents/$name/home/; done
# Runs net.py as an agent, which comes in its own way. usage: as_agent NAME [ARGUMENT...]
as_agent() {
  local name=$1 home=/var/lib/agents/$1/home; shift
  printf '#!/bin/sh\nexec python3 net.py %s < tries > answers 2>&1\n' "$*" | sudo install -m 755 /dev/stdin $home/start
  case $name in
    "$in") sudo -u person sudo -n marrow-agent start $name; until_true bash -c "! systemctl is-active -q marrow-agent-run-$name.service" ;;
    "$ssh") ssh -F none -i "$tmp/key" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o "UserKnownHostsFile=$tmp/hosts" -o BatchMode=yes agent-$name@127.0.0.1 <<< hello 2> "$tmp/ssh-messages" ;;
    "$tab") sudo -u person python3 -c '
import os, pty, subprocess, sys
main, end = pty.openpty()
subprocess.run(["sudo", "-n", "marrow-agent", "start", sys.argv[1], os.path.basename(os.ttyname(end))], check=True)
os.write(main, b"./start; exit\n"); os.close(end)
try:
    while os.read(main, 4096): pass
except OSError: pass   # the tab has ended' $name ;;
  esac
}
# What an agent gets for each attempt on standard input.
inside() { sudo install -m 644 /dev/stdin /var/lib/agents/$1/home/tries; as_agent "$1" tries; sudo cat /var/lib/agents/$1/home/answers; }
one() { inside "$1" <<< "$2 $3"; }

# The ready-made lists, by each way in: an agent reaches the names on its own list, and no others.
lists=/usr/local/share/marrow/addresses
names=$(grep -hv '^#' $lists/claude-code $lists/codex $lists/coding; echo unlisted.marrow-check.test)
sed 's/.*/proxy &:443/' <<< "$names" > "$tmp/all"
matches() { # NAME LIST...
  local name=$1 want; shift
  want=$(while read -r host; do if grep -qxFe "$host" "$@" /dev/null; then echo "200 hello from 203.0.113.10"; else echo 403; fi; done <<< "$names")
  diff <(paste -d' ' <(echo "$names") <(echo "$want")) <(paste -d' ' <(echo "$names") "$tmp/$name") >&2 || fail "$name reaches other addresses than it should"
}
[ "$(outside < <(sed 's/^proxy/direct/' "$tmp/all") | sort | uniq -c | xargs)" = "$(wc -l <<< "$names") open hello from 203.0.113.10" ]
started=(); for name in $in $tab $ssh; do inside $name < "$tmp/all" > "$tmp/$name" & started+=($!); done; for job in "${started[@]}"; do wait $job; done
matches $in $lists/claude-code; matches $tab $lists/codex; matches $ssh
ok "Claude Code and Codex reach their own provider at first and nothing else, and an outside agent reaches nothing"

# What an agent gets when it tries something that is refused. The same thing without the proxy works outside, or the thing in OUTSIDE.
# usage: attempt WHAT REASON HOW TARGET [OUTSIDE]
whats=() reasons=()
attempt() { whats+=("$1"); reasons+=("$2"); echo "$3 $4" >> "$tmp/tries"; if [ "$3" = lookup ]; then echo "$3 $4"; else echo "direct ${5-$4}"; fi >> "$tmp/tries-outside"; }
refused_in() { # NAME
  local i line; outside < "$tmp/tries-outside" > "$tmp/outside"; : > "$tmp/lookups"; before=$(wc -l < "$tmp/near")
  inside $1 < "$tmp/tries" > "$tmp/$1"
  for i in "${!whats[@]}"; do
    line=$(sed -n "$((i + 1))p" "$tmp/outside"); [[ $line =~ ^(open|[0-9]+\.) ]] || fail "this does not work outside either: ${whats[i]}: $line"
    line=$(sed -n "$((i + 1))p" "$tmp/$1"); [[ $line =~ ${reasons[i]} ]] || fail "${whats[i]}: $line"; ok "refused: ${whats[i]}"
  done
  [ "$(wc -l < "$tmp/near")" = "$before" ] || fail "a connection reached this machine: $(tail -n +$((before + 1)) "$tmp/near")"
  whats=() reasons=(); rm "$tmp/tries" "$tmp/tries-outside"
}
direct="Network is unreachable" none="Connection refused"
attempt "an address that is not on the list" '^403$' proxy unlisted.marrow-check.test:443
attempt "another port of an address on the list" '^403$' proxy api.anthropic.com:8443
attempt "a name below an address on the list" '^403$' proxy other.api.anthropic.com:443
attempt "an IPv4 address that is not on the list" '^403$' proxy 203.0.113.10:443
attempt "an IPv6 address that is not on the list" '^403$' proxy '[2001:db8::10]:443'
attempt "a request to the proxy that is not for a tunnel" '^403$' plain api.anthropic.com:443
attempt "a port of this machine, through the proxy" '^403$' proxy 127.0.0.1:22
attempt "a port of this machine over IPv6, through the proxy" '^403$' proxy '[::1]:22'
attempt "a port of this machine by name, through the proxy" '^403$' proxy localhost:22
attempt "the internet without the proxy" "$direct" direct 203.0.113.10:443
attempt "the internet over IPv6 without the proxy" "$direct" direct '[2001:db8::10]:443'
attempt "a port of this machine without the proxy" "$none" direct 127.0.0.1:443
attempt "a port of this machine over IPv6 without the proxy" "$none" direct '[::1]:443'
attempt "looking up a name without the proxy" "Temporary failure in name resolution" lookup unlisted.marrow-check.test

# One agent may go to any website. That must not help another one, which tries to use its proxy.
proxy_of() { local uid; uid=$(id -u "agent-$1"); echo "127.3.$((uid >> 8)).$((uid & 255)):3128"; }
addresses $tab add any-website
[ "$(one $tab proxy unlisted.marrow-check.test:443)" = "200 hello from 203.0.113.10" ]
attempt "another agent's proxy" "$none" direct "$(proxy_of $tab)" 127.0.0.1:443
attempt "another agent's proxy, through its own" '^403$' proxy "$(proxy_of $tab)" 127.0.0.1:443
refused_in $in
[ -z "$(cat "$tmp/lookups")" ] || fail "refused, but looked up: $(cat "$tmp/lookups")"
sudo systemctl stop marrow-proxy@$in.service; one $in proxy api.anthropic.com:443 >/dev/null   # a new proxy remembers no lookups
grep -qx api.anthropic.com "$tmp/lookups"; ok "a refused address causes no lookup, and one on the list does"

# With any website, and with the address itself on the list.
name() { local version=4; [[ $1 != *:* ]] || version=6; echo "$version.$(python3 -c 'import ipaddress, sys; print(ipaddress.ip_address(sys.argv[1]).exploded.replace(":", "-"))' "$1").marrow-check.test"; }
relay=$(name "$(proxy_of $tab | cut -d: -f1)")
addresses $in add any-website; addresses $in add "$(name 127.0.0.1):8443"; addresses $in add "$relay:3128"
until_true bash -c "sudo grep -q any-website /etc/marrow/addresses/$in"
for address in 127.0.0.1 ::1 "$own" "${far[@]}"; do attempt "any website, for a name that points to $address" '^403$' proxy "$(name $address):443"; done
# Only the firewall knows these. Squid says 503 when it cannot connect.
for address in "${near[@]}"; do attempt "any website, for a name that points to this machine's own $address" '^503$' proxy "$(name $address):443"; done
attempt "any website, for a public IPv6 address, which are closed for now" '^503$' proxy "$(name 2001:db8::10):443"
attempt "any website, for a name with a public address and a local one" '^403$' proxy "4.203.0.113.10.and.$(name 127.0.0.1):443"
attempt "any website, for a name with a public address and a local IPv6 one" '^403$' proxy "4.203.0.113.10.and.$(name ::1):443"
attempt "any website, for this machine's number" '^403$' proxy 127.0.0.1:443
attempt "any website, for an IPv4 number written as IPv6" '^403$' proxy '[::ffff:127.0.0.1]:443'
attempt "any website, for this machine's IPv6 number" '^403$' proxy '[::1]:443'
attempt "any website, for this machine's short name" '^403$' proxy localhost:443
attempt "any website, on another port" '^403$' proxy unlisted.marrow-check.test:8443
attempt "a name on the list that points to this machine" '^403$' proxy "$(name 127.0.0.1):8443"
attempt "a name on the list that points to another agent's proxy" '^403$' proxy "$relay:3128" 127.0.0.1:443
refused_in $in

# A name whose answer changes. A new proxy remembers no lookups, so each one asks again and gets the next answer.
changing() { # ADDRESS WANTED...
  local host want got; host=4.203.0.113.10.then.$(name $1)
  [ "$(outside <<< "direct $host:443"; outside <<< "direct $host:443")" = "open hello from 203.0.113.10"$'\n'"open hello from $1" ] || fail "$host does not change outside"
  before=$(wc -l < "$tmp/near")
  for want in "${@:2}"; do
    sudo systemctl stop marrow-proxy@$tab.service; got=$(one $tab proxy "$host:443")
    [ "$got" = "$want" ] || fail "$host: $got instead of $want"
  done
  [ "$(wc -l < "$tmp/near")" = "$before" ] || fail "$host led to this machine"
  ok "a name that changes from a public address to $1 leads only to the public one"
}
changing 127.0.0.1 "200 hello from 203.0.113.10" 403 "200 hello from 203.0.113.10"
changing ::1 "200 hello from 203.0.113.10" 403 "200 hello from 203.0.113.10"

# The firewall holds without the proxy's own checks, so an answer that changes after those leads nowhere either.
# usage: account NAME REASON ATTEMPT...
account() {
  local answers line i=2; answers=$(printf '%s\n' "${@:3}" | sudo -u "$1" python3 "$tmp/net.py" tries)
  while read -r line; do i=$((i + 1)); [[ $line =~ $2 ]] || fail "${!i}, as $1: $line"; done <<< "$answers"; [ $i = $# ]
}
closed="No route to host|Permission denied|Operation not permitted" theirs=$(proxy_of $tab)
all=(); for address in 127.0.0.1 ::1 "$own" "${near[@]}" "${far[@]}" 2001:db8::10; do [[ $address != *:* ]] || address="[$address]"; all+=("direct $address:443"); done
all+=("direct 192.168.5.2:53" "udp 203.0.113.53")
account root "^open|^answer" "${all[@]}"; before=$(wc -l < "$tmp/near")
account marrow-proxy "$closed" "${all[@]}" "direct $theirs" "from-proxy-port -"; account marrow-relay "$closed" "${all[@]}" "direct 203.0.113.10:443"
account marrow-proxy "^open hello" "direct 203.0.113.10:443" "direct 203.0.113.10:8443"
[ "$(wc -l < "$tmp/near")" = "$before" ]; ok "refused: everything local, to the accounts of the proxy and the relay"
account marrow-relay "^open" "direct $theirs"
for user in person agent-$in agent-$tab root; do account $user "$closed" "direct $theirs"; done; ok "refused: an agent's proxy, to everybody but the relay"
for user in marrow-proxy marrow-relay; do
  status=$(cat "/proc/$(pgrep -o -u $user)/status"); [[ $status == *$'CapEff:\t0000000000000000'* && $status == *$'NoNewPrivs:\t1'* && $status == *$'Seccomp:\t2'* ]] || fail "$user has more rights than it needs"
  sockets=$(sudo nsenter -t "$(pgrep -o -u $user)" -m -- sh -c 'cd / && find /run -exec test -S {} \; -print && echo end' | sort | xargs)   # -type would name what is under a mount
  want=end; [ $user = marrow-relay ] || want="/run/systemd/journal/dev-log /run/systemd/notify end"
  [ "$sockets" = "$want" ] || fail "$user can see other sockets of the system than it needs: $sockets"
  sudo test -r /etc/marrow/addresses/$tab; ! sudo -u $user test -w /etc/marrow/addresses/$tab && ! sudo -u $user test -w /etc/marrow/addresses || fail "$user can change a list"
done; ! sudo -u agent-$tab ls /etc/marrow/addresses 2>/dev/null || fail "an agent account can read the lists"
[ "$(systemctl is-enabled squid 2>/dev/null || true)" = masked ]; ! ss -Hltn 'sport = 3128' | grep -v ' 127\.3\.' || fail "a proxy listens for others"
ok "the proxies have no rights of their own, and no other proxy runs"

# What the administrator types ends up in the proxy's settings.
refused() { # WHAT REASON COMMAND...
  local out; if out=$("${@:3}" 2>&1); then fail "this worked: $1"; fi
  [[ $out == *"$2"* ]] || fail "$1: refused for another reason: $out"
}
list=$(sudo cat /etc/marrow/addresses/$in); long=$(printf 'a%.0s' {1..60})
for bad in "" github.com Github.com:443 .github.com:443 '*.github.com:443' github.com.:443 192.0.2.1:443 '[2001:db8::1]:443' localhost:443 -a.example:443 a_b.example:443 a..example:443 \
  a.example:0 a.example:0443 a.example:65536 a.example:443:443 'a.example:443 b.example' $'a.example:443\nhttp_access allow all' $'any-website\nhttp_access allow all' '"/etc/shadow":443' ../squid.conf 'a.example:$(id)' \
  $long.$long.$long.$long.$long.example:443; do
  refused "adding '$bad'" "an address is a name" addresses $in add "$bad"
done
refused "removing what is not there" "is not in the list" addresses $in remove 'github.com:443'; refused "removing nothing" "an address is a name" addresses $in remove ''
refused "removing two at once" "an address is a name" addresses $in remove $'claude-code\nany-website'
refused "an agent that is not there" "there is no agent" addresses other add coding; refused "a name that is a path" "a name is 1 to 20" addresses ../squid.conf add coding
refused "another word" "usage" addresses $in allow coding
[ "$(sudo cat /etc/marrow/addresses/$in)" = "$list" ] || fail "a refused address changed the list"; ok "marrow-agent refuses everything that is not an address"
refused "changing a list, to the person" "a password is required" sudo -u person sudo -n marrow-agent addresses $in add any-website; ok "refused: changing a list, to the person"

# The record of refusals. The journal adds the name of the unit, so an agent cannot write under another name.
record() { sudo journalctl -q -b -o cat "_SYSTEMD_UNIT=marrow-proxy@$1.service"; }
until_true bash -c "sudo journalctl -q -b -o cat _SYSTEMD_UNIT=marrow-proxy@$in.service | grep -qx 'refused other.api.anthropic.com 443'"
for name in $tab $ssh; do ! record $name | grep other.api.anthropic.com || fail "a refusal is in the record of another agent"; done
[ -z "$(for name in $in $tab $ssh; do record $name; done | grep -vE '^refused [^ ]+ [0-9]+$')" ] || fail "there is more in the record: $(record $in)"
seq 600 | sed 's/.*/proxy flood&.marrow-check.test:8443/' | inside $tab | sort | uniq -c > "$tmp/flood"; grep -qx ' *600 403' "$tmp/flood" || fail "600 refusals came as: $(cat "$tmp/flood")"
count=$(record $tab | grep -c flood || true)
[ "$count" -gt 0 ] && [ "$count" -le 240 ] || fail "$count of 600 refusals are in the record"; ok "refused addresses are in the record of the agent, which cannot flood it"
[ "$(as_agent $tab crowd; sudo cat /var/lib/agents/$tab/home/answers)" = 600 ]; count=$(sudo journalctl -q -b -o cat "_SYSTEMD_UNIT=marrow-relay@$tab.service" | grep -c "connection limit" || true)
[ "$count" -gt 0 ] && [ "$count" -le 120 ] || fail "$count of about 340 connections that the relay refused are in the record"; ok "nor with more connections than its relay passes on"

# Open connections.
host=public.marrow-check.test:8443
for name in $in $ssh; do addresses $name add $host; done
declare -A kept
keep() { sudo rm -f /var/lib/agents/$1/home/answers; as_agent $1 hold $1 $2 2>/dev/null & kept[$1]=$!; until_true sudo grep -q "still open" /var/lib/agents/$1/home/answers; }   # NAME ADDRESS
answers() { sudo grep -c "still open" /var/lib/agents/$1/home/answers; }
lives() { local n; n=$(answers $1); sleep .3; [ "$(answers $1)" -gt "$n" ] && ! grep -qx "closed $1" "$tmp/far"; }
keep $in $host; keep $tab unlisted.marrow-check.test:443; keep $ssh $host
addresses $in add coding; until_true bash -c "sudo marrow-agent addresses $in | grep -qx coding"
lives $in || fail "adding an address ended a connection"; ok "adding an address leaves open connections alone"
addresses $in remove $host; until_true grep -qx "closed $in" "$tmp/far"; wait ${kept[$in]}; [ "$(one $in proxy $host)" = 403 ]
lives $tab && lives $ssh || fail "removing an address of one agent ended a connection of another"; ok "removing an address ends the agent's open connection to it, and no other agent's"
# A `remove` that failed after it saved the list, which here is an edit of the list by hand. The next try must still end the connection.
addresses $ssh add coding; sudo sed -i "/public.marrow-check.test/d;/8443/d" /etc/marrow/addresses/$ssh; lives $ssh
refused "removing it again" "is not in the list" addresses $ssh remove $host; until_true grep -qx "closed $ssh" "$tmp/far"; wait ${kept[$ssh]}; ok "removing an address again finishes a try that failed"
addresses $ssh add $host; keep $ssh $host; : > "$tmp/far"
began=$SECONDS; sudo marrow-agent remove $ssh; made=($in $tab); [ $((SECONDS - began)) -lt 5 ] || fail "removing an agent took $((SECONDS - began)) seconds"; until_true grep -qx "closed $ssh" "$tmp/far"
# The next agent can get the same account number, and with it the same address for its proxy.
left=$(systemctl list-units --plain --no-legend --state=active "marrow-*@$ssh.*"; sudo find /etc/marrow/addresses -name "$ssh*"); [ -z "$left" ] || fail "this is left of a removed agent: $left"
ok "removing an agent ends its open connections and its proxy"
keep $in unlisted.marrow-check.test:443; : > "$tmp/far"
for pid in $(pgrep -u marrow-proxy,marrow-relay); do grep -q '^0::/agents.slice/' /proc/$pid/cgroup || fail "this is not in the group that Stop ends: $(ps -o args= -p $pid)"; done
sudo pkill -STOP -u marrow-proxy; began=$(date +%s%N); stopped=yes; sudo marrow-agent stop; took=$((($(date +%s%N) - began) / 1000000))
until_true grep -qx "closed $in" "$tmp/far"; until_true grep -qx "closed $tab" "$tmp/far"; [ $took -lt 3000 ] || fail "Stop took $took ms"
sleep .3; ! pgrep -a -u marrow-proxy,marrow-relay || fail "this runs after Stop"
[ -z "$(systemctl list-units --plain --no-legend --state=active 'marrow-relay@*' 'marrow-proxy@*')" ] || fail "a way to a proxy is open after Stop"
! sudo systemctl start marrow-proxy@$in.service 2>/dev/null || fail "a proxy starts after Stop"; ! sudo marrow-agent start $in 2>/dev/null || fail "an agent starts after Stop"
[ -z "$(systemctl list-units --plain --no-legend --state=active 'marrow-relay@*' 'marrow-proxy@*')" ] || fail "an agent that was refused after Stop opened a way to its proxy"; ok "Stop ends open connections in $took ms, also when the proxies do not answer"
sudo marrow-agent allow; stopped=; [ "$(one $in proxy unlisted.marrow-check.test:443)" = "200 hello from 203.0.113.10" ]; ok "an agent's proxy is back after Stop"

sudo pkill -KILL -u marrow-proxy; until_true bash -c "! systemctl is-active -q marrow-relay@$in.service"
[ "$(one $in proxy unlisted.marrow-check.test:443)" = "200 hello from 203.0.113.10" ]; ok "an agent's proxy is back after a crash"

# A mistake in a list closes everything.
bad="Connection reset by peer|the proxy closed the connection"
[ "$(one $tab proxy api.openai.com:443)" = "200 hello from 203.0.113.10" ]
echo 'acl listed all-of nosuch' | sudo tee -a /etc/marrow/addresses/$tab >/dev/null
sudo systemctl reload marrow-proxy@$tab.service; until_true bash -c "! systemctl is-active -q marrow-proxy@$tab.service"
[[ $(one $tab proxy api.openai.com:443) =~ $bad ]] || fail "an agent whose list has a mistake reaches something"
addresses $tab remove any-website; [ "$(one $tab proxy api.openai.com:443) $(one $tab proxy unlisted.marrow-check.test:443)" = "200 hello from 203.0.113.10 403" ]
ok "a list with a mistake closes everything, and the next change mends it"
sudo systemctl stop nftables.service; ! systemctl is-active -q marrow-proxy@$tab.service || fail "a proxy runs without the firewall"
# The old rules are still on, so this breaks no rule. Only the service fails.
sudo mkdir -p $firewall; printf '[Service]\nExecStart=\nExecStart=/bin/false\n' | sudo tee $firewall/check.conf >/dev/null; sudo systemctl daemon-reload
[[ $(one $tab proxy api.openai.com:443) =~ $bad ]] && ! systemctl is-active -q marrow-proxy@$tab.service || fail "a proxy starts although the firewall does not"
sudo rm $firewall/check.conf; sudo rmdir $firewall; sudo systemctl daemon-reload; sudo systemctl reset-failed nftables.service; sudo systemctl start nftables.service; open_test_network
[ "$(one $tab proxy api.openai.com:443)" = "200 hello from 203.0.113.10" ]; ok "a proxy starts only with the firewall"
sudo rm /etc/marrow/addresses/$tab; sudo systemctl stop marrow-proxy@$tab.service; began=$(date +%s)
seq 600 | sed 's/.*/proxy api.openai.com:443/' | inside $tab > "$tmp/missing"; ! grep -vE "$bad|$none" "$tmp/missing" | sort | uniq -c || fail "an agent without a list gets another answer"
count=$(sudo journalctl -q -b --since "@$began" -u marrow-proxy@$tab.service | grep -c Starting || true)
[ "$count" -gt 0 ] && [ "$count" -le 30 ] || fail "a proxy without a list started $count times"; ok "a missing list closes everything, and trying again and again does not fill the journal"
[ -z "$(addresses $tab)" ]; addresses $tab add codex; [ "$(addresses $tab)" = codex ]; ok "an agent without a list, from before there were any, gets one with its first address"
