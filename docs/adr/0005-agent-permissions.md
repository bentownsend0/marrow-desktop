# 0005: What agents may do, and how that is enforced

Status: Accepted, 23 December 2026

## Context

Agents should be as useful as they are on a normal computer and work without constant interruptions, but must not be able to destroy, leak or buy things unasked. They read untrusted text, so we assume an agent can be tricked into trying anything its account allows. Rules that rely on the agent behaving well are not enough.

An installed agent also has its own shell. A rule that exists only in the control service does nothing if the agent can run `rm` or connect to the compositor directly.

The [isolation test](../research/isolation.md) shows which of these rules plain Linux already enforces, and that direct access can be limited to one folder.

## Decision

**One account per agent.** Each agent has its own agent account, created when the person adds it. The account has no access to the person's home folder, session or input devices, the system's name lookup, other agents, or administrator rights. It cannot see other accounts' processes. The Linux kernel enforces this.

The base also refuses every request an agent account makes to a system service, such as starting background services of its own, and hides the system message bus from it. No program an agent starts can gain rights the agent does not have.

**Workspace.** Each agent account has a private folder where the agent can do as it likes, including run programs.

**Grants.** A person grants one agent specific apps and folders. The whole home folder, hidden folders in it, and places that programs load settings from cannot be granted. A folder grant works in one of two ways.

**Through Marrow** is the default. The agent account cannot open the folder. The control service reads and changes files for it, so every read is checked and logged. Removing the grant stops the next read.

With a grant the control service notes which folder it is, by numbers that the volume gives it ([0013](0013-a-files-worker-reads-granted-folders.md)). It checks them on every request and starts every path from that folder, without following links. It does not cross into another volume, unless Marrow made that volume from a folder inside the grant. A different folder put at the same path later is not the granted one, also after a restart. A folder that is moved cannot be read until it is back at its path, or the person grants it again. When Marrow itself swaps a folder, to prepare direct access or to put it back, it holds back requests for it and moves the grants on it and inside it to the new folder in the same step. A crash halfway does not change that. A grant on a folder inside moves only if the same folder is there afterwards, and not another one that has its name or its old number. Otherwise that grant is suspended until the person gives it again. It checks each file in a request by itself, and refuses devices, pipes and sockets.

It never writes into an existing file. It copies what it is about to use to a place agents cannot reach, and checks and uses that copy. It prepares the new file without a name, on the volume where it will go, so that nothing else can open it. If nothing is at the path, the file gets its name there in one step, which fails if something has appeared meanwhile. To replace a file, it does this:

1. gives the original a second name in its own keeping, then claims it, which works only while no other program has it open
2. checks, now that nobody can change it, that the original is still the version it read
3. gives the agent's version a second name too, and swaps the two files in one step
4. checks that the original came out, and that no other program is waiting to open it

Because of the second names, neither file can disappear, whatever others do at the path.

Linux takes a claim away 45 seconds after another program asks for the file, for example when the disk or the service itself is held up. The service treats a claim that ran out, or may have, as if another program had opened the file.

If another program saved or opened the file in that moment, the service takes the change back before it gives up the claim. It gives the file that came out a second name too, puts it back, and goes on until the file that comes out is the one it last put there. So the newest save stays at the path. A program that was waiting writes into the file it was waiting for. If a newer save has taken the path by then, that is no longer the file at the path, and the service keeps both. The agent is told and can ask again, as it is when the file cannot be claimed. If saves keep coming, the service stops after a tenth of a second. By then only the person's own saves are moving, and never the agent's version. If someone deletes or moves away the file at the path in that moment, the service stops too and leaves the path free.

After a change that stayed, the old file becomes the kept version. A program may have found a file at the path just before the swap and open it only now. So the service keeps every file that was at the path and no longer is, and holds its claim on each for one more second. That covers the old file, the agent's version if it was taken back, and every save that a newer one replaced. The file at the path is released at once.

The service keeps every version and tells the person, who can compare them and choose, when:

- a program has or wants to open one of the person's files that is no longer at the path
- one of those files has changed since the service last looked at it, even if the program that wrote it has closed it
- a program wanted to open the agent's version that was taken back
- saves kept coming, so the newest may be in either of the last two files
- someone took the file away from the path

So another agent, or a save by the person at the same moment, can neither redirect a change nor be lost to it.

A change that needed an approval must not be seen if it is taken back. The service empties the agent's version before it gives up the claim on it, also when taking it back fails. A program that was waiting for that version finds nothing in it. Two limits remain. If the disk stops accepting any change in that moment, the service can neither empty the version nor take it back. If the claim ran out, or may have, before the version was empty, a waiting program may have read it, or saved something into it. The service then no longer empties it, and keeps it as it is. In both cases the service tells the person which file held the change, also when taking it back works in the end.

**Direct access** is a choice the person makes for one agent and one folder, in Settings. The folder appears in the agent's account and its own tools and shell work on it at full speed. Nothing else of the person's is reachable, including through links.

| | Through Marrow | Direct access |
| --- | --- | --- |
| Reading | Each read is logged | Not logged |
| Creating, editing, renaming | Allowed, each change logged, previous version kept | Allowed. The timeline shows changes between snapshots |
| Deleting | Needs an approval | Allowed. The person can put files back from a snapshot |
| Hidden files, and files that can run | Need an approval | Allowed |
| Taking access away | Next request is refused | The agent's processes are ended first |

**The folder becomes a volume.** A snapshot covers one storage volume, so a folder with direct access must be a volume of its own. When the person gives direct access to an ordinary folder, Marrow copies it into a new volume, which takes almost no extra space, checks the copy and swaps the two. Its path stays the same. For the last check and the swap, Marrow pauses the person's other programs for a moment, so that no save is lost. It refuses if a program cannot be paused, has something in the folder open or is working in it, as a terminal can be, and says which program. The pause, the check and the swap are one short job that the system watches. If the job fails or takes too long, the system ends it first and the pause after that, so it can never swap once the programs go on. A swap that the disk has already begun cannot be ended. The pause then lasts until the disk answers, and Marrow says why. How the job ended does not show whether it swapped, so Marrow looks at which folder is at the path before it lets requests through again. A folder that contains another volume is refused, because snapshots would miss what is in it. If the agent makes one, its direct access ends.

**The way in.** The agent sees the folder through a mount that only the base can set up. Programs in the folder cannot run with their owner's rights there, and device files do not work. Marrow checks this before the agent starts and refuses direct access if anything is wrong.

**Snapshots.** Marrow takes one before the agent gets in, and again while it works whenever something has changed. The agent cannot reach them. The first one is kept for as long as the grant lasts. If a snapshot cannot be taken, direct access is refused, or ends if it had started. Only what a snapshot caught can be put back: a file made and deleted between two snapshots is gone.

**Putting things back** first ends every agent with direct access to that folder. To put a whole folder back, it pauses the person's programs and looks again before the swap, as above, and asks about any file they saved meanwhile. It refuses for the same reasons too. Single files can still be put back then. If the file still exists, it is replaced in the four steps above. If it was deleted, it goes back only while its path is free. A link also goes back only to a free path. Links are put back as links and never followed. Nothing put back can run with its owner's rights.

**Room.** Each workspace and each folder with direct access has a size limit, and Marrow keeps space aside for the log and the snapshots.

Taking a grant away cannot take back what the agent has already read.

**Effects.** This table covers everything that goes through Marrow. The control service decides by what a request would do, not by the name of the action. Anything missing from the table is refused:

| Effect | Rule |
| --- | --- |
| Read, create, edit, rename or move inside the agent's grants | Allowed. An edit keeps the previous version |
| Rename or move onto an existing file | Refused |
| Run a command in the agent's own Terminal tab, if Terminal is granted | Allowed |
| Change appearance or wallpaper, if Settings is granted | Allowed |
| Change a hidden file, or make a file runnable | Needs an approval |
| Move to the Bin, move out of the agent's grants, or remove a kept version | Needs an approval |
| Send, install or spend | Needs an approval |
| Gain a grant or a network address | Needs an approval. It never includes direct access |
| Give direct access, allow any website, allow agents again after Stop, or add an agent or a key | Only the person, in Settings |
| Change the activity log or a snapshot | Nobody |

**Files that agents write.** They carry a mark. Files shows a marked file as a preview, and nothing in Marrow runs it. Every file in a folder that has had direct access counts as marked until the person clears it.

**Approval.** An approval works once and expires. It is tied to the agent account, the exact action, and the identity and version of every file involved. If any of these change before the action happens, the approval is void. One request can cover many files, so an agent does not have to ask about each one.

**Approval prompt.** A request first shows as a one-line notice with a Review button, in the agent lane when it is open and under the menu bar when it is not. The notice never takes the keyboard. When the person chooses Review, the control service has the prompt drawn above everything ([0012](0012-a-program-of-the-session-draws-the-approval-prompt.md)), which holds the keyboard until it is answered or closed. Keys and clicks from before the prompt was visible do not count, and an answer goes only to the request on show. It is missing from the screen tree and from screenshots, and no action can target it. The service writes its text and shows full paths, with unusual characters made visible. An agent's reason appears separately, as a quote.

**Terminal.** A shell with the person's rights can do anything the person can, so agents cannot see or use the person's terminal tabs. A tab opened for an agent runs under its agent account.

**Network.** Agent accounts can reach only a local proxy, which allows the addresses on a list the person controls. The system tells the proxy which agent account each connection comes from. The proxy checks the exact address and port before looking up the name, refuses results that point to this computer or its local network, and connects to the result it checked. Removing an address closes connections to it. An installed agent starts with its own model provider, and an outside agent with nothing. In Settings the person can add addresses, add a ready-made list for coding (code hosts and package sites), or allow any website. The computer's own network and other local services stay blocked in every case.

**What a grant shares.** An installed agent sends what it reads to its model provider. An outside agent sends it to its own machine. Both use the person's plan or credit with that provider. A grant allows this without further prompts, and the grant screen must say so.

**Visibility.** The menu bar shows an agent for as long as any of its processes or connections exist. The activity log records every request and its result, refused addresses, and when each agent starts and ends. Each entry names the task, which the control service sets, and for a change also the kind, the old and new path, the file's identity, its version before and after, and the kept version. Taking a change back later checks these first, so a different file at the same path is noticed. The service logs a change before making it, and makes no change if the log cannot be written. After a crash it compares each unfinished entry with the files and records what happened, or that it cannot tell. The log does not record what an agent does inside its own workspace.

**Stop.** One shortcut and one button stop every agent. Stop first refuses new requests, sign-ins and agent starts. Then it does all of these at once, and none waits for another:

- saves itself, so that it survives a restart
- voids approvals and cancels every change that has not taken effect
- ends every process of every agent account, wherever it runs, and closes their network connections

Last, it checks that nothing is left and takes away folders with direct access.

Through Marrow, no change begins more than one second after Stop. A change that the disk had already begun can still finish late, and is then at its path for a moment. So the service checks for Stop again when the disk answers, and takes that change back before it gives up its claim. With direct access, every process is told to end straight away, but a write that the disk had already begun can still finish. The menu bar says "Still stopping" until every process is gone, the folders have been taken away and no change is waiting for the disk or to be taken back. If a change cannot be taken back, Marrow says which file holds it. Changes that had already happened are in the log. For direct access, the timeline shows what differs between the snapshots. If Stop cannot be saved, it stops everything all the same and says that it may not last through a restart. If the saved state cannot be read, agents stay stopped. Only the person can allow agents again, in Settings.

Taking away direct access follows the same steps for one agent.

Any change to this record needs the project owner's approval.

## Consequences

- Through Marrow, Claude Code and Codex cannot use their own file tools or shell on a granted folder. That suits documents. Coding work will usually want direct access.
- With direct access, the log does not say what an agent read, and an agent that is tricked can change or delete anything in that folder. Snapshots undo what they caught. They cannot undo a leak.
- If the person runs code that an agent wrote, it runs as the person, even after Stop. That includes Git hooks, build scripts and editor settings in a folder with direct access, which other tools can start by themselves. The mark warns about this in Files, but a terminal or an editor ignores it. Settings must say so when the person gives direct access.
- An agent can leak anything it has read to any address it is allowed to reach, including its model provider. The list for coding includes code hosts, which accept uploads. Allowing any website removes the limit. Settings must say both.
- Marrow cannot cap what an agent costs. The person sets that limit with the provider.
- Stop shuts an outside agent out. It cannot end the program on the other machine.
- Anything running as the person can still imitate the person. labwc lets any app in the person's session create a virtual keyboard. This design protects against agents and not against malicious apps the person installs.
- Tests must attempt each forbidden thing from the agent account and prove that it fails. Each needs a matching case that works, so that a broken test cannot pass as a refusal.
