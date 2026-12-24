# 017: Test malformed input to the control service

Track: Desktop  
Needs: 010  
Reviews: Code, security

## Why

It reads messages from programs we do not trust, in a young language.

## Do

- Use Blood's seeded fuzzing on the message reader, and on the control service as if the message reader had been taken over.
- Take over one message reader in a test and have it send requests, replies and process signals meant for another agent's.
- Limit message size, nesting, waiting time and requests in progress.

## Done when

- [x] A 10-minute run finds no crash, hang or memory growth. `make fuzz` does this.
- [x] The message reader that was taken over reaches only what its own agent can. Ticket 010 added these tests to `vm/check-control.sh`.
- [x] Each crash found becomes a permanent test. There was none. Every `make check` runs a short version of the tests in Blood, and every `make vm-check` one of the live test.
