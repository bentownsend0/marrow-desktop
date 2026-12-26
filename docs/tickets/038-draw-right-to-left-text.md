# 038: Draw right-to-left text

Track: Desktop  
Needs: 007, 013  
Reviews: Code, accessibility

## Why

Blood's Linux host shapes each line as one run in one direction (`pkg/ui/linux/text_linux.c`). A line that begins with Hebrew or Arabic shows its Latin letters and digits backwards, so `ינואר 2026.pdf` ends in "fdp". In a line that begins with Latin, the Hebrew or Arabic letters run the wrong way. Files, the menus and every other app have this fault. The approval prompt shows such letters as codes until it is fixed.

## Do

- Split each line into runs with one direction and put them in order. `pkg/ui/tokens/bidi.blood` already does this for the caret in text fields. See first whether a newer Blood has it.
- Measure, wrap, cut and select text by the same runs.
- Let the approval prompt show Hebrew and Arabic letters again. The parts of a path must still follow each other from left to right.

## Done when

- [ ] `ינואר 2026.pdf`, `תיקייה/a.txt` and `report مارس.pdf` are right in Files, a menu and the title of a window.
- [ ] The caret and the selection in a text field agree with what is drawn.
- [ ] In the approval prompt, no name with such letters can change the order of a path or how its ending reads.
