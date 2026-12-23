# Design reviews

Date: 2026-12-23  
Subject: [mockups/index.html](mockups/index.html), light and dark

These reviews cover drawings of the desktop, not the desktop itself. Each interface ticket gets its own reviews on the running system.

## The combined design

This is the design in [direction.md](direction.md).

### Design critique

The question and the file it is about are the two teal things on screen, so the eye goes to them first. The lane reads downwards: what is being done, what happened, what is being asked, what else is going on, what next.

| Finding | Severity | Result |
| --- | --- | --- |
| After an answer, the timeline stopped one step before the present | Critical | Fixed. The test below caught it |
| Terminal text showed through the edge of the lane | Moderate | Fixed. The blurred layer now reaches past the edge |
| The second task was cut off | Moderate | Fixed with smaller gaps |
| "Nothing has changed yet" was unclear when looking back | Moderate | Fixed. It says "Showing the folder at 14:48." |
| The label of the new task field wrapped | Minor | Fixed |
| The open lane covers part of a window on a small screen | Minor | Kept. It hides with one click, as the owner asked |
| The Files title bar showed an item count that labwc cannot draw | Minor | Fixed. The count is gone |

What works well: both answers have equal weight, looking back never changes a pending question, and every time a folder is put back can be undone on its own.

A second round followed the code and security reviews:

| Finding | Severity | Result |
| --- | --- | --- |
| The answer buttons were on screen from the start, so a stray key could answer | Critical | Fixed. A one-line notice comes first, and Review opens the question. This costs one more click |
| After Stop an agent could still be given a new task | Critical | Fixed. Only the person can start a task until agents are allowed in Settings |
| Undo after putting a folder back twice went to the wrong moment | Moderate | Fixed. Each time is a step of its own, and Undo takes away the last one |
| The keyboard was left nowhere after some buttons disappeared | Moderate | Fixed. It goes to the slider, or to the lane button when the lane is closed |
| The notice took four lines in the lane | Minor | Fixed with shorter words |

### Accessibility review

Standard: WCAG 2.1 AA. **Found:** 1, minor, fixed: the menu bar had no name for screen readers (1.3.1).

| Check | Result |
| --- | --- |
| Lowest text contrast, light | 4.78:1, white on the teal button. 4.5:1 needed |
| Lowest text contrast, dark | 5.94:1. 4.5:1 needed |
| Agent colour, Stop outline and focus ring on glass | 3.72:1 or better. 3:1 needed |
| Tab through everything | 17 stops in reading order with the question closed, each with a name and a visible ring |
| Question open | The keyboard moves to the question and not to a button, so a held Enter key answers nothing. Tab stays inside it. Escape closes it and leaves the notice |
| Timeline | Up and Down, Home, dragging and clicking a step all work. It announces the time and the step |
| Hidden lane | Cannot take focus. Escape closes the lane and returns focus to its button |
| Reduced motion | Nothing moves. The lane hides at once |
| Page at 600 px and 375 px wide | No sideways scrolling. The mockup itself scales down |
| Target size | Every button and field is at least 24 px in both directions. The slider is 20 px wide, and the steps beside it do the same job |

Text contrast was measured against the real pixels behind each word, in seven states and both appearances. The states are waiting, question open, approved, kept and stopped, and the first two again with the lane hidden. Keys and clicks were real browser events in headless Chrome: 43 checks, all passing.

**Not tested:** a real screen reader, larger text sizes and simulated colour blindness. The running system gets its own reviews.

## The first three directions

These led to the combined design. The recommendation at the time was direction 2 with direction 3's timeline. The owner's choice replaces it.

### Design critique of the three

All three show who is acting, what they did and what they are asking for. The main choice is where the agent lives: in the menu bar (1), in its own lane (2) or in the task (3).

| Finding | Severity | Result |
| --- | --- | --- |
| "Move to Bin" was drawn as the main button, which nudged people to approve | Critical | Fixed. Both answers have equal weight |
| The prompt stated the agent's claim as fact ("It is an exact copy") | Critical | Fixed. It now says "Claude Code says" |
| Direction 3 had no way to open an app or a menu | Critical | Fixed. Apps sit in the task column and each window has a menu button |
| Direction 3's prompt opened with a bare file name | Moderate | Fixed |
| Approving while looking back left the folder in the past | Moderate | Fixed. An answer returns to the present |
| A mistyped address hid the page's content | Minor | Fixed. It opens normally |
| The file name wrapped in direction 2's lane | Moderate | Fixed. The lane is 306 px wide |
| Direction 3's panel was nearly empty after an answer | Minor | Fixed. It says what happened and what you can do next |
| Direction 1's prompt covers whatever is under the menu bar's right side | Moderate | Settled by the combined design |
| Direction 2's lane takes 306 px even when nothing needs an answer | Moderate | Settled. The lane shows and hides |
| Direction 3 asks people to sort their work into tasks | Moderate | Settled by the combined design |

#### Visual hierarchy

- **What draws the eye first:** the prompt in 1 and 2, which is right while an agent is waiting. In 3 it is the clock, then the prompt.
- **Reading flow:** 1 goes from the menu bar to the prompt to the outlined file. 2 reads down the lane, from what happened to what is being asked. 3 reads along the bottom, from history to question.
- **Emphasis:** teal marks agents and nothing else, so the outlined file and the prompt read as one thing.

#### Consistency

| Element | Issue | Result |
| --- | --- | --- |
| Icons in direction 3 | Overflowed the task column | Fixed |
| Settings and Bin icons | Pale edges vanished on light panels | Fixed with an outline |
| Timeline heading in direction 3 | Moved when Stop disappeared | Fixed |

#### What works well

- The same task, files and prompt appear in all three, so only the layout differs.
- Stop is always on screen while an agent is working or waiting.
- Direction 3's timeline shows the folder at each step, which explains an agent's work better than a list does.

### Accessibility review of the three

Standard: WCAG 2.1 AA

**Found:** 4. **Critical:** 0. **Major:** 2. **Minor:** 2. All four are fixed.

| Finding | Criterion | Severity | Fix |
| --- | --- | --- | --- |
| The focus ring on the teal capsule was 1.39:1 in light and 1.05:1 in dark | 1.4.11 | Major | The ring there is now 4.78:1 and 8.37:1 |
| The timeline slider announced a bare number | 4.1.2 | Major | It announces the time and the step |
| The agent dot pulsed without end | 2.2.2 | Minor | It pulses twice, and not at all with reduced motion |
| Pale icon edges were hard to see | 1.4.11 | Minor | Added an outline |

#### Colour contrast

| Element | Light | Dark | Needed |
| --- | --- | --- | --- |
| Lowest text pair (white on teal, light) | 4.78:1 | higher | 4.5:1 |
| Menu bar text on glass, worst sampled pixel | 11.21:1 | 10.66:1 | 4.5:1 |
| Lowest control (window buttons) | 3.44:1 | higher | 3:1 |

#### Keyboard

Tested with real key events in headless Chrome.

| Action | Result |
| --- | --- |
| Tab through the page | 36 stops in reading order, each with a name and a visible ring |
| Enter on Keep file, Move to Bin and Stop | Each works and the result appears in the status region |
| Left arrow on the timeline | Moves one step and the folder changes |
| Smallest target | 24 px high (Stop, direction 1). The 44 px target is AAA and meant for touch |

#### Not tested

- A real screen reader.
- 200% zoom and larger text.
- Simulated colour blindness. Agent items also carry a label or an outline, so none relies on teal alone.
- Escape, moving focus to a new prompt, and window controls, which are drawn but do nothing. Ticket 013 covers the prompt's behaviour.
