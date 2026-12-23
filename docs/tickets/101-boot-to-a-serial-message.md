# 101: Boot to a serial message

Track: Kernel  
Needs: nothing  
Reviews: Code, security

## Why

It proves the toolchain and the boot layer.

## Do

- Write the arm64 start-up assembly and linker script for QEMU's `virt` machine.
- Print a line from C over the serial port.
- Add `make kernel` and a test that checks the output.

## Done when

- [ ] The test boots QEMU, reads the line and exits by itself.
