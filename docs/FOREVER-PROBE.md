# What the live client does: Parse Partout's measurements

Measured on the live client, with the build. The plan (`docs/PLAN.md`) rests on some of these as
assumptions until they are measured here; a result here wins over the plan, and the plan is
updated in the same PR.

The probe is `Tools/PartoutProbe`, a ForeverProbe module (`..\ForeverProbe\docs\GUIDE.md`).
Deploy it with `pwsh Tools\deploy.ps1 -Probe`, then `/reload` in game:
- `/fp partout` lists its commands: `state`, `globals`, `info`, `target <First Surname>`,
  `ping [First Surname]`, `census`, `clear`.
- `/fp steps partout owner`, `/fp steps partout officer` and `/fp steps partout annuaire` start
  the procedures below.
- Results: `WTF\Account\<account>\SavedVariables\PartoutProbe.lua` (its log) and
  `ForeverProbe.lua` (`steps.records["PartoutProbe/<name>"]`), read after a `/reload`.

Addon messages in the probe use the test prefix `ParsePartoutT`, never the addon's own. A
whisper is logged by shape only (type and length), never its words or its sender. Other players'
names (the whisperer, the target, anyone in a guild line) are logged as a label and the name's
shape, e.g. `the target [2 words]` or `a name [2 words-realm]` (so a realm suffix still shows),
never spelled out. A system line is logged as the client string it matches (`[ERR_...]`) with its
arguments' shapes, or by its shape alone when it matches none (`unrecognized line str26`, plus
whether the target's or the whisperer's name is in it), never its text. Only guild strings count
as guild lines: the group invite (`ERR_INVITE_PLAYER_S`) is not one, since an earlier version
counted it and saved an invited player's name (#18). Notes are logged and returned by shape, or as
`the marker` when they hold the probe's `PartoutProbe`, never their text; GUIDs by shape, except
the server field's number (a realm hint, porting guide). After an invite, every line is collected
for 10 s, then guild lines for 5 minutes; the join and decline waits end only on that line (their
timeout records a FAIL).

## Still open

| Question | Why it matters | Measured by |
|---|---|---|
| Does `C_GuildInfo.Invite` work from an addon button's click? | The Inviter button, or only the copy-`/ginvite` fallback. One reference says no (70790, beta), another addon in production says yes. | officer procedure |
| Whisper + invite in one click: both delivered? | Whether "Prévenir" can be merged into "Inviter". | officer procedure |
| What comes back after an invite: sent, declined, joined, already in a guild, nobody by that name; which event (CHAT_MSG_SYSTEM, UI_INFO_MESSAGE, UI_ERROR_MESSAGE) and which global | The invite result watcher (sent / blocked / unconfirmed). | officer procedure |
| `C_GuildInfo.SetNote` from a click (`HasRestrictions`): public and officer note | The [Notes] editor. | officer procedure |
| `C_GuildInfo.GetInfoText` / `GetGuildInfoText` from a click (`HasRestrictions`) | The "take the guild info" welcome text (cut from v1 until measured). | owner procedure (any member) |
| Can a member who can't invite read the rank flags (`C_GuildInfo.GuildControlGetRankFlags`)? | Only informative: each client decides with its own `CanGuildInvite()`. | owner procedure, `state` |
| GUILD addon messages between two of the owner's clients, and an addon whisper to "First Surname" | The relay and sync transport (#3's base). | owner procedure |
| A whisper sent from a click, from a timer (no click) and from a chat link's click, to "First Surname" | The [Bienvenue] link, the [Répondre] link; whether anything can be sent without a click. | owner procedure |
| A whisper's payload outside an instance: text, sender, GUID (arg 12), secret or not | Detection and the requester's GUID. | owner procedure (shape only) |
| The join line in this client's language | Closing requests on a join. Measured enUS on 70338 (GuildSpy); French not yet. | `globals`, and passively: the probe logs every guild system line it recognizes |
| Is the roster complete with "Show offline members" on, and with it off: rows = `GetNumGuildMembers()`, distinct GUIDs, no row without a name, rank name or GUID? The census logs both the legacy flag and the `communitiesShowOffline` CVar the checkbox writes (it never sets the legacy flag, `CommunitiesMemberList.lua:574-582`). | The Annuaire (#18) trusts only a complete read: whether Blizzard's checkbox can make the roster API drop offline rows. | annuaire procedure, `census` |
| `C_GuildInfo.GetInfoText` from a click: does it work, is it secret, and is the Annuaire's marker (`Annuaire=x.y.z`, or `ParsePartout=x.y.z`) read back? | The version check's target version (#18). | annuaire procedure (length and marker only) |
| Can a Member rewrite their own public note with the rank's "Edit Public Note" flag off, and does the other client see it? | Whether a note is a trustworthy source for teams and alt links, or #4's officer-pushed data must be the authority. | annuaire procedure (verdict only when the flag is readable and off; flag 10's label is logged to confirm the index) |
| A GUILD addon query answered 2-5 s later by an addon WHISPER to the sender string exactly as the GUILD message carried it: delivered? Any system line ("No player named ...")? Same server field on both? | The version check's answers (#18) and #4's replies. | annuaire procedure |

## The procedures

**owner** (the owner: two accounts, both with a character in the guild, no invite rights).
Guild state and strings; the guild info text from a click; a GUILD ping on the test prefix and the
other client's pong; a whisper from the other account (the event's shape); a whisper back from a
click, from a timer, and from a chat link's click (yes/no: received?); an addon whisper to
"First Surname" and its pong. Deploy `-Probe` on both accounts' clients.

**officer** (an officer with invite rights, and a non-member who agrees to be invited: a real
recruit, or someone removed afterwards). `/fp partout target <First Surname>` first. The invite
from the Invite button (received? then declined: what came back, including
`ERR_GUILD_DECLINE_AUTO_S` for a player who blocks guild invites); whisper + invite in one click
(both received? then accepted: the join line); an invite to someone already in the guild, and to a
name nobody has (what came back); the notes read, written from a click, read back and restored;
the guild info text. ForeverProbe is a private developer tool: give the officer the
`ForeverProbe` and `PartoutProbe` folders, or run it on an officer's account yourself.

**annuaire** (#18; the owner's two clients, both Member rank, both in the guild). Deploy `-Probe`
on both; the panel runs on client A, and client B only needs the probe loaded, since it answers by
itself. Client A's state: locale, the roster's completeness (the legacy
`GetGuildRosterShowOffline()`, the `communitiesShowOffline` CVar Blizzard's checkbox writes,
`GetNumGuildMembers()` total and online against the rows read), rank names, `CanEditPublicNote()`
and the own rank's "Edit Public Note" flag (`C_GuildInfo.GuildControlGetRankFlags`, flag 10, its
client label logged). Then the roster re-counted with "Show offline members" unticked, and again
ticked. The guild info text from a click (length and marker). A GUILD query (`AQ n` on the test
prefix): client B whispers `AR n` back 2-5 s later to the sender string as received, and logs any
system line for 5 s after; client A waits 15 s (a timeout is a FAIL), then asks whether either
client printed a line. The own-note test: write the note down, set it to `PartoutProbe` in
Blizzard's roster, client B re-reads the roster and reports that row's note by shape
(`AN`/`AM`, by GUID), put it back and check again; the verdict is "self-edit possible with the
permission off" only when the flag is readable and off, otherwise "inconclusive". Optional: the
query again from inside a dungeon. `/reload` both clients.

## Measured

Nothing yet.
