# 040: Cross into volumes that Marrow made

Track: Desktop  
Needs: 039  
Reviews: Code, security, owner

## Why

Direct access turns a folder into a volume of its own (ticket 028). When such a volume is inside a granted folder, agents must still reach it through the control service, and move files between the two.

## Do

- Keep a list of the volumes that Marrow made and of the folder each was made from. Cross into one only if that folder is inside the grant.
- Move a file to another volume in this order: claim the original and check it, log both paths, put a checked copy at the free path, then take the original away and keep it. If the original can no longer be claimed or has changed, remove the copy, unless someone has changed that too. After a crash, use the log to finish the move or to remove the copy.

## Done when

- [ ] Editing, creating and moving work in a grant that contains a volume registered as made by Marrow, and in both directions between the two. The test makes and registers one itself. In a volume that is not registered they are refused.
- [ ] A move between volumes leaves one complete file at one of the two paths when the original changes, or the control service is ended, between any two steps.
- [ ] List, read and search enter a registered volume in the grant, and no other.
