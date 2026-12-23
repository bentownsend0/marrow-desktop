#!/bin/sh
# Boots the kernel in QEMU and checks the lines it prints, the second by Blood
# code. Also checks that the test fails for a kernel that faults, for one that
# prints nothing and for one whose Blood code traps.
# Run by `make test`, which builds the kernels first.
set -eu
cd "$(dirname "$0")"

BLOOD_LINE="Blood says 1 + 2 + 3 = 6"
LINE="Marrow kernel started
$BLOOD_LINE"
LIMIT=3 # seconds; a boot takes well under one

fail() {
	echo "FAIL: $*"
	exit 1
}

# Leaves what the kernel prints in build/out and in $out, which has no line end.
# Sets $status to QEMU's exit status, which is 124 if timeout had to stop it.
# $2 is the machine: virt starts the CPU at EL1, virt,virtualization=on at EL2.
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

# Blood builds the line at run time: only the Blood library holds its start,
# and no file holds all of it.
for f in build/start.o build/setjmp.o build/libc.o build/kernel.o; do
	! grep -q "Blood says" "$f" || fail "$f holds the Blood line"
done
grep -q "Blood says" build/libblood.a || fail "the Blood library lacks the Blood line"
! grep -q "$BLOOD_LINE" build/kernel.elf || fail "build/kernel.elf holds the whole Blood line"
echo "ok: only the Blood library holds the Blood line, and only in part"

# The kernel leaves FP and SIMD off, and QEMU's Cortex-A72 is ARMv8.0, so
# none of their instructions may appear. Disassembling without them prints
# any such instruction as unknown.
llvm-objdump-19 -d --mcpu=cortex-a72 --mattr=-fp-armv8,-neon build/kernel.elf >build/kernel.dis
grep -q "<blood_main>:" build/kernel.dis || fail "the disassembly lacks the Blood code"
unknown=$(grep -c "<unknown>" build/kernel.dis || true)
[ "$unknown" -eq 0 ] || fail "$unknown instructions need FP, SIMD or more than a Cortex-A72"
echo "ok: no instruction needs FP, SIMD or more than a Cortex-A72"

passes build/kernel.elf || fail "kernel printed '$out', QEMU status $status"
echo "ok: started at EL2, the kernel printed '$out' and QEMU ended by itself"

passes build/kernel.elf virt || fail "kernel printed '$out', QEMU status $status"
echo "ok: started at EL1, the kernel printed '$out' and QEMU ended by itself"

passes build/fault.elf && fail "the faulting kernel passed"
[ "$status" -eq 0 ] || fail "the faulting kernel ended with status $status"
# Vector 4 is an exception in the kernel itself. The rest are the kind of fault,
# the instruction that made it and the address it read.
at=$(llvm-nm-19 build/fault.elf | awk '$3 == "test_fault" { print $1 }')
printed "Exception at vector 0x0000000000000004, ESR 0x0000000096000005, ELR 0x$at, FAR 0x0000000300000000" ||
	fail "the faulting kernel printed '$out' for a fault at 0x$at"
echo "ok: the faulting kernel failed and printed '$out'"

boot build/c_library.elf virt
[ "$status" -eq 0 ] && printed "Marrow kernel started
C library works" || fail "the C library test printed '$out', QEMU status $status"
echo "ok: ${out##*
}"

passes build/hang.elf && fail "the silent kernel passed"
[ "$status" -eq 124 ] || fail "the silent kernel ended with status $status"
[ ! -s build/out ] || fail "the silent kernel printed '$out'"
echo "ok: the silent kernel failed at the $LIMIT second limit"

passes build/panic.elf && fail "the kernel whose Blood code traps passed"
[ "$status" -eq 0 ] || fail "the trapping kernel ended with status $status"
case $out in
"$LINE
Blood failed: trap: bounds_check in "*": index 3 out of bounds for len 3") ;;
*) fail "the trapping kernel printed '$out'" ;;
esac
printed "$out" || fail "the trapping kernel printed more than one line end"
echo "ok: the kernel whose Blood code traps failed, stopped and printed '${out##*
}'"
