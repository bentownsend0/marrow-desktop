# 022: Carry out approved actions

Track: Desktop  
Needs: 013, 014, 027, 039  
Reviews: Code, security, owner

## Why

The prompt is only useful if the answer decides exactly one action.

## Do

- Hold a sensitive request while the prompt is open. Carry it out once on yes, and drop it on no or when it expires.
- Send the question to the prompt as [ADR 0012](../adr/0012-a-program-of-the-session-draws-the-approval-prompt.md) says. Connect again when the prompt refuses or ends, and take an answer only for a question that still waits. An answer can cross with the message that its question has ended. Give each question a higher number than the one before, and keep to the limits of `apps/prompt/waiting.blood`: 100 questions at once, each of at most 1 MiB. Refuse a sensitive request about a path that is not UTF-8, because the prompt cannot show it in full.
- Tie each approval to the agent account, the action, and the identity and version of every file.
- For a file that leaves the grant, copy it to the volume where it will go, as a file without a name, check the copy against the approval and use the copy. Put it into place at a free path as ticket 039 does. A move never replaces a file.
- If an approved edit is taken back, empty the agent's version before giving up the claim on it, so that no waiting program sees it. Do that on every way out while the claim lasts, also when taking it back fails or the file has gone from its path. If the claim ran out, or may have, do not empty the version, because a program may have saved into it. Keep it as it is. In that case, and when the disk refuses both, tell the person which file held the change, also when taking it back works in the end.
- Let one request cover many files, and list every one in the prompt.
- Connect moving to the Bin, moving out of a grant, removing a kept version, changing a hidden file and making a file runnable.
- Add stand-ins for send, install and spend that exist only in test builds.

## Done when

- [ ] Before an answer, nothing changes. After yes, the action happens once. After no or no answer, it never happens. Each sensitive action and stand-in has a test for all three.
- [ ] If a file, its folder, the destination or the grant changes after the prompt appears, the approval no longer applies. It cannot be used twice. A test account that can write to the folder tries this between the preview and the change, with links at both ends, and the person saves the file at the last moment. The save is kept. A program that opens the file in that moment, or up to a second after, sees nothing of the change that was taken back. The same holds when the person deletes the file while it is being taken back. When the disk turns read-only right after the swap, the person is told which file held the change.
- [ ] With a healthy disk, a test holds up the service while it has the claim, until a waiting program gets in, reads the change and saves into that file, and then lets it go on. The save is kept, and the person is told which file held the change, although taking it back then works. The same holds when the disk is what answers too late. The test covers each place where the service would empty the version, and the notice says that the change may have been seen.
- [ ] A move to another volume works, and one to a path where a file has appeared since the preview changes nothing.
- [ ] An approved request for many files stops at the first file that no longer matches, and the log says which files moved.
- [ ] Restarting the control service drops every waiting request.
- [ ] The log shows the request, the answer and the result.
- [ ] A release build contains no stand-in.
