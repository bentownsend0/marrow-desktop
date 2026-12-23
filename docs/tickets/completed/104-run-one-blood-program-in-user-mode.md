# 104: Run one Blood program in user mode

Track: Kernel  
Needs: 103  
Reviews: Code, security

## Why

This is the kernel milestone.

## Do

- Build a small static Blood program with the pinned compiler. Record every system call it makes on Linux from start to exit, and what its file needs from a loader.
- If that list is too long for one session, split this ticket before writing code.
- Load the program and support the recorded calls.
- Compare its output and exit code on Linux and on the kernel.

## Done when

- [x] The recorded list is in `docs/research/`.
- [x] The same file prints the same line and exits with the same code on both. The kernel stops a program after 5 seconds, and the test fails if QEMU has not ended after 10.
- [x] The program cannot read or write kernel memory.
