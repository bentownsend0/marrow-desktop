# 039: Let agents change files in granted folders

Track: Desktop  
Needs: 014, 020  
Reviews: Code, security, owner

## Why

Agents can only read granted folders after ticket 020. Changes need more care, because the person may be working on the same file.

## Do

- Offer create, edit, rename and move inside granted folders, using the library from ticket 023.
- Decide by effect, as the table in ADR 0005 says. Refuse anything that needs an approval until ticket 022 is done.
- Check every file in a request that covers many, or a whole folder, by itself.
- Keep what is needed to take every change back: the previous version of an edited file, and the old place of one that moved. Mark files that agents write.
- Never write into an existing file. Build the new one without a name on the volume where it will go, with the old one's rights and attributes, and check it there. If the path is free, give it that name, which fails if something has appeared. Otherwise replace the old one in the four steps from ADR 0005: claim, check, swap, check again. Give the old file its second name before claiming it, and every other file one before putting it at the path. Compare the version again once the file is claimed. Take the change back before giving up the claim if anyone saved or opened the file. Treat a claim that ran out, or may have, as if another program had opened the file. Note the version of every save before putting it back, and compare again once it has left the path and is claimed, so that a write counts even if the program has closed the file. Stop after a tenth of a second if saves keep coming, and at once if the path has become free. Then hold for a second every file that was at the path and no longer is, and release the one at the path. The [swap test](../research/isolation.md#replacing-a-file-without-losing-a-save) shows that this works without administrator rights.
- In the cases ADR 0005 lists, keep every version and tell the person where each one is.
- Rename and move only to a free path, with the kernel's own refusal to replace anything. The swap is for edits.
- Log a change before making it, and wait until the disk has the entry. Record the kind of change, the old and new path, the file's identity, its version before and after, and which kept version holds the file from before. Ticket 029 takes a task's changes back from this alone.
- Keep the entries about changes in files of their own. Many reads push old entries out of the [activity log](../adr/0014-the-control-service-writes-the-activity-log.md), and they must not push out a change.
- After a crash, compare each change that has no result with the files. Record that it happened, that it did not, or that Marrow cannot tell.

## Done when

- [ ] Every file row of the effects table has a test. A folder request that includes one hidden or runnable file changes nothing without an approval.
- [ ] Links, swapped folders and files changed halfway cannot make an action touch anything outside the grant. A test account that can write to the folder keeps swapping files and links while the actions run.
- [ ] The person's save is in the file at its path when it lands between the check and the swap, whether the editor writes into the file or replaces it. While a program keeps saving and changes go on, its newest save is at the path at the end, or in one of the two files that the person is told about because the service gave up. A file that another program has open is refused with a reason.
- [ ] A save that lands in a file that is not at the path is kept, and the person is told. A test makes each case in the ADR happen, with the save going into the old file, the agent's version, and an older save, also when a third save has replaced that one, and when the program has closed the file before the service claims it.
- [ ] If the file is deleted or moved away while it is being replaced, nothing appears at its path, and every version is kept.
- [ ] A new file never replaces one that appears at its path in the last moment.
- [ ] A full disk or a flood of requests cannot cause a change that is missing from the log, and cannot remove the entry of an earlier one.
- [ ] The entry for a change is enough to tell whether the file now at that path is the one the agent left there.
- [ ] Ending the control service between the entry and the change, and between the change and its result, leaves a log that says what happened.
- [ ] Another folder put at the granted path is never changed, also after a restart.
