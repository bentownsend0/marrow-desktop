# 0013: A files worker reads granted folders

Status: Accepted, 26 December 2026. It changes a sentence of 0005.

## Context

[0005](0005-agent-permissions.md) lets a person grant an agent a folder, which the agent then reads through the control service. The service handles every agent in one loop and may never wait for a disk. A volume can stop answering, for example when it is a network share, and Linux then holds the program that asked.

0005 said that the service keeps the granted folder itself open. An open folder would stop the person from ejecting its volume, and it does not last over a restart. Handing open folders from one program to another also fails here. systemd gives each service its own view of the mounts, and for a folder from another view Linux no longer says at which path it is.

## Decision

**Which folder.** A grant holds the folder's path and an identity: the number of the volume, and the handle by which the volume finds that folder again. Linux gives out both. Another folder at the same path has another identity, also when it got the old one's inode number. This holds after a restart too. A volume that has no such numbers cannot be granted.

The grants of an agent are lines in `/etc/marrow/folders/NAME`. An administrator writes them with `marrow-agent folders`. The service reads them for every question, and again before it passes on the answer. So removing a grant stops the next read, and also one that is under way.

**Who reads.** Each connection of an agent that asks for files gets a process of its own, the files worker. systemd starts it, and it runs as the person. The service sends it the question with the grants of that moment. The worker opens the granted folder, compares the identity, and goes on from there one name at a time, without following links. Then it checks that what it read is still at the path that it reports.

**Volumes.** The worker tells Linux to stay in the mount that the granted folder is in, and compares the number of the volume for everything it takes hold of. So it does not enter another volume, a Btrfs subvolume, or the same volume mounted a second time. Linux refuses before it asks the other volume anything, so one that has stopped answering holds nothing up. In a list, the agent sees only its name. Devices, pipes and sockets are refused before they are opened.

**Limits.** An answer takes ten seconds at most. After that the agent hears that it took too long, and its next question gets a new worker. The worker can write nothing, start nothing and reach no network. It has 64 MiB of memory. An answer has at most 64 KiB of a file, and the agent asks for the rest with a second question.

## Consequences

- A slow volume holds up only the agent that asked for it.
- When a granted folder is itself on a volume that has stopped answering, each question about it can leave a process that nothing can end until the volume answers or is ejected. An agent can have 16 of them. After that it can read no files until then, but the other agents still can.
- A granted folder that is moved or renamed cannot be read, even though it is the same folder. When it is back at its path, the grant works again. Following it would mean that an agent keeps what the person has put somewhere else.
- The worker runs as the person, so a flaw in it could show an agent any file of the person's. It reads nothing from an agent except one line that the service has already checked. It does not look inside the files.
- A folder that somebody swaps very fast can give a refusal, never something from outside the grant.
- Ticket 039 lets agents change files. That worker needs the right to write, and a longer time limit for large files.
