# 032: Block merging when checks fail

Track: Both  
Needs: 016  
Reviews: Code, security, owner

## Why

GitHub runs the checks on every pull request but does not stop a merge when they fail. It answers 403 to rulesets and branch protection on a private repository with this account's plan.

## Do

- The owner chooses one: pay for GitHub Pro, make the repository public, or leave it as it is and rely on whoever merges to look at the checks.
- For either of the first two, add a ruleset for `main` that requires a pull request and the `check` job.
- Before making the repository public, look through its whole history for anything private.

## Done when

- [ ] The choice is written here.
- [ ] Unless the choice is to leave it, GitHub refuses to merge a pull request with a failing test, and refuses a push straight to `main`.
