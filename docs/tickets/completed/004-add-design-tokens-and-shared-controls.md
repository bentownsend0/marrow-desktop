# 004: Add design tokens and shared controls

Track: Desktop  
Needs: 001, 002, 003  
Reviews: Code, security, design, accessibility

## Why

Every app should draw from the same colours, type, spacing and controls.

## Do

- Turn the chosen direction into a Blood theme for light and dark.
- Theme the labwc title bars to match.
- Correct the colours of translucent panels and their round corners, which Blood draws too bright ([graphics test](../../research/graphics.md#problems-found-in-blood), problem 3). Then change the formula in the lane check of `measure.sh`, which expects today's colours.
- Put window, keyboard and focus handling in shared code that every built-in app uses.
- Build a gallery program that shows every control in every state.

## Done when

- [x] The gallery matches the mockup in light and dark. A translucent panel and its corners have the mockup's colours over a dark and a light background, read from a picture of the screen.
- [x] A test checks each text and background pair against WCAG 2.1 AA.
- [x] Every control in the gallery works from the keyboard, with a visible focus ring.
