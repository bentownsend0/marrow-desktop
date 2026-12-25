# 037: Connect screen readers

Track: Desktop  
Needs: 007  
Reviews: Code, accessibility

## Why

Every window describes its parts, and agents read that. A Linux screen reader such as Orca hears nothing, because Blood has not finished its connection to AT-SPI, the way screen readers on Linux work. A blind person cannot use Marrow until this works.

## Do

- See whether a newer Blood has the connection. If not, decide between building it in our copy of Blood and in a program of ours, and record the choice.
- Install Orca in the virtual machine and try the menu bar, the Dock, Files and Terminal with it.

## Done when

- [ ] Orca reads the name, kind, value and state of the control that has the keyboard, in each built-in app.
- [ ] It follows the current row in a list and the text in Terminal.
- [ ] Agent accounts cannot reach the connection.
