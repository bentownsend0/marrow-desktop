"""Opens the desktop in Screen Sharing, with the Mac's mouse and keyboard. Runs on the Mac. `make view` calls it.
usage: view.py NAME

The machine opens no port for this, and its SSH server still forwards none. This program takes connections on the Mac's
own loopback address and joins each one, over a normal command, to a socket that only the person's account can open.
Other programs on the Mac can reach that address too, so it asks for a password, which is new each time."""
import ctypes, fcntl, os, secrets, signal, socket, subprocess, sys, threading

machine = ["limactl", "shell", "--workdir", "/", sys.argv[1]]
desktop = [*machine, "on-desktop"]
START = """systemctl --user stop marrow-view 2>/dev/null; rm -f "$XDG_RUNTIME_DIR/marrow-view"
systemd-run --user --quiet --collect --unit=marrow-view wayvnc -C /dev/null -u "$XDG_RUNTIME_DIR/marrow-view" || exit
for _ in $(seq 50); do [ ! -S "$XDG_RUNTIME_DIR/marrow-view" ] || exit 0; sleep .1; done
journalctl --user -u marrow-view -n 5 >&2; exit 1"""
# systemd calls a unit that it has forgotten inactive too. No answer at all is neither of these.
STOP = "systemctl --user stop marrow-view 2>/dev/null; systemctl --user show -P ActiveState marrow-view | grep -qx 'inactive\\|failed'"


def exactly(read, size):
    data = b""
    while len(data) < size:
        more = read(size - len(data))
        if not more:
            raise ConnectionError("closed")
        data += more
    return data


def right(password, challenge, answer):
    # The sign-in of VNC: the challenge in DES, with the password as the key and the bits of each byte in reverse.
    key = bytes(int(f"{byte:08b}"[::-1], 2) for byte in password.encode())
    want, size = ctypes.create_string_buffer(16), ctypes.c_size_t()
    number, data, length = ctypes.c_uint32, ctypes.c_void_p, ctypes.c_size_t
    crypt = ctypes.CDLL("/usr/lib/libSystem.dylib").CCCrypt
    crypt.argtypes = number, number, number, data, length, data, data, length, data, length, ctypes.POINTER(length)
    crypt.restype = ctypes.c_int32
    encrypt, des, ecb = 0, 1, 2   # from CommonCryptor.h
    failed = crypt(encrypt, des, ecb, key, 8, None, challenge, 16, want, 16, size)
    return not failed and size.value == 16 and secrets.compare_digest(want.raw, answer)


def sign_in(caller, password):
    caller.sendall(b"RFB 003.003\n")
    exactly(caller.recv, 12)
    challenge = secrets.token_bytes(16)
    caller.sendall((2).to_bytes(4, "big") + challenge)
    good = right(password, challenge, exactly(caller.recv, 16))
    caller.sendall((0 if good else 1).to_bytes(4, "big"))
    if not good:
        raise ConnectionError("wrong password")


def shut(connection):
    try:
        connection.shutdown(socket.SHUT_RDWR)   # ends each read and write that still waits for it
    except OSError:
        pass


def pump(come, go):
    """Copies one way until either side closes. Then the other way ends too."""
    try:
        while data := come.recv(1 << 16):
            go.sendall(data)
    except OSError:
        pass
    shut(come)
    shut(go)


def join(caller):
    """Joins a caller that has signed in to the desktop, which needs no password and has a newer version of the protocol."""
    # Sockets and not pipes, because shutting one ends a read whatever the programs at the other end do.
    desk, theirs = socket.socketpair()
    with desk:
        with theirs:   # in a group of its own, because limactl starts ssh, which would go on without it
            there = subprocess.Popen([*desktop, "sh", "-c", 'exec socat - "UNIX-CONNECT:$XDG_RUNTIME_DIR/marrow-view"'],
                                     stdin=theirs, stdout=theirs, start_new_session=True)
        late = threading.Timer(15, shut, [desk])
        try:
            late.start()
            if not exactly(desk.recv, 12).startswith(b"RFB 003."):
                raise ConnectionError("the desktop does not speak VNC")
            desk.sendall(b"RFB 003.008\n")
            if 1 not in exactly(desk.recv, exactly(desk.recv, 1)[0]):
                raise ConnectionError("the desktop asks for a password")
            desk.sendall(b"\1")
            if exactly(desk.recv, 4) != bytes(4):
                raise ConnectionError("the desktop refused")
            late.cancel()
            up = threading.Thread(target=pump, args=(caller, desk), daemon=True)
            up.start()
            pump(desk, caller)
            up.join()
        finally:
            late.cancel()
            shut(desk)   # without input, socat and then ssh and limactl end by themselves
            try:
                there.wait(5)
            except subprocess.TimeoutExpired:
                os.killpg(there.pid, signal.SIGTERM)
                there.wait()


def serve(caller, password, places):
    late = threading.Timer(15, shut, [caller])
    try:
        with caller:
            late.start()
            sign_in(caller, password)
            late.cancel()
            join(caller)
    except OSError as error:
        print(f"A connection ended: {error}", flush=True)
    finally:
        late.cancel()
        places.release()


def show(enough):
    password = secrets.token_hex(4)   # VNC uses 8 characters at most
    places = threading.BoundedSemaphore(8)
    with socket.create_server(("127.0.0.1", 0)) as listener:
        listener.settimeout(.5)
        subprocess.run(["open", *sys.argv[2:], f"vnc://:{password}@127.0.0.1:{listener.getsockname()[1]}"], check=True)
        print("The desktop opens in Screen Sharing. Press Control-C here when you are done", flush=True)
        while not enough:
            try:
                caller, _ = listener.accept()
            except TimeoutError:
                continue
            if places.acquire(blocking=False):
                threading.Thread(target=serve, args=(caller, password, places), daemon=True).start()
            else:
                caller.close()


def main():
    # Control-C only leaves a note here. An exception could come at any point, also in the middle of cleaning up.
    enough = []
    for end in signal.SIGINT, signal.SIGTERM, signal.SIGHUP:
        signal.signal(end, lambda *_: enough.append(True))
    folder = subprocess.run(["limactl", "list", "--format", "{{.Dir}}", sys.argv[1]], stdout=subprocess.PIPE, text=True, check=True).stdout.strip()
    lock = open(os.path.join(folder, "marrow-view.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("The desktop is open already")
    # It is not part of the machine that provision.sh makes, because nothing else needs it.
    if subprocess.run([*machine, "which", "wayvnc"], stdout=subprocess.DEVNULL).returncode and not enough:
        print("Installing wayvnc in the machine. This happens only once", flush=True)
        if subprocess.run([*machine, "sudo", "sh", "-c", "apt-get install -qq -y --no-install-recommends wayvnc >/dev/null"]).returncode:
            sys.exit("wayvnc cannot be installed")
    if enough:
        return
    # Control-C does not reach these two, so the second one always comes after the first.
    failed = subprocess.run([*desktop, "sh", "-c", START], stdin=subprocess.DEVNULL, start_new_session=True).returncode
    try:
        if failed:
            print("The desktop cannot be shown", file=sys.stderr)
        else:
            show(enough)
    finally:
        if subprocess.run([*desktop, "sh", "-c", STOP], stdin=subprocess.DEVNULL, start_new_session=True).returncode:
            failed = 1
            print(f"wayvnc may still run in the machine. Try: limactl shell {sys.argv[1]} on-desktop systemctl --user stop marrow-view", file=sys.stderr)
    sys.exit(1 if failed else 0)


main()
