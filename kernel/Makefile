# Builds the kernel for QEMU's virt machine and tests it on Linux arm64.
# Debian packages: clang-19 lld-19 llvm-19 make qemu-system-arm

CC := clang-19
LD := ld.lld-19
# With the MMU off all memory is Device memory, where unaligned access faults,
# so -mstrict-align. -mgeneral-regs-only keeps the compiler off FP and SIMD.
CFLAGS := --target=aarch64-none-elf -std=c11 -O2 -ffreestanding -fno-pic \
	-mgeneral-regs-only -mstrict-align -Wall -Wextra -Werror
LDFLAGS := -nostdlib -static --fatal-warnings -T kernel.ld

all: build/kernel.elf

test: build/kernel.elf build/fault.elf build/hang.elf
	./test.sh

clean:
	rm -rf build

build:
	mkdir -p build

build/start.o: start.S Makefile | build
	$(CC) $(CFLAGS) -c -o $@ start.S

build/kernel.o: main.c Makefile | build
	$(CC) $(CFLAGS) -c -o $@ main.c

# Test builds that must fail: one faults, one prints nothing.
build/fault.o: main.c Makefile | build
	$(CC) $(CFLAGS) -DTEST_FAULT -c -o $@ main.c

build/hang.o: main.c Makefile | build
	$(CC) $(CFLAGS) -DTEST_HANG -c -o $@ main.c

build/%.elf: build/start.o build/%.o kernel.ld Makefile
	$(LD) $(LDFLAGS) -o $@ build/start.o build/$*.o

.PHONY: all test clean
