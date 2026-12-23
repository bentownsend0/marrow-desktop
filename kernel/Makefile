# Builds the kernel for QEMU's virt machine and tests it on Linux arm64.
# Debian packages: clang-19 lld-19 llvm-19 make qemu-system-arm. Blood is the version in vm/pins.env.

CC := clang-19
LD := ld.lld-19
# The kernel sees physical address p at KERNEL_BASE + p. This is the lowest
# 39-bit address in the kernel's half of the address space.
KERNEL_BASE := 0xffffff8000000000
# -mgeneral-regs-only keeps the compiler off FP and SIMD, which the kernel
# leaves disabled.
CFLAGS := --target=aarch64-none-elf -std=c11 -O2 -ffreestanding -fno-pic \
	-mgeneral-regs-only -DKERNEL_BASE=$(KERNEL_BASE) -Wall -Wextra -Werror
LDFLAGS := -nostdlib -static --fatal-warnings --gc-sections \
	--orphan-handling=error --defsym KERNEL_BASE=$(KERNEL_BASE) -T kernel.ld
# Blood builds no bare-metal arm64 code yet (ADR 0007), so build a Linux library
# and supply what its runtime calls in libc.c and setjmp.S. BLOOD_CPU keeps it
# off FP, SIMD and the newer atomic instructions as well; without it Blood
# targets the build machine's CPU.
BLOOD := BLOOD_CC=clang-19 BLOOD_CPU=-mgeneral-regs-only blood

all: build/kernel.elf

# Functions in tests.c. Each becomes a kernel that runs it instead of Blood.
REFUSED := write_code write_constants run_data run_constants run_devices \
	overflow_stack read_unmapped read_user_half
TESTS := $(REFUSED) keep_registers c_library name_bus_errors

test: build/kernel.elf build/fault.elf build/hang.elf build/panic.elf \
	$(TESTS:%=build/%.elf)
	./test.sh $(REFUSED)

clean:
	rm -rf build blood/.blood

build:
	mkdir -p build

build/start.o: start.S Makefile | build
	$(CC) $(CFLAGS) -c -o $@ start.S

build/setjmp.o: setjmp.S Makefile | build
	$(CC) $(CFLAGS) -c -o $@ setjmp.S

build/libc.o: libc.c Makefile | build
	$(CC) $(CFLAGS) -c -o $@ libc.c

build/timer.o: timer.c Makefile | build
	$(CC) $(CFLAGS) -c -o $@ timer.c

build/registers.o: registers.S Makefile | build
	$(CC) $(CFLAGS) -c -o $@ registers.S

# Blood finds the package's files itself, so ask it every time.
build/libblood.a: always | build
	cd blood && $(BLOOD) build . --emit staticlib --target linux-arm64 -o ../$@

build/kernel.o: main.c Makefile | build
	$(CC) $(CFLAGS) -c -o $@ main.c

# Test builds that must fail: one faults, one prints nothing, one makes
# Blood trap.
build/fault.o: main.c Makefile | build
	$(CC) $(CFLAGS) -DTEST_FAULT -c -o $@ main.c

build/hang.o: main.c Makefile | build
	$(CC) $(CFLAGS) -DTEST_HANG -c -o $@ main.c

build/panic.o: main.c Makefile | build
	$(CC) $(CFLAGS) -DTEST_BLOOD_PANIC -c -o $@ main.c

$(TESTS:%=build/%.o): build/%.o: main.c tests.c Makefile | build
	$(CC) $(CFLAGS) -DTEST=$* -c -o $@ main.c

# Every kernel shares these. The Blood library goes last so that the linker
# takes from it only what the kernel calls.
SHARED := build/start.o build/setjmp.o build/libc.o build/timer.o build/libblood.a

$(TESTS:%=build/%.elf): build/registers.o

build/%.elf: build/%.o $(SHARED) kernel.ld Makefile
	$(LD) $(LDFLAGS) -o $@ $(filter %.o %.a,$^)

.PHONY: all test clean always
