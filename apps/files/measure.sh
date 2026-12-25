#!/usr/bin/env bash
# Times Files with 10,000 files under labwc, on a headless screen of 1280x800: how long until the rows are there, and each
# frame while a mouse wheel turns. Ticket 007 says how fast it must be. Run inside the test VM; it takes about 15 seconds.
# usage: measure.sh FILES_BINARY MANY_FILES_SCRIPT OUT_DIR
set -euo pipefail
fail() { echo "FAILED: $*" >&2; exit 1; }
files=$(realpath "$1"); many=$(realpath "$2"); mkdir -p "$3"; out=$(realpath "$3")
export HOME=$out/home XDG_RUNTIME_DIR=$out/run XDG_CONFIG_HOME=$out/config; unset DISPLAY WAYLAND_DISPLAY
rm -rf "${HOME:?}" "${XDG_RUNTIME_DIR:?}"; mkdir -p "$HOME" "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME/labwc"; chmod 700 "$XDG_RUNTIME_DIR"
bash "$many" "$HOME/many"
cat > "$XDG_CONFIG_HOME/labwc/rc.xml" <<'C'
<labwc_config><windowRules>
  <windowRule identifier="marrow.files"><action name="Maximize"/></windowRule>
</windowRules></labwc_config>
C
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman labwc > "$out/labwc.log" 2>&1 &
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.1; done
[ -S "$XDG_RUNTIME_DIR/wayland-0" ] || fail "labwc did not start"
export WAYLAND_DISPLAY=wayland-0
wlr-randr --output HEADLESS-1 --custom-mode 1280x800 --scale 1; sleep 0.3

first=()
for n in 1 2 3; do
  start=$(date +%s%N)
  WAYLAND_DEBUG=1 "$files" "$HOME/many" 2> "$out/files.wl" & app=$!
  # The folder is read before the first picture is drawn.
  until grep -q 'attach(wl_buffer' "$out/files.wl"; do
    kill -0 $app 2>/dev/null && [ $(($(date +%s%N) - start)) -lt 10000000000 ] || fail "Files drew nothing"
    sleep 0.01
  done
  first+=($((($(date +%s%N) - start) / 1000000)))
  [ $n = 3 ] || { kill $app; wait $app 2>/dev/null || true; }
done
# Blood learns where the pointer is from a move inside the window, not from the one that brings it in.
wlrctl pointer move -3000 -3000; wlrctl pointer move 700 400; sleep 0.2; wlrctl pointer move 2 2
sleep 0.5; grim "$out/first.png"
from=$(wc -l < "$out/files.wl"); end=$((SECONDS + 5))
while [ $SECONDS -lt $end ]; do wlrctl pointer scroll 11 0; sleep 0.006; done
to=$(wc -l < "$out/files.wl"); sleep 0.3; grim "$out/last.png"
kill -0 $app 2>/dev/null || fail "Files stopped"
! cmp -s "$out/first.png" "$out/last.png" || fail "the wheel moved nothing"
sed -n "$((from+1)),${to}p" "$out/files.wl" | python3 -I -c '
import re, sys
first = sorted(map(int, sys.argv[1:]))
times = []
for line in sys.stdin.buffer.read().decode(errors="replace").splitlines():
    m = re.match(r"\[\s*(?:(\d+):(\d+):)?(\d+\.\d+)\]", line)
    if m and "wl_surface" in line and ".commit(" in line:
        h, mi, s = m.groups()
        times.append((int(h) * 3600 + int(mi) * 60 + float(s)) * 1000 if h else float(s))
gaps = sorted(b - a for a, b in zip(times, times[1:]))
if len(gaps) < 60: sys.exit(f"FAILED: only {len(gaps)} frames")
median, late = gaps[len(gaps) // 2], gaps[int(len(gaps) * .95)]
print(f"first rows after {first} ms   {len(gaps)} frames   median {median:.1f} ms   p95 {late:.1f} ms")
if first[1] > 500 or median > 20 or late > 33: sys.exit("FAILED: too slow")' "${first[@]}"
