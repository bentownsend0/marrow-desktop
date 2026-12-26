# Tickets

One ticket is one working session. Finished tickets move to [completed](completed/). Numbers show when a ticket was written, not the order of work. The second column gives the order.

## Desktop, first milestone

| Ticket | Needs |
| --- | --- |
| [001: Build the virtual machine](completed/001-build-the-virtual-machine.md) | finished |
| [002: Test Blood graphics in the virtual machine](completed/002-test-blood-graphics-in-the-virtual-machine.md) | finished |
| [003: Choose the visual direction](completed/003-choose-the-visual-direction.md) | finished |
| [004: Add design tokens and shared controls](completed/004-add-design-tokens-and-shared-controls.md) | finished |
| [005: Build the menu bar](completed/005-build-the-menu-bar.md) | finished |
| [006: Build the Dock and wallpaper](completed/006-build-the-dock-and-wallpaper.md) | finished |
| [007: Build the Files browser](completed/007-build-the-files-browser.md) | finished |
| [008: Build Terminal](completed/008-build-terminal.md) | finished |
| [009: Build Settings](completed/009-build-settings.md) | finished |
| [010: Start the control service](completed/010-start-the-control-service.md) | finished |
| [011: Add actions for the built-in apps](011-add-actions-for-the-built-in-apps.md) | 008, 022, 025 |
| [012: Isolate agent accounts](completed/012-isolate-agent-accounts.md) | finished |
| [013: Build the approval prompt](completed/013-build-the-approval-prompt.md) | finished |
| [014: Add the activity log and indicator](completed/014-add-the-activity-log-and-indicator.md) | finished |
| [015: Run the milestone task](015-run-the-milestone-task.md) | 005 to 014, 019 to 031, 033, 036, 039 to 041 |
| [016: Run checks automatically](completed/016-run-checks-automatically.md) | finished |
| [017: Test malformed input to the control service](completed/017-test-malformed-input-to-the-control-service.md) | finished |
| [018: Test a compositor written in Blood](018-test-a-compositor-written-in-blood.md) | 001 |
| [019: Limit agents' network access](completed/019-limit-agents-network-access.md) | finished |
| [020: Let agents read granted folders](completed/020-let-agents-read-granted-folders.md) | finished |
| [021: Build the activity view](021-build-the-activity-view.md) | 014 |
| [022: Carry out approved actions](022-carry-out-approved-actions.md) | 013, 014, 027, 039 |
| [023: Add file changes to Files](completed/023-add-file-changes-to-files.md) | finished |
| [024: Let agents see their own windows](completed/024-let-agents-see-their-own-windows.md) | finished |
| [025: Add agent and network settings](025-add-agent-and-network-settings.md) | 009, 019, 020 |
| [026: Add Stop](026-add-stop.md) | 014, 022, 025 |
| [027: Build the agent lane](027-build-the-agent-lane.md) | 013, 014, 025 |
| [028: Prepare a folder for direct access](028-prepare-a-folder-for-direct-access.md) | 040 |
| [029: Add the timeline](029-add-the-timeline.md) | 027, 031 |
| [030: Take and restore snapshots](030-take-and-restore-snapshots.md) | 014, 028 |
| [031: Give and take away direct access](031-give-and-take-away-direct-access.md) | 019, 025, 026, 030 |
| [032: Block merging when checks fail](032-block-merging-when-checks-fail.md) | 016 |
| [033: Limit each agent](completed/033-limit-each-agent.md) | finished |
| [034: Open the desktop on the Mac](completed/034-open-the-desktop-on-the-mac.md) | finished |
| [035: Make Marrow easy to install](035-make-marrow-easy-to-install.md) | 007, 008 |
| [036: Add agents' tabs to Terminal](036-add-agents-tabs-to-terminal.md) | 008, 012, 024 |
| [037: Connect screen readers](037-connect-screen-readers.md) | 007 |
| [038: Draw right-to-left text](038-draw-right-to-left-text.md) | 007, 013 |
| [039: Let agents change files in granted folders](039-let-agents-change-granted-folders.md) | 014, 020 |
| [040: Cross into volumes that Marrow made](040-cross-into-volumes-that-marrow-made.md) | 039 |
| [041: Let agents see their windows of Files](completed/041-let-agents-see-their-windows-of-files.md) | finished |

Ticket 018 can wait until after 015, because ticket 013 found that labwc is enough.

The first version that others can try ends with ticket 035. The project owner decided on 26 December 2026 to stop there. The other open tickets are parked.

## Kernel, second milestone

| Ticket | Needs |
| --- | --- |
| [101: Boot to a serial message](completed/101-boot-to-a-serial-message.md) | finished |
| [102: Run Blood code in the kernel](completed/102-run-blood-code-in-the-kernel.md) | finished |
| [103: Handle memory, exceptions and the timer](completed/103-handle-memory-exceptions-and-the-timer.md) | finished |
| [104: Run one Blood program in user mode](completed/104-run-one-blood-program-in-user-mode.md) | finished |
