# 030: Take and restore snapshots

Track: Desktop  
Needs: 014, 028  
Reviews: Code, security, owner

## Why

With direct access, snapshots are the only way back from what an agent changed or deleted.

## Do

- Take a read-only snapshot of a prepared folder on request, and again whenever something in it has changed. Keep them where agents cannot reach them.
- Look for a volume inside the folder each time, and report it. Ticket 031 then ends direct access.
- Keep the first snapshot for as long as the grant lasts. Remove others on a schedule the person can see. Keep space aside for snapshots and the activity log.
- List what changed between two snapshots.
- Put back one file or the whole folder. End every agent with direct access to it first. Take a snapshot before, so that it can be undone. A file that still exists is replaced in the four steps of ticket 020. A deleted file, and any link, goes back only to a free path, with the kernel's own refusal to replace anything. For the whole folder, pause the person's programs, look again, refuse if one of them is working in it, swap and move the grants, all as in ticket 028. A grant on a folder inside moves only if the folder there now has the same number and the same Btrfs generation, the count of the transaction that made it, as the granted one. Snapshots keep both. The number alone is not enough, because it can be given out again, and creation times can be equal. Take the snapshot for undo first: it ends the transaction, so a folder made later always has a higher generation. If either differs, suspend the grant and tell the person.
- Put links back as links. Leave out devices, pipes and sockets, and remove set-ID bits and file capabilities.

## Done when

- [ ] After a test account with write access deletes everything, `.git` included, and leaves links to files outside, the folder goes back to how it was. Nothing outside changes, and undo works.
- [ ] A test account that keeps swapping files and links during a restore cannot make it read or write outside the folder.
- [ ] If a file changed after the person saw the preview, it is not overwritten without asking. That includes a save between the last look and the swap.
- [ ] A deleted file or link goes back only if nothing is at its path, also when something appears there at the last moment. A file from a snapshot goes back although the snapshot is another volume.
- [ ] After the whole folder was put back, every grant through Marrow on it still works, also after a crash. If a granted folder inside was deleted and another made under its name before or after the snapshot, that grant is suspended and reads nothing. One test gives the other folder the same number as well. With a terminal in the folder it is refused, and the message names the program.
- [ ] A folder filled to its limit, and an agent's workspace filled to its limit, do not stop the log or the next snapshot.
- [ ] If a snapshot fails, the caller is told, and nothing says that the folder is protected.
- [ ] An agent account cannot read, change or remove a snapshot.
