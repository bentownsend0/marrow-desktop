#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# It creates and removes one account and one snapshot of the person's home.
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
. <(sudo cat /var/lib/marrow/vm/pins.env)
second=check$$; snapshot=; sudo useradd -m "$second"; tmp=$(mktemp -d)
clean() { trap - ERR; set +e; sudo userdel -r "$second" 2>/dev/null; [ -z "$snapshot" ] || sudo btrfs -q subvolume delete "$snapshot"; rm -rf "${tmp:?}"; }
trap clean EXIT

[[ $(uname -r) != *cloud* ]]; sudo modprobe uinput; [ -c /dev/uinput ]; ok "kernel $(uname -r) has the virtual input device"
sites=$(apt-get indextargets --format '$(REPO_URI)' | sort -u)
[ "$sites" = "$(printf 'https://snapshot.debian.org/archive/%s/\n' "debian-security/$DEBIAN_SNAPSHOT" "debian/$DEBIAN_SNAPSHOT")" ] || fail "packages come from: $sites"
ok "packages come only from the pinned archive"
[ "$(blood --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)" = "$BLOOD_VERSION" ]
[ "$(git -C ~/blood rev-parse HEAD)" = "$BLOOD_SOURCE_COMMIT" ]; ok "Blood and its source are the pinned versions"

# A wrong checksum stops the build and leaves no file. The right one works.
echo hello > "$tmp/file"; right=$(sha256sum < "$tmp/file" | cut -d' ' -f1); wrong=${right//[0-9]/0}
sudo cat /var/lib/marrow/vm/fetch.sh > "$tmp/fetch.sh"
bash "$tmp/fetch.sh" "file://$tmp/file" "$right" "$tmp/good"; cmp "$tmp/file" "$tmp/good"
if bash "$tmp/fetch.sh" "file://$tmp/file" "$wrong" "$tmp/bad" 2>/dev/null || compgen -G "$tmp/bad*" >/dev/null; then fail "a wrong checksum was accepted"; fi
ok "a wrong checksum is refused"

shared=$(findmnt -rn -o FSTYPE,TARGET | grep -E '^(virtiofs|9p|fuse\.sshfs|fuse\.|nfs)' || true)
[ -z "$shared" ] || fail "shared folders: $shared"; [ ! -e /Users ]; ok "no Mac folder is shared"
[ -z "${SSH_AUTH_SOCK:-}" ]; keys=$(sudo find /root ~/.ssh /home /tmp /run \( -name 'agent.*' -o -name 'id_*' \) 2>/dev/null || true)
[ -z "$keys" ] || fail "keys or an SSH agent: $keys"
ok "no SSH agent and no private key"
# A Match rule could change these settings for some connections only. So the files must be exactly Debian's, the two lines its cloud image adds, and ours.
sed 's/^#PasswordAuthentication yes$/PasswordAuthentication no/; $a ClientAliveInterval 120' /usr/share/openssh/sshd_config > "$tmp/sshd_config"
cmp "$tmp/sshd_config" /etc/ssh/sshd_config || fail "/etc/ssh/sshd_config is not the expected one"
[ "$(ls -A /etc/ssh/sshd_config.d)" = 00-marrow.conf ] && sudo cmp /var/lib/marrow/vm/files/sshd.conf /etc/ssh/sshd_config.d/00-marrow.conf || fail "there are other SSH settings"
why=$(sudo dpkg -V openssh-server) && [ -z "$why" ] || fail "the SSH server's own files were changed: $why"
for user in dev person; do sudo sshd -T -C "user=$user,host=x,addr=127.0.0.1"; done > "$tmp/sshd"
for line in "allowgroups dev" "allowgroups agents" "authenticationmethods publickey" "passwordauthentication no" "permitrootlogin no" "disableforwarding yes" \
  "authorizedkeysfile .ssh/authorized_keys" "authorizedkeyscommand none" "trustedusercakeys none"; do
  [ "$(grep -cx "$line" "$tmp/sshd")" = 2 ] || fail "SSH setting not in force: $line"
done; ok "SSH settings in force match"

[ "$(id -nG person)" = person ]; [[ $(sudo sudo -l -U dev) == *"(ALL) NOPASSWD: ALL"* ]]
why=$(sudo sudo -l -U "$second"); [ "$why" = "User $second is not allowed to run sudo on $(hostname)." ] || fail "$why"
why=$(sudo sudo -l -U person | sed '1,/may run the following/d')
[ "$why" = '    (root : root) NOPASSWD: /usr/local/sbin/marrow-agent ^(start|end) [a-z0-9]+( [0-9]+)?$, /usr/local/sbin/marrow-agent stop' ] || fail "$why"
ok "the only administrator right of the person is to start, end and stop agents, and a second account has none"
sudo test -s /mnt/lima-cidata/user-data   # the disk that Lima writes the Mac's settings to
[ -z "$(sudo grep -riE '_proxy["'\'']?[=:] *["'\'']?[^"'\'' ]' /etc/environment /etc/profile.d /etc/apt /etc/systemd /mnt/lima-cidata/{etc_environment,lima.env,param.env,user-data} 2>/dev/null |
  grep -vxF '/etc/systemd/system/marrow-agent-.service.d/sandbox.conf:Environment=HTTPS_PROXY=http://127.0.0.1:3128 https_proxy=http://127.0.0.1:3128' || true)" ]
ok "no proxy settings came from the Mac"
[ "$(findmnt -no FSTYPE /home)" = btrfs ]; [ "$(sudo stat -c '%i %a %U' /home/person)" = "256 700 person" ]
name=/home/.check$$; sudo test ! -e $name; sudo btrfs -q subvolume snapshot -r /home/person $name; snapshot=$name; sudo test -e $name/.bashrc
sudo btrfs -q subvolume delete $name; snapshot=; sudo test ! -e $name; ok "a snapshot of the person's home can be made and removed"

[ "$(ls /sys/class/net | xargs)" = "eth0 lo" ]; ok "Lima's own network card is the only one"
rules() { sudo nft list ruleset | sed 's/counter packets.*reject/reject/'; }
stop=$(systemctl show -P ExecStop nftables); [ -z "$stop" ] || fail "stopping the firewall service would open the firewall: $stop"   # so do not try it
before=$(rules); [[ $before == *"reject with icmpx admin-prohibited"* ]]; sudo systemctl stop nftables; stopped=$(rules); sudo systemctl start nftables
[ "$stopped" = "$before" ] && [ "$(rules)" = "$before" ] || fail "restarting the firewall service changes the rules"; ok "the firewall stays on while its service restarts"
# The machine has no way to the internet over IPv6 today, so this makes one that leads nowhere. Without the rule there is no answer.
sudo ip -6 route add 2001:db8::/32 dev eth0; why=$(timeout 5 bash -c 'echo > /dev/tcp/2001:db8::1/80' 2>&1 || true); sudo ip -6 route del 2001:db8::/32 dev eth0
[[ $why == *"Permission denied"* ]] || fail "IPv6 is open: ${why:-no answer}"; ok "IPv6 is closed"

picture=(env "XDG_RUNTIME_DIR=/run/user/$(id -u person)" WAYLAND_DISPLAY=wayland-0 grim -)
touch "$tmp/before"; sudo -u person "${picture[@]}" > "$tmp/picture"; [ "$(head -c 4 "$tmp/picture" | tail -c 3)" = PNG ]
if why=$(sudo -u "$second" "${picture[@]}" 2>&1 >/dev/null); then fail "a second account took a picture of the desktop"; fi
[[ $why == *"failed to create display"* ]] || fail "a picture from a second account: $why"
ok "the person can take a picture of the desktop, and a second account cannot"
[ "$(awk '/^Cap(Inh|Prm|Eff|Amb)/ { print $2 }' "/proc/$(pgrep -u person -o labwc)/status" | sort -u)" = 0000000000000000 ] ||
  fail "the compositor has a right of the administrator, and so has each program that it starts"
ok "the compositor has no right of the administrator"
on-desktop grim - >/dev/null; left=$(sudo find / /home /run /run/user/* /tmp /dev/shm -xdev -newer "$tmp/before" -type f \( -name '*.png' -o -name '*grim*' \) -not -path '/proc/*' 2>/dev/null)
[ -z "$left" ] || fail "a picture was left behind: $left"; ok "taking one leaves no file in the machine"
# The title bars follow the look that the person chose. "labwc" is a stand-in here, which ends at the signal that the real one reads its files at.
home=$tmp/home; look=$home/.config/marrow/look; link=$home/.local/share/themes/Marrow; dark=/usr/local/share/themes/Marrow-dark
mkdir -p "${look%/*}"; cp /usr/bin/sleep "$tmp/labwc"; [ -d "$dark" ]
bars() { # LOOK SIGNALLED PROGRAM
  [ -z "$1" ] || printf %s "$1" > "$look"
  "$3" 60 & local pid=$! got=no; until [ "$(cat /proc/$pid/comm)" = "${3##*/}" ]; do sleep .01; done
  env -u XDG_CONFIG_HOME -u XDG_DATA_HOME HOME="$home" LABWC_PID=$pid /usr/local/libexec/marrow-title-bars
  sleep .1; kill -0 $pid 2>/dev/null || got=yes; kill $pid 2>/dev/null || true; wait $pid 2>/dev/null || true
  [ $got = "$2" ] || fail "title bars, look '$1': the signal came: $got"
}
bars "" no "$tmp/labwc"; [ ! -L "$link" ]
bars $'dark\n1\n/a.png' yes "$tmp/labwc"; [ "$(readlink "$link")" = "$dark" ]; bars dark no "$tmp/labwc"
bars light yes "$tmp/labwc"; [ ! -L "$link" ]; bars light no "$tmp/labwc"; bars darker no "$tmp/labwc"; [ ! -L "$link" ]
bars dark no /usr/bin/sleep; [ -L "$link" ]; rm "$look"; bars "" yes "$tmp/labwc"; [ ! -L "$link" ]
ln -s /none "$link"; for l in dark light; do bars $l no "$tmp/labwc"; [ "$(readlink "$link")" = /none ]; done
rm "$link"; mkdir "$link"; for l in dark light; do bars $l no "$tmp/labwc"; [ -d "$link" ]; done
ok "the title bars follow the person's choice, and a theme of their own stays"
sockets=$(ss -lxH); [[ $sockets == *wayland-0* ]]; x11=$(grep -i x11 <<< "$sockets" || true); [ -z "$x11" ] || fail "X11 is on: $x11"; ok "X11 is off"
sudo -u "$second" test -d /home/person; sudo -u "$second" test -d ~dev
for look in "ls /home/person" "sudo -u $second ls /home/person" "sudo -u $second ls $HOME"; do
  if why=$($look 2>&1); then fail "a private home is open: $look"; fi; [[ $why == *"Permission denied"* ]] || fail "$look: $why"
done; ok "homes are private"
