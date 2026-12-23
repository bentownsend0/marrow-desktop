#!/usr/bin/env bash
# Takes pictures of the gallery and of a glass panel under labwc on a headless screen, then lets the gallery
# compare their colours with the mockup's (pixels.blood). `make pictures` runs it inside the virtual machine.
# usage: pictures.sh GALLERY_BINARY MOCKUP   Leaves the pictures in the current folder.
set -euo pipefail
fail() { echo "FAILED: $*" >&2; exit 1; }
gallery=$1 mockup=$2 out=$PWD
export XDG_RUNTIME_DIR=$out/run XDG_DATA_HOME=$out/data; unset DISPLAY WAYLAND_DISPLAY
rm -rf "${XDG_RUNTIME_DIR:?}" "${XDG_DATA_HOME:?}" "$out"/*.png
mkdir -p "$XDG_DATA_HOME/themes"; mkdir -m 700 "$XDG_RUNTIME_DIR"
# labwc's own configuration without its autostart, so that the title bars are the real ones.
mkdir -p config; cp /etc/marrow/labwc/rc.xml config/
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman labwc -C config > labwc.log 2>&1 & labwc=$!
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.1; done
[ -S "$XDG_RUNTIME_DIR/wayland-0" ] || fail "labwc did not start"
export WAYLAND_DISPLAY=wayland-0
wlr-randr --output HEADLESS-1 --custom-mode 1280x800 --scale 1; sleep 0.3

start() { # ARGUMENTS OF THE GALLERY
  WAYLAND_DEBUG=1 "$gallery" "$@" 2> "$1.wl" & pid=$!
  for _ in $(seq 100); do grep -q 'attach(' "$1.wl" && sleep 0.5 && break; sleep 0.1; done
  kill -0 $pid 2>/dev/null && grep -q 'attach(' "$1.wl" || fail "gallery $* drew nothing"
}
stop() { kill "$@"; wait "$@" 2>/dev/null || true; }

for look in light dark; do
  if [ $look = dark ]; then ln -s /usr/local/share/themes/Marrow-dark "$XDG_DATA_HOME/themes/Marrow"; kill -HUP $labwc; sleep 0.3; fi
  start $look
  # Each run of wtype is a new keyboard, and keys that it sends before the gallery knows of it are lost.
  wtype -s 300 -k Tab -s 100 -k Tab -s 300   # shows the focus ring
  grim "gallery-$look.png"
  wtype -s 300 -M shift -k Tab -k Tab -k Tab -k Tab -k Tab -m shift -s 100 -k space -s 100 -k Down -s 300   # opens the menu
  grim "menu-$look.png"; stop $pid
  start $look 180 62;      grim "hover-$look.png"; stop $pid
  start $look 180 62 down; grim "pressed-$look.png"; stop $pid
  start white; white=$pid
  start panel $look
  grim "panel-$look.png"; stop $pid $white
done
"$gallery" check "$out" "$mockup"
echo "The colours are the mockup's. The pictures are in $out"
