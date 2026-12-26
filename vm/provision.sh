#!/bin/bash
# Turns a fresh Debian machine into the Marrow machine. `make vm` runs it as root inside the machine.
# It is safe to run again. If it leaves /run/marrow-restart behind, restart the machine and run it once more.
# In a release (release/build.sh) the folder built/ holds the finished programs. Then nothing is built here, and the tools for it are left out.
set -Eeuo pipefail
trap 'echo "FAILED: $0 line $LINENO: $BASH_COMMAND" >&2' ERR
cd "$(dirname "$0")"; . ./pins.env
export DEBIAN_FRONTEND=noninteractive
tmp=$(mktemp -d /var/tmp/marrow.XXXXXX); trap 'rm -rf "${tmp:?}"' EXIT

echo "== Packages, from Debian's archive as it was on ${DEBIAN_SNAPSHOT%T*}"
source_for() { # ARCHIVE SUITES
  printf 'Types: deb deb-src\nURIs: https://snapshot.debian.org/archive/%s/%s/\nSuites: %s\nComponents: main\n' "$1" "$DEBIAN_SNAPSHOT" "$2"
  printf 'Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg\nCheck-Valid-Until: no\n\n'
}
{ source_for debian "trixie trixie-updates"; source_for debian-security trixie-security; } > "$tmp/marrow.sources"
mkdir -p /var/lib/marrow "$tmp/sources"; mv "$tmp/marrow.sources" "$tmp/sources/"; have=$(cat /var/lib/marrow/packages 2>/dev/null || true)
if [[ $have > $DEBIAN_SNAPSHOT ]]; then echo "This machine has newer packages, from $have. Make a new one to go back." >&2; exit 1; fi
if [ "$have" != "$DEBIAN_SNAPSHOT" ] || ! cmp -s "$tmp/sources/marrow.sources" /etc/apt/sources.list.d/marrow.sources; then
  # The new file takes its place only after a complete download, so a run that failed here tries again next time.
  apt-get update -qq -o APT::Update::Error-Mode=any -o Dir::Etc::SourceList=/dev/null -o Dir::Etc::SourceParts="$tmp/sources"
  rm -f /etc/apt/sources.list /etc/apt/sources.list.d/*
  install -m 644 "$tmp/sources/marrow.sources" /etc/apt/sources.list.d/
  echo "$DEBIAN_SNAPSHOT" > /var/lib/marrow/packages
fi
# Debian's service drops all firewall rules when it stops, and an upgrade restarts it. Here they stay until new ones load.
install -D -m 644 files/nftables-keep.conf /etc/systemd/system/nftables.service.d/marrow.conf; systemctl daemon-reload
# These two finish what a run that was cut off, with the machine or without it, left half installed.
dpkg --configure -a >/dev/null 2>&1 || true; apt-get install -qq -y --fix-broken >/dev/null
apt-get full-upgrade -qq -y >/dev/null
systemctl mask -q squid.service 2>/dev/null   # Debian would start one for everybody. Each agent gets its own instead.
if [ -d built ]; then   # what the finished programs need to run, and what shows the desktop on the Mac (view.py)
  tools="wayvnc libwlroots-0.18 libseat1 libsfdo0 librsvg2-2 libpangocairo-1.0-0 libfontconfig1 libfreetype6 libharfbuzz0b libsqlite3-0 libwayland-client0
    libxcb1 libxcb-randr0 libxcb-ewmh2 libxcb-icccm4 libxkbcommon0 libegl1 libgles2 libvulkan1 ca-certificates"
else
  tools="clang-19 lld-19 llvm-19 musl-dev qemu-system-arm git make pkg-config unzip curl ca-certificates
    libfontconfig-dev libfreetype-dev libharfbuzz-dev libsqlite3-0 libwayland-dev libxcb1-dev libxcb-randr0-dev libxkbcommon-dev"
fi
apt-get install -qq -y --no-install-recommends >/dev/null \
  linux-image-arm64 btrfs-progs nftables polkitd dbus-user-session procps socat squid \
  grim wlr-randr wtype wlrctl mesa-vulkan-drivers fonts-inter fonts-jetbrains-mono $tools

echo "== Firewall"
# Before the restart and before anything that can start a proxy. It knows the proxies of the agents by their accounts.
id marrow-proxy >/dev/null 2>&1 || useradd --system --user-group --no-create-home --home-dir / --shell /usr/sbin/nologin marrow-proxy
id marrow-relay >/dev/null 2>&1 || useradd --system --gid marrow-proxy --no-create-home --home-dir / --shell /usr/sbin/nologin marrow-relay
nft --check --file files/nftables.conf   # stops here if it has a mistake, with the old rules still on
install -m 644 files/nftables.conf /etc/nftables.conf
systemctl enable -q nftables; systemctl reload-or-restart nftables
if [[ $(uname -r) == *cloud* ]]; then
  # Debian's cloud kernel has no graphics, virtual input device or Btrfs.
  echo "linux-base linux-base/removing-running-kernel boolean false" | debconf-set-selections
  apt-get purge -qq -y 'linux-image*cloud*' >/dev/null
  touch /run/marrow-restart; exit 0
fi

echo "== Accounts"
# The person's home is on Btrfs, so that later work can take snapshots of it.
if ! mountpoint -q /home; then
  [ -e /var/lib/marrow/home.img ] || { fallocate -l 8G "$tmp/home.img"; mkfs.btrfs -q "$tmp/home.img"; mv "$tmp/home.img" /var/lib/marrow/; }
  chmod 600 /var/lib/marrow/home.img
  grep -q ' /home ' /etc/fstab || echo "/var/lib/marrow/home.img /home btrfs loop,nosuid,nodev 0 0" >> /etc/fstab
  systemctl daemon-reload; mount /home
fi
id person >/dev/null 2>&1 || useradd --no-create-home --shell /bin/bash person
if ! [ -e /home/person ]; then   # It gets its name last, so an interrupted run never leaves half a home there.
  [ ! -e /home/.new ] || btrfs -q subvolume delete /home/.new
  btrfs -q subvolume create /home/.new; cp -a /etc/skel/. /home/.new; chown -R person: /home/.new; chmod 700 /home/.new
  mv -T /home/.new /home/person
fi
# Agent accounts (ADR 0005). marrow-agent adds them.
getent group agents >/dev/null || groupadd --system agents
install -d /workspace /etc/marrow/agent-keys /etc/marrow/apps; install -d -m 750 -g person /etc/marrow/folders; install -d -m 700 /var/lib/agents
if ! [ -e /var/lib/marrow/agents ]; then   # The first time, agents are allowed. Later, Stop stays in force.
  mkdir -m 700 "$tmp/agents"; touch "$tmp/agents/allowed"; mv "$tmp/agents" /var/lib/marrow/
fi
chown root:person /var/lib/marrow/agents; chmod 710 /var/lib/marrow/agents   # the control service and the windows of agents look whether the file is there
units=/etc/systemd/system
install -D -m 755 files/agents/bridge /usr/local/libexec/marrow-agent-bridge
install -m 644 files/agents/agents.slice $units/
install -D -m 644 files/agents/agent-slice.conf $units/agents-.slice.d/limits.conf
install -D -m 644 files/agents/sandbox.conf $units/marrow-agent-.service.d/sandbox.conf
install -D -m 644 files/agents/run.conf $units/marrow-agent-run-.service.d/run.conf
install -D -m 644 files/agents/tab.conf $units/marrow-agent-tab-.service.d/tab.conf
install -D -m 644 files/agents/bridge-service.conf $units/marrow-agent-bridge-.service.d/bridge.conf
install -D -m 644 files/agents/bridge-socket.conf $units/marrow-agent-bridge-.socket.d/bridge.conf
install -m 644 files/agents/pam /etc/pam.d/marrow-agent
install -m 644 files/agents/polkit.rules /etc/polkit-1/rules.d/00-marrow-agents.rules
# The proxies of the agents
install -d -m 750 -g marrow-proxy /etc/marrow/addresses
install -D -m 644 -t /usr/local/share/marrow/addresses files/network/addresses/*
install -m 644 files/network/squid.conf /etc/marrow/
install -m 644 files/network/marrow-{relay@.socket,relay@.service,proxy@.service} $units/
visudo -cqf files/agents/sudoers; install -m 440 files/agents/sudoers /etc/sudoers.d/marrow-agents
install -m 644 files/agents/dbus.conf /etc/dbus-1/system.d/marrow-agents.conf
systemctl daemon-reload; systemctl reload dbus
systemctl stop 'marrow-relay@*.service' 'marrow-proxy@*.service'   # the next connection starts them with the new settings
install -m 644 files/sshd.conf /etc/ssh/sshd_config.d/00-marrow.conf
sshd -t; systemctl reload ssh

if [ -d built ]; then
  echo "== Marrow's programs"
  install -m 755 built/labwc /usr/local/bin/
  install -m 644 built/libwgpu_native.so /usr/local/lib/; ldconfig
  install -D -m 755 -t /opt/marrow/bin built/bin/*
else
echo "== Blood $BLOOD_VERSION and wgpu-native"
blood=/opt/blood-$BLOOD_VERSION-$BLOOD_SHA256   # another checksum means another folder
if ! [ -e "$blood" ]; then
  ./fetch.sh "$BLOOD_URL" "$BLOOD_SHA256" "$tmp/blood.tar.gz"
  mkdir "$tmp/blood"; tar -xzf "$tmp/blood.tar.gz" -C "$tmp/blood" --no-same-owner; chmod 755 "$tmp/blood"; mv "$tmp/blood" "$blood"
fi
rm -f /usr/local/lib/marrow-control.sum   # from here on Blood and the control service may not match, until both are done
ln -sfn "$blood/blood" /usr/local/bin/blood
if [ "$(cat /usr/local/lib/wgpu.sha256 2>/dev/null)" != "$WGPU_SHA256" ]; then
  ./fetch.sh "$WGPU_URL" "$WGPU_SHA256" "$tmp/wgpu.zip"
  unzip -q "$tmp/wgpu.zip" -d "$tmp/wgpu"
  install -m 644 "$tmp/wgpu/lib/libwgpu_native.so" /usr/local/lib/
  install -D -m 644 -t /usr/local/include/webgpu "$tmp"/wgpu/include/webgpu/*.h
  ldconfig; echo "$WGPU_SHA256" > /usr/local/lib/wgpu.sha256
fi
runuser -u dev -- bash -euo pipefail -c '
  mkdir -p ~/blood; cd ~/blood; [ -d .git ] || git init -q
  git cat-file -e "$2^{commit}" 2>/dev/null || git fetch -q --depth 1 "$1" "$2"
  git -c advice.detachedHead=false checkout -q --force "$2"
  [ "$(git rev-parse HEAD)" = "$2" ]
  git apply' - "$BLOOD_SOURCE_URL" "$BLOOD_SOURCE_COMMIT" < blood.patch   # correct colours, see docs/research/graphics.md
fi

echo "== Control service"
control=built/marrow-control
if [ ! -d built ]; then
  # In the same places as in the repository, because the control service finds the library for folders through workspace.blood.
  control=$tmp/marrow/marrow-control
  chmod 711 "$tmp"; install -d "$tmp/marrow/vm"; cp -r ../workspace.blood ../pkg "$tmp/marrow/"; cp -r control "$tmp/marrow/vm/"; chown -R dev "$tmp/marrow"
  runuser -u dev -- env -C "$tmp/marrow/vm/control" BLOOD_CC=clang-19 blood build control.main -o "$control"
fi
install -m 755 "$control" /usr/local/libexec/
# From nothing each time, so that a machine that has had older versions works the same as a new one. systemd makes the other
# folders, but not the two that reader-service.conf hides, and without them no reader starts.
rm -rf /usr/local/lib/marrow-reader; install -d /usr/local/lib/marrow-reader/{tmp,var/tmp}
install -m 755 files/control/bridge /usr/local/bin/marrow-bridge
install -m 755 files/control/marrow-{log,journal} /usr/local/libexec/
install -d -m 750 -g person /var/lib/marrow/log   # the activity log (docs/adr/0014)
install -m 644 files/control/marrow-control.{socket,service} files/control/marrow-journal.service files/control/marrow-door@.{socket,service} $units/
install -D -m 644 files/control/reader-socket.conf $units/marrow-reader-.socket.d/reader.conf
install -D -m 644 files/control/reader-service.conf $units/marrow-reader-.service.d/reader.conf
install -D -m 644 files/control/files-socket.conf $units/marrow-files-.socket.d/files.conf
install -D -m 644 files/control/files-service.conf $units/marrow-files-.service.d/files.conf
# From before each agent had its own. Then the control service took the connections itself.
if [ -e $units/marrow-reader.socket ]; then systemctl stop marrow-control.socket marrow-control.service; systemctl disable -q --now marrow-reader.socket; rm $units/marrow-reader.socket $units/marrow-reader@.service; fi
# Agents from before there were files workers get theirs here.
files=()
for reader in $units/marrow-reader-*.socket; do
  [ -e "$reader" ] || continue
  name=${reader##*/marrow-reader-}; files+=("marrow-files-$name")
  sed s/reader/files/ "$reader" > "$units/marrow-files-$name"
  echo "# Its settings are in marrow-files-.service.d." > "$units/marrow-files-${name%.socket}@.service"
done
# The sockets are not started again, because the agents that run now would lose the way to them.
systemctl daemon-reload; systemctl enable -q --now marrow-control.socket "${files[@]}"; systemctl enable -q marrow-control.service
systemctl restart marrow-control.service; systemctl try-restart "marrow-door@*.service"
# Not before, because it works with all of these.
install -m 755 files/agents/marrow-agent /usr/local/sbin/
# `make fuzz` compares this, so that it does not test an older version than the one in the checkout.
[ -d built ] || find pins.env control files/control ../workspace.blood ../pkg -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum > /usr/local/lib/marrow-control.sum

echo "== Desktop"
# Debian's labwc always opens an X11 socket that every account can reach. This is the same source without X11. And it gives each new window the keyboard before its
# rules can minimise the window, which labwc.patch turns round (docs/adr/0011). The patch also draws the shadow around round corners at the
# bottom of a window, because labwc rounds only the top ones itself, and behind the whole of each corner when the shadow is small.
labwc="$DEBIAN_SNAPSHOT $(sha256sum < labwc.patch)"
if [ ! -d built ] && [ "$(cat /usr/local/lib/labwc.snapshot 2>/dev/null)" != "$labwc" ]; then
  apt-get build-dep -qq -y --no-install-recommends labwc >/dev/null
  mkdir "$tmp/labwc"; chown _apt "$tmp/labwc"; chmod 711 "$tmp"
  (cd "$tmp/labwc"; apt-get source -qq labwc >/dev/null; cd labwc-*/; patch -s -p1
   eval "$(DEB_BUILD_MAINT_OPTIONS=hardening=+all dpkg-buildflags --export=sh)"
   meson setup build --prefix=/usr/local --buildtype=plain --wrap-mode=nofallback -Dxwayland=disabled >/dev/null; meson install -C build >/dev/null) < labwc.patch
  echo "$labwc" > /usr/local/lib/labwc.snapshot
fi
install -m 755 files/marrow-run files/on-desktop /usr/local/bin/
install -D -m 755 -t /usr/local/libexec files/marrow-desktop files/marrow-title-bars
install -D -m 644 -t /etc/marrow/labwc files/labwc/*
install -m 644 files/session/* /etc/systemd/user/
on-desktop systemctl --user daemon-reload 2>/dev/null || true   # the person may not be there yet
install -m 644 files/fonts.conf /etc/fonts/local.conf
install -D -m 644 -t /usr/local/share/marrow ../docs/design/mockups/wallpaper-*.jpg
files/window-theme /usr/local/share/themes
install -m 644 files/marrow-desktop.service /etc/systemd/system/
systemctl daemon-reload; systemctl mask -q --now getty@tty1.service
systemctl enable -q marrow-desktop.service
# A restart closes every open program, so only do it when something changed.
desktop=$(cat $(compgen -G 'built/bin/*' || true) files/labwc/* files/session/* files/window-theme files/fonts.conf files/marrow-desktop files/marrow-desktop.service /usr/local/bin/labwc /var/lib/marrow/packages | sha256sum)
if [ "$(cat /var/lib/marrow/desktop 2>/dev/null)" != "$desktop" ]; then
  systemctl restart marrow-desktop.service; echo "$desktop" > /var/lib/marrow/desktop
else systemctl start marrow-desktop.service; fi
for _ in $(seq 100); do on-desktop wlr-randr >/dev/null 2>&1 && break; sleep .1; done
on-desktop wlr-randr
