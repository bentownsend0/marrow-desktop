# 002: Test Blood graphics in the virtual machine

Track: Desktop  
Needs: nothing  
Reviews: Code, security

## Why

Blood has never been run on this setup. Its speed limits how much blur and animation the design can use.

## Do

- Run a Blood panel and a Blood window under labwc.
- Measure frame times for a full-screen redraw, a scrolling list and a blurred panel, at 1x and 2x.
- If the CPU is drawing everything, list the ways to get GPU acceleration and what each one installs on the Mac.

## Done when

- [x] Results are in `docs/research/graphics.md` with the commands that produced them.
- [x] There is a clear limit for blur and animation that ticket 004 can use.
