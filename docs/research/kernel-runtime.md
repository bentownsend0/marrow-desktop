# Blood's runtime in the kernel

Date: 2026-12-23. Blood 0.0.19, clang, lld and LLVM 19, QEMU's virt machine with a Cortex-A72, on Debian 13 arm64. Run `make kernel` to repeat. The test takes about 5 seconds from a clean build.

Blood builds no bare-metal arm64 code, so the kernel links a static library that Blood builds for Linux arm64 ([ADR 0007](../adr/0007-kernel-copies-linux-calls.md)). Blood code in `kernel/blood/kernel.blood` prints `Blood says 1 + 2 + 3 = 6` after the kernel's first line. That library brings Blood's whole Linux runtime with it, and the runtime calls the C library. `kernel/libc.c` and `kernel/setjmp.S` supply what it calls.

## What we measured

| | |
| --- | --- |
| Blood library | 880,656 bytes, 28 objects, 1,798 defined symbols |
| C library symbols it still needs after the linker drops unused code | 37 |
| Kernel code | 96,492 bytes, of 217,032 for the whole file |
| Thread-local data | 544 bytes copied, 1,552 bytes cleared |
| Stack used by a boot, with or without a trap | 3,008 of 16,384 bytes |
| Heap used | 448 bytes, at most 216 in one request |

The kernel boots at EL2 and at EL1 and prints both lines. With the linker told to keep only what is called, nothing in `libc.c` is dropped, so the link needs every function in it.

## What Blood's code needs from the machine

- **No FP or SIMD, and no ARMv8.1 atomics.** By default Blood compiles for the build machine's CPU. That kernel had 296 instructions a Cortex-A72 with FP and SIMD off cannot run. `BLOOD_CPU=cortex-a72` uses calls to 11 `__aarch64_*` atomic helpers instead. `BLOOD_CPU=-mgeneral-regs-only` gives no FP or SIMD and makes the atomics plain ARMv8.0 exclusive loads and stores, 188 of them, so the Makefile uses that. `test.sh` checks that no instruction needs more.
- **The MMU on.** Blood's code is not built for strict alignment and it uses exclusive loads and stores. With the MMU off all memory is Device memory, where an unaligned access faults and exclusives are not promised by the architecture. So `start.S` maps the first 2 GiB one to one: devices as Device memory that cannot run code, RAM as cacheable Normal memory. This does not depend on QEMU being lenient.
- **Thread-local storage.** The runtime keeps its state per thread and finds it through `TPIDR_EL0`. `kernel.ld` reserves the block in `.bss` and `start.S` copies `.tdata` into it.
- **New sections.** `.got` (8 bytes), `.tdata`, `.tbss` and `.blood_blame`, which holds the names a trap report prints. The linker script places each one and stops the link if any other appears. There is no `.init_array`.

## Supplied functions

"Called" means a boot or the trap test runs it. A function that is linked but never called stops the machine with `Blood runtime called <name>`, so a wrong guess shows up as a failure, not as a made-up success.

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

`serial_write` in `main.c` is not part of the C library. It is the `Serial` service the Blood code calls, in C because Blood has no volatile memory access and cannot drive the serial port itself.

## When Blood fails

Inside an export a trap does not end the program: the export returns 0 and the runtime keeps a code and a message. `kernel_main` checks `blood_last_trap_code()`, prints `Blood failed: ` and the message, and powers the machine off. For an index out of range the line is:

```
Blood failed: trap: bounds_check in kernel:kernel.blood_main at kernel.blood:18: index 3 out of bounds for len 3
```

If the export returns the wrong item without a trap, `kernel_main` says so.

`test.sh` boots a kernel built to make that trap and requires this line and that QEMU ends by itself. A trap outside an export would call `dprintf` and then `_exit`, which stop the machine with `Blood runtime called dprintf`.

## Limits

- RAM is one 1 GiB block that EL1 may write and run, so nothing refuses a write to code while the kernel runs. The ELF file still has no segment that is both. Ticket 103 adds separate kernel and user memory.
- Freed memory is never reused. Blood code that allocates much more, or that calls `free`, `realloc` or `calloc`, will stop the machine until the allocator is real.
- Everything assumes one thread on one CPU. More threads need real futexes, thread keys and one thread-local block per thread.
- The runtime is the one Blood ships for Linux programs, and it still looks for files, settings and loader symbols at start-up. These calls only fail quietly because the answers above are the ones Linux gives when something is absent.
