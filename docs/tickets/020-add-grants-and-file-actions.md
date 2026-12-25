# 020: Add grants and file actions

Track: Desktop  
Needs: 010, 023  
Reviews: Code, security, owner

## Why

Agents work on granted folders through the control service, so this is where the file rules are enforced.

## Do

- Finish the library `pkg/folders` for agents first. It can cross into another volume today, and it reports the path it was asked for and not that of the file it read. Return the path of the very file or folder that is open.
- Never let a slow or dead volume hold up the control service. Read folders and files outside its loop, with a time limit.
- Let Files tell the control service every path it shows, also the folders in the sidebar, and leave out of an agent's sidebar what it was not granted. Only then put Files in the list of apps that an agent can open.
- Store grants for each agent, with folders limited to what [ADR 0005](../adr/0005-agent-permissions.md) allows.
- Offer list, read, search, create, edit, rename and move inside granted folders, using the library from tickets 007 and 023.
- Decide by effect, as the table in ADR 0005 says. Refuse anything that needs an approval until ticket 022 is done.
- Check every file in a request that covers many, or a whole folder, by itself.
- Keep what is needed to take every change back: the previous version of an edited file, and the old place of one that moved. Mark files that agents write.
- Keep each granted folder open and start every path from it, without following links. Cross into another volume only if Marrow made it from a folder inside the grant. After a restart, check that it is still the same folder. Refuse devices, pipes and sockets.
- Never write into an existing file. Build the new one without a name on the volume where it will go, with the old one's rights and attributes, and check it there. If the path is free, give it that name, which fails if something has appeared. Otherwise replace the old one in the four steps from ADR 0005: claim, check, swap, check again. Give the old file its second name before claiming it, and every other file one before putting it at the path. Compare the version again once the file is claimed. Take the change back before giving up the claim if anyone saved or opened the file. Treat a claim that ran out, or may have, as if another program had opened the file. Note the version of every save before putting it back, and compare again once it has left the path and is claimed, so that a write counts even if the program has closed the file. Stop after a tenth of a second if saves keep coming, and at once if the path has become free. Then hold for a second every file that was at the path and no longer is, and release the one at the path. The [swap test](../research/isolation.md#replacing-a-file-without-losing-a-save) shows that this works without administrator rights.
- In the cases ADR 0005 lists, keep every version and tell the person where each one is.
- Rename and move only to a free path, with the kernel's own refusal to replace anything. The swap is for edits.
- Move a file to another volume in this order: claim the original and check it, log both paths, put a checked copy at the free path, then take the original away and keep it. If the original can no longer be claimed or has changed, remove the copy, unless someone has changed that too. After a crash, use the log to finish the move or to remove the copy.

## Done when

- [ ] Every file row of the effects table has a test. A folder request that includes one hidden or runnable file changes nothing without an approval.
- [ ] Links, swapped folders and files changed halfway cannot make an action touch anything outside the grant. A test account that can write to the folder keeps swapping files and links while the actions run.
- [ ] Another folder put at the granted path is never read or changed, also after a restart.
- [ ] The person's save is in the file at its path when it lands between the check and the swap, whether the editor writes into the file or replaces it. While a program keeps saving and changes go on, its newest save is at the path at the end, or in one of the two files that the person is told about because the service gave up. A file that another program has open is refused with a reason.
- [ ] A save that lands in a file that is not at the path is kept, and the person is told. A test makes each case in the ADR happen, with the save going into the old file, the agent's version, and an older save, also when a third save has replaced that one, and when the program has closed the file before the service claims it.
- [ ] If the file is deleted or moved away while it is being replaced, nothing appears at its path, and every version is kept.
- [ ] A new file never replaces one that appears at its path in the last moment.
- [ ] Editing, creating and moving work in a grant that contains a volume registered as made by Marrow, and in both directions between the two. The test makes and registers one itself. In a volume that is not registered they are refused.
- [ ] A move between volumes leaves one complete file at one of the two paths when the original changes, or the control service is ended, between any two steps.
- [ ] List, read and search do not enter a volume that Marrow did not register, also one mounted inside the grant while they run.
- [ ] When a file is swapped while it is read, the reported path is that of the file whose text came back, or the read fails.
- [ ] A folder on a volume that does not answer fails after its time limit, and other agents get their answers meanwhile.
- [ ] An agent sees its own window of Files while that shows only its grants, also in the sidebar, and not while the window shows anything else. The sidebar that a person sees always has Home, which no agent is ever granted.
- [ ] Removing a grant stops the next read.
