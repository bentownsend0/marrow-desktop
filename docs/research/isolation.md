# Isolation test

Date: 2026-12-23. Debian 13 on arm64 in the virtual machine from ticket 001, kernel 6.12, systemd 257. Run `make isolation` to repeat the second and the third script. It takes about 25 seconds.

We asked what a second Linux account can reach before any of our own code exists. Ticket 012 has since closed the gaps it found. Its script became [vm/check-agents.sh](../../vm/check-agents.sh), which `make vm-check` runs against the real agent accounts. It needs the full kernel, because the cloud kernel has no virtual input device to attack.

Every refusal is paired with a case that must work, such as the same command from the person's account. It must also fail for the reason we expect, such as "Permission denied". A command that cannot start, runs out of time or gives no answer counts as a broken test. Each script stops with an error at the first answer it does not expect.

Earlier versions were less strict and got two things wrong. One reported that an agent could not stay after sign-out, and it can. Another counted `systemd-run --user` as refused when the command had given up by itself, so the script now connects to the service manager's socket directly. That is refused too.

| Attempt from the agent account | Result |
| --- | --- |
| Read the person's home or session folder, which holds the compositor's socket | Refused |
| Open the virtual input device or a real one | Refused |
| Start a system service, or one in the person's session | Refused |
| Switch on background services of its own, which outlive the sign-out | **Allowed** |
| The same, with a system rule that refuses agent accounts | Refused |
| See the person's running processes | **Allowed** |
| Connect to the internet or to other local ports, IPv4 and IPv6, with a firewall rule for the account | Refused |
| Look up a domain name with the same firewall rule on | **Allowed** |

Ending the control group stopped four processes, two of them detached from their parent, in 13 to 18 ms.

## What this means

- Separate accounts, a firewall rule per account and one control group for all agents do most of the work.
- **Background services escape Stop.** Debian lets any account ask for a service manager of its own. It runs outside the agents' control group, so ending that group misses it. Refuse every such request from agent accounts, and have Stop end everything an agent account runs, wherever it runs.
- Domain lookups go around the firewall. They reach the internet through systemd's resolver, whose local socket is open to every account. Data can be hidden in the names looked up, so agents must not reach that socket.
- Process lists show other programs' names and arguments, which can include file names. Hide them from agents.
- Debian's labwc always opens an X11 socket that every account can reach, and there is no setting to turn it off. Our machine builds the same version without X11. The price is that programs which only support X11 do not run.

## A size limit on a workspace

We tried Btrfs simple quotas first, with a limit of 32 MB on a group that holds the workspace. The file system lets an ordinary account make a volume inside its own folder, and say which groups the new volume belongs to.

| Attempt from the agent account | Result |
| --- | --- |
| Write more than the limit into the workspace | Refused at 31 MB |
| The same in a new volume inside it, made the usual way | Refused at 31 MB |
| The same in a new volume made with an empty list of groups | **Allowed.** It wrote 64 MB and nothing stopped it |

So a Btrfs limit does not hold against an agent. Each workspace is an ext4 file system in one file of a fixed size, and all of its space is set aside when the agent is added. Two things would hand that space back to the disk: `mkfs.ext4` clears the whole file first, and ext4 fills its tables with zeros later on. The file is zero already, so `marrow-agent` turns both off.

## Direct access to one folder

A second [script](isolation/direct.sh) gives the agent account one of the person's folders to use with its own tools. The folder is a Btrfs volume, shown to the agent through a mount that makes the agent appear as its owner. The mount ignores set-ID programs and device files, and sits under a folder only the system can open.

| Attempt | Result |
| --- | --- |
| Search 10,000 files, edit, and commit with Git | Allowed |
| Delete a file, or everything | Allowed. The snapshot put it all back |
| Follow a link that stays in the folder | Allowed |
| Read a private file outside the folder, through a link or by its path | Refused |
| Read the snapshot, or change it even as the person | Refused |
| Mark a program to run with its owner's rights | Refused |
| Run such a program that was already in the folder | It runs with the agent's rights |
| Use a device file that was already in the folder | Refused |
| Reach the mount from a third account | Refused |
| Bring a file from elsewhere into the volume as a hard link | Refused by Btrfs |
| Make a volume inside the folder | **Allowed.** The next snapshot misses the files in it |

- A snapshot of 10,000 files took 40 to 240 ms.
- New files belong to the person on disk.
- The agent deleted everything, `.git` included, and left links to the person's private files. Putting the folder back swapped it with a copy of the snapshot in 1 to 2 ms. Names, contents, dates and rights matched, and nothing outside the folder changed. A folder inside kept its number and its generation, the count of the Btrfs transaction that made it. Putting the same snapshot back twice and making a new folder each time gave two folders with the same number, and their generations told them apart.
- Ending the agent and taking the folder away took 15 to 25 ms. A program that was writing at the time stopped.

So an agent can use its own tools at full speed on one folder without reaching the rest. Two rules follow. The folder must be a volume of its own, and it must not contain another one, because a snapshot leaves out what is in the inner one. Tickets 028, 030 and 031 build this.

## Replacing a file without losing a save

The control service must never lose what the person saves while it is replacing the same file. A third [script](isolation/swap.sh) tries this from the person's account, without administrator rights, on Btrfs.

| Case | Result |
| --- | --- |
| Claim a file that another program has open | Refused |
| Another program opens the file while it is claimed | It has to wait, and the service notices. The change is taken back first, so what the program writes is in the file at the path |
| A program saves into the same file after the service read it, and closes it before the claim | Noticed when the service reads it again under the claim. Nothing changes |
| Another program opens the agent's version just before it is taken back | Noticed, so that version is kept with what was written into it. If the change needed an approval, the program finds nothing of it |
| The same, just after it was taken back, or when somebody deletes the file at that moment | Noticed too, and the program finds nothing of a change that needed an approval |
| A program found the old file just before the swap and opens it just after | Noticed, because the service still has its claim. The old file is kept with what was written into it |
| A program waits for the old file while another one saves by replacing it | The newer save is at the path, and the old file is kept with what was written into it |
| A program still has an older save open when a newer one takes its place | Noticed, because the older save cannot be claimed. Both are kept |
| A third save replaces the older one while a program has it open | Noticed too, because a file gets a second name before it is put back |
| The file is deleted before the swap, or while the change is taken back | Nothing is put at the free path. Every version is kept |
| An editor saves by replacing the file, between the check and the swap | The wrong file comes out, and swapping again restores the save. A second save during that is restored too |
| A save lands before every single swap | The service stops after a tenth of a second. The last two saves are both kept, and the agent's version never comes back to the path |
| A program saves by replacing the file as fast as it can, for five seconds, while the service keeps changing it | The newest save was at the path at the end of every round |
| Give a new file a name that is free | Allowed |
| Give it a name where a file has appeared | Refused. The other file stays |
| Swap in a file from another volume | Refused by the kernel. The new file has to be prepared on the same volume |
| Swap a whole folder while a program works in it, or has a file in it open from elsewhere | The program is found, so the swap can be refused |
| A program keeps saving into a folder that is about to be swapped as a whole | Pausing it shows the late save. Copy, compare and swap, then let it go on. Nothing is lost |
| The job that pauses, compares and swaps hangs, starts its pause late, or is killed | The system ends the job, and only then the pause. Nothing is swapped, and the programs go on |
| The disk stops answering during that swap | The programs stay paused until it answers. With a limit on ending the job, they went on while the swap was still to come. The job is reported as failed although the folder was swapped |

The claim is a Linux write lease. The kernel takes it back 45 seconds after another program asks for the file, so a claim must be short. The swap is one step in the file system, and pausing uses systemd. The disk that stops answering is part of the second script, because it needs administrator rights. Tickets 020, 022, 028 and 030 use these steps.

## Not covered

The tests did not cover SSH sign-in, screenshots or the approval prompt. Tickets 012, 013 and 024 do. They also did not cover a folder that an agent reaches in both ways at once, which tickets 020, 022 and 030 do.
