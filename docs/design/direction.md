# Visual direction

Status: Approved by the owner, 23 December 2026  
Mockup: [mockups/index.html](mockups/index.html), the first design on the page

## What the owner chose

On 23 December 2026 the owner looked at three directions and asked for a combination.

| Part | From | Decision |
| --- | --- | --- |
| Floating glass menu bar and Dock | 1 | Keep |
| Agent lane on the right | 2 | Keep, and let it show and hide |
| Tasks | 3 | Keep the idea of getting things done. Drop the left-hand column |
| Timeline | 3 | Keep |

## The design

- **Menu bar and Dock** float over the wallpaper as glass. They stay put when windows are maximised.
- **One button in the menu bar** says what agents are doing and opens the lane. Stop sits beside it while an agent is working or waiting.
- **The agent lane** slides over the windows from the right and moves none of them. It opens in 200 ms, or at once with reduced motion. Escape closes it.
- **Tasks live in the lane.** The current one is at the top with its timeline. Others are one line each. A text field at the bottom starts a new one, for an agent or for the person.
- **The timeline** is a vertical slider beside a list of steps. Choosing a step shows the folder in Files as it was, with a banner that offers to put it back. Putting it back adds a step of its own, which Undo takes away again.
- **A request** starts as a one-line notice, in the lane when it is open and under the menu bar when it is not. Its Review button opens the full question with both answers. Hiding the lane never hides a notice.
- **After Stop** the menu bar and the lane say that agents are stopped, and only the person can start a task. Agents stay stopped until the person allows them in Settings.
- **Teal means an agent.** Nothing else uses it, and an agent's work always has a label or an outline as well.

## What the current system cannot draw

| Limit | What we do instead |
| --- | --- |
| labwc has no blur, and an app cannot read the windows behind it. Blood's own blur works only on macOS | Glass draws a copy of the wallpaper that was blurred ahead of time. A window that passes behind the lane does not show through |
| labwc draws title bars, so an app cannot put its own controls there | Title bars hold only the window's name and buttons |
| labwc draws one centred shadow per window and no light edge. The mockup moves its shadow down and gives dark windows a faint light edge | The nearest centred shadow, and no edge |
| labwc starts a window's title right after its buttons and cannot add a gap | The title starts 77 points from the window's edge. The mockup has 86 |
| labwc rounds only the top corners of a window | The shared window code rounds the bottom ones. They stay round when a window is maximised |
| At 2x, labwc scales up the corner pieces of its title bar and leaves a thin line beside them | Nothing yet. The virtual machine runs at 1x, where there is no line |
| Blood draws shadows in black only | Black, at the mockup's strength |
| Without a GPU, a full window redraws at 30 to 38 frames a second on a large screen at 2x | Only the lane moves, for 200 ms. It hands labwc 53 frames a second there. Test at 1x until the virtual machine has a GPU |
| A panel's place is fixed when it opens | The lane is a panel that stays still, with its content sliding inside it |

labwc can place everything in this design. The [graphics test](../research/graphics.md) shows the floating bar, the Dock and the lane over a maximised window. The lane hands labwc 56 frames a second at 1x. Three runs did not detect a slowdown from a panel lying over a moving window. No part of the design needs ticket 018 first.

## Rules for every interface ticket

- Icons, type and names are our own. Copy nothing from Apple.
- The typefaces are Inter for the interface and JetBrains Mono for code. This waits for the owner's approval.
- Text meets 4.5:1 and controls 3:1 in light and dark, measured against the real pixels behind them.
- Everything works from the keyboard with a visible ring.
- Agent-supplied words are shown as the agent's: "Claude Code says".
