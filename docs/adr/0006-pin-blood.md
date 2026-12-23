# 0006: Pin Blood and upgrade on purpose

Status: Accepted, 23 December 2026

## Context

Blood is pre-alpha. Its repository was created on 12 December 2026, it promises no compatibility before 1.0, and it releases often. Its documentation says the ownership checker still accepts some unsafe programs, and that its cryptography and TLS packages are unaudited.

## Decision

Pin two things in the repository: the compiler release with its checksum, and the commit of the Blood source that supplies the interface package. We start with compiler 0.0.19 and commit `c9f9739`. Upgrades get their own pull request with nothing else in it.

Build our programs inside a checkout of that source. The [graphics test](../research/graphics.md) showed that the interface package does not build on Linux as an ordinary dependency, and that release 0.0.19 lacks menu bar panels. Building inside the checkout fixes both.

Do not use Blood's cryptography or TLS for anything that protects data. Use SSH and the base system instead.

If we need a change to Blood, carry it as a small patch file in this repository with a link to the upstream issue. Do not maintain a fork.

## Consequences

- Builds are repeatable.
- The first build downloads about 265 MB of Blood source.
- Code inside the checkout skips the limits Blood puts on downloaded packages, including the block on C headers that contain assembly. We must trust the pinned commit, so upgrades get a security review.
- Upgrades will sometimes mean rewriting our code.
- Blood's ownership checks do not replace a security review. The control service gets one on every change, along with malformed-input tests.
- If Blood is abandoned, we own a compiler problem. The desktop could stay on the last good release, but it would get no fixes.
