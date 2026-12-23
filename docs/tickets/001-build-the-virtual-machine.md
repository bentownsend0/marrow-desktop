# 001: Build the virtual machine

Track: Desktop  
Needs: nothing  
Reviews: Code, security

## Why

Everything else runs inside it.

## Do

- Add a Lima configuration for Debian 13 on arm64 with pinned package sources. Install the full `linux-image-arm64` kernel: the cloud kernel has no graphics or virtual input device ([graphics test](../research/graphics.md)).
- Share no folders, keys or SSH agent with the Mac. Create the test files inside the virtual machine.
- Install the pinned Blood compiler and wgpu-native, checking their checksums.
- Fetch the pinned Blood source commit and build our programs inside it ([ADR 0006](../adr/0006-pin-blood.md)).
- Find out whether Debian's linked arm64 headers still trip Blood's package check there ([graphics test](../research/graphics.md)).
- Put the person's home on Btrfs, so later tickets can take snapshots of it.
- Start labwc automatically and add `make vm`, `make run` and `make shot` (saves a screenshot).
- Bring the two [isolation](../research/isolation.md) scripts and the graphics script up to date with this machine.

## Done when

- [ ] `make vm` works from a clean checkout on the development Mac.
- [ ] `make shot` writes a PNG of the running desktop.
- [ ] A wrong checksum stops the build.
- [ ] A snapshot of the person's home can be made and removed.
- [ ] A check inside the virtual machine finds no Mac folder and no forwarded SSH agent.
- [ ] The running kernel has the virtual input device, and the isolation scripts pass on this machine.
- [ ] The SSH server accepts only the development key, with agent forwarding off. The check reads the settings in force and not just the file.
- [ ] A second account can neither take a picture of the desktop nor read one that `make shot` saved.
