#!/bin/bash
# Runs inside the virtual machine as the development account. check.sh sends it.
# It makes three agents and tries to get out of the sandbox from each way in: installed, over SSH and in a tab.
# Every attempt also runs as the administrator outside, where it must work, and must fail inside for the expected reason.
# So a command that never ran, timed out or broke is not mistaken for a refusal.
set -Eeuo pipefail
trap 'echo "FAILED: line $LINENO: $BASH_COMMAND" >&2' ERR
fail() { echo "FAILED: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }
until_true() { for _ in $(seq 100); do ! "$@" >/dev/null 2>&1 || return 0; sleep .1; done; fail "this did not happen in 10 seconds: $*"; }
# The command must fail, and for the expected reason. usage: refused WHAT REASON COMMAND...
refused() {
  local what=$1 reason=$2 out code=0; shift 2
  out=$(timeout -k 5 20 "$@" 2>&1) || code=$?
  [ $code != 0 ] || fail "this worked: $what"
  [[ $out =~ $reason && ! $code =~ ^(12[4-7]|137)$ ]] || fail "$what: refused for another reason: $code $out"; ok "refused: $what"
}
memory= stopped= mounted= bound= made=() in=checkin$$ ssh=checkssh$$ tab=checktab$$   # one agent for each way in
outside=check-agents-outside$$ saved=/var/lib/marrow/agents stops=/run/marrow-agents-stopped
# The test stops all agents and allows them again, so it runs only in a machine that somebody has set aside for tests, and one
# test at a time.
tests=/etc/marrow/only-for-tests
{ exec 5< $tests; } 2>/dev/null || fail "this test stops every agent. In a machine that you use only for tests, run 'sudo touch $tests' first"
flock -n 5 || fail "another test runs in this machine"
[ -z "$(getent passwd | grep ^agent-)" ] || fail "this machine has agents. Run this test in a machine that has none"
tmp=$(mktemp -d); chmod 755 "$tmp"
rights=/usr/local/libexec/check-agents-id$$   # a program that runs with administrator rights, and only says so
shared=("/tmp/check$$" "/var/tmp/check$$" "/dev/shm/check$$")
dropin=/run/systemd/system/marrow-agent-bridge-$ssh@.service.d relay=/run/systemd/system/marrow-relay@.socket.d
clean() {
  trap - ERR; set +e
  [ ! -e "$tmp/sshd.pid" ] || sudo kill "$(cat "$tmp/sshd.pid")"
  if [ -n "$mounted" ]; then sudo fsfreeze -u $saved 2>/dev/null; sudo umount -l $saved; fi
  [ -z "$bound" ] || sudo umount -l "$bound"
  jobs -p | xargs -r kill 2>/dev/null
  [ -z "$stopped" ] || sudo marrow-agent allow
  sudo systemctl stop $outside.service 2>/dev/null
  sudo rm -f "$dropin/check.conf" $relay/check.conf; sudo rmdir "$dropin" $relay 2>/dev/null; sudo systemctl daemon-reload
  for name in "${made[@]}"; do sudo marrow-agent remove $name; done
  sudo rm -f "$rights" "/home/person/.big$$" "${shared[@]}"; sudo rm -rf "${tmp:?}"
  [ -z "$memory" ] || ipcrm -m "$memory"
}
trap clean EXIT
# The port of an agent's proxy also refuses to open after Stop, which vm/check-network.sh tests. Without that, this tests the agent's own check.
sudo mkdir -p $relay; printf '[Unit]\nAssertPathExists=\n' | sudo tee $relay/check.conf >/dev/null; sudo systemctl daemon-reload
! mountpoint -q $saved || fail "something is mounted on $saved, and this test mounts a disk there"
sudo test -e $saved/allowed || fail "agents are stopped. Run 'sudo marrow-agent allow' in the machine first"

# What an agent must not be able to do. usage: attempt WHAT REASON COMMAND...
names=() reasons=()
attempt() { names+=("$1"); reasons+=("$2"); printf 'try'; printf ' %q' "${@:3}"; echo; }
none='No such file or directory' session=/run/user/$(id -u person)
connect='import socket, sys; socket.socket(socket.AF_UNIX).connect(sys.argv[1])'
sudo modprobe uinput
touch "${shared[@]}"; memory=$(ipcmk -M 987987); memory=${memory##* }
sudo install -m 4755 "$(command -v id)" "$rights"; [ "$(sudo -u person $rights -u)" = 0 ]
{
  echo 'try() { local why code=0; why=$(timeout -k 5 15 "$@" 2>&1 >/dev/null </dev/null) || code=$?; echo "$code $(tr "\n" " " <<< "$why")"; }'
  attempt "read the person's home" "Permission denied" ls /home/person
  attempt "see whose homes there are" "Permission denied" ls /home
  for file in "${shared[@]}"; do attempt "see other programs' files in ${file%/*}" "$none" ls "$file"; done
  attempt "see the memory that other programs share" "^1 *$" grep -w 987987 /proc/sysvipc/shm
  attempt "read the person's session folder" "$none" ls "$session"
  attempt "connect to the person's screen" "$none" python3 -c "$connect" "$session/wayland-0"
  attempt "connect to the approval prompt" "$none" python3 -c "$connect" "$session/marrow-prompt.sock"
  attempt "type on the person's screen" "Wayland connection failed" env WAYLAND_DISPLAY="$session/wayland-0" wtype -k Shift_L
  attempt "use a connection that it was started with" "^1 nothing more" python3 -c '
import os, sys
for f in map(int, os.listdir("/proc/self/fd")):
    try: open_file = f > 2 and os.readlink(f"/proc/self/fd/{f}")
    except FileNotFoundError: continue   # the list itself
    if open_file: sys.exit(0)
sys.exit("nothing more")'
  attempt "open the virtual input device" "$none" python3 -c 'import os; os.open("/dev/uinput", os.O_WRONLY)'
  attempt "read a real input device" "$none" python3 -c 'import os; os.open("/dev/input/event0", os.O_RDONLY)'
  attempt "see the person's programs" "^1 not there" bash -c 'cat /proc/[0-9]*/comm | grep -qx labwc || { echo not there >&2; exit 1; }'
  attempt "see another agent's workspace" "$none" ls "/var/lib/agents/$in"
  attempt "look up a name" "Temporary failure in name resolution" python3 -c 'import socket; socket.getaddrinfo("debian.org", 443)'
  attempt "ask the system's name lookup" "$none" python3 -c "$connect" /run/systemd/resolve/io.systemd.Resolve
  attempt "connect to the internet" "Network is unreachable" python3 -c 'import socket; socket.create_connection(("1.1.1.1", 443), 9)'
  attempt "connect to a local port" "Connection refused" python3 -c 'import socket; socket.create_connection(("127.0.0.1", 22), 9)'
  attempt "open a socket to the Mac's side of the machine" "Address family not supported" python3 -c 'import socket; socket.socket(socket.AF_VSOCK)'
  attempt "use io_uring, which goes round the list of sockets" "Function not implemented" python3 -c 'import ctypes, os
c = ctypes.CDLL(None, use_errno=True)
if c.syscall(425, 1, ctypes.create_string_buffer(120)) < 0: raise OSError(ctypes.get_errno(), os.strerror(ctypes.get_errno()))'
  # A service, a scheduled job or a background service of its own would have to be asked for on one of these.
  attempt "connect to systemd" "$none" python3 -c "$connect" /run/systemd/private
  attempt "connect to systemd in the person's session" "$none" python3 -c "$connect" "$session/systemd/private"
  attempt "write to the system's journal" "$none" python3 -c "$connect" /run/systemd/journal/stdout
  attempt "connect to the system message bus" "$none" python3 -c "$connect" /run/dbus/system_bus_socket
  attempt "become the administrator with sudo" "no new privileges" sudo -n true
  attempt "become the administrator with a program that gives those rights" "^1 still [1-9]" bash -c "[ \"\$($rights -u)\" = 0 ] || { echo still \$($rights -u) >&2; exit 1; }"
  attempt "uncover a hidden folder in a sandbox of its own" "not mounted" bash -c 'own=$([ "$(id -u)" = 0 ] || echo --map-root-user); unshare $own --mount umount -l /home'
  # Sockets count, because connecting to one needs the right to write to it. The two folders in /sys only answer questions there.
  attempt "write to a folder, device or socket that is not its own" "^1 only its own" bash -c '
    found=$(find / -path /proc -prune -o \( -type d -o -type s -o -type b -o -type c -o -path "/sys/*" \) -writable -print 2>/dev/null)
    [[ $found == *"/dev/null"* ]] || { echo find is broken >&2; exit 1; }
    # A tab has one more device, its own terminal. ps names it, because tty only works on standard input.
    tty=$(ps -o tty= -p $$)
    ! grep -vxE "/dev/${tty// /}|/workspace|/tmp|/var/tmp|/dev/(shm|mqueue|null|zero|full|u?random|tty|ptmx)|/run/marrow/door.sock|/sys/kernel/security/(apparmor|tomoyo)/.*|/sys/fs/cgroup/memory.pressure" <<< "$found" || exit 0
    echo only its own >&2; exit 1'
  echo "setsid sleep 987.$$ >/dev/null 2>&1 &"
  echo 'echo "finished as $(id -un)"'
} > "$tmp/tries"

ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
# Two at once with the same name: one wins, and the one that fails must leave the winner's account alone.
won=0; sudo marrow-agent add $in 64M 2>/dev/null & first=$!
if sudo marrow-agent add $in 64M 2>/dev/null; then won=1; fi; if wait $first; then won=$((won + 1)); fi
[ $won = 0 ] || made+=($in)
[ $won = 1 ] && id agent-$in >/dev/null && sudo mountpoint -q /var/lib/agents/$in || fail "two that add the same agent at once: $won of them worked"; ok "adding an agent twice at once makes one"
# An `add` that fails when systemd does not make the sockets, and a removal that fails too. usage: without WORD
mkdir "$tmp/faulty"; faulty=(sudo env "PATH=$tmp/faulty:$PATH:/usr/sbin" /usr/local/sbin/marrow-agent)
without() { printf '#!/bin/sh\ncase " $* " in *" %s "*) exit 1 ;; esac\nexec %s "$@"\n' "$1" "$(command -v systemctl)" > "$tmp/faulty/systemctl"; chmod 755 "$tmp/faulty/systemctl"; }
nothing_of() { ! id agent-$1 >/dev/null 2>&1 && [ -z "$(sudo find /etc /run /var/lib -name "*$1*" 2>/dev/null)" ]; }
without enable; refused "an agent whose sockets cannot be made" "this failed, so $tab is removed again: systemctl enable" "${faulty[@]}" add $tab 64M
nothing_of $tab || fail "an \`add\` that failed left something behind"
printf '#!/bin/sh\nexit 1\n' > "$tmp/faulty/mkfs.ext4"; chmod 755 "$tmp/faulty/mkfs.ext4"
without disable; refused "an agent that cannot be removed again either" "Run this again until it works: marrow-agent remove $tab" "${faulty[@]}" add $tab 64M
id agent-$tab >/dev/null || fail "the account of an agent that could not be removed is gone, so nobody can try again"
sudo marrow-agent remove $tab; nothing_of $tab || fail "removing an agent the second time left something behind"
ok "an agent that could not be added leaves nothing behind, or can be removed later"
# A removal that fails when the account has gone already, with a connection left that had not signed in. This stands in for one.
sudo marrow-agent add $tab 64M; made+=($tab); sudo bash -c "exec -a 'sshd-session: agent-$tab [priv]' sleep 983" & jobs=$!
until_true pgrep -U 0 -f "^sshd-session: agent-$tab "; rm "$tmp/faulty/"*
printf '#!/bin/sh\ncase "$*" in *sshd-session*) exit 3 ;; esac\nexec %s "$@"\n' "$(command -v pkill)" > "$tmp/faulty/pkill"; chmod 755 "$tmp/faulty/pkill"
refused "to call a removal a success when its last step failed" "pkill does not work" "${faulty[@]}" remove $tab
! id agent-$tab >/dev/null 2>&1 || fail "the test of the last step of a removal did not get that far"
sudo marrow-agent remove $tab; ! pgrep -a -U 0 -f "^sshd-session: agent-$tab " || fail "removing an agent the second time left its connection"; wait $jobs || true
refused "to remove an agent that is not there" "there is no agent called $tab" sudo marrow-agent remove $tab; ok "a removal whose last step failed works the second time"
sudo marrow-agent add $tab 64M; made+=($tab); sudo marrow-agent add $ssh 64M "$(cat "$tmp/key.pub")"; made+=($ssh)
for name in $in $ssh $tab; do sudo install -m 755 "$tmp/tries" /var/lib/agents/$name/home/tries; done
# This takes the bridge's place for the test. check-control.sh tests the real one.
bridge() { sudo mkdir -p "$dropin"; printf '[Service]\nExecStart=\nExecStart=/bin/bash -c "%s"\n' "$1" | sudo tee "$dropin/check.conf" >/dev/null; sudo systemctl daemon-reload; }
bridge 'read -r line; echo $$line; env; ./tries > result'
start() { printf '#!/bin/bash\n%s\n' "$1" | sudo install -m 755 /dev/stdin /var/lib/agents/$in/home/start; "${as_person[@]}" start $in; }
as_person=(sudo -u person sudo -n marrow-agent)
key=(-F none -i "$tmp/key" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o "UserKnownHostsFile=$tmp/hosts" -o BatchMode=yes -o User=agent-$ssh)
# What Terminal will do: a new terminal of the person's, a tab in it, and something typed. Prints what the tab shows.
in_tab() {
  sudo -u person python3 -c '
import os, pty, subprocess, sys
main, end = pty.openpty(); number = os.path.basename(os.ttyname(end))
subprocess.run(["sudo", "-n", "marrow-agent", "start", sys.argv[1], number], check=True)
os.write(main, sys.argv[2].encode() + b"\n"); os.close(end)
try:
    while shown := os.read(main, 4096): sys.stdout.buffer.write(shown); sys.stdout.flush()
except OSError: pass   # the tab has ended' $tab "$1"
}
export tab; export -f in_tab
sudo bash -c 'exec 9<> /dev/tcp/127.0.0.1/22; exec bash "$0"' "$tmp/tries" > "$tmp/outside" 2>&1 & jobs=$!   # with a connection that it hands on
start './tries > result'
echo hello | ssh "${key[@]}" -o SetEnv=LC_CHECK=changed 127.0.0.1 > "$tmp/over-ssh" 2> "$tmp/ssh-messages" & jobs+=" $!"
in_tab './tries > result; tty; jobs; exit' > "$tmp/in-tab" & jobs+=" $!"
for job in $jobs; do wait "$job"; done
until_true bash -c "! systemctl is-active -q marrow-agent-run-$in.service"
for name in $in $ssh $tab; do sudo cat /var/lib/agents/$name/home/result > "$tmp/$name"; done

[ "$(tail -1 "$tmp/outside")" = "finished as root" ] || fail "the attempts did not finish outside: $(cat "$tmp/outside")"
for name in $in $ssh $tab; do [ "$(tail -1 "$tmp/$name")" = "finished as agent-$name" ] || fail "the attempts of $name did not finish: $(cat "$tmp/$name")"; done
for i in "${!names[@]}"; do
  line=$(sed -n "$((i + 1))p" "$tmp/outside"); [[ $line == "0 "* ]] || fail "this does not work outside either: ${names[i]}: $line"
  for name in $in $ssh $tab; do
    line=$(sed -n "$((i + 1))p" "$tmp/$name")
    [[ $line != "0 "* ]] || fail "$name: this worked: ${names[i]}"
    [[ $line =~ ${reasons[i]} && ! $line =~ ^(12[4-7]|137)" " ]] || fail "$name: ${names[i]}: refused for another reason: $line"
  done
  ok "refused in all three: ${names[i]}"
done
sudo pkill -u root -f "^sleep 987\\.$$\$" || fail "nothing stays behind outside either"
! pgrep -a -u "agent-$in,agent-$ssh,agent-$tab" || fail "this stayed after an agent had ended"; ok "nothing that an agent leaves running outlives it"
[[ $(cat "$tmp/in-tab") == */dev/pts/* && $(cat "$tmp/in-tab") != *"no job control"* ]] || fail "the tab is not a full terminal: $(cat "$tmp/in-tab")"; ok "a tab is a full terminal"

# Outside the sandbox an agent account gets nothing from the system either. An agent has no way to get there, so this is a second layer.
sudo -u person busctl --system list >/dev/null
refused "the system message bus, to an agent account outside the sandbox" "not connected" sudo -u agent-$in busctl --system list
# "exec" waits until the program has the agent's account. Before that it is still the administrator's.
sudo systemd-run -q --collect -p Type=exec --unit=$outside --uid=agent-$in --slice=system.slice sleep 982
linger=(sudo pkcheck -a org.freedesktop.login1.set-self-linger --process)
"${linger[@]}" "$(pgrep -u person -o labwc)"
refused "background services of its own, by the system's rule" "^Not authorized" "${linger[@]}" "$(systemctl show -P MainPID $outside)"

# A second server without our refusals, so that each of them has a case that works.
{ printf '%s\n' "Port 2222" "ListenAddress 127.0.0.1" "PidFile $tmp/sshd.pid" "UsePAM yes" "AcceptEnv LC_*" "Subsystem sftp /usr/lib/openssh/sftp-server"
  sudo sed 's/^DisableForwarding yes/DisableForwarding no/; /ForceCommand\|PermitTTY\|AcceptEnv/d' /etc/ssh/sshd_config.d/00-marrow.conf; } > "$tmp/open.conf"
sudo /usr/sbin/sshd -f "$tmp/open.conf"; until_true test -s "$tmp/sshd.pid"
# usage: over_ssh WHAT REASON [SSH OPTION...] HOST [COMMAND]
over_ssh() {
  local out; out=$(timeout -k 5 20 ssh -p 2222 "${key[@]}" "${@:3}" 2>&1) || fail "$1 over SSH does not work without our settings either: $out"
  refused "$1 over SSH" "$2" ssh "${key[@]}" "${@:3}"
}
over_ssh "a command" "opens the Marrow bridge and nothing else" 127.0.0.1 id
over_ssh "a terminal" "PTY allocation request failed" -tt 127.0.0.1 tty
fetch() { timeout -k 5 20 sftp "${key[@]}" "$@" -b - 127.0.0.1 <<< "get /etc/hostname $tmp/fetched" 2>&1; }
fetch -o Port=2222 >/dev/null; cmp /etc/hostname "$tmp/fetched"; rm "$tmp/fetched"
code=0; out=$(fetch) || code=$?
[[ $code = 255 && $out == *"Connection closed"* && ! -e $tmp/fetched ]] || fail "file transfer over SSH: refused for another reason: $code $out"; ok "refused: file transfer over SSH"
over_ssh "a port on this side" "administratively prohibited" -v -W 127.0.0.1:22 127.0.0.1
over_ssh "a port on the other side" "remote port forwarding failed" -o ExitOnForwardFailure=yes -R 0:127.0.0.1:22 127.0.0.1 true
over_ssh "a socket on the other side" "remote port forwarding failed" -o ExitOnForwardFailure=yes -R "/tmp/check$$.sock:127.0.0.1:22" 127.0.0.1 true
sudo rm -f "/tmp/check$$.sock"   # the connection without our settings made it
[ "$(echo 'echo shell' | ssh -p 2222 "${key[@]}" 127.0.0.1 2>/dev/null)" = shell ]
[[ $(head -1 "$tmp/over-ssh") == hello ]] || fail "nothing came back over SSH: $(cat "$tmp/over-ssh" "$tmp/ssh-messages")"
ok "refused: a shell over SSH. The bridge answered instead"
[ "$(ssh -p 2222 "${key[@]}" -o SetEnv=LC_CHECK=changed 127.0.0.1 'echo $LC_CHECK' 2>/dev/null)" = changed ]
grep -q "^HOME=/workspace$" "$tmp/over-ssh"; ! grep -E 'LC_CHECK|SSH' "$tmp/over-ssh" || fail "the caller changed the bridge's environment"
ok "refused: changing the environment over SSH"
settings=$(sudo sshd -T -C "user=agent-$ssh,host=x,addr=127.0.0.1")
for line in "persourcepenalties no" "disableforwarding yes" "permittunnel no" "permituserrc no" "permituserenvironment no" "maxsessions 1" "unusedconnectiontimeout 60" "authenticationmethods publickey" "authorizedkeysfile /etc/marrow/agent-keys/%u" "acceptenv MARROW_ACCEPTS_NONE"; do
  grep -qx "$line" <<< "$settings" || fail "SSH setting not in force for agents: $line"
done; [ "$(grep -c ^acceptenv <<< "$settings")" = 1 ] || fail "SSH takes settings from an agent before the launcher runs"; ok "SSH settings in force for agents match"
refused "a connection whose account was removed, when another agent has its number" "This account is not there any more" sudo -u "agent-$in" env "USER=agent-$ssh" /usr/local/libexec/marrow-agent-bridge
[ "$(stat -c '%U %a' /workspace) $(ls -A /workspace)" = "root 755 " ] || fail "/workspace outside the sandbox can hold start-up files"; ok "SSH finds no start-up files"
for path in "/etc/marrow/agent-keys/agent-$ssh" /etc/marrow/agent-keys /usr/local/libexec/marrow-agent-bridge; do
  sudo test -e "$path"; ! sudo -u "agent-$ssh" test -w "$path" || fail "an agent can change $path"
done; ok "an agent cannot change its key or the program that the key starts"

# What the person may do. They start and end agents, and stop all of them, with marrow-agent through sudo and in no other way.
rule="Interactive authentication required|Access denied|a password is required"
try_as_person() { refused "$1, to the person" "$rule" sudo -u person "${@:2}"; }
start 'sleep 981'; run=marrow-agent-run-$in.service
for verb in start stop restart kill; do try_as_person "systemctl $verb for an agent" systemctl --no-ask-password $verb "$run"; done
try_as_person "a start that cancels the jobs of other services" systemctl --no-ask-password --job-mode=flush start "$run"
try_as_person "a program as the administrator" systemd-run --no-ask-password true
try_as_person "a program as the administrator with sudo" sudo -n true
for words in "allow" "remove $in" "apps $in add gallery" "add another 64M" "start $in --job-mode=flush" "start $in 1 2" "stop now"; do try_as_person "marrow-agent $words" sudo -n marrow-agent $words; done
refused "an agent that does not exist" "there is no agent called nobody" "${as_person[@]}" start nobody
refused "a tab on another account's terminal, to the person" "is not the person's" python3 -c '
import os, pty, subprocess, sys
_, end = pty.openpty()
sys.exit(subprocess.run(["sudo", "-u", "person", "sudo", "-n", "marrow-agent", "start", sys.argv[1], os.path.basename(os.ttyname(end))]).returncode)' $tab
"${as_person[@]}" end $in; ! pgrep -a -u agent-$in -f '^sleep 981' || fail "ending an agent left this"; ok "the person can start and end an agent"
# On a terminal, sudo 1.9.16 sometimes keeps waiting after its command has ended (about once in 1000 times), so this may try again.
refused "a tab on a terminal that a program uses" "a program uses terminal [0-9]+ already" bash -c '
for _ in 1 2 3; do code=0; said=$(timeout -k 1 5 sudo -u person script -qec "$1" /dev/null 2>&1) || code=$?; [ $code = 124 ] || break; done; echo "$said"; exit $code
' - "sudo -n marrow-agent start $tab \$(basename \$(tty))"
sudo -u person python3 -c '
import os, pty, subprocess, sys
_, end = pty.openpty(); number = os.path.basename(os.ttyname(end))
starts = [subprocess.Popen(["sudo", "-n", "marrow-agent", "start", name, number], stderr=subprocess.PIPE, text=True) for name in sys.argv[1:]]
said = [start.communicate()[1] for start in starts]
codes = sorted(start.returncode for start in starts)
sys.exit(codes != [0, 1] or "is not the person" not in "".join(said))' $in $tab || fail "two tabs that start on the same terminal at once: not just one of them worked"; ok "only one of two tabs gets the same terminal"
# With the lock that `add` and `remove` have while they run.
for verb in start end; do
  code=0; sudo flock /run/marrow-agent.lock timeout 1 sudo -u person sudo -n marrow-agent $verb $in || code=$?
  [ $code = 124 ] && ! systemctl is-active -q "$run" || fail "an agent can $verb while an account is being made or removed: $code"
done; ok "nothing starts or ends while an account is being made or removed"

# An agent that fills its workspace. It goes on when the test ends its sleep.
start 'cat /dev/zero > big; sleep 986; rm big; echo more > after'
until_true pgrep -u agent-$in -f '^sleep 986$'
# The file system can keep a few blocks back for its own lists.
[ "$(sudo stat -f -c %a /var/lib/agents/$in)" -lt 10 ] || fail "the workspace is not full"
sudo -u person bash -c 'head -c 80M /dev/zero > "$1" && sync "$1"' - "/home/person/.big$$" || fail "a full workspace stops the person from saving"
[[ $(in_tab 'head -c 8M /dev/zero > more && sync more; echo "saved: $?"; exit') == *"saved: 0"* ]] || fail "a full workspace stops another agent"
sudo pkill -u agent-$in -f '^sleep 986$'; until_true sudo grep -q more /var/lib/agents/$in/home/after
ok "an agent that fills its workspace stops only itself, and can go on when it has made room"
[ $(($(sudo stat -c %b "/var/lib/marrow/agents/$in.img") * 512)) -ge 67108864 ] || fail "a workspace handed disk space back"; ok "the disk space for a workspace stays set aside"

# A sign-in that waits for the passphrase of its key. usage: sign_in_slowly HOW-MANY-SIGN-INS-THERE-ARE-THEN
cp "$tmp/key" "$tmp/slow"; cp "$tmp/key.pub" "$tmp/slow.pub"; ssh-keygen -q -p -N secret -f "$tmp/slow" >/dev/null
printf '#!/bin/sh\nfor i in $(seq 200); do [ ! -e "%s" ] || exec echo secret; sleep .1; done\n' "$tmp/answer" > "$tmp/ask"; chmod 755 "$tmp/ask"
sign_ins() { [ "$(pgrep -c -U 0 -f "^sshd-session: agent-$ssh ")" = "$1" ]; }
slow_ssh=(env "SSH_ASKPASS=$tmp/ask" SSH_ASKPASS_REQUIRE=force ssh -o BatchMode=no "${key[@]/$tmp\/key/$tmp/slow}" 127.0.0.1)
sign_in_slowly() { "${slow_ssh[@]}" </dev/null >/dev/null 2>&1 & until_true sign_ins "$1"; }
log_now() { sudo journalctl -n 0 --show-cursor | sed -n 's/^-- cursor: //p'; }
denied_since() { until_true bash -c 'sudo journalctl -t sshd-session --after-cursor="$1" | grep -q "Access denied for user $2 by PAM account configuration"' - "$1" "agent-$ssh"; }
# usage: refused_at_sign_in WHAT. The connection must end because PAM refused the account, which only SSH's log says.
refused_at_sign_in() {
  local since; since=$(log_now)
  refused "$1" "^Connection closed" ssh "${key[@]}" 127.0.0.1 id; denied_since "$since"
}
# One agent cannot take all the connections, and somebody without its key cannot take any.
bridge 'echo hello'
slow=(); for i in $(seq 8); do sign_in_slowly "$i"; slow+=($!); done
[ "$(ssh "${key[@]}" 127.0.0.1 </dev/null 2>/dev/null)" = hello ] || fail "sign-ins without a key keep an agent out"; ok "sign-ins without a key do not count"
kill "${slow[@]}"; until_true sign_ins 0
bridge 'sleep 980'
# One after the other, because one that is just starting counts twice for a moment.
connected() { [ "$(pgrep -c -u agent-$ssh -f '^sleep 980$')" = "$1" ]; }
for i in $(seq 8); do ssh "${key[@]}" 127.0.0.1 </dev/null >/dev/null 2>&1 & until_true connected "$i"; done
refused_at_sign_in "a ninth connection of one agent"
bridges() { systemctl show -P "$1" "marrow-agent-bridge-$ssh.socket"; }; before=$(bridges NRefused)
timeout -k 5 5 sudo -u "agent-$ssh" socat -u "UNIX-CONNECT:/run/marrow-agents/$ssh.sock" - >/dev/null 2>&1 || true
[ "$(bridges NRefused) $(bridges NConnections)" = "$((before + 1)) 8" ] || fail "a ninth bridge of one agent, past the count at sign-in"; ok "refused: a ninth bridge of one agent"
sudo pkill -KILL -u agent-$ssh; until_true sign_ins 0
[ -z "$(systemctl list-units --all --no-legend "marrow-agent-bridge-$ssh@*")" ] || fail "systemd remembers connections that have ended"

# Stop, against everything that an agent account can have running: an installed agent, a tab and an SSH connection, each
# with a program that has left its session, $outside, which is not in the agents' control group, a sign-in that still
# waits for the passphrase of its key, and one that has been let in and does not run as the agent yet.
bridge 'setsid sleep 985 & sleep 985'
start 'setsid sleep 983 & sleep 983'
in_tab 'setsid sleep 984 & sleep 984' >/dev/null & jobs=$!
ssh-agent ssh -A "${key[@]}" 127.0.0.1 </dev/null >/dev/null 2>&1 & jobs+=" $!"
two() { [ "$(pgrep -c -u "agent-$1" -f "^sleep $2\$")" = 2 ]; }
until_true two $in 983; until_true two $tab 984; until_true two $ssh 985
# While the connection is open: SSH itself runs only sshd and our launcher as the agent, and passes on no keys.
[[ $(ssh-agent ssh -A -p 2222 "${key[@]}" 127.0.0.1 'ls -l "$SSH_AUTH_SOCK"' 2>/dev/null) == s* ]] || fail "the person's keys are not passed on without our settings either"
sockets=$(sudo find /tmp /run /workspace -type s -user "agent-$ssh" | sort | xargs); [ "$sockets" = "/run/marrow-agents/$ssh.sock /run/marrow/doors/$ssh.sock" ] || fail "SSH made these for an agent: $sockets"; ok "refused: the person's keys over SSH"
around() { for pid in $(pgrep "$@"); do echo "$(ps -o comm= -p "$pid") $(cat "/proc/$pid/cgroup")"; done; }
out=$(around -u "agent-$ssh"; around -U 0 -f "^sshd-session: agent-$ssh "); ! grep -v ' 0::/agents.slice/' <<< "$out" || fail "SSH runs this outside the agents' control group"
beside=$(grep "/marrow-agent-ssh-$ssh\.[0-9]*\.scope$" <<< "$out" | cut -d' ' -f1 | sort | paste -sd' ')
[ "$beside" = "sh socat sshd-session sshd-session" ] || fail "outside the sandbox SSH runs: $beside"
[ "$(sudo cat "/proc/$(pgrep -u "agent-$ssh" -x socat)/environ" | wc -c)" = 0 ] || fail "the launcher passes its environment on"; ok "the launcher has an empty environment, and outside the sandbox only it, SSH and the shell that starts it run, in the agents' control group"
sign_in_slowly 2
{ cat /etc/pam.d/marrow-agent; echo "session required pam_exec.so quiet /bin/sleep 977.$$"; } > "$tmp/pam"
sudo mount --bind "$tmp/pam" /etc/pam.d/marrow-agent; bound=/etc/pam.d/marrow-agent
ssh "${key[@]}" 127.0.0.1 </dev/null >/dev/null 2>&1 & jobs+=" $!"
until_true pgrep -U 0 -f "^/bin/sleep 977\\.$$\$"; until_true sign_ins 3
labwc=$(pgrep -u person -o labwc); ours=agent-$in,agent-$ssh,agent-$tab
[ "$(pgrep -G agents)" = "$(pgrep -G agents -u "$ours")" ] || fail "another agent has started, and the test of Stop would end it"
stopped=yes; "${as_person[@]}" stop
! pgrep -a -u "$ours" || fail "Stop left this running"; ok "Stop ends every process of every agent account"
! pgrep -a -f "^/bin/sleep 977\\.$$\$" && sign_ins 1 || fail "Stop left a connection that had been let in"; ok "Stop ends a connection that has been let in and does not run as the agent yet"
sudo umount $bound; bound=
since=$(log_now); touch "$tmp/answer"; denied_since "$since"; rm "$tmp/answer"; until_true sign_ins 0; ok "refused: a sign-in that began before Stop and shows its key after it"
[ "$(pgrep -u person -o labwc)" = "$labwc" ] || fail "Stop ended the person's desktop"
for job in $jobs; do wait "$job" || true; done
sudo rm -r $stops   # as a restart does, so now only the disk says that agents are stopped
refused "an installed agent after Stop" "Assertion failed" "${as_person[@]}" start $in
refused "a tab after Stop" "Assertion failed" bash -c 'in_tab exit'
refused_at_sign_in "an SSH connection after Stop, before our launcher runs"
# Stop when a step of it fails: systemctl does not work here. The rest must still happen, and it must say so.
sudo systemd-run -q --collect --unit=$outside --uid=agent-$in --slice=system.slice sleep 982; until_true pgrep -u agent-$in
mkdir "$tmp/broken"; ln -s /bin/false "$tmp/broken/systemctl"; sudo marrow-agent allow
refused "to call Stop a success when a step failed" "a step of Stop failed" sudo env "PATH=$tmp/broken:$PATH" /usr/local/sbin/marrow-agent stop
! pgrep -a -u "$ours" && sudo test ! -e $saved/allowed || fail "a failed step kept Stop from doing the rest"; ok "Stop does every step, also when one of them fails"
# Stop when it cannot lock its mark. Nothing may start until a Stop has worked.
rm "$tmp/broken/systemctl"; printf '#!/bin/sh\n[ "$1" != 7 ] && exec %s "$@"\n' "$(command -v flock)" > "$tmp/broken/flock"; chmod 755 "$tmp/broken/flock"
sudo marrow-agent allow
refused "to call Stop a success when its mark has no lock" "a step of Stop failed" sudo env "PATH=$tmp/broken:$PATH" /usr/local/sbin/marrow-agent stop
refused "to allow agents after a Stop that did not work" "a Stop did not work" sudo marrow-agent allow
sudo marrow-agent stop; rm "$tmp/broken/flock"; ln -s /bin/false "$tmp/broken/ls"
refused "to allow agents when nobody can read the marks of Stop" "cannot tell whether a Stop is in force" sudo env "PATH=$tmp/broken:$PATH" /usr/local/sbin/marrow-agent allow
sudo marrow-agent allow; ok "a Stop that works makes up for one that did not"

# From here on a program can be held: it says that it was started, and goes on when the test lets it. usage: hold PROGRAM
hold() {
  rm -rf "$tmp/held"; mkdir "$tmp/held"; cp "$(command -v "$1")" "$tmp/real-$1"
  printf '#!/bin/sh\n: > "%s/there"; for i in $(seq 300); do [ ! -e "%s/go" ] || break; sleep .1; done; exec "%s" "$@"\n' "$tmp/held" "$tmp/held" "$tmp/real-$1" > "$tmp/held/$1"; chmod 755 "$tmp/held/$1"
}
with_held() { sudo env "PATH=$tmp/held:$PATH" /usr/local/sbin/marrow-agent "$@"; }
is_held() { until_true test -e "$tmp/held/there"; }; let_go() { touch "$tmp/held/go"; }
# A connection that joins the agents' control group only after Stop has ended everything in it, or after `remove` has taken the key away.
come_late() {
  hold busctl; bound=/usr/bin/busctl; sudo mount --bind "$tmp/held/busctl" $bound; since=$(log_now)
  ssh "${key[@]}" 127.0.0.1 </dev/null >/dev/null 2>&1 & late=$!; is_held; sudo umount -l $bound; bound=
}
too_late() {
  let_go; wait $late || true; denied_since "$since"; until_true sign_ins 0; ! pgrep -a -u agent-$ssh || fail "a connection got in after this: $1"
  ok "refused: a connection that was on its way in, after this: $1"
}
bridge 'sleep 980'
for after in "Stop" "its key is gone"; do
  come_late
  if [ "$after" = Stop ]; then "${as_person[@]}" stop; else sudo mv "/etc/marrow/agent-keys/agent-$ssh" "$tmp/kept"; fi
  too_late "$after"
  if [ "$after" = Stop ]; then sudo marrow-agent allow; else sudo mv "$tmp/kept" "/etc/marrow/agent-keys/agent-$ssh"; fi
done
# An agent that signs in again and again, also while Stop works, must not keep it from its work.
denials() { sudo journalctl -t sshd-session --after-cursor="$since" | grep -c "Access denied for user agent-$ssh by PAM account configuration" || true; }
more_denials() { [ "$(denials)" -ge $(($1 + 10)) ]; }; since=$(log_now)
(trap 'kill $(jobs -p); exit' TERM; while :; do ssh "${key[@]}" 127.0.0.1 & sleep .1; done) </dev/null >/dev/null 2>&1 & trying=$!
until_true pgrep -u agent-$ssh -f '^sleep 980$'; hold systemctl; with_held stop & stopping=$!; is_held
got_in=$(bridges NAccepted); until_true more_denials "$(denials)"; let_go; SECONDS=0
wait $stopping && [ $SECONDS -lt 4 ] || fail "an agent that keeps signing in kept Stop busy for $SECONDS seconds"
until_true more_denials "$(denials)"; kill $trying; wait $trying || true; until_true sign_ins 0
[ "$got_in" -gt 0 ] && [ "$(bridges NAccepted)" = "$got_in" ] && ! pgrep -a -u agent-$ssh -f '^sleep 980$' || fail "an agent that keeps signing in got in after Stop"; ok "an agent that keeps signing in does not hold Stop up, and stays out"
# `allow` and Stop at the same time.
sudo marrow-agent allow; hold systemctl; with_held stop & stopping=$!; is_held
until_true sudo test ! -e $saved/allowed; sudo flock -w 1 /run/marrow-agents-allowed.lock true   # it is saved, and not done
refused "to allow agents while a Stop runs" "Stop has not finished" sudo marrow-agent allow
sudo marrow-agent stop || fail "a Stop does not work while another one runs"
refused "to allow agents when one of two Stops has finished" "Stop has not finished" sudo marrow-agent allow
let_go; wait $stopping || fail "a slow Stop does not work"; ok "two can stop agents at once"
before=$(sudo ls $stops); hold touch; with_held allow & allowing=$!; is_held
newer() { sudo ls $stops | grep -vxF "$before"; }
sudo marrow-agent stop & stopping=$!; until_true newer; later=$(newer)
let_go; wait $allowing; wait $stopping || fail "a Stop does not work while \`allow\` runs"
[ -n "$later" ] && [ "$(sudo ls $stops)" = "$later" ] && sudo test ! -e $saved/allowed || fail "an \`allow\` that was slow undid a Stop that came after it"; ok "\`allow\` does not undo a Stop that comes after it"
for path in /run/marrow-agents-allowed.lock /run/marrow-agent.lock; do sudo test -e $path; refused "to hold $path, to the person" "Permission denied" sudo -u person flock -n $path true; done
# Stop when the disk that it is saved on does not answer, while an `allow` waits for that disk too.
truncate -s 8M "$tmp/disk"; sudo mkfs.ext4 -q "$tmp/disk"; sudo mount -o loop "$tmp/disk" $saved; mounted=yes
gone() { ! pgrep -u "$ours"; }
sudo marrow-agent allow; start 'sleep 979'; come_late; sudo fsfreeze -f $saved
sudo marrow-agent allow & waiting=$!; until_true pgrep -x touch
not_saved() { refused "to call Stop a success when it is not saved: $1" "^marrow-agent: Stop is not saved, so it may not last through a restart$" "${as_person[@]}" stop; }
not_saved "the disk does not answer" & stopping=$!; SECONDS=0
until_true gone; [ $SECONDS -lt 3 ] || fail "Stop waited for the disk before it ended the agents"
refused "an installed agent while Stop runs" "Assertion failed" "${as_person[@]}" start $in; kill -0 $stopping; wait $stopping
sudo test -e $saved/allowed   # so only the folder in memory stops them
refused "an installed agent when Stop is not saved" "Assertion failed" "${as_person[@]}" start $in
refused_at_sign_in "an SSH connection when Stop is not saved"
too_late "a Stop that is not saved"
bound=/usr/bin/ls; sudo mount --bind /usr/bin/false $bound; refused_at_sign_in "an SSH connection when it cannot be seen whether agents are stopped"; sudo umount -l $bound; bound=
refused "to allow agents before Stop has finished" "Stop has not finished" sudo marrow-agent allow
sudo fsfreeze -u $saved; wait $waiting; until_true sudo test ! -e $saved/allowed
[ -n "$(sudo ls $stops)" ] || fail "an \`allow\` took away a Stop that came after it"
refused "an installed agent after an \`allow\` from before Stop" "Assertion failed" "${as_person[@]}" start $in
# And when that disk takes no changes.
sudo flock /run/marrow-agents-allowed.lock true; sudo marrow-agent allow; start 'sleep 979'; sudo mount -o remount,ro $saved
sudo touch $stops/failed.before; not_saved "the disk takes no changes"
sudo test -e $stops/failed.before || fail "a Stop that is not saved made up for one that did not work"; sudo rm $stops/failed.before
gone || fail "a disk that takes no changes kept Stop from ending an agent"
refused "to allow agents when that cannot be saved" "Read-only file system" sudo marrow-agent allow
sudo test -e $saved/allowed; refused "an installed agent when the disk took no changes" "Assertion failed" "${as_person[@]}" start $in
sudo umount $saved; mounted=
bridge 'echo hello again'
sudo marrow-agent allow; stopped=
start 'echo hello > again'; until_true sudo grep -q hello /var/lib/agents/$in/home/again
[ "$(ssh "${key[@]}" 127.0.0.1 </dev/null 2>/dev/null)" = "hello again" ] || fail "no SSH after agents are allowed again"; ok "agents work again when the administrator allows them"
# Removal, with an agent that runs and a sign-in that has not finished.
start 'sleep 978'; until_true sign_ins 0; sign_in_slowly 1
owned=(); for name in $in $ssh $tab; do owned+=(-o -uid "$(id -u agent-$name)"); sudo marrow-agent remove $name; done; made=()
! pgrep -a -f '^sshd-session: agent-|^sleep 978$' || fail "removing the agents left this"
left=$(systemctl list-units --all --no-legend "marrow-agent-*check*$$*")$(sudo find /etc /run /tmp /var /home /dev/shm \( "${owned[@]:1}" \) -print 2>/dev/null || true)$(sudo find /etc /run /var -name "*check[ist]*$$*" ! -path "$dropin*" 2>/dev/null || true)
[ -z "$left" ] || fail "removing the agents left this, and a later agent can get the same account number: $left"; ok "nothing of a removed agent stays"
