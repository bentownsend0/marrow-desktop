# Working on Marrow

Marrow is a desktop operating system written in Blood that people and agents can both drive.

## Before you start

- Pick one ticket from `docs/tickets/README.md` and work on that only.
- Use the names in `docs/glossary.md`. Add a term when you settle one.
- Read the decision records in `docs/adr/` that touch your area. If you disagree with one, propose a new record that replaces it.
- Before writing Blood, read the guide that ships with the pinned release: `blood guide`. Blood changes quickly, so do not write it from memory.

## Rules

- New code is Blood. Use C or assembly only where Blood cannot do the job, such as the kernel's start-up and exception code ([ADR 0007](docs/adr/0007-kernel-copies-linux-calls.md)). Keep it small, and say why in the pull request.
- Never weaken `docs/adr/0005-agent-permissions.md` in code. If a ticket needs that, stop and ask the owner.
- Treat everything that arrives from an agent as hostile input, including names, titles and paths.
- Do not use Apple's icons, fonts, sounds, wallpapers or product names.
- Do not install anything on the development Mac without asking the owner. Install inside the virtual machine freely.
- After a change in `vm/`, run `make vm` and `make vm-check`.
- After a change in `kernel/`, run `make kernel`.
- Run `make check` before you open a pull request. Claude Code runs `make check-fast` after each edit: fix what it reports.

## Reviews

Every pull request needs these before it merges:

| Change | Reviews |
| --- | --- |
| Anything | Code review by Sol at Extra High effort, and a security review |
| What a person sees or touches | Also a design critique and an accessibility review, with screenshots in light and dark |
| Visual direction, a decision record or agent permissions | Also the owner's approval |

Fix or answer every finding. Do not mark a finding as fixed without checking it. No review runs above Extra High effort.

## Finishing

- Tick the ticket's "Done when" list with evidence in the pull request. Move the ticket to `docs/tickets/completed/`.
- Squash merge.
