#!/bin/sh
# Boots the kernel in QEMU and checks the line it prints. Also checks that the
# test fails for a kernel that faults and for one that prints nothing.
# Run by `make test`, which builds the three kernels first.
set -eu
cd "$(dirname "$0")"

LINE="Marrow kernel started"
LIMIT=3 # seconds; a boot takes well under one

fail() {
	echo "FAIL: $*"
	exit 1
}

# Leaves what the kernel prints in build/out and in $out, which has no line end,
# and sets $status to QEMU's exit status,
# which is 124 if timeout had to stop it. $2 is the machine: virt starts the
# CPU at EL1, virt,virtualization=on at EL2.
boot() {
	status=0
	timeout "$LIMIT" qemu-system-aarch64 -machine "$2" -cpu cortex-a72 \
		-nodefaults -display none -serial stdio -kernel "$1" </dev/null >build/out ||
		status=$?
	out=$(tr '\0' '?' <build/out)
}

# Whether the kernel printed exactly $1 and a line end, byte for byte. $out cannot
# show this, because the shell drops the line ends after the last line.
printed() {
	printf '%s\n' "$1" | cmp -s - build/out
}

# Passes only if the kernel prints $LINE and QEMU ends by itself.
passes() {
	boot "$1" "${2:-virt,virtualization=on}"
	[ "$status" -eq 0 ] && printed "$LINE"
}

# Flags are printed as R, W and E in fixed columns, so W followed by E means
# both. Nothing else in this output is upper case W or E.
headers=$(llvm-readelf-19 --program-headers --wide build/kernel.elf)
case $headers in *LOAD*) ;; *) fail "no loadable segment in build/kernel.elf" ;; esac
case $headers in *WE*) fail "a segment is both writable and executable" ;; esac
echo "ok: no segment is both writable and executable"

# Access can only be set for whole pages, so writable memory may not share one.
start=$(echo "$headers" | awk '$1 == "LOAD" && /W/ { print $3; exit }')
case $start in *000) ;; *) fail "writable memory starts at '$start', which is not the start of a page" ;; esac
echo "ok: writable memory starts a page of its own"

passes build/kernel.elf || fail "kernel printed '$out', QEMU status $status"
echo "ok: started at EL2, the kernel printed '$out' and QEMU ended by itself"

passes build/kernel.elf virt || fail "kernel printed '$out', QEMU status $status"
echo "ok: started at EL1, the kernel printed '$out' and QEMU ended by itself"

passes build/fault.elf && fail "the faulting kernel passed"
[ "$status" -eq 0 ] || fail "the faulting kernel ended with status $status"
# Vector 4 is an exception in the kernel itself. The rest are the kind of fault,
# the instruction that made it and the address it read.
at=$(llvm-nm-19 build/fault.elf | awk '$3 == "test_fault" { print $1 }')
printed "Exception at vector 0x0000000000000004, ESR 0x0000000096000010, ELR 0x$at, FAR 0x0000000300000000" ||
	fail "the faulting kernel printed '$out' for a fault at 0x$at"
echo "ok: the faulting kernel failed and printed '$out'"

passes build/hang.elf && fail "the silent kernel passed"
[ "$status" -eq 124 ] || fail "the silent kernel ended with status $status"
[ ! -s build/out ] || fail "the silent kernel printed '$out'"
echo "ok: the silent kernel failed at the $LIMIT second limit"
