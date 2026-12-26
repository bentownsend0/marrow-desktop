# 0014: The control service writes the activity log

Status: Accepted, 26 December 2026. It adds to 0005 and changes one sentence in it and one in 0013. See "What this changes".

## Context

[0005](0005-agent-permissions.md) wants a record of every request of an agent and its result, of refused addresses, and of when each agent starts and ends. Nobody may change it, and no change to a file may be missing from it. An agent decides how many requests it makes and which words are in them.

## Decision

**One file.** The log is `/var/lib/marrow/log/activity`. It belongs to root and has the kernel's append-only flag, so whoever has it open can add to it and do nothing else. Only root could take the flag away. The programs of the person can read the log, and agents cannot.

Each line is one JSON object. JSON writes a line break inside a text as `\n`, so the words of an agent cannot start a line of their own. Each line also begins with a line break. Several programs write to the file, and one of them can leave half a line when it ends at a bad moment. The next line then still stands on its own. Whoever reads the log skips empty lines and those that are not whole.

**Who writes.**

| What | Who |
| --- | --- |
| Requests and results | The control service. systemd opens the log for it as standard output |
| When a program or a connection of an agent starts and ends | A small service that follows the system journal, where systemd writes it |
| When an agent is added or removed | `marrow-agent` |
| Refused addresses | The same small service. The proxies write them to the journal ([0009](0009-one-proxy-for-each-agent.md)). It also passes on how many the journal left out, but not whose they were: the journal counts by name, and an earlier agent can have had the same one |

The small service takes only entries whose sender the journal itself or systemd vouches for, so no program can write one for another. Its lines carry the time of the entry in the journal and can come a moment later than the lines around them. When an agent is removed and another gets its name, that time says which of the two an entry is about, unless somebody set the clock back in between, or the journal was so busy that it took the entry only then. `marrow-agent` writes that an agent was added before the agent can do anything, and that it was removed about a second after its last program and its proxy have ended, and after the control service has let go of its last connection. A question that nobody has looked at by then is dropped, so it never counts as the next agent's.

It remembers its place in the journal. When that place is lost or damaged, or the journal no longer goes back that far, it starts again from the last start of the machine. It first writes a line that says that something can be missing, and then writes some entries a second time. If the place goes only while it opens the journal, it writes the line and goes on with what is there. It writes the same line when the journal's own program has started again while the machine runs, because that forgets how much it had left out.

Three losses in the journal leave no such line. The journal says how much of a flood it left out only when the same proxy writes something again, and it can forget that before then. So the end of a flood can be missing, above all of an agent's last one. Entries can be missing that the journal could not write to a full disk, or that somebody deleted from it before the small service had read them. All of these can only be about refused addresses and about when programs started and ended. Requests and their results never pass through the journal.

**Two lines for each request.** The control service writes the request before it does anything about it, and the result once the answer has left. When it cannot write, it ends, and every agent loses its connection. So nothing goes on without a record. A request without a result, followed by a line that says that the service started, means that Marrow stopped in between. The two have the same number, which counts from 1 again after each start of the service.

The message reader itself refuses a tool that does not exist, or one with wrong arguments. It tells the control service first, so those are in the log too, as `unknown` with the first 100 bytes of the name that the agent gave. A message that asks for no tool, such as a question for the list of tools, or one that is not valid JSON, is not in it.

**The task.** The control service asks the kernel which process connected, and systemd which start of which unit that process belongs to. The number of that start is the task. An installed agent therefore has one task for each run and each tab, and an outside agent one for each connection. Nothing that an agent sends plays a part. When the process that connected has gone by then, there is no connection. The kernel says whether it is still the same process, because the number alone could belong to another one by now. A process that root started under an agent's account and outside its units has no task, and neither have its entries.

**A flood.** Each agent's requests can add about 4 KB a second to the log, and up to 1 MiB at once after a quiet time. Above that the control service leaves the agent's next question unread until there is room. The agent waits, and nothing is lost.

**Space.** 32 MiB are reserved on the disk for the file, so a full disk does not stop the log. From 16 MiB on, the control service ends when no agent is connected. From 24 MiB on it ends in any case, and every agent that is connected at that moment loses its connection. It looks at the size whenever it has done something, and at least every ten minutes. Entries from the journal can take the file past these sizes until then. If they use up the 32 MiB on a full disk, the next request cannot be written, so the service ends and gets a new file. systemd starts it again, and `marrow-log`, a short script that runs as root before each start, gives it a new file. The 16 newest old files stay, and the oldest goes only when the new one is there. That makes about 450 MiB, and more when the journal adds a lot while agents stay connected.

When the disk has no 32 MiB left for a new file, the control service does not start, and no agent can ask for anything. systemd tries again every second, so it goes on by itself when there is room.

**The menu bar** shows an agent while the kernel counts a process in one of its units, so an agent that asks for nothing shows too. Its proxy does not count. What the agent does now comes from the last 64 KiB of the log. While other agents ask for a lot, that can be too little, and the bar then says only that the agent is working. It says the same about a request that has had no result for a minute. The bar has a fixed phrase for each tool and shows no other word of an agent.

## What this changes

- 0005 says that each entry names the task. An entry about a refused address names only the agent. All programs of an agent share one proxy, which cannot tell its runs and tabs apart.
- [0013](0013-a-files-worker-reads-granted-folders.md) says that the control service may never wait for a disk. It now waits for the system disk when it writes to the log, because a request may not go on before its line is written. It still never waits for a volume of the person's. If the system disk hangs, everything else on the machine does too.

## Consequences

- One busy agent can interrupt the others. An agent that asks without a pause fills the log to 24 MiB in about 100 minutes, and then all agents have to connect again. In ordinary use a new file starts when nobody is connected. If this turns out to matter, the service can be given the new file without ending.
- An agent that asks without a pause for more than a day pushes everything older out of the log. Several of them do it sooner. Reads and refusals can be lost this way. A change must not be, so ticket 039 keeps the lines about changes in files of their own.
- The lines are safe when the control service crashes. When the power fails, the last few seconds can be missing. That is enough for reads. Ticket 039 waits for the disk before it makes a change.
- The person's own programs run under the same account as the control service. One of them could take over the service and write lines that are not true. It could not change or remove any. 0005 already trusts these programs with everything of the person's.
- Paths, names of files and words that an agent searched for are in the log. Contents of files and windows are not.
- What an agent does in its own workspace, and what it sends through the proxy to an address that is allowed, is not in the log.
