#!/usr/bin/env bash
# Takes pictures of the gallery, of a glass panel, of the menu bar and of the Dock under labwc on a headless screen, then
# lets the gallery check them (pixels.blood). `make pictures` runs it inside the virtual machine.
# usage: pictures.sh FOLDER_OF_THE_PROGRAMS MOCKUP   Leaves the pictures in the current folder.
set -euo pipefail
fail() { echo "FAILED: $*" >&2; exit 1; }
gallery=$1/gallery bar=$1/menu_bar wallpaper=$1/wallpaper mockup=$2 out=$PWD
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
wtype -s 3600000 &   # a keyboard that stays, as on a real machine. Without one no app has the focus.

start() { # PROGRAM ARGUMENTS
  local log; log=$(basename "$1")-$2.wl
  WAYLAND_DEBUG=1 "$@" 2> "$log" & pid=$!
  for _ in $(seq 100); do grep -q 'attach(' "$log" && sleep 0.5 && break; sleep 0.1; done
  kill -0 $pid 2>/dev/null && grep -q 'attach(' "$log" || fail "$* drew nothing"
}
click() { # X Y   Each run of wlrctl is a new pointer, which moves from where the last one was.
  wlrctl pointer move -9999 -9999; wlrctl pointer move "$1" "$2"; sleep 0.3; wlrctl pointer click left
}
stop() { kill "$@"; wait "$@" 2>/dev/null || true; }

# The Dock shows the built-in apps that are in its own folder. The gallery stands in for Files, and nothing starts the others.
# Nothing in the folder of the pictures may run, so they are in /tmp, which systemd empties afterwards.
programs=$(mktemp -d); cp "$1/dock" "$programs/"; cp "$gallery" "$programs/files"
touch "$programs"/{terminal,settings,activity}
sed -i "s|/opt/marrow/bin/dock|$programs/dock|; s|<default/>|&<keybind key=\"C-F9\"><action name=\"ToggleAlwaysOnTop\"/></keybind>|" config/rc.xml; kill -HUP $labwc

other=dark
for look in light dark; do
  if [ $look = dark ]; then ln -s /usr/local/share/themes/Marrow-dark "$XDG_DATA_HOME/themes/Marrow"; kill -HUP $labwc; sleep 0.3; fi
  start "$gallery" $look
  # Each run of wtype is a new keyboard, and keys that it sends before the gallery knows of it are lost.
  wtype -s 300 -k Tab -s 100 -k Tab -s 300   # shows the focus ring
  grim "gallery-$look.png"
  wtype -s 300 -M shift $(printf ' -k Tab%.0s' {1..12}) -m shift -s 100 -k space -s 100 -k Down -s 300   # opens the menu
  grim "menu-$look.png"; stop $pid
  start "$gallery" $look 180 62;      grim "hover-$look.png"; stop $pid
  start "$gallery" $look 180 62 down; grim "pressed-$look.png"; stop $pid
  start "$gallery" white; white=$pid
  start "$gallery" panel $look
  grim "panel-$look.png"; stop $pid $white

  # The menu bar: alone, with an app in front, with a menu open, after a pick with the keyboard, after a
  # key for the app, after a click on a title, and with the app maximised.
  start "$wallpaper" $look; wall=$pid
  start "$bar" $look; top=$pid
  grim "bar-alone-$look.png"
  start "$gallery" $look
  wtype -s 300 -k Tab -s 500
  grim "bar-$look.png"
  wtype -s 300 -M ctrl -k F2 -m ctrl -s 1500   # without a shader cache the first drawing is slow
  grim "bar-menu-$look.png"
  wtype -s 300 -k Right -s 100 -k Return -s 500                 # View, Dark
  grim "bar-pick-$look.png"
  wtype -s 300 -M ctrl -M shift -k D -m shift -m ctrl -s 500    # the shortcut of the same line
  grim "bar-back-$look.png"
  click 125 25; sleep 1.5
  grim "bar-click-$look.png"
  wtype -s 300 -k Escape -s 500
  wtype -s 300 -M logo -k a -m logo -s 500
  grim "bar-max-$look.png"
  # The window's close button lies in the bar's shadow, and a click there must reach it (vm/blood.patch).
  click 17 72
  for _ in $(seq 30); do kill -0 $pid 2>/dev/null || break; sleep 0.1; done
  ! kill -0 $pid 2>/dev/null || fail "the menu bar takes the clicks below its strip"

  # The Dock: alone, with two apps of which the front one is maximised, after a click on the other one, with the keyboard,
  # after a pick with it, after Escape and a key for the app, and the same with another window above the app.
  start "$programs/dock" $look; dock=$pid
  grim "dock-alone-$look.png"
  start "$programs/files" $other; files=$pid
  start "$gallery" $look; app=$pid
  wtype -s 300 -M logo -k a -m logo -s 800
  grim "dock-apps-$look.png"
  click 492 750; sleep 0.8
  grim "dock-click-$look.png"
  wtype -s 300 -M ctrl -k F3 -m ctrl -s 1500 -k Right -s 500
  grim "dock-keys-$look.png"
  wtype -s 300 -k Right -s 100 -k Right -s 100 -k Return -s 1000   # the gallery
  grim "dock-pick-$look.png"
  wtype -s 300 -M ctrl -k F3 -m ctrl -s 1500 -k Escape -s 800 -M ctrl -M shift -k D -m shift -m ctrl -s 500
  grim "dock-back-$look.png"
  # Files stays above the others. A click in the Dock's shadow goes to the gallery below it, which must get the keyboard
  # back after Escape although its window is not on top.
  click 492 750; sleep 0.8; wtype -s 300 -M ctrl -k F9 -m ctrl -s 300
  click 20 700; sleep 0.5
  wtype -s 300 -M ctrl -k F3 -m ctrl -s 1500 -k Escape -s 800 -M ctrl -M shift -k D -m shift -m ctrl -s 500
  grim "dock-under-$look.png"
  stop $dock $files $app $top $wall; other=light
done
"$gallery" check "$out" "$mockup"
echo "The colours are the mockup's, and no window covers the menu bar. The pictures are in $out"
