# 016: Run checks automatically

Track: Both  
Needs: 001  
Reviews: Code, security

## Why

Checks that run themselves catch more than review comments.

## Do

- Add `make check` for Blood check, lint and tests.
- Include the documents: broken links, and ticket needs that disagree or loop.
- Run it in GitHub Actions on every pull request.
- Add a Claude Code hook that runs the fast part after edits.

## Done when

- [ ] A pull request with a failing test cannot be merged.
- [ ] The fast part takes under 10 seconds.
