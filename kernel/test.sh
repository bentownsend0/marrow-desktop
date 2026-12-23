#!/bin/sh
# Boots the kernel in QEMU and checks the lines it prints, all but the first by
# Blood code. Also checks that the test fails for a kernel that faults, for one
# that prints nothing and for one whose Blood code traps. Then boots a kernel for
# each access the kernel must refuse, named in the arguments, and one that checks
# registers across interrupts and the interrupts themselves.
# Run by `make test`, which builds all the kernels first.
set -eu
cd "$(dirname "$0")"

BLOOD_LINE="Blood says 1 + 2 + 3 = 6"
LINE="Marrow kernel started
$BLOOD_LINE
Blood's sums were the same through 5 ticks"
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
	timeout "$LIMIT" qemu-system-aarch64 -machine "$2,gic-version=2" -cpu cortex-a72 \
		-nodefaults -display none -serial stdio -kernel "$1" </dev/null >build/out ||
		status=$?
	out=$(tr '\0' '?' <build/out)
}

# Whether the kernel printed exactly $1 and a line end, byte for byte. $out cannot
# show this, because the shell drops the line ends after the last line.
printed() {
	printf '%s\n' "$1" | cmp -s - build/out
}

# The same for a grep pattern, which has | for each line end but the last. A | that
# the kernel printed becomes a ?.
matches() {
	tr '\0|\n' '??|' <build/out | grep -qx "$1|"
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

# An interrupt can arrive while Blood code runs, so its handler may call nothing
# that keeps state: not Blood, not the C library, no thread-local data.
needs=$(llvm-nm-19 --undefined-only --format=just-symbols build/timer.o)
[ "$needs" = unexpected_interrupt ] || fail "timer.c calls: $needs"
echo "ok: the interrupt handler calls nothing outside timer.c but the fault report"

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
# Vector 4 is an exception in the kernel itself. The rest are the kind of fault
# and the instruction that made it. A breakpoint leaves FAR as it was.
at=$(llvm-nm-19 build/fault.elf | awk '$3 == "test_fault" { print $1 }')
matches "Exception: breakpoint instruction, by the instruction at 0x$at|\
Exception at vector 0x0000000000000004, ESR 0x00000000f2000001, ELR 0x$at, FAR 0x[0-9a-f]\{16\}" ||
	fail "the faulting kernel printed '$out' for a fault at 0x$at"
echo "ok: the faulting kernel failed and printed '$out'"

boot build/c_library.elf virt
[ "$status" -eq 0 ] && printed "Marrow kernel started
C library works" || fail "the C library test printed '$out', QEMU status $status"
echo "ok: ${out##*
}"

boot build/name_bus_errors.elf virt
[ "$status" -eq 0 ] && printed "Marrow kernel started
bus error at 0x0000000000001234
bus error at an unknown address
bus error in the page tables at 0x0000000000001234" || fail "the bus error test printed '$out', QEMU status $status"
echo "ok: a bus error is reported with its address only if the CPU knows it"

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

# Boots build/$1.elf at both levels. It must print exactly what a refused access
# prints: the line after the access that works, then the cause $2 and the address
# from that line, and the raw registers. $3 is the low half of ESR, which holds the
# same facts as the cause.
refuses() {
	for machine in virt,virtualization=on virt; do
		boot "build/$1.elf" "$machine"
		[ "$status" -eq 0 ] || fail "$1 on $machine: QEMU status $status, printed '$out'"
		address=$(sed -n 's/^[a-z]* next at \(0x[0-9a-f]*\)$/\1/p' build/out)
		[ -n "$address" ] || fail "$1 on $machine: the allowed access failed: '$out'"
		# The stack grows down, so it overflows just under the address.
		[ "$1" != overflow_stack ] || address='0xffffff80407ff[0-9a-f]\{3\}'
		matches "Marrow kernel started|[a-z]* next at 0x[0-9a-f]*|\
Exception: $2 at \($address\), by the instruction at \(0x[0-9a-f]*\)|\
Exception at vector 0x0000000000000004, ESR 0x00000000$3, ELR \2, FAR \1" ||
			fail "$1 on $machine printed '$out'"
	done
	echo "ok: $1 was refused at EL2 and EL1 starts: '$(sed -n 's/^Exception: //p' build/out)'"
}

# Exception class 0x25 is a data access and 0x21 running code. Fault status 0e is
# permission at level 2, 0d at level 1; 04 to 06 is unmapped at levels 0 to 2. Bit
# 6 is a write.
for test; do
	case $test in
	write_code | write_constants) refuses "$test" "write to read-only memory" 9600004e ;;
	run_data | run_constants) refuses "$test" "running memory that is not code" 8600000e ;;
	run_devices) refuses "$test" "running memory that is not code" 8600000d ;;
	overflow_stack) refuses "$test" "stack overflow" 96000046 ;;
	read_unmapped) refuses "$test" "read from unmapped memory" 96000006 ;;
	read_user_half) refuses "$test" "read from unmapped memory" 96000004 ;;
	*) fail "no check for $test" ;;
	esac
done

for machine in virt,virtualization=on virt; do
	boot build/keep_registers.elf "$machine"
	[ "$status" -eq 0 ] && printed "Marrow kernel started
Registers kept through 5 ticks" || fail "keep_registers on $machine: status $status, printed '$out'"
done
echo "ok: at EL2 and EL1 starts, '${out##*
}'"
