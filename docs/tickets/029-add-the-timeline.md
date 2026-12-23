# 029: Add the timeline

Track: Desktop  
Needs: 027, 031  
Reviews: Code, security, design, accessibility

## Why

It shows what an agent did to the person's files, step by step, and takes them back.

## Do

- Show each task's steps in the lane, with a slider and a list. Use the activity log for steps through Marrow and snapshots for direct access.
- Work out the folder at a step by starting from the present and taking back that task's later changes, newest first. Leave changes by other tasks and by the person alone.
- Show that folder in Files, read-only, with a banner that says so.
- Offer to put the folder back to that step once the agent has stopped. Each time is a step of its own, and Undo takes away the last one.

## Done when

- [ ] After the receipts task, each step shows the right names and files.
- [ ] Two tasks change the same folder in turns. Taking back one leaves the other's changes in place, and a file that both changed is asked about.
- [ ] A file that was replaced by another at the same path is noticed and asked about, never changed as if it were the agent's.
- [ ] Direct access shows the files changed between snapshots, and says that reads are not listed and that the person or another program may have made some of the changes.
- [ ] An approval always shows the present, whatever the timeline shows.
- [ ] Putting a folder back keeps files the person changed since, or asks about each one. Putting it back twice and undoing twice ends where it began.
- [ ] A link, or a file edited between the preview and the change, cannot make it write outside the folder or lose the edit.
- [ ] No agent can see the timeline or an old version of a folder.
- [ ] The slider and list work from the keyboard and announce the time and the step.
