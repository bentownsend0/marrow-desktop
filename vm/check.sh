#!/bin/bash
# Checks the running virtual machine from the Mac, then from inside. `make vm-check` calls it.
# Every refusal has a matching case that must work, so a broken machine is not mistaken for a safe one.
# usage: check.sh NAME
set -Eeuo pipefail
cd "$(dirname "$0")"
python3 -c '' || { echo "This needs a working python3 on the Mac" >&2; exit 1; }
vm=$1; tmp=$(mktemp -d); trap 'rm -rf "${tmp:?}"' EXIT
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
# The command must fail, and for the expected reason. usage: refused WHAT REASON COMMAND...
refused() {
  local what=$1 reason=$2 out; shift 2
  if out=$("$@" 2>&1 </dev/null); then fail "this worked: $what"; fi
  [[ $out == *"$reason"* ]] || fail "$what: refused for another reason: $out"; ok "refused: $what"
}
# A new connection each time, with an empty SSH agent of its own, so the Mac's own keys are never offered.
dir=$(limactl list --format '{{.Dir}}' "$vm")
ssh_with() { ssh-agent ssh -F "$dir/ssh.config" -o ControlMaster=no -o ControlPath=none -o BatchMode=yes -o LogLevel=ERROR "$@"; }
host=lima-$vm

./settings.sh; ok "Lima adds no settings of its own to the machine"
# A folder that is a link, and a name in other letters, which the Mac's disk treats as the same file.
mkdir "$tmp/linked" "$tmp/lima"; ln -s ../linked "$tmp/lima/_config"
for name in default.yaml override.YAML base.yaml; do
  echo 'env: { all_proxy: "http://name:password@proxy:1" }' > "$tmp/linked/$name"
  refused "a machine that Lima's own $name would change" "would change this machine" env LIMA_HOME="$tmp/lima" ./settings.sh; rm "$tmp/linked/$name"
done
[ "$(ssh_with "$host" id -un)" = dev ]; ok "the development key signs in"
[ "$(ssh_with "$host" "awk '{ print \$1, \$2 }' .ssh/authorized_keys")" = "$(awk '{ print $1, $2 }' "$dir/../_config/user.pub")" ]; ok "it is the only key that may"
ssh-keygen -q -t ed25519 -N '' -f "$tmp/other"
sed "s|^\( *IdentityFile\) .*|\1 \"$tmp/other\"|" "$dir/ssh.config" > "$tmp/other.config"
# The server lists the ways to sign in that it offers. A key must be the only one.
only_key="Permission denied (publickey)."
refused "signing in with another key" "$only_key" ssh_with -F "$tmp/other.config" "$host" true
refused "signing in without a key" "$only_key" ssh_with -o PreferredAuthentications=none "$host" true
for user in root person; do refused "signing in as $user" "$only_key" ssh_with -l $user "$host" true; done
agent=$(ssh_with -A "$host" 'echo "agent:$SSH_AUTH_SOCK"'); [ "$agent" = agent: ] || fail "the SSH agent was forwarded: $agent"; ok "the SSH agent is not forwarded, even when asked"
refused "forwarding a port" "administratively prohibited" ssh_with -v -W 127.0.0.1:22 "$host"

# A private service on the Mac. The machine can look names up through the Mac, and that is all.
mkdir "$tmp/www"; python3 -m http.server 8377 --bind 127.0.0.1 -d "$tmp/www" >/dev/null 2>&1 & server=$!; disown
trap 'kill $server 2>/dev/null; rm -rf "${tmp:?}"' EXIT
for _ in $(seq 50); do curl -s -o /dev/null http://127.0.0.1:8377/ && break; sleep .1; done; curl -s -o /dev/null http://127.0.0.1:8377/
ssh_with "$host" 'echo > /dev/tcp/192.168.5.2/53' || fail "the machine cannot look names up"
why=$(ssh_with "$host" 'timeout 5 bash -c "echo > /dev/tcp/192.168.5.2/8377" 2>&1' || true)
[[ $why == *"No route to host"* ]] || fail "a service on the Mac's loopback address: ${why:-reached}"; ok "services on the Mac's loopback address cannot be reached"
# The same for every other address the Mac has now. Without the firewall the answer would be "Connection refused" or silence.
for address in $(ifconfig | awk '$1 == "inet" && $2 !~ /^127\./ { print $2 }'); do for port in 8377 443; do
  why=$(ssh_with "$host" "timeout 5 bash -c 'echo > /dev/tcp/$address/$port' 2>&1" || true)
  [[ $why == *"No route to host"* ]] || fail "port $port of the Mac at $address is open to the machine: ${why:-connected}. If the Mac has a public address, add its range to vm/files/nftables.conf"
done; done; ok "none of the Mac's IPv4 addresses can be reached"
# Any other address, public ones included, answers only on the port for HTTPS.
ssh_with "$host" 'timeout 20 bash -c "echo > /dev/tcp/snapshot.debian.org/443"' || fail "the machine cannot reach a web server"
why=$(ssh_with "$host" 'timeout 20 bash -c "echo > /dev/tcp/snapshot.debian.org/80" 2>&1' || true)
[[ $why == *"No route to host"* ]] || fail "port 80 of a web server: ${why:-reached}"; ok "public addresses can be reached over HTTPS only"

limactl shell --workdir / "$vm" bash -s < check-inside.sh
# These are long, and SSH sometimes refuses a long command, so the machine reads them from the connection first.
for script in check-agents.sh check-control.sh check-windows.sh check-folders.sh check-prompt.sh check-network.sh check-limits.sh check-log.sh; do
  limactl shell --workdir / "$vm" bash -c 'script=$(cat); [ -n "$script" ] && exec bash -c "$script" </dev/null' < $script
done

make -s -C .. shot VM="$vm" SHOT="$tmp/desktop.png"
[ "$(python3 -I picture.py "$tmp/desktop.png")" = "1280 800" ]
[ "$(stat -f %Lp "$tmp/desktop.png")" = 600 ]; ok "make shot saved a picture that only this Mac account can read"
# A machine that sends the picture as it is, and then damaged ones. None of those may replace the one from before.
mkdir "$tmp/bin"; printf '#!/bin/sh\ncat "%s"\n' "$tmp/sent.png" > "$tmp/bin/limactl"; chmod +x "$tmp/bin/limactl"
python3 -I - "$tmp" <<'P'
import sys, zlib
def save(name, data): open(f"{sys.argv[1]}/{name}.png", "wb").write(data)
good = open(f"{sys.argv[1]}/desktop.png", "rb").read(); half = len(good) // 2
save("same", good); save("half", good[:half]); save("longer", good + b".")
save("damaged", good[:half] + bytes([good[half] ^ 1]) + good[half + 1:])
save("full end", good[:-12] + b"\0\0\0\1IENDx" + zlib.crc32(b"IENDx").to_bytes(4, "big"))
P
send() { cp "$tmp/$1.png" "$tmp/sent.png"; PATH="$tmp/bin:$PATH" ./shot.sh "$vm" "$tmp/desktop.png"; }
send same >/dev/null
while IFS=: read -r name reason; do
  refused "a picture sent as '$name'" "$reason" send "$name"; cmp "$tmp/same.png" "$tmp/desktop.png"
done <<< $'damaged:a part is damaged\nhalf:the end is missing\nlonger:the end is missing\nfull end:the end holds something'
ok "the picture from before stayed each time"
echo "The machine passed."
