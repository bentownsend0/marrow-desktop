#!/usr/bin/env bash
# Times Blood frames under labwc on a headless screen, with the CPU use of every program involved,
# then checks the chosen layout: a floating bar and Dock, and an agent lane that slides over a window.
# Run inside the test VM. Stops at the first case that fails. Run it several times before comparing two cases.
# usage: measure.sh PROBE_BINARY OUT_DIR [layout]   With "layout" it skips the timing, which takes most of a minute.
set -euo pipefail
fail() { echo "FAILED: $*" >&2; exit 1; }
probe=$(realpath "$1"); mkdir -p "$2"; out=$(realpath "$2")
export XDG_RUNTIME_DIR=$out/run XDG_CONFIG_HOME=$out/config; unset DISPLAY WAYLAND_DISPLAY
rm -rf "${XDG_RUNTIME_DIR:?}"; mkdir -p "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME/labwc"; chmod 700 "$XDG_RUNTIME_DIR"
cat > "$XDG_CONFIG_HOME/labwc/rc.xml" <<'C'
<labwc_config><windowRules>
  <windowRule title="Probe"><action name="Maximize"/></windowRule>
</windowRules></labwc_config>
C
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman labwc > "$out/labwc.log" 2>&1 & labwc=$!
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.1; done
[ -S "$XDG_RUNTIME_DIR/wayland-0" ] || fail "labwc did not start"
export WAYLAND_DISPLAY=wayland-0

screen() { # SCALE
  local size=$((1280*$1))x$((800*$1)) now
  wlr-randr --output HEADLESS-1 --custom-mode "$size" --scale "$1"; sleep 0.3
  now=$(wlr-randr)
  grep -q "$size px.*current" <<< "$now" && grep -q "Scale: $1\.0" <<< "$now" || fail "screen is not $size at ${1}x"
}
start() { # MODE LOG. Sets pid
  WAYLAND_DEBUG=1 "$probe" "$1" 2> "$2" & pid=$!
  for _ in $(seq 50); do grep -q 'wl_surface.*\.commit(' "$2" && sleep 0.5 && break; sleep 0.1; done
  kill -0 $pid 2>/dev/null && grep -q 'wl_buffer\|attach(' "$2" || fail "$1 drew nothing"
}
stop() { kill "$@"; wait "$@" 2>/dev/null || true; }
ticks() { sed 's/.*) //' "/proc/$1/stat" | awk '{ print $12 + $13 }'; }   # CPU used so far, in 1/100 s

start bar "$out/bar.wl"; bar=$pid; start dock "$out/dock.wl"; dock=$pid
[ "${3:-}" = layout ] || for scale in 1 2; do screen $scale; for mode in window overlay over slide; do
  name=$mode$scale; panel=
  case $mode in
    over|slide) start window "$out/$name-window.wl"; app=$pid; start $mode "$out/$name-panel.wl"; panel=$pid ;;
    *) start $mode "$out/$name-window.wl"; app=$pid ;;
  esac
  case $mode in slide) moving=panel ;; *) moving=window ;; esac
  wtype -s 100 -k space -s 100; sleep 0.5
  pids=("$app" "$labwc" "$bar" "$dock" $panel); before=(); used=(); t0=$(date +%s%N)
  for p in "${pids[@]}"; do before+=("$(ticks "$p")"); done
  from=$(wc -l < "$out/$name-$moving.wl"); sleep 4; to=$(wc -l < "$out/$name-$moving.wl")
  for i in "${!pids[@]}"; do used+=($(($(ticks "${pids[$i]}") - before[i]))); done
  ms=$((($(date +%s%N) - t0) / 1000000)); grim "$out/$name.png"; stop $app $panel
  sed -n "$((from+1)),${to}p" "$out/$name-$moving.wl" | python3 -c '
import re, sys
name, moving, ms, *used = sys.argv[1:]
times = []
for line in sys.stdin.buffer.read().decode(errors="replace").splitlines():
    m = re.match(r"\[\s*(?:(\d+):(\d+):)?(\d+\.\d+)\]", line)
    if m and "wl_surface" in line and ".commit(" in line:
        h, mi, s = m.groups()
        times.append((int(h) * 3600 + int(mi) * 60 + float(s)) * 1000 if h else float(s))
gaps = sorted(b - a for a, b in zip(times, times[1:]))
if len(gaps) < 60: sys.exit(f"FAILED: {name} drew only {len(gaps)} frames")
cpu = [int(u) * 1000 / int(ms) for u in used]
print(f"{name:9} {moving} frames {len(gaps):3}  median {gaps[len(gaps)//2]:4.1f} ms  p95 {gaps[int(len(gaps)*.95)]:4.1f} ms  "
      f"CPU: window {cpu[0]:3.0f}%  labwc {cpu[1]:3.0f}%  panels {sum(cpu[2:]):3.0f}%  all {sum(cpu):3.0f}%")
' "$name" "$moving" "$ms" "${used[@]}" | tee "$out/$name.txt"
done; done

# The bar and Dock keep their space. The lane covers the window at the right place, moves, and changes nothing else.
pics=$(mktemp -d "$out/pictures.XXXXXX")
screen 1; start window "$out/layout.wl"; app=$pid
grim "$out/layout-lane-closed.png"; grim -t ppm "$pics/closed.ppm"
start slide "$out/layout-lane.wl"; lane=$pid
grim "$out/layout-lane-open.png"; grim -t ppm "$pics/open.ppm"
wtype -s 100 -k space -s 100; for i in $(seq 12); do grim -t ppm "$pics/moving$i.ppm"; done
stop $lane $app $bar $dock
python3 - "$pics" <<'P'
import sys
W, H, WHITE = 1280, 800, b"\xff\xff\xff"
def screen(name):
    raw = open(f"{sys.argv[1]}/{name}.ppm", "rb").read()
    assert raw.split(b"\n", 2)[1] == b"%d %d" % (W, H), "the screen has another size"
    return raw[-W * H * 3:]
def lane(pixels):  # The rectangle that holds every run of pure white that is long or ends at the screen's edge. The pointer has short ones.
    left, top, right, bottom = W, H, 0, 0
    for y in range(H):
        row = pixels[y * W * 3:(y + 1) * W * 3]; x = 0
        while x < W:
            start = x
            while x < W and row[x * 3:x * 3 + 3] == WHITE: x += 1
            if x - start > 20 or start < x == W: left, top, right, bottom = min(left, start), min(top, y), max(right, x), y + 1
            x += 1
    return bottom and (left, top, right, bottom)
def outside(pixels, box):  # The screen without that rectangle, or all of it if there is none.
    left, top, right, bottom = box or (0, 0, 0, 0)
    return [pixels[y * W * 3:(y + 1) * W * 3] if not top <= y < bottom else
            pixels[y * W * 3:(y * W + left) * 3] + pixels[(y * W + right) * 3:(y + 1) * W * 3] for y in range(H)]
R, TALL = 24, H - 58  # the size of a rounded corner, and the lane's height
def corners(x, y):  # Each point of the lane's four corners that is on the screen, if the lane is at x, y.
    for dy in [*range(R), *range(TALL - R, TALL)]:
        for dx in [*range(R), *range(300 - R, 300)]:
            if x + dx < W: yield (dx, min(dy, TALL - 1 - dy)), dy >= R, ((y + dy) * W + x + dx) * 3, ((want[1] + dy) * W + want[0] + dx) * 3
def odd(now, at):  # Says what in this rectangle is not the lane as it was when open. A corner's clear points show what is behind it.
    for y in range(at[1], at[3]):
        cut = R if y < at[1] + R or y >= at[3] - R else 0; end = min(at[2], at[0] + 300 - cut)
        if now[(y * W + at[0] + cut) * 3:(y * W + end) * 3] != opened[(y * W + want[0] + cut) * 3:(y * W + want[0] + end - at[0]) * 3]: return f"row {y}"
    for spot, low, p, home in corners(*at[:2]):
        point, behind = now[p:p + 3], closed[p:p + 3]
        # What labwc shows for a partly covered point today, which is too bright (problem 3 in graphics.md). Ticket 004 puts it right.
        share = cover[spot] / 255; share = ((share + .055) / 1.055) ** 2.4 if share > .04 else share / 12.92
        part = all(abs(a - min(255, cover[spot] + b * (1 - share))) < 4 for a, b in zip(point, behind))
        fine = {0: point == behind, 255: point == opened[home:home + 3]}.get(cover[spot], part)
        if not fine: return f"{'a lower' if low else 'an upper'} corner at {spot}"
closed, opened = screen("closed"), screen("open")
if lane(closed): sys.exit("FAILED: something looks like the lane before it opens")
box, want = lane(opened), (W - 312, 48, W - 12, H - 10)
if box != want: sys.exit(f"FAILED: the lane is at {box} and not at {want}")
if outside(opened, box) != outside(closed, box): sys.exit("FAILED: the lane changed something outside itself")
if any(any(closed[(y * W + want[0]) * 3:(y + 1) * W * 3]) for y in range(want[3] - R, want[3])): sys.exit("FAILED: the screen behind the lane's lower corners is not black")
cover = {}  # How much of each corner point the white lane covers, from 0 to 255. The lower corners tell, because black is behind them.
for spot, low, p, _ in corners(*want[:2]):
    if low: cover[spot] = opened[p]
# Over black, a point in this range looks like neither the screen behind it nor the lane. There are 56 in two smooth corners.
if {0, 255} - set(cover.values()) or sum(15 < c < 240 for c in cover.values()) < 40: sys.exit("FAILED: the lane has no smooth rounded corners")
if odd(opened, box): sys.exit(f"FAILED: the open lane looks wrong in {odd(opened, box)}")
places = set()
for i in range(1, 13):
    now = screen(f"moving{i}"); at = lane(now)
    if at:
        places.add(at[0]); whole = (at[0], want[1], min(at[0] + 300, W), want[3])
        if at != whole: sys.exit(f"FAILED: the moving lane is at {at} and not at {whole}")
        if odd(now, at): sys.exit(f"FAILED: the moving lane at {at} looks different in {odd(now, at)}")
    if outside(now, at) != outside(closed, at): sys.exit("FAILED: the moving lane left something behind or changed something beside it")
if len(places) < 4 or min(places) < want[0]: sys.exit(f"FAILED: the lane was seen only at {sorted(places)}")
print(f"The lane opens at the right place and changes nothing outside itself. It was caught at {len(places)} places while it moved.")
P
rm -rf "${pics:?}"
echo "All cases passed. Results are in $out"
