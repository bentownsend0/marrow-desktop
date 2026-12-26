# Design reviews

Date: 2026-12-23  
Subject: [mockups/index.html](mockups/index.html), light and dark

The first reviews cover drawings of the desktop, not the desktop itself. Each interface ticket gets its own on the running system.

## Settings

Date: 2026-12-25  
Subject: `apps/settings` on the running desktop at 1280x800, light and dark, next to Files and Terminal, with five wallpapers and real keys

### Design critique

Two pages, and each choice shows on the whole desktop at once. That is the preview, so nothing has to be confirmed. The eye goes to the current wallpaper, then to its name, then to the list.

| Finding | Severity | Result |
| --- | --- | --- |
| The keyboard was nowhere when the window opened, and again after Ctrl+1 or Ctrl+2 | Critical | Fixed, with a test. It goes to the list of pages |
| Every window kept its focus ring while another had the keyboard, and Terminal its solid cursor. With three windows there were three rings | Moderate | Fixed for all apps. Only the window with the keyboard shows one, and the cursor of Terminal is hollow in the others |
| The list of wallpapers has names without small pictures | Minor | Kept. Moving through the list puts each picture on the desktop |
| An open menu, and the Dock while the keyboard is in it, keep the old look | Minor | Kept. They are right the next time they open |
| A large photo holds the window still for some hundred milliseconds | Minor | Kept, and noted in the code |
| In the smallest window, a long sentence about a picture that cannot be used was cut off at the bottom | Moderate | Fixed, with a test |

What works well: title bars, menu bar, Dock and open windows change together, a long name keeps its ending, and a picture that cannot be used says why and leaves the old one in place.

### Accessibility review

Standard: WCAG 2.1 AA. **Found:** 3, all fixed: the keyboard lost its place when the page changed (2.4.3), the rings in other windows hid where the keyboard was (2.4.7), and over a white wallpaper the words in the dark menu bar were at 4.2:1 (1.4.3). The dark glass is now a little less clear, 66% instead of 62%.

| Check | Light | Dark | Needed |
| --- | --- | --- | --- |
| Text on the window | 16.8:1 | 14.1:1 | 4.5:1 |
| Second level of text on the window | 6.8:1 | 7.7:1 | 4.5:1 |
| "In use" on the current row, the lowest text pair | 5.5:1 | 5.5:1 | 4.5:1 |
| Words in the menu bar and the Dock, over a black and a white wallpaper | 6.4:1 or better | 4.8:1 or better | 4.5:1 |
| Focus ring on the window, the sidebar and the current row | 5.2:1 or better | 5.9:1 or better | 3:1 |

| Check | Result |
| --- | --- |
| Tab through everything | Pages, then Light and Dark or the wallpapers, each with a name and a visible ring |
| In a list | The arrows move and choose. A wallpaper that cannot be shown is skipped by the next arrow |
| What each part says about itself | "Wallpapers, button, Hills by day.jpg, In use, 2 of 5". The picture has a name too |
| The current choice | Marked with a bar as well as a colour, and with "In use" in the list of wallpapers |
| Hidden characters in a name | Taken out, as in Files |
| Smallest window, 480x300 | The list of wallpapers scrolls. Everything else fits |

Contrast was worked out from the colours in the code. Blood does not connect to screen readers on Linux yet ([ticket 037](../tickets/037-connect-screen-readers.md)). **Not tested:** larger text sizes and simulated colour blindness.

## Terminal

Date: 2026-12-24  
Subject: `apps/terminal` on the running desktop at 1280x800, light and dark, with a colour test, `vim`, `htop`, 12 tabs, and real keys and pointer

### Design critique

The text fills the window and the controls take one line above it. The current tab is the only thing in that line that stands out.

| Finding | Severity | Result |
| --- | --- | --- |
| Blood's question about a paste could not be answered from the keyboard. In Marrow its card covers the text and gets no keys. Blood's own terminal program hands them to it | Critical | Fixed. Terminal asks its own question, and Cancel has the keyboard first |
| A program's picture could cover the question about a paste | Critical | Fixed, with a test. The question is above everything that a program draws |
| After a click on a tab, typing went to the row of tabs and not to the shell | Critical | Fixed, with a test |
| The question ran all lines of the paste together, so nobody could see what would run | Moderate | Fixed. It shows the first four lines as the program will get them, with all spaces, keys by name, such as `[Tab]`, hidden characters by number, and how many more lines there are |
| With 12 tabs, each showed only dots | Moderate | Fixed. Narrow tabs show their number |
| In dark, the title bar stays light, as for every app | Moderate | Fixed with [Settings](#settings) |
| Chinese, Japanese and Korean characters show as boxes | Moderate | Left to ticket [035](../tickets/035-make-marrow-easy-to-install.md), because the machine has no such font |
| Tabs whose program gives no title are all called "Terminal" | Minor | Kept. The order tells them apart |

What works well: colours that a program chooses stay readable in light and dark, and a shell that does not start says why in its tab.

### Accessibility review

Standard: WCAG 2.1 AA. **Found:** 5, all fixed: no key reached the paste question (2.1.1), a click on a tab lost the keyboard's place (2.4.3), a shell that ended took the keyboard away from the row of tabs (2.4.3), the cursor blinked for a minute (2.2.2), and a narrow tab gave its number without its name (4.1.2).

| Check | Light | Dark | Needed |
| --- | --- | --- | --- |
| Text that a program colours itself, at least | 4.5:1 | 4.5:1 | 4.5:1 |
| Name of the current tab | 13.8:1 | 10.1:1 | 4.5:1 |
| Second level of text in the paste question | 7.1:1 | 6.7:1 | 4.5:1 |
| Focus ring on the text | 6.0:1 | 9.2:1 | 3:1 |

| Check | Result |
| --- | --- |
| Leaving the text by keyboard | Tab belongs to the shell, so Ctrl+Shift+Up goes to the tabs. The menu names it |
| Paste question | Enter and Escape cancel. Tab, then Enter, pastes. Until then nothing that is typed reaches the program |
| Larger text | From 9 to 32 points |
| Smallest window, 480x300 | The tabs, the text and the paste question fit |

Contrast was worked out from the colours in the code. A program can still make its own text blink. Blood does not connect to screen readers on Linux yet ([ticket 037](../tickets/037-connect-screen-readers.md)). **Not tested:** simulated colour blindness.

## Files

Date: 2026-12-24  
Subject: `apps/files` on the running desktop at 1280x800, light and dark, as a list and as icons, with real keys, pointer and wheel

### Design critique

The window is quiet: names in the strongest ink, sizes and the count in the second level, and one row that stands out. The eye goes to the current row, then to the folder's name.

| Finding | Severity | Result |
| --- | --- | --- |
| Arrow keys and Enter did nothing until the first click | Critical | Fixed. The keyboard is in the list from the start |
| After a resize the list kept its old size, and left part of the window empty | Critical | Fixed, with a test over three sizes |
| The start of a long text looked like the whole file | Moderate | Fixed. The header says "the start of 1.2 MB" |
| The first letter of each line in a text stood under the focus ring | Moderate | Fixed. Texts have a margin |
| Texts broke in the middle of a word | Moderate | Fixed. A line breaks after a space, unless one word is longer than the line |
| In dark, the title bar stays light. The compositor draws it, so this is so for every app | Moderate | Fixed with [Settings](#settings) |
| Icons give no hint of what kind of file it is | Minor | Kept. The name says so, and nothing opens these files yet |
| A large picture holds the window still for some hundred milliseconds | Minor | Kept, and noted in the code |

What works well: Back and Enclosing Folder return to the same row at the same height, a name that is too long keeps its ending, and each folder or file that does not open says why in a sentence.

### Accessibility review

Standard: WCAG 2.1 AA. **Found:** 2, both fixed: the keyboard was nowhere when the window opened (2.4.3), and a picture had no name, because Blood leaves pictures out of the screen tree (1.1.1).

| Check | Light | Dark | Needed |
| --- | --- | --- | --- |
| Name on the current row | 13.8:1 | 10.1:1 | 4.5:1 |
| Size on the current row, the lowest text pair | 5.5:1 | 5.5:1 | 4.5:1 |
| Focus ring on the window, the sidebar and the current row | 5.2:1 or better | 5.9:1 or better | 3:1 |
| Scroll bar | 3.5:1 | 5.9:1 | 3:1 |

| Check | Result |
| --- | --- |
| Tab through everything | Sidebar, Back, view and files, each with a name and a visible ring |
| In the list | Arrows, Page Up, Page Down, Home and End move, and the current row stays in view. Enter or Space opens |
| Leaving a preview | Escape, Back or Enclosing Folder. The keyboard returns to the same file |
| What each part says about itself | "Files, button, Budget.csv, 8 bytes, 2 of 16". The whole name is there when the icon view shortens it |
| The current row and place | Marked with a bar or an outline as well as a colour |
| Hidden characters in a name | Taken out, so a name cannot be read backwards to look like another |
| Target size | Rows are 26 px high and tiles 84 px |
| Smallest window, 480x300 | Nothing is cut off that cannot be scrolled to |

Contrast was worked out from the colours in the code. Blood does not connect to screen readers on Linux yet, so nobody hears these names ([ticket 037](../tickets/037-connect-screen-readers.md)). **Not tested:** larger text sizes and simulated colour blindness.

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
