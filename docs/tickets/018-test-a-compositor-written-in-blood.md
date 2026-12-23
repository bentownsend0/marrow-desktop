# 018: Test a compositor written in Blood

Track: Desktop  
Needs: 001  
Reviews: Code, security

## Why

It would move title bars, live blur and input into Blood, and let us protect the approval prompt properly.

## Do

- Call wlroots from Blood with as little C as possible.
- Show one window and move it with the pointer.

## Done when

- [ ] A decision record says whether to replace labwc, with the size of the C layer and frame times as evidence.

Do this after ticket 015, unless ticket 003 or 013 finds that labwc is not enough.
