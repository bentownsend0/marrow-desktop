#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# Three agents each take all that they can get, and a fourth must still work in every way that it can start.
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
until_true() { for _ in $(seq 200); do ! "$@" >/dev/null 2>&1 || return 0; sleep .1; done; fail "this did not happen in 20 seconds: $*"; }
greedy=(limita$$ limitb$$ limitc$$) other=limitd$$ made=() first=limita$$
# As in check-agents.sh: this test stops all agents, so it needs a machine that is set aside for tests, and one test at a time.
tests=/etc/marrow/only-for-tests
{ exec 5< $tests; } 2>/dev/null || fail "this test stops every agent. In a machine that you use only for tests, run 'sudo touch $tests' first"
flock -n 5 || fail "another test runs in this machine"
[ -z "$(getent passwd | grep ^agent-)" ] || fail "this machine has agents. Run this test in a machine that has none"
sudo test -e /var/lib/marrow/agents/allowed || fail "agents are stopped. Run 'sudo marrow-agent allow' in the machine first"
tmp=$(mktemp -d); chmod 755 "$tmp"
clean() {
  trap - ERR; set +e
  jobs -p | xargs -r kill 2>/dev/null
  sudo marrow-agent stop; sudo marrow-agent allow
  for name in "${made[@]}"; do sudo marrow-agent remove $name; done
  sudo rm -rf "${tmp:?}"
}
trap clean EXIT

cat > "$tmp/take.c" <<'C'
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

// Takes all that it can get of one thing, and more as soon as there is more. It never ends by itself.
int main(int n, char **args) {
  const char *what = n > 1 ? args[1] : "";
  int most = n > 2 ? atoi(args[2]) : 1000000, made = 0;
  for (;;) {
    pid_t one = made < most ? fork() : -1;
    if (one > 0) made++;
    if (one < 0) usleep(100000);
    while (waitpid(-1, 0, WNOHANG) > 0) made--;
    if (one) continue;
    if (!strcmp(what, "memory")) {
      char *all = malloc(32 << 20);
      if (all) memset(all, 1, 32 << 20);
    } else if (!strcmp(what, "time")) for (;;) __asm__ volatile("");
    else if (!strcmp(what, "connections")) for (int i = getpid();; ) {
      struct sockaddr_un a = {.sun_family = AF_UNIX, .sun_path = "/run/marrow/door.sock"};
      int s = socket(AF_UNIX, SOCK_STREAM | (i % 2 ? SOCK_NONBLOCK : 0), 0);
      if (connect(s, (void *)&a, sizeof a)) usleep(1000);
      close(s);
    }
    for (;;) pause();
  }
}
C
# -O0, or the compiler leaves out memory that nothing reads.
clang-19 -O0 -static -o "$tmp/take" "$tmp/take.c"
ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
for name in "${greedy[@]}" $other; do sudo marrow-agent add $name 64M "$(cat "$tmp/key.pub")"; made+=($name); done
start() { printf '#!/bin/sh\n%s\n' "$2" | sudo install -m 755 /dev/stdin "/var/lib/agents/$1/home/start"; sudo -u person sudo -n marrow-agent start "$1"; }
end() { sudo -u person sudo -n marrow-agent end "$1"; }
# usage: take WHAT [AGENT...]
take() { for name in "${@:2}"; do sudo install -m 755 "$tmp/take" "/var/lib/agents/$name/home/take"; start $name "exec ./take $1"; done; }
over_ssh() { timeout -k 5 20 ssh -F none -i "$tmp/key" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o BatchMode=yes -o "User=agent-$1" 127.0.0.1; }
group() { echo "/sys/fs/cgroup/agents.slice/agents-$1.slice"; }
use() { cat "$(group "$1")/$2"; }

meta='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}'
whoami() { echo '{"jsonrpc":"2.0","id":"'$1'","method":"tools/call","params":{'$meta',"name":"whoami","arguments":{}}}'; }
# The whole answer to `whoami ID`, and nothing else.
answer() { cmp -s - <(echo '{"jsonrpc":"2.0","id":"'$1'","result":{"resultType":"complete","content":[{"type":"text","text":"'$other'"}],"isError":false,"_meta":{"io.modelcontextprotocol/serverInfo":{"name":"marrow","version":"0.1.0"}}}}'); }
answered() { sudo cat "/var/lib/agents/$other/home/answer" | answer $1; }
# The other agent starts, signs in, and gets its own name each way. Its answer is there once the bridge has ended well.
# That takes a new bridge and a new message reader. usage: works WHEN
works() {
  local at=$EPOCHREALTIME; sudo rm -f "/var/lib/agents/$other/home/answer"
  start $other "echo '$(whoami $at)' | marrow-bridge > all && mv all answer" || fail "$1: another agent does not start"
  until_true answered $at
  whoami $at-ssh | over_ssh $other | answer $at-ssh || fail "$1: another agent does not get its name over SSH"
  at=$(((${EPOCHREALTIME/./} - ${at/./}) / 1000)); [ $at -lt 10000 ] || fail "$1: another agent needs $at ms to start twice"
  ok "$1: another agent starts, signs in and gets its own name, in $at ms"
}
works "alone"
# The limits that the kernel really applies. Memory is in whole pages.
total=$(($(sed -n 's/^MemTotal: *\([0-9]*\) kB/\1/p' /proc/meminfo) * 1024)); is() { [ "$2" = "$3" ] || fail "$1 is $2 and not $3"; }
start $first 'exec sleep 60'; all=/sys/fs/cgroup/agents.slice
is "the limit on all processes" "$(cat $all/pids.max)" 4000; is "the part of all memory" $((($(cat $all/memory.max) * 1000 / total + 5) / 10)) 50
is "one agent's limit on processes" "$(use $first pids.max)" 500; is "one agent's part of the memory" $((($(use $first memory.max) * 1000 / total + 5) / 10)) 15
is "one agent's share of the time" "$(use $first cpu.weight)" 100; end $first; ok "one agent may use 500 processes and 15% of the memory, and all together 4000 and 50%"

# SSH signs in only with room for 8 more processes, for the agent and for all agents together. It looks before and after the
# connection counts as one itself. A look that fails before that keeps it out of the group, so systemd starts no scope for it.
start $other 'exec sleep 600'; small() { [ "$(cat $all/pids.current)" = 1 ]; }
for of in $all "$(group $other)"; do
  most=$(< "$of/pids.max")
  for room in 7 8 9; do
    until_true small; echo $((1 + room)) | sudo tee "$of/pids.max" >/dev/null; at=$EPOCHREALTIME got=yes; whoami $room | over_ssh $other | answer $room || got=no
    sudo journalctl --sync; [ -z "$(sudo journalctl -q -o cat _PID=1 --since "@$at" --grep "^Started marrow-agent-ssh-$other\.")" ] && got+=" and stayed out" || got+=" and joined"
    case $room in 7) want="no and stayed out" ;; 8) want="no and joined" ;; 9) want="yes and joined" ;; esac
    [ "$got" = "$want" ] || fail "a connection with room for $room more in $of: $got, and not $want"
  done
  echo "$most" | sudo tee "$of/pids.max" >/dev/null
done; end $other; ok "refused: a connection over SSH without room for it, in the agent's group or in that of all agents"

# Everything of an agent in one group: a program, a connection over SSH, a bridge, a message reader and its proxy.
mkfifo "$tmp/input"; exec 6<> "$tmp/input"; over_ssh $first < "$tmp/input" >/dev/null & open=$!
sudo install -m 755 "$tmp/take" "/var/lib/agents/$first/home/take"
start $first 'curl -s -m 5 -o /dev/null https://debian.org; until [ -e go ]; do sleep .1; done; exec ./take processes'
units() { for pid in $(sudo find "$(group $first)" -name cgroup.procs -exec cat {} +); do sed "s|.*/||; s/[-@]$first.*//" "/proc/$pid/cgroup"; done | sort -u | paste -sd' '; }
every() { [ "$(units)" = "marrow-agent-bridge marrow-agent-run marrow-agent-ssh marrow-proxy marrow-reader marrow-relay" ]; }; until_true every
for pid in $(pgrep -u "agent-$first,marrow-proxy,marrow-relay") $(pgrep -f '^/usr/local/libexec/marrow-control reader'); do
  grep -q "^0::/agents.slice/agents-$first.slice/" "/proc/$pid/cgroup" 2>/dev/null || [ ! -e "/proc/$pid" ] || fail "this does not count towards the agent's limits: $(ps -o args= -p "$pid")"
done
sudo touch "/var/lib/agents/$first/home/go"
full() { for name in "$@"; do [ "$(use $name pids.current)" = "$(use $name pids.max)" ] || return 1; done; }; until_true full $first
taken=$(pgrep -c -u "agent-$first" -x take); every && [ "$taken" -gt 400 ] && [ "$taken" -lt $(($(use $first pids.max) - 8)) ] || fail "$taken programs next to: $(units)"
ok "an agent's programs, SSH connections, bridges, message readers and proxy count towards one limit"
code=0 at=$EPOCHSECONDS; said=$(whoami 1 | over_ssh $first) || code=$?
[ $code = 255 ] && [ -z "$said" ] || fail "an agent with all its processes was not refused another connection: $code $said"   # 124 is no answer at all
denied() { sudo journalctl -t sshd-session --since "@$at" | grep -q "Access denied for user agent-$first by PAM account configuration"; }; until_true denied
[ "$(use $first pids.peak)" = "$(use $first pids.max)" ] || fail "an agent had $(use $first pids.peak) processes"; ok "refused: another connection of an agent that has used up its limit"
works "beside an agent with all its processes"
end $first; kill $open; wait $open || true

take processes "${greedy[@]}"; until_true full "${greedy[@]}"; works "beside three agents with all their processes"
for name in "${greedy[@]}"; do end $name; done
# The kernel ends a program each time that an agent wants more. The others of that agent go on, and take it again.
take memory "${greedy[@]}"
no_memory() { for name in "${greedy[@]}"; do [ "$(sed -n 's/^oom_kill //p' "$(group $name)/memory.events")" -ge 5 ] || return 1; done; }; until_true no_memory
works "beside three agents with all their memory"
for name in "${greedy[@]}"; do
  [ $(($(use $name memory.peak) * 100 / $(use $name memory.max))) -ge 95 ] || fail "$name took only $(use $name memory.peak) bytes"
  systemctl is-active -q "marrow-agent-run-$name.service" || fail "an agent that uses up its memory ends as a whole"
  end $name
done; ok "an agent that uses up its memory loses one program and not all"
# Here the kernel can only end the agent's main program. systemd calls that "signal", because it lets an agent go on without a program.
kills() { sed -n 's/^oom_kill //p' "$(group $first)/memory.events"; }; before=$(kills)
start $first 'exec tail /dev/zero'; ended() { [ "$(systemctl show -P ActiveState "marrow-agent-run-$first.service")" = failed ]; }; until_true ended
[ "$(kills)" -gt "$before" ] && [ "$(systemctl show -P Result -P ExecMainStatus "marrow-agent-run-$first.service" | paste -sd' ')" = "signal 9" ] || fail "the agent ended, and not because of its memory"
start $first 'exec sleep 60'; end $first; ok "an agent whose main program uses up its memory ends, and can start again"

# Processor time: equal parts, although three of the four have many more programs.
take time "${greedy[@]}"; until_true full "${greedy[@]}"; works "beside three agents that use the processor all the time"
take "time 12" $other; spent() { sed -n 's/^usage_usec //p' "$(group $1)/cpu.stat"; }
sleep 1; before=(); for name in "${greedy[@]}" $other; do before+=("$(spent $name)"); done
sleep 3; all=0; for name in "${greedy[@]}" $other; do part=$(($(spent $name) - before[0])); before=("${before[@]:1}"); all=$((all + part)); done
[ $((part * 100 / all)) -ge 15 ] || fail "the agent with 12 programs got $((part * 100 / all))% of the time, and not about a quarter"
ok "an agent with 12 programs gets $((part * 100 / all))% of the time beside three with 500 each"
for name in "${greedy[@]}" $other; do end $name; done
take connections "${greedy[@]}"; until_true full "${greedy[@]}"; for i in 1 2 3; do works "beside three agents that connect without a pause ($i)"; done
for name in "${greedy[@]}"; do end $name; done

# Stop and removal, while each takes something else.
take processes ${greedy[0]}; take memory ${greedy[1]}; take connections ${greedy[2]}; until_true full ${greedy[0]} ${greedy[2]}
at=$EPOCHREALTIME; sudo -u person sudo -n marrow-agent stop; at=$(((${EPOCHREALTIME/./} - ${at/./}) / 1000))
! pgrep -a -G agents && ! pgrep -af '^/usr/local/libexec/marrow-control reader' || fail "Stop left this"; [ $at -lt 5000 ] || fail "Stop took $at ms"; ok "Stop ends them all in $at ms"
sudo marrow-agent allow; take memory $first
for name in "${made[@]}"; do sudo marrow-agent remove $name; done; made=()
left=$(systemctl list-units --all --plain --no-legend "*limit?$$*"; find /sys/fs/cgroup /etc/systemd /run -name "*limit?$$*" 2>/dev/null || true)
[ -z "$left" ] || fail "removing the agents left this: $left"; ok "nothing of a removed agent's limits stays"
