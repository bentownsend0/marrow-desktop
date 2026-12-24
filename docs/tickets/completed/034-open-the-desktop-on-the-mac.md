# 034: Open the desktop on the Mac

Track: Desktop  
Needs: 001  
Reviews: Code, security

## Why

The desktop runs on a made-up screen inside the virtual machine. The owner could look at pictures of it, but not use it.

## Do

- `make view` opens the desktop in the Mac's own Screen Sharing, with mouse and keyboard.
- The machine opens no port for it, and its SSH server still forwards none.
- Other programs on the Mac need a password to connect, and it is new each time.
- It installs wayvnc the first time. That brings about 90 packages, so machines that nobody looks at stay without it.
- `make view` leaves the picture format ZRLE out of what Screen Sharing offers. neatvnc 0.9.1, the library of wayvnc, makes broken pictures in it once a part of the screen has some colours, and Screen Sharing then ends the connection. A plain desktop did not show this.
- Ctrl+F2 opens the menus. It never did outside `make pictures`, and the first look at the real desktop showed it: a login at the machine itself gave the compositor one right of the administrator, to set alarms that wake the machine. The kernel hides a program's file from one with fewer rights, so the menu bar and `menu_bar open` could not check each other.

A real screen from Lima (`video.display: vz`) would need no extra program and could follow the Mac's sharper screen. It changes [marrow.yaml](../../../vm/marrow.yaml), and `make vm` refuses a machine that was made from another version of that file. Think of it when the file changes anyway.

## Done when

- [x] Screen Sharing connects and stays connected.
- [x] Mouse and keyboard work: the Dock shows a name under the pointer, a click opens a menu, and Ctrl+F2 opens the first menu.
- [x] A wrong password is refused.
- [x] Control-C ends it on both sides.
