# 0007: The kernel copies a small part of Linux's interface

Status: Accepted, 23 December 2026

## Context

The kernel track needs user programs to run. Designing our own system calls would mean porting Blood's runtime to them. Blood already builds programs for Linux on arm64.

Blood cannot yet build a bare-metal arm64 program. An open pull request adds this for x86-64 only and still leaves 16 C library functions for the kernel to supply. Blood code cannot contain assembly. C files built alongside it can, but Blood refuses them in downloaded packages ([0006](0006-pin-blood.md)). The kernel's own C and assembly live in this repository, so that limit does not apply.

## Decision

The kernel runs on arm64 in QEMU's `virt` machine and uses Linux's arm64 system call numbers and meanings. It adds calls one at a time, only when a test program needs one.

A small C and assembly layer handles boot, exceptions and the C functions that Blood's runtime expects. Everything above that is Blood, built as a static library.

The milestone is one unmodified, statically linked Blood program that prints a line and exits.

## Consequences

- The same program can be run on Linux and on our kernel, and the results compared.
- We inherit Linux's design choices, including the awkward ones.
- The C and assembly layer is unsafe code. Keep it small, and review every change to it.
- Better bare-metal support in Blood would let us delete part of that layer. Check at each Blood upgrade.
