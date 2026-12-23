# Blood's runtime in the kernel

Date: 2026-12-23. Blood 0.0.19, clang, lld and LLVM 19, QEMU's virt machine with a Cortex-A72, on Debian 13 arm64. Run `make kernel` to repeat. Building and testing takes about 10 seconds from nothing. Programs in user mode have [notes of their own](user-mode.md).

Blood builds no bare-metal arm64 code, so the kernel links a static library that Blood builds for Linux arm64 ([ADR 0007](../adr/0007-kernel-copies-linux-calls.md)). Blood code in `kernel/blood/kernel.blood` prints `Blood says 1 + 2 + 3 = 6` after the kernel's first line, then checks that its sums stay right through five timer interrupts. That library brings Blood's whole Linux runtime with it, and the runtime calls the C library. `kernel/libc.c` and `kernel/setjmp.S` supply what it calls.

## What we measured

Before the kernel ran programs:

| | |
| --- | --- |
| Blood library | 884,306 bytes, 28 objects, 1,809 defined symbols |
| C library symbols it still needs after the linker drops unused code | 37 |
| Kernel code | 97,324 bytes, of 318,352 for the whole file |
| Thread-local data | 544 bytes copied, 1,552 bytes cleared |
| Stack used by a boot, with or without a trap | 3,072 of 16,384 bytes |
| Stack used by one timer interrupt | 160 bytes, on the stack of the code it interrupts |
| Heap used | 448 bytes, at most 216 in one request |

The kernel boots at EL2 and at EL1 and prints the same lines. With the linker told to keep only what is called, nothing in `libc.c` is dropped, so the link needs every function in it.

## What Blood's code needs from the machine

- **No FP or SIMD, and no ARMv8.1 atomics.** By default Blood compiles for the build machine's CPU. That kernel had 296 instructions a Cortex-A72 with FP and SIMD off cannot run. `BLOOD_CPU=cortex-a72` uses calls to 11 `__aarch64_*` atomic helpers instead. `BLOOD_CPU=-mgeneral-regs-only` gives no FP or SIMD and makes the atomics plain ARMv8.0 exclusive loads and stores, 188 of them, so the Makefile uses that. `test.sh` checks that no instruction needs more.
- **The MMU on.** Blood's code is not built for strict alignment and it uses exclusive loads and stores. With the MMU off all memory is Device memory, where an unaligned access faults and exclusives are not promised by the architecture. So `start.S` turns the MMU on before any C or Blood runs, with the kernel's RAM as cacheable Normal memory. This does not depend on QEMU being lenient.
- **Thread-local storage.** The runtime keeps its state per thread and finds it through `TPIDR_EL0`. `kernel.ld` reserves the block in `.bss` and `start.S` copies `.tdata` into it. The first copy stays with the constants, read only.
- **New sections.** `.got` (8 bytes), `.tdata`, `.tbss` and `.blood_blame`, which holds the names a trap report prints. The kernel only reads the first four, so they lie with the constants. The linker script places each one and stops the link if any other appears. There is no `.init_array`.

## Supplied functions

"Called" means a boot or the trap test runs it. A function that is linked but never called stops the machine with `Blood runtime called <name>`, so a wrong guess shows up as a failure, not as a made-up success. A boot does not show every mistake in the others, so one test kernel, `c_library`, checks the results that a boot would not.

| Function | Called | What the kernel's version does, and why |
| --- | --- | --- |
| `memcpy`, `memmove`, `memset` | `memmove` | Real byte loops. The library calls them for copies. |
| `_setjmp`, `_longjmp` | `_setjmp`; `_longjmp` on a trap | Assembly, because C cannot save its own registers. Every Blood `@export` calls `_setjmp`, and a trap calls `_longjmp` to make the export return. |
| `snprintf` | On a trap | Formats the trap message. Handles only `%s`, `%.*s`, `%d` and `%llu`, the formats Blood's trap handler uses, and stops on any other. C, because Blood cannot define a variadic C function. |
| `dlsym` | Yes | Always finds nothing: there is no loader. The runtime looks for optional glibc and sanitiser symbols. |
| `getauxval` | Yes | Returns 0 and sets `ENOENT`: no loader passes an auxiliary vector. For `AT_SECURE`, which the runtime asks for, 0 is the answer and no error: the kernel is not set-user-ID. |
| `open` | Yes | Fails with `ENOENT`: there are no files. The runtime tries `/proc/self/environ` for its settings and carries on without them. |
| `__errno_location` | Yes | One `errno` for the kernel's one thread. |
| `syscall` | Yes | Only futex. A wake wakes nobody, because there is one thread. A wait whose value has changed fails with `EAGAIN`; any other wait could never end, so it stops the machine, as does any other call, futex operation or flag. The boot makes one wake. |
| `pthread_key_create`, `pthread_setspecific` | Yes | The runtime makes a key so that its destructor runs when a thread exits. The kernel's thread never exits and nothing reads the key back, so these keep nothing. |
| `malloc` | Yes | Hands out 16-byte aligned memory from a 64 KiB array in `.bss` and never takes it back. Asking for 0 bytes gives an address of its own. Fails with `ENOMEM` when full. |
| `mmap` | Yes | Fails with `ENOMEM`: there is no virtual memory to hand out. The runtime then allocates with `malloc`. |
| `environ` | Data | An empty environment. |
| `_exit`, `atexit`, `calloc`, `close`, `dprintf`, `fcntl`, `free`, `fstat`, `getpagesize`, `getpid`, `getppid`, `madvise`, `mprotect`, `munmap`, `posix_memalign`, `pthread_atfork`, `pthread_self`, `read`, `realloc`, `sched_yield`, `write` | No | Stop the machine and name themselves. |

`serial_write` and `serial_send` in `main.c` and `timer_ticks` in `timer.c` are not part of the C library. They are the `Serial` and `Timer` services the Blood code calls, in C because Blood has no volatile memory access and cannot drive devices itself.

## Memory

An arm64 address space has two halves. The kernel half starts at `0xffffff8000000000` and shows physical address `p` at that number plus `p`. The number is set once, as `KERNEL_BASE` in the `Makefile`. The user half starts at 0 and is empty except while [a program](user-mode.md) runs.

| Physical address | Holds | Kernel may |
| --- | --- | --- |
| 0 to 1 GiB | Devices | read, write |
| `0x40000000` | QEMU's device tree | nothing: unmapped |
| `0x40200000` | Code | read, run |
| `0x40400000` | Constants and the translation tables | read |
| `0x40600000` | Guard under the stack | nothing: unmapped |
| `0x40800000` | Stack and data | read, write |
| `0x41000000` | The program's memory, 16 MiB | read, write |

- Each row after the first is one 2 MiB block, but the program's memory is eight. The link stops if a part outgrows its block. The rest of RAM is unmapped.
- The kernel half's tables are constants in the kernel file, so the kernel cannot change its own permissions by a stray write. Nothing changes a live entry there, so there is no break-before-make to do. The user half's tables are data. They change only while the program is stopped, and the whole TLB is dropped before it goes on.
- Once the MMU is on, nothing is both writable and runnable, not even through the second mapping that start-up uses for a moment. Before that, the first instructions of a boot run with no permissions at all. Two things say so for the stack and data: their table entry, and the `WXN` bit, which makes the CPU refuse to run anything writable whatever the tables say. The tests cannot tell which of the two refused.
- QEMU works with any memory type, but hardware does not. So each boot asks the CPU which type the tables give the serial port and the kernel's code, and stops if either is wrong.
- For a few instructions both halves use the same tables, because the code that turns the MMU on still runs at physical addresses. After the jump to the kernel half, `EPD0` empties the user half and the TLB is cleared.

## Exceptions

An exception prints its cause in words with the address, then the raw registers, and powers the machine off:

```
Exception: write to read-only memory at 0xffffff8040200000, by the instruction at 0xffffff804020041c
Exception at vector 0x0000000000000004, ESR 0x000000009600004e, ELR 0xffffff804020041c, FAR 0xffffff8040200000
```

The report starts again at the top of the stack, because a full stack may be the cause. It is C, not Blood: the exception may have stopped Blood code half way through a change to its own state.

`test.sh` boots one kernel for each access that must be refused. Each kernel first makes a similar access that must work, and prints the address it will use next.

## Timer interrupt

The CPU's virtual timer interrupts 100 times a second, through the GICv2 of QEMU's virt machine. The virtual timer needs no permission from EL2, so it works the same from both starts.

An interrupt can arrive in the middle of any Blood code. Blood's runtime keeps its state in thread-local storage, which can be half changed at that moment. So the handler calls no Blood and no `libc.c`, and leaves `TPIDR_EL0` alone. It counts a tick, sets the next one and returns. `test.sh` checks what `timer.c` calls.

The entry code saves `x0` to `x18` and `x30`. C code keeps `x19` to `x29`. FP and SIMD registers need no saving, because the kernel uses none and only one program runs at a time. Blood code sees ticks only by asking for the count.

## When Blood fails

Inside an export a trap does not end the program: the export returns 0 and the runtime keeps a code and a message. `kernel_main` checks `blood_last_trap_code()`, prints `Blood failed: ` and the message, and powers the machine off. For an index out of range the line is:

```
Blood failed: trap: bounds_check in kernel:kernel.blood_main at kernel.blood:48: index 3 out of bounds for len 3
```

If the export returns the wrong item without a trap, `kernel_main` says so.

`test.sh` boots a kernel built to make that trap and requires this line and that QEMU ends by itself. A trap outside an export would call `dprintf` and then `_exit`, which stop the machine with `Blood runtime called dprintf`.

## Limits

- The kernel maps only its own blocks and the program's memory. It cannot use the rest of RAM yet.
- An exception before the MMU is on is not reported, because the exception table is at a kernel half address.
- QEMU cannot show a missing TLB or cache step. Those steps follow the Arm rules, but no test here can prove them.
- The timer needs a GICv2. `test.sh` asks QEMU for one.
- Blood's own allocator accepts only addresses below 2^48, and kernel half addresses are above that. It uses `malloc` while `mmap` fails. A real `mmap` must take this into account.
- Freed memory is never reused. Blood code that allocates much more in one export, or that calls `free`, `realloc` or `calloc`, will stop the machine until the allocator is real.
- Everything assumes one thread on one CPU. More threads need real futexes, thread keys and one thread-local block per thread.
- The runtime is the one Blood ships for Linux programs, and it still looks for files, settings and loader symbols at start-up. These calls only fail quietly because the answers above are the ones Linux gives when something is absent.
