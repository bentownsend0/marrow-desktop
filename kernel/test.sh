#!/bin/sh
# Boots the kernel in QEMU and checks the lines it prints, all but the first by
# Blood code. Also checks that the test fails for a kernel that faults, for one
# that prints nothing and for one whose Blood code traps. Then boots a kernel for
# each access the kernel must refuse, named in the arguments, and one that checks
# registers across interrupts and the interrupts themselves. Last come programs: the
# same files run here, on Linux, and must do the same in the kernel.
# Run by `make test`, which builds all the kernels first.
set -eu
cd "$(dirname "$0")"

BLOOD_LINE="Blood says 1 + 2 + 3 = 6"
LIMIT=10 # seconds; a boot takes about one

fail() {
	echo "FAIL: $*"
	exit 1
}

# What the kernel must print for a program that runs with the same arguments here.
# Command substitution drops the last line end, and every program here prints one.
on_linux() {
	linux_status=0
	linux=$(timeout "$LIMIT" "$@" </dev/null) || linux_status=$?
	[ "$linux_status" -ne 124 ] || fail "$* did not exit on Linux"
	printf '%s\nThe program exited with %s' "$linux" "$linux_status"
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

HELLO=$(on_linux build/hello)
[ "$HELLO" = "Hello from a Blood program
The program exited with 7" ] || fail "on Linux: '$HELLO'"
LINE="Marrow kernel started
$BLOOD_LINE
Blood's sums were the same through 5 ticks
$HELLO"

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
for f in build/start.o build/setjmp.o build/libc.o build/user.o build/user_run.o build/kernel.o; do
	! grep -q "Blood says" "$f" || fail "$f holds the Blood line"
done
grep -q "Blood says" build/libblood.a || fail "the Blood library lacks the Blood line"
! grep -q "$BLOOD_LINE" build/kernel.elf || fail "build/kernel.elf holds the whole Blood line"
echo "ok: only the Blood library holds the Blood line, and only in part"

# The kernel leaves FP and SIMD off, and QEMU's Cortex-A72 is ARMv8.0, so
# none of their instructions may appear. Disassembling without them prints
# any such instruction as unknown. Only user_clear_vectors may, for programs, and
# those may use FP and SIMD but nothing newer.
llvm-objdump-19 -d --mcpu=cortex-a72 --mattr=-fp-armv8,-neon build/kernel.elf |
	sed '/<user_clear_vectors>:$/,/^$/d' >build/kernel.dis
grep -q "<blood_main>:" build/kernel.dis || fail "the disassembly lacks the Blood code"
unknown=$(grep -c "<unknown>" build/kernel.dis || true)
[ "$unknown" -eq 0 ] || fail "$unknown instructions need FP, SIMD or more than a Cortex-A72"
llvm-objdump-19 -d --mcpu=cortex-a72 build/hello >build/hello.dis
grep -q "section .text:" build/hello.dis || fail "the disassembly lacks the program"
! grep -q "<unknown>" build/hello.dis || fail "the program needs more than a Cortex-A72"
echo "ok: no instruction needs more than a Cortex-A72, or FP or SIMD in the kernel"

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

boot build/full_serial_port.elf virt
[ "$status" -eq 0 ] && printed "Marrow kernel started
A full serial port does not hold the kernel" || fail "the serial port test printed '$out', QEMU status $status"
echo "ok: ${out##*
}"

LIMIT=3
passes build/hang.elf && fail "the silent kernel passed"
[ "$status" -eq 124 ] || fail "the silent kernel ended with status $status"
[ ! -s build/out ] || fail "the silent kernel printed '$out'"
echo "ok: the silent kernel failed at the $LIMIT second limit"
LIMIT=10

passes build/panic.elf && fail "the kernel whose Blood code traps passed"
[ "$status" -eq 0 ] || fail "the trapping kernel ended with status $status"
case $out in
"${LINE%"
$HELLO"}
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

# Leaves what the programs kernel printed for the case $1 in build/out and $out.
section() {
	sed -n "/^Test $1\$/,/^Test /{/^Test /!p;}" build/programs >build/out
	out=$(tr '\0' '?' <build/out)
	checked=$((checked + 1))
}

# The program must be stopped at the access it named, and the report must say it was
# the program. $2 is the cause and $3 the low half of ESR. Vector 8 is an exception
# in a program.
stopped() {
	section "$1"
	matches "[a-z]* next at \(0x[0-9a-f]*\)|\
The program was stopped: $2 at \1, by the instruction at \(0x[0-9a-f]*\)|\
Exception at vector 0x0000000000000008, ESR 0x00000000$3, ELR \2, FAR \1" ||
		fail "$1 on $machine printed '$out'"
}

# The same for an instruction that only the kernel may use, which has no address.
forbidden() {
	section "$1"
	matches "[a-z]* next at 0x0*|\
The program was stopped: $2, by the instruction at \(0x[0-9a-f]*\)|\
Exception at vector 0x0000000000000008, ESR 0x00000000$3, ELR \1, FAR 0x[0-9a-f]*" ||
		fail "$1 on $machine printed '$out'"
}

# The kernel must name the call that it does not support.
unsupported() {
	section "$1"
	matches "call next at 0x[0-9a-f]*|The program was stopped: system call $2" ||
		fail "$1 on $machine printed '$out'"
}

# Exception class 0x24 is a data access by a program and 0x20 running code, 0x18 a
# system register and 0 an instruction that does not exist at EL0. Fault status 0f is
# permission at level 3 and 0e at level 2, 07 is unmapped at level 3 and 06 at level 2.
for machine in virt,virtualization=on virt; do
	boot build/programs.elf "$machine"
	[ "$status" -eq 0 ] || fail "programs on $machine: QEMU status $status, printed '$out'"
	cp build/out build/programs
	checked=0
	for test in clean keeps bad_pointers memory; do
		section "$test"
		expected=$(on_linux build/attack "$test")
		[ "$expected" = "ok
The program exited with 0" ] || fail "$test on Linux: '$expected'"
		[ "$test" != clean ] || expected="$expected
$expected" # it runs twice, also after a program that filled every register
		printed "$expected" || fail "$test on $machine printed '$out'"
	done
	section past_the_end
	printed "ok
The program exited with 0" || fail "past_the_end on $machine printed '$out'"
	stopped read_kernel "read from kernel memory" 9200000e
	stopped write_kernel "write to kernel memory" 9200004e
	stopped run_kernel "running kernel memory" 8200000e
	stopped read_device "read from kernel memory" 9200000d
	stopped read_unmapped_kernel "read from kernel memory" 92000006
	stopped read_null "read from unmapped memory" 92000007
	stopped read_past_the_end "read from unmapped memory" 92000006
	stopped read_returned "read from unmapped memory" 92000007
	stopped overflow_stack "write to unmapped memory" 92000047
	stopped write_code "write to read-only memory" 9200004f
	stopped write_constant "write to read-only memory" 9200004f
	stopped run_constant "running memory that is not code" 8200000f
	stopped run_data "running memory that is not code" 8200000f
	stopped run_stack "running memory that is not code" 8200000f
	forbidden mask_interrupts "privileged instruction" "6[0-9a-f]\{7\}"
	forbidden stop_timer "privileged instruction" "6[0-9a-f]\{7\}"
	forbidden change_tables "unknown instruction" 02000000
	unsupported unknown_call "172 is not supported with 1, 2, 3, 4, 5, 6"
	unsupported unknown_use "222 is not supported with 0, 4096, 7, 34, 18446744073709551615, 0"
	most=18446744073709551615
	unsupported unknown_longest "4294967295 is not supported with $most, $most, $most, $most, $most, $most"
	section endless
	matches "loop next at 0x0*|The program was stopped: it ran for too long" ||
		fail "endless on $machine printed '$out'"
	section endless_calls
	matches "##*The program was stopped: it ran for too long" ||
		fail "endless_calls on $machine printed '$(tr -s '#' <build/out)'"
	# `clean` runs twice, and the last section is the kernel itself.
	[ "$(grep -c "^Test " build/programs)" -eq $((checked + 2)) ] ||
		fail "a program in tests.c has no check here"
	sed '1,/^Test end$/d' build/programs >build/out
	printed "$HELLO
The timer still runs" || fail "after the programs, the kernel on $machine printed '$(cat build/out)'"
done
echo "ok: at EL2 and EL1 starts, a hostile program changed nothing in the kernel, was
stopped at each access it may not make or when it ran for too long, and got the same
answers as on Linux"
