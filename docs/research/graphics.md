# Blood graphics in the virtual machine

Tested on 23 December 2026 for [ticket 002](../tickets/completed/002-test-blood-graphics-in-the-virtual-machine.md).

## Result

Blood can draw the whole layout on Linux: menu bar, Dock, app windows and a lane that slides over them. With no GPU in the VM, the CPU draws every pixel.

Every case below ran with the menu bar and Dock on screen, three times for four seconds each. The window fills the space between them. "All" adds up every program: the window, any panel over it, the bar, the Dock and labwc. A range runs from the lowest of the three results to the highest.

| What moves | Median frame | 95th percentile | Frames per second | CPU: window | CPU: all, of 600% |
| --- | --- | --- | --- | --- | --- |
| A list in the window, 1280x800 | 17 ms | 19 ms | 58 to 59 | 232 to 251% | 237 to 257% |
| The same, with a translucent row in the window | 17 ms | 18 to 21 ms | 58 | 274 to 311% | 280 to 318% |
| The same, with a translucent panel over the window | 17 ms | 18 to 20 ms | 58 to 59 | 228 to 269% | 234 to 279% |
| The lane sliding over a still window | 17 to 18 ms | 20 to 22 ms | 56 | 2 to 3% | 43 to 63% |
| A list in the window, 2560x1600 at 2x | 26 to 27 ms | 27 to 31 ms | 36 to 38 | 550 to 561% | 556 to 567% |
| The same, with a translucent row, 2x | 31 to 32 ms | 35 to 39 ms | 30 to 32 | 560 to 564% | 566 to 570% |
| The same, with a translucent panel over it, 2x | 26 to 27 ms | 28 to 31 ms | 36 to 38 | 549 to 552% | 559 to 561% |
| The lane sliding over a still window, 2x | 18 to 19 ms | 21 ms | 53 to 54 | 2% | 102 to 103% |

At 1x the screen refresh sets the limit. At 2x a window that redraws completely is limited by the CPU, and the lane still draws more than 50 frames a second, because nothing else is redrawn.

A translucent row inside the window slows it down at 2x. The three runs did not detect a slowdown from a translucent panel over the window: its ranges overlap those of the plain window in every column. A small cost could still be there.

All frame numbers here are for the program that moves, measured when it hands each frame to labwc. They do not show how long labwc then takes to put it on a real screen.

![The menu bar, Dock and test window under labwc](graphics/labwc-1x.png)

## Layout

labwc places everything the chosen design needs. The menu bar floats 10 px from the top and the Dock is centred at the bottom. Both reserve their space, and a maximised window fits between them. The lane opens over the window on the right and reaches down beside the Dock. For that it has to ignore the space the Dock reserves (`exclusive_zone: -1`).

The script finds the lane's exact edges and takes 12 pictures while it moves. It fails if anything outside the lane changed in any of them, or if the lane is in the wrong place or has a damaged row or corner.

![The lane open over a maximised window, with the bar and Dock in place](graphics/labwc-layout.png)

A panel's distance from the screen edge is fixed when it opens. So the lane is a panel that stays still, and its content slides inside it.

labwc draws the title bar in both pictures. A Blood app cannot put its own controls there.

## Limits for the design

- **No live blur.** Blood's Linux renderer has no blur. The `frost` setting works only in its macOS renderer. On Linux it gives plain translucency.
- **A glass look is still possible over the wallpaper.** The menu bar and Dock can draw a copy of the wallpaper that was blurred ahead of time. Windows passing underneath would not show through.
- **Never animate the whole screen at 2x.** Move small areas, for 200 ms or less, and have a version without motion.
- **Use 1x or a smaller 2x screen in the VM** until it has GPU acceleration.

## Problems found in Blood

1. **The interface package does not build as a dependency on Linux.** The compiler blocks inline assembly in downloaded packages, and `pkg/ui/linux` uses it to name the libraries it links. It does build inside a Blood source checkout. [ADR 0006](../adr/0006-pin-blood.md) covers what we do about it.
2. **Menu bar panels are not in release 0.0.19.** `Window.open_layer` is on the main branch only.
3. **Translucent panels are too bright. Fixed in ticket 004.** Blood applied transparency in linear light, and the compositor expects it in encoded colour. A 72% panel of `#F5F6F7` over black should be `#B0B1B2` and showed as `#D4D5D6`. The same happened at the smooth edge of a round corner. [vm/blood.patch](../../vm/blood.patch) makes Blood mix encoded colours, as a browser does, and stops a shadow at the edge of its box so that it no longer darkens a translucent one. `make pictures` compares every point of a translucent panel with the design's colours: flat points are within 1 of 255, and partly covered corner points within 8.
4. **A panel takes presses in its shadow. Fixed in ticket 005.** The menu bar draws its shadow below the strip that it reserves, over the window there. Blood gave the bar the presses in that part too, so the top of a maximised window did not get them. [vm/blood.patch](../../vm/blood.patch) limits a panel at the top to the strip that it reserves. `make pictures` checks what the bar asks the compositor for.
5. **Debian's arm64 system headers trip the package check, but not for us.** Debian links `/usr/include/aarch64-linux-gnu/asm` to files elsewhere, and Blood refuses links that leave their folder. Programs built inside the source checkout, which is how we build, are not affected.

## Kernel

Debian's cloud kernel for arm64 has no graphics support and no virtual input device. The full `linux-image-arm64` kernel has both, and Btrfs. Ticket 001 installs that one.

## Ways to get GPU acceleration

None of these is installed or tested. Each one adds software to the Mac, so the project owner decides.

| Option | Adds to the Mac | Note |
| --- | --- | --- |
| krunkit (libkrun) | krunkit and its libraries | Passes Vulkan through to the Mac's GPU. Lima has a driver for it. |
| UTM | The UTM app | Its QEMU build includes GPU support. Harder to script. |
| Stay on the CPU | Nothing | Enough for the first milestone at 1x. |

I recommend staying on the CPU for now and looking again after ticket 006, when there is a real desktop to time.

## Run it again

The virtual machine from ticket 001 is Debian 13 on arm64 with the full `linux-image-arm64` kernel, 6 CPUs and 6 GB of memory, labwc 0.8.3, Mesa's CPU Vulkan driver, and the wgpu-native and Blood versions in [pins.env](../../vm/pins.env). With it running:

```bash
make graphics
```

This builds the test program from [main.blood](graphics/main.blood) and runs [measure.sh](graphics/measure.sh), which counts the frames each program sends to labwc, reads the CPU use of every program over the same four seconds, and saves a picture of each case. It takes about a minute, or six seconds with `make graphics ONLY=layout`, which checks only the layout. It stops with an error if a case draws nothing, the screen does not change size, or the lane is in the wrong place, looks different while it moves, or disturbs anything outside it. Run it three times with nothing else running before you compare two cases.
