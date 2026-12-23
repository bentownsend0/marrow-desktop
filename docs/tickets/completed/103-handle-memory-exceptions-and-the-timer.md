# 103: Handle memory, exceptions and the timer

Track: Kernel  
Needs: 102  
Reviews: Code, security

## Why

User programs need all three.

## Do

- Turn on address translation with separate kernel and user memory.
- Report exceptions with their cause and address.
- Handle a regular timer interrupt.

## Done when

- [x] Tests show a bad kernel access is reported, and a write to read-only memory is refused.
