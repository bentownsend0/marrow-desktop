# 102: Run Blood code in the kernel

Track: Kernel  
Needs: 101  
Reviews: Code, security

## Why

This is the first point where Blood runs with no operating system beneath it.

## Do

- Build a Blood static library for Linux arm64 and link it into the kernel.
- Supply only the C functions Blood's runtime asks for.
- Print a line from Blood.

## Done when

- [ ] The list of supplied functions is documented with a reason for each.
- [ ] A Blood failure prints a message and stops the machine.
