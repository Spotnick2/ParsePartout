# What the live client does: Parse Partout's measurements

Measured on the live client, with the build. The plan (`docs/PLAN.md`) rests on some of these as
assumptions until they are measured here; a result here wins over the plan, and the plan is
updated in the same PR.

The probe is `Tools/PartoutProbe`, a ForeverProbe module (`..\ForeverProbe\docs\GUIDE.md`).
Deploy it with `pwsh Tools\deploy.ps1 -Probe`, then `/reload` in game:
- `/fp partout` lists its commands: `state`, `globals`, `info`, `target <First Surname>`,
  `ping [First Surname]`, `census`, `clear`; for the group board (#6): `finder`, `page`, `open`,
  `art [page]`, `advert`, `lockdown`, `taint on|off`.
- `/fp steps partout owner`, `officer` and `annuaire` start the procedures below; the group
  board's (#6, `Tools/PartoutProbe/Groupes.lua`) are `finder`, `onglet`, `groupes` and `instance`.
- Results: `WTF\Account\<account>\SavedVariables\PartoutProbe.lua` (its log, and
  `PartoutProbeDB.groupes.activities[<locale>]`: every activity's name in that client's language)
  and `ForeverProbe.lua` (`steps.records["PartoutProbe/<name>"]`), read after a `/reload`.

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
| **P2** A side tab of ours, a page over each Blizzard page and a band at HIGH strata around the eye: what is under the cursor where Blizzard's controls sit; clicks, typing, Enter, the wheel, Esc, the eye and the close button; a covered edit box's focus; a native dropdown left open across a slash switch; every native selection (`PanelTemplates_SetTab`, the selected tab and `/who` included) hiding ours; another addon's side tab; on B, the party leader's listing changes (`LFG_LIST_ACTIVE_ENTRY_UPDATE`, Blizzard's tab marks a frame later) | The gate before the board's panel is coded: the cover's arrangement, its band's exact pieces | onglet procedure; groupes procedure on B |
| **P3** Opening the finder from our code (`ShowUIPanel` from a click, cold and warm; from a slash command after a `/reload`; in combat; the key with a pending open; a chat link), then Blizzard's own search, menu, listing and delist, with the taint log on | The Groupes button, `/pp groupes`, the minimap clicks and the [Voir] link: open directly, or ask for the key | onglet procedure (then `Logs\taint.log`) |
| **P4** `C_PartyInfo.InviteUnit("First Surname")` from an addon button's click | The board's Inviter, the issue's "invite from the leader's click" | groupes procedure |
| **P5** `ChatFrameUtil.SendTell` from a click: the box, the whisper sent, then a hand-typed whisper and a party line still sent | Chuchoter, or a copy box | groupes procedure |
| **P6** Addon messages inside a dungeon, each way and each channel, in and out of combat: the sender's result, what arrives (plain, secret, nothing), when the lockdown ends after leaving | The board's sends in an instance (plan 1.8) | instance procedure, `lockdown` |
| **P7** The group: `GROUP_ROSTER_UPDATE` count and timing after an invite; `UnitGUID("party1")` against the roster's GUID; `GetUnitName(unit, false)`; `PARTY_LEADER_CHANGED` on a promotion; raid units | Joining by membership (plan rule 8), the publishing form's members, a lost lead | groupes procedure |
| **P8** How long after a logoff the roster reads the character plainly offline (the probe's own reads and Parse Partout's `Roster.OnChange`), with GuildSpy loaded or not | The board's logoff hiding rule | groupes procedure (`advert` on B) |
| **P9** The activities' names in French (measured in English: Measured, below) | `GroupesData.lua`'s other-language names | the finder procedure on a French client, or the client tables |
| **P11** `UnitGetAvailableRoles("player")` inside a dungeon (plain outside: Measured, below) | Eligibility, role preselection | instance procedure |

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

**finder** (#6, one client; a level 60 first, a low character worth a second run). The finder at
login and now (P1); the class's roles (P11); the activities, each one's size and levels, and every
activity's name saved under the client's locale (P9); the loading-screen thumbnails page by page
at UI scale 1.0, page 1 at 0.8 and 0.64 and in two other crops, a screenshot each (P9); the three
sounds, each with a question (P10).

**onglet** (#6, one client). Build: the probe's tab under Blizzard's three, its page and its
band, the layout logged (the finder, the eye, Who's search box and button, the close button, the
side tabs). Over Lister, Parcourir and Qui: a screenshot and a question each; on Qui, what is
under the pointer at the band's edit box, under the eye and on the eye's edge; the band's edit
box, Enter, check box, button and dropdown; a click under the eye (did Who's box take the focus?);
the wheel; the eye and the close button; Esc. A covered edit box's focus cleared; a native
dropdown left open across `/fp partout page`; the selected tab clicked again; `/who`; optional:
a delist. Then the taint log on, and the opens: cold from a button after a `/reload`, Blizzard's
own actions, warm, cold from a slash command, in combat, the key with a pending open, the [Voir]
link; the taint log back as it was.

**groupes** (#6, the owner's two clients; A runs the panel, B only needs the probe). A GUILD ping
finds B (its pong's sender, kept in memory). The invite from a click (P4); the group read (P7);
`SendTell` from a click, then a whisper and a party line by hand (P5); on B, the probe's page
while A lists the group and edits the listing (P2); a promotion back and forth and a raid
(P7); leaving. Then B sends `/fp partout advert` and logs out at once: A logs each roster read
until B reads plainly offline, up to 10 min (P8).

**instance** (#6, the owner's two clients; A inside a 5-player dungeon, B outside). The lockdown,
combat and roles inside; GUILD and WHISPER pings each way, with the pongs; a ping in combat; the
lockdown's end after leaving, timed from entering the world (P6, P11). An addon message with a
secret value is counted and logged by shape.

## Measured

### The group board (#6): the finder procedure

Build 71139, 2026-12-03, a level 47 mage on an English (`enUS`) client at UI scale 0.64. The
owner has no level 60; the low character is the board's usual user.

- **P1, the finder at login.** `Blizzard_GroupFinder_VanillaStyle` was already loading when the
  probe loaded: the probe attached at its `ADDON_LOADED`. `LFGParentFrame` exists, as do
  `LargeSideTabButtonTemplate` and `WowStyle1DropdownTemplate`. `GetPremadeGroupFinderStyle()`
  returns 2 (Vanilla), `CanPlayerUsePremadeGroup()` returns `true, ""` at 47, and
  `TOGGLEGROUPFINDER` is bound to I.
- **P11, roles, outside an instance.** `UnitGetAvailableRoles("player")` returns plain booleans
  (a mage: damage only).
- **P9, the activities.**
  - The categories at 47 are 2, 116, 118 and 120. There is no Raid category (114) below 60, and
    `GetAvailableActivities(114)` is empty. `LFGUtil_GetFilteredActivities(2)` keeps 4 of the 34
    dungeon activities (Blizzard's level filter).
  - `GetActivityInfoTable` fills all 114 activity ids at 47, raids included (839, Molten Core).
    So the client names every instance whatever the character's level.
  - `minLevel` is 0 for every activity. The level range is `minLevelSuggestion` to
    `maxLevelSuggestion` (Zul'Farrak 44-54).
  - `maxNumPlayers`: dungeons 5 (36 activities), plus 10 for Upper Blackrock Spire; raids 10, 15,
    20, 25 or 40; Quests (116) and Custom (120) 0.
  - `C_LFGList.GetCategoryInfo` doesn't exist: Blizzard's is `GetLfgCategoryInfo`, which the probe
    didn't ask for. The board uses its own labels, so this doesn't matter.
  - The names were saved in English only, because the client runs in English. The French names
    are still open.
- **P9, the thumbnails.**
  - 40 loading screens render: every one whose file id comes from the original game (131818 to
    131886).
  - 7 draw the green missing-texture square instead. All their file ids are over 6,000,000, and
    all are Forever's own instances: Demon Fall Canyon 6213069, Storm Cliffs 6213070, The Tainted
    Scar 6213071, Scarlet Enclave 6422642, Karazhan Crypts 6514589, The Crystal Vale 6650900 and
    Nightmare Grove 6730949.
  - Setting 12 thumbnails takes 0.2 to 0.4 ms. The longest frame in the next second was 57 ms the
    very first time (the textures loading), then 9 to 23 ms.
  - At UI scale 0.64 the instances are still recognisable by their picture (the owner), with the
    one-pixel border.
  - The full-width crop shows the game's logo, printed at the top of every loading screen. The
    default crop (x 0.10 to 0.90, y 0.20 to 0.80) and the tight one avoid it.
- **P10, the sound.** 8960 (the ready check) suits a new applicant: yes, twice. 47615 wasn't heard
  the first time, then got one yes and two "unsure". 888 got no: it's the level-up fanfare.

The plan's changes: the minimum level is prefilled with `minLevelSuggestion`; `GroupesData.lua`
keeps the 40 thumbnails that render, with the default crop and no per-instance override;
`groupSound` plays 8960.
