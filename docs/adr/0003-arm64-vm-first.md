# 0003: arm64 virtual machine first, real hardware second

Status: Accepted, 23 December 2026

## Context

Marrow should run on real hardware eventually. Development happens on an Apple silicon Mac, where arm64 virtual machines run at close to native speed and x86-64 ones are emulated. Blood publishes a Linux arm64 build.

## Decision

The first target is an arm64 virtual machine on the development Mac, managed with Lima. One command must build it from a clean checkout.

Choose the first real machine after the desktop milestone. Until then, keep machine-specific settings in one place and avoid anything that only works in a virtual machine.

## Consequences

- The CPU draws the virtual machine's graphics. That gives 58 frames a second at 1x and 30 to 37 at 2x when a full window redraws. See the [graphics test](../research/graphics.md) for the limits this puts on the design.
- We will not learn about Wi-Fi, sleep, battery or touchpads until the hardware step.
- An x86-64 machine will need a second build. Blood supports it, but nothing here will have been tested on it.
