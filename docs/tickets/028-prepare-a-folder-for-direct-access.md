# 028: Prepare a folder for direct access

Track: Desktop  
Needs: 020  
Reviews: Code, security, owner

## Why

A snapshot covers one volume. Before an agent can work in a folder with its own tools, the folder has to be a volume of its own, and most folders are not.

## Do

- Turn an ordinary folder into a volume: make a new volume beside it, copy the folder in without using extra space, check the copy, then swap the two names.
- Pause the person's other programs for the last step, compare the copy with the original again, swap, and let them go on. Do all of that in one unit outside the paused programs, with a time limit, and let the service manager end the pause once the unit has ended for any reason. The unit must become the program that swaps, and the manager must wait for that program without a limit, because a swap that the disk has begun cannot be ended. If that takes more than a second, tell the person which disk is not answering. The [swap test](../research/isolation.md#replacing-a-file-without-losing-a-save) shows how. Never pause the desktop itself.
- Keep the original until the copy has been checked. Finish or undo the work after a crash. Look at which folder is at the path to find out whether the swap happened, and never go by how the unit ended.
- Refuse a folder that contains another volume, and say which one. Refuse while a program has the folder or anything in it open, or as its current folder, because it would go on in the old copy. Say which program. Refuse too when one of the person's programs cannot be paused.
- Hold back requests for the folder during the swap, and move every grant on it or inside it to the new folder in the same step. Marrow made the copy, so it knows which new folder stands for which old one. Write that down first, so that this can be finished after a crash.
- Give the volume a size limit. Try Btrfs simple quotas first.

## Done when

- [ ] Names, contents, dates, rights, links and `.git` are the same afterwards, and the folder's path has not changed.
- [ ] A file that shared its contents with one outside the folder (a hard link) no longer does.
- [ ] A crash at any step, or a full disk, leaves either the old folder or the new one in place and complete.
- [ ] A grant through Marrow on the folder, on one inside it and on the one around it each work before and after, also when the control service is ended at any step. A different folder put at the path by someone else still does not count as granted.
- [ ] With a terminal in the folder, or a program holding it or a file in it open, nothing changes and the message names the program.
- [ ] A folder with a volume inside it, however deep, is refused and left as it was.
- [ ] An editor saves between the first check and the swap, once by writing into the file and once by replacing it. Both saves are in the folder afterwards.
- [ ] The person's programs are paused for less than half a second for 10,000 files, and go on within two seconds if the control service, or the unit that does the swap, is ended right after pausing them.
- [ ] A unit that runs out of time leaves the old folder or the new one at the path, complete, and requests go to the one that is there. Tests end it before the swap and just after.
- [ ] On a disk that does not answer during the swap, the person's programs stay paused until it does, and a message says so. No save made after the pause is missing from the folder.
- [ ] Editing, creating and moving through Marrow work across the edge of a volume that this ticket prepared.
- [ ] A project of 10,000 files is ready within two seconds in the virtual machine.
