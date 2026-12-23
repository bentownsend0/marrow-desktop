# 0001: Two tracks in one repository, desktop first

Status: Accepted, 23 December 2026

## Context

We want a desktop written in Blood and a kernel written in Blood. The two differ a lot in size and risk. macOS's kernel alone is about 73 MB of C and C++. SerenityOS has had about 1,400 contributors since 2018. A desktop on Linux can show something useful within weeks because Linux already supplies drivers, filesystems and networking.

## Decision

Keep both in this repository. The desktop on Linux is the product. The kernel is a research track that must never block it.

The desktop milestone comes first. The kernel milestone (boot in QEMU and run one Blood program in user mode) comes second.

The two tracks meet at a small set of Linux system calls. See [0007](0007-kernel-copies-linux-calls.md).

## Consequences

- Desktop work can use everything Linux offers without waiting for the kernel.
- The desktop will not run on our kernel for years, if ever. A Wayland compositor and Vulkan drivers need far more of Linux than the kernel milestone provides.
- The tracks share the glossary, the review rules and the pinned Blood version.
