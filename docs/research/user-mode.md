# One Blood program in user mode

Date: 2026-12-23. Blood 0.0.19, clang, lld and LLVM 19, musl from Debian 13, Linux 6.12 on arm64, and QEMU's virt machine with a Cortex-A72. Run `make kernel` to repeat the tests.

`kernel/hello` is a small static Blood program for Linux. It prints `Hello from a Blood program` and exits with 7. The kernel holds that file unchanged, loads it in the user half and answers its system calls with Linux's numbers and meanings ([ADR 0007](../adr/0007-kernel-copies-linux-calls.md)). `test.sh` runs the same file on Linux and requires the same line and exit code.

## How the program is built

`blood build . --target aarch64-linux-musl` with `BLOOD_CPU=-mno-outline-atomics`.

- Blood's static target uses musl, so the build needs Debian's `musl-dev`. We also tried glibc. It needs a wrapper to link statically, makes more calls and leaves relocations for the program to apply to itself.
- Without that `BLOOD_CPU` the file holds 11 instructions that a Cortex-A72 lacks. `test.sh` checks that there are none.

## System calls

Recorded with `strace` in a folder without `/proc`, from start to exit. These are 12 different calls.

| Call | Number | What the program asks for, in order of first use |
| --- | --- | --- |
| `mmap` | 222 | Private, anonymous memory, readable and writable: 856 bytes, 64 KiB, 4 KiB, 2 MiB and 512 KiB. Also one page without access at a fixed address, the start of the heap |
| `set_tid_address` | 96 | The thread's number |
| `sigaltstack` | 132 | A 64 KiB stack for signals |
| `rt_sigprocmask` | 135 | Unblock two signals, block all, then restore |
| `rt_sigaction` | 134 | Handlers for `SIGSEGV`, `SIGBUS`, `SIGILL`, `SIGFPE`, `SIGTRAP` and `SIGABRT` |
| `brk` | 214 | The end of the heap, then 8 KiB more |
| `openat` | 56 | `/proc/self/environ`, read only. The answer is `ENOENT` |
| `futex` | 98 | One private wake, with nobody waiting |
| `munmap` | 215 | 1 MiB, twice |
| `write` | 64 | The line, 27 bytes to standard output |
| `madvise` | 233 | `MADV_DONTNEED` on 16 KiB |
| `exit_group` | 94 | Exit code 7 |

Where `/proc` exists, the program reads that file too, with `read` (63), `fcntl` (25) and `close` (57). The kernel has no files, so it never gets that far.

The list was short enough for one session, so ticket 104 was not split.

## What the file needs from a loader

The file is 136,416 bytes, for fixed addresses, with no relocations and no dynamic loader. It starts at `0x212b40`, in the segment that runs.

| Segment | Offset | Address | Bytes in the file | Bytes in memory | Access |
| --- | --- | --- | --- | --- | --- |
| Load | `0` | `0x200000` | `0x2b34` | `0x2b34` | read |
| Load | `0x2b40` | `0x212b40` | `0x1e03c` | `0x1e03c` | read, run |
| Load | `0x20b80` | `0x240b80` | `0x2b8` | `0x480` | read, write |
| Load | `0x20e38` | `0x250e38` | `0x100` | `0x1a48` | read, write |
| Thread-local data | `0x20b80` | `0x240b80` | `0x218` | `0x251` | read |

- **Alignment.** Load segments are aligned to 64 KiB, so no two share a 4 KiB page. An address and its offset are equal within a page, and the loader refuses a file where they are not. The bytes a segment has only in memory start as 0.
- **Addresses.** Another compiler setting moved the start to `0x400000`, so the loader follows the headers.
- **Thread-local storage.** musl sets it up itself. It finds the segment through the program headers, takes memory with `mmap` and writes `TPIDR_EL0`.
- **Entry stack.** From the stack pointer up: the number of arguments, a pointer to each, 0, the environment, 0, then the auxiliary vector. The stack pointer is a multiple of 16. The kernel gives one argument, the program's name, and an empty environment.
- **Auxiliary vector.** The kernel gives `AT_PHDR`, `AT_PHENT`, `AT_PHNUM`, `AT_PAGESZ`, `AT_HWCAP` (FP and SIMD) and `AT_RANDOM`. musl also looks for user and group numbers and `AT_SECURE`, and takes 0 for a missing one.
- **Registers.** All are 0 at the start. The program uses FP and SIMD, `TPIDR_EL0` and `dc zva`, so these must work at EL0.
- **Program headers.** They are in the first segment, where musl reads them through `AT_PHDR`. The loader refuses a file unless one readable segment holds the whole table, from the file.
- **First instruction.** The loader refuses a file unless it is at a multiple of 4 and all 4 bytes of it are in the part of an executable segment that comes from the file.
- **Other headers.** One asks for the thread-local data to become read only after start-up. musl makes no call for it in a static program. One asks for a stack that cannot run code, which the kernel always gives.

## Memory

A program has 16 MiB of addresses from 0. They are 4 KiB pages of physical memory from `0x41000000`, which the kernel also sees in its own half.

- `program.blood` fills the page table and copies the file. It refuses a file with a segment that is writable and executable, that shares a page with another or that does not fit.
- The stack is 1 MiB at the top, with an unmapped page under it. Nothing is mapped in the first 64 KiB, so a null pointer always faults.
- Every page is cleared before the program gets it.
- The kernel never uses an address from a program as it is. `calls.blood` checks the whole range in the program's page table, then reads or writes the kernel's own view of those bytes. A bad pointer gives `EFAULT`, as on Linux.
- The tables give EL0 no access to the kernel half. While no program runs, `EPD0` empties the user half again.
- Each entry to the program drops the whole TLB, in case a call changed a page. That is slow and simple.

## Running and stopping a program

- `user_run.S` loads every general register before it enters EL0, so none of the kernel's values reach the program. It gives `TPIDR_EL0` to the program and takes it back on the way out, because the kernel's Blood code finds its own thread-local storage there.
- The kernel uses no FP or SIMD, so it does not save those registers. It clears them before each program.
- An interrupt during a program leaves the program first. The kernel then takes the interrupt on its own stack, with its own `TPIDR_EL0`, and goes back.
- A program cannot mask interrupts and has no access to the timer, the counter or the debug and performance registers.
- Each run has a limit, which is 5 seconds for `hello`. The kernel compares it with the CPU's counter before it enters the program, so after every system call and every interrupt. The timer interrupts a program that makes no calls every 10 ms.
- One `write` sends at most 4096 bytes and waits at most 100 ms for the serial port. It then returns how many bytes it sent, or `EIO` if the port took none. Programs must write the rest again, as on Linux. `hello` still printed its line when we set the limit to 5 bytes.
- The other calls do at most as much work as the program has memory. In QEMU, mapping or clearing 12 MiB took less than 30 ms. So a run can pass its limit by one call.
- `program_call` allocates only to print the line for a program's last call. Blood takes back a little memory by itself when an export returns. For more, it calls `free`, which stops the kernel. So a test makes the longest line there can be, and another makes 20,000 calls.

A fault in a program is reported as the program's, and the kernel goes on:

```
The program was stopped: read from kernel memory at 0xffffff80409ffff8, by the instruction at 0x0000000000212584
Exception at vector 0x0000000000000008, ESR 0x000000009200000e, ELR 0x0000000000212584, FAR 0xffffff80409ffff8
```

Vector 8 is an exception in a program. A kernel fault starts with `Exception:` and has vector 4.

A program that reaches its limit gets a shorter line:

```
The program was stopped: it ran for too long
```

A call that is not in the table above stops the program and names itself. So does a use of a listed call that the kernel does not support, such as `mmap` with a file:

```
The program was stopped: system call 172 is not supported with 1, 2, 3, 4, 5, 6
```

## Tests

`kernel/attack.c` is a hostile program with one case for each thing it tries. Each case that must be stopped first makes a similar access that works. The cases that Linux allows also run on Linux and must give the same answers. All run in one boot, and after them the kernel runs `hello` again and waits for another tick.

- Two cases never end. One makes no calls and the other writes without end. Both have a limit of 100 ms, and the test fails if the kernel does not stop them soon after it.
- One case gives every register a value, waits, then makes a system call. The test fails if fewer than 5 interrupts arrived while the program itself ran.
- QEMU always has room for more output, so `full_serial_port` in `tests.c` tests the wait with a port in memory that is full for a while after each byte.

`calls_tests.blood` and `program_tests.blood` run on Linux with `blood test`, which `make kernel` does not do but `make check-fast` does. They use the kernel's own list of calls, with a sink in place of the serial port. They make 30,000 calls with hostile values and load 400 damaged files, and check that nothing traps and that no page outside the program's memory is ever mapped.

## Differences from Linux

- `write` with a buffer that is only partly readable prints nothing and gives `EFAULT`. Linux may write the readable part.
- `write` sends at most 4096 bytes at a time, and gives `EIO` if the serial port takes nothing for 100 ms. Linux waits.
- A program is stopped when it reaches its time limit.
- The loader refuses a file whose program headers or first instruction are not in its memory, as described above. Linux starts it, and the program faults if it uses them.
- `munmap` of addresses above the program's 16 MiB gives `EINVAL`.
- `sigaltstack` and `rt_sigaction` are checked and then forgotten. The kernel sends no signals: a fault stops the program.
- `mmap` with an address but without `MAP_FIXED` stops the program, as does asking `sigaltstack` or `rt_sigaction` for the old setting.
- The stack does not grow.
- Reading the counter, `CTR_EL0` or a CPU identification register stops the program. Linux allows or imitates these.

## Limits

- The bytes behind `AT_RANDOM` come from the CPU's counter. A program can guess them, so they protect no secret.
- One program runs at a time, with one thread.
- QEMU cannot show a missing cache step. The kernel cleans the data cache and empties the instruction cache after it loads code, but no test here can prove that. The same goes for the `"memory"` clobbers that keep the compiler from moving writes past those steps.
- When the program that reads QEMU's serial output stops reading, QEMU itself can block inside the kernel's store to the port, and no limit in the kernel can run then. A real port does not do this.
- The kernel waits without a limit when it prints its own lines, such as the reports above.
- A system error while a program runs stops the machine as a kernel fault. No test makes one.
