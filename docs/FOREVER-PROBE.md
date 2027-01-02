# What the live client does: Parse Partout's measurements

Measured on the live client, with the build. The plan (`docs/PLAN.md`) rests on some of these as
assumptions until they are measured here; a result here wins over the plan, and the plan is
updated in the same PR.

The probe is `Tools/PartoutProbe`, a ForeverProbe module (`..\ForeverProbe\docs\GUIDE.md`).
Deploy it with `pwsh Tools\deploy.ps1 -Probe`, then `/reload` in game:
- `/fp partout` lists its commands: `state`, `globals`, `info`, `target <First Surname>`,
  `ping [First Surname]`, `census`, `clear`; for the group board (#6): `finder`, `page`, `open`,
  `art [page]`, `advert`, `lockdown`, `taint on|off`; for the Armory pack (#36): `pack`,
  `portraits`, `armoryid`.
- `/fp steps partout owner`, `officer` and `annuaire` start the procedures below; the group
  board's (#6, `Tools/PartoutProbe/Groupes.lua`) are `finder`, `onglet`, `couverture`, `groupes` and `instance`,
  and its publishing form's (`Tools/PartoutProbe/Publier.lua`) is `publier`; the board beside the
  V3 frames (`Tools/PartoutProbe/Tableau.lua`) is `tableau`, and PR D's two-client acceptance run
  (`Tools/PartoutProbe/Alertes.lua`) is `chef` on the leader's client with `candidat` on the other,
  and its rerun of what the first pass didn't see is `chef2` with `candidat2`;
  the Armory pack's (#36, `Tools/PartoutProbe/Armory.lua`) is `armurerie`, and the Armory
  sheet's (#134, `Tools/PartoutProbe/Fiche.lua`) is `fiche`.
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
| A whisper's payload outside an instance: text, sender, GUID (arg 12), secret or not. **Answered by M6 (run #682, 71309): all plain.** | Detection and the requester's GUID. | owner procedure (shape only) |
| The join line in this client's language | Closing requests on a join. Measured enUS on 70338 (GuildSpy); French not yet. | `globals`, and passively: the probe logs every guild system line it recognizes |
| Is the roster complete with "Show offline members" on, and with it off: rows = `GetNumGuildMembers()`, distinct GUIDs, no row without a name, rank name or GUID? The census logs both the legacy flag and the `communitiesShowOffline` CVar the checkbox writes (it never sets the legacy flag, `CommunitiesMemberList.lua:574-582`). | The Annuaire (#18) trusts only a complete read: whether Blizzard's checkbox can make the roster API drop offline rows. | annuaire procedure, `census` |
| `C_GuildInfo.GetInfoText` from a click: does it work, is it secret, and is the Annuaire's marker (`Annuaire=x.y.z`, or `ParsePartout=x.y.z`) read back? | The version check's target version (#18). | annuaire procedure (length and marker only) |
| Can a Member rewrite their own public note with the rank's "Edit Public Note" flag off, and does the other client see it? | Whether a note is a trustworthy source for teams and alt links, or #4's officer-pushed data must be the authority. | annuaire procedure (verdict only when the flag is readable and off; flag 10's label is logged to confirm the index) |
| A GUILD addon query answered 2-5 s later by an addon WHISPER to the sender string exactly as the GUILD message carried it: delivered? Any system line ("No player named ...")? Same server field on both? | The version check's answers (#18) and #4's replies. | annuaire procedure |
| **P6** Addon messages during a boss encounter (none locked in a 5-player dungeon: Measured, below) | Chat lockdown (plan 1.8) | a later two-client run |
| **P7** `PARTY_LEADER_CHANGED` on a promotion (the rest: Measured, below) | A lost lead (the board also reads `UnitIsGroupLeader` on `GROUP_ROSTER_UPDATE`) | groupes procedure, or PR C's two-client run |
| **P8** A logoff with GuildSpy off (17 s with it on: Measured, below) | The board's logoff hiding rule | groupes procedure (`advert` on B) |
| **A4** The profession names in French (English: Measured, below) | The names in a French client | armurerie procedure on a `frFR` client, or the reader's own run |
| **C2** A profession cast while our page shows (twice the step got a tab click instead: runs #645, #647). Either the cast fires `TRADE_SKILL_SHOW` or `TRADE_SKILL_CLOSE`, both of which dismiss it, or nothing changes under it | The UI PR's in-game checklist | the addon itself |
| **C3** WhatsTraining's page over ours (run #647): our tab's click leaves it shown, above our page | Our page with WhatsTraining loaded | fusionpit/WhatsTraining#81, then the UI PR |
| **M1** `C_PartyInfo.InviteUnit` from a `C_Timer` 5 s after a click, and from a `GROUP_ROSTER_UPDATE` handler (no click): does B get it? | Core invites (#107): the first batch on its own after the countdown, the later batches from the group's event. Until M1 confirms the timer, the countdown ends on an Inviter button (CORE-INVITE.md 6.3). | invitations procedure |
| **M2** `C_PartyInfo.ConvertToRaid()` (`HasRestrictions`) from `GROUP_ROSTER_UPDATE`, no click: a raid, and after how long? | The convert between the party's room and the rest. | invitations procedure |
| **M3** From one click, a PARTY line (the guild line's stand-in) and 10 whispers to B: how many arrive, any throttle line? Then paced from a timer, one every 0.2 s. A whisper to an offline character: what comes back. | The warnings (6.2): in the click, or paced by us. The GUILD line itself is never sent by a probe (the owner, 2026-12-07). | avertir procedure |
| **M4** The system lines after an invite: sent, already in your group, declined, nobody by that name, offline, unanswered (when it expires), a second invite while one is pending, and a pending invite across the leader's `/reload` | The run's results (6.5) and its pending invites (6.4). B in another group needs a third character: open. | invitations procedure |
| **M5** A tab and a page of ours on the Social window: the tab's slot under the pooled tabs, before and after a rebuild; our page's level; a pooled tab's click (the selected one too), the Raid key or `/raidinfo`, Esc; the taint log | The plugin's tab and page (section 5). | social procedure |
| **M6** An `inv` whisper from B's alt, then its main: text, sender and GUID (arg 12) secret or not, the whole word, the GUID resolved to the roster; an invite from the whisper's handler | The swap notice's `inv` (6.8). | inv procedure |
| **M7** A suggested invite (B, without invite rights, invites a third character C): A's `GROUP_INVITE_CONFIRMATION`, its queue head, type and GUID; answered from the event with `RespondToInviteConfirmation`; a second suggestion behind it keeps its popup; B's `CanInvite` and assistant in a party, a raid, a raid as assistant | The raider page's Suggérer and the auto-accept setting (6.9), offered only if this passes. Needs a consenting third character. | suggestions procedure (A), suggerer (B) |
| **R1** `C_EncodingUtil.DeserializeJSON` on made-up JSON: what `null`, `[]` and `{}` become; escapes, `ä` and a surrogate pair; quoted and bare 18-digit ids; whether malformed text raises or returns nil; a 60 KB made-up export, timed, its ids and names kept | The Raid-Helper import (#111): the client's decoder, or one of our own that keeps numbers as their source text (plan section 3). | raidhelper procedure |
| **R2** A multi-line `EditBox` with `SetMaxLetters(0)`: what `SetText` keeps at 60 KB, 256 KB and 1 MB, and how long `GetText` takes; a 60 KB paste through the clipboard, the longest frame while it lands; a `|` and an accent pasted from outside the game | The paste box: no silent cut, no freeze, and whether a pasted `|` comes back as `||`. | raidhelper procedure |
| **R3** A real Raid-Helper export pasted and decoded by the client, read by shape only (fields, types, counts; its ids compared with the text's, digit for digit) | The parser's input, decoded in game. The same export, read offline on 2026-12-09, is in #111 (comment 7558806303). | raidhelper procedure |
| **A6** A chat line's sender GUID (arg 12): plain, empty or secret, by chat type (guild, officer, party, raid, whisper, say) and context (in combat or not; outside, in a dungeon, in a raid); a plain one on the roster or not, or "roster unknown" while the roster isn't complete | Mains in chat (#63, step E of #5): whether a line can be matched to a character by GUID where it matters. Counts only. | comptes, listening from load (`/fp partout chat`) |
| **A7** The "has come online" / "has gone offline" lines (`ERR_FRIEND_ONLINE_SS`, `ERR_FRIEND_OFFLINE_S` on `CHAT_MSG_SYSTEM`): a GUID (arg 12), a player link, and whether the name they give is exactly one roster member ("roster unknown" while the roster isn't complete) | The same, for presence lines. Counts only. | comptes, listening from load |
| **B1** The guild bank's open: the interaction manager's GuildBanker show, `GUILDBANKFRAME_OPENED` (AltStable: never fires), when `GetNumGuildBankTabs()` turns non-zero | Core banks (#189, docs/CORE-BANK.md section 9): when the recorder may start. | banque procedure |
| **B2** `QueryGuildBankTab(i)` on a tab the window isn't showing: does `GUILDBANKBAGSLOTS_CHANGED` follow, how soon, and does it fill that tab (cold, then warm) | Whether one open reads every viewable tab, without `SetCurrentGuildBankTab`. | banque procedure |
| **B3** Completion: occupied slots whose link is missing, secrets, a random-suffix item; the tabs' fingerprints cold and warm | The recorder's complete-or-nothing rule (F10). | banque procedure |
| **B4** Interference: the shown tab before, during and 2 s after a sweep; the owner clicking tabs, Log and Info during a slow sweep; an item moved mid-sweep; the vault closed and reopened quickly | That the recorder never disturbs the window (F10). | banque procedure |
| **B5** The slots after the window closes: still readable, the same fingerprints? | Whether a read may finish after a close. | banque procedure |
| **B6** `GetGuildBankMoney()`: readable or secret | Gold in a snapshot. | banque procedure |
| **B7** `GetGuildInfo`'s rank index against the roster's own row, in Parse Partout and in a core's bank guild | The snapshot's `rank` (section 3). Names are never saved: "Parse Partout" or "another guild". | banque procedure |
| **B8** A whole read: time and allocations | The recorder's frame budget. | banque procedure |
| **M6b**, the engineer's part: the bot's summon cast on the engineer's own client (22700, 1307385 or 1324661), its spell id plain out of combat in a raid | The repair bot (#196), announced by the engineer's client since M6c (Measured, below). The owner has no bot. | #196's own in-game check, with an engineer |
| **M13**, what run #844 left open (the rest: Measured, below): a plain member's clicks **out of combat** (run #844's "member" was still assistant: handing the lead keeps it); the bar shown again when invited back and the group converted to a raid (step 53 read it while still a party); `DoReadyCheck` and `DoCountdown` from an assistant **in combat** | The raid tools bar (#206): its tooltips and greying, its re-show, « Appel » and « Pull » in a fight. | the bar's own in-game check (RAID-HELPERS.md 8.6) |
| **M16b**, what the raid night left open: the report works in the raid (the owner, 2026-12-20) and at a dungeon's ready check (the owner, 2026-12-20); a member in another zone, and the automatic `READY_CHECK` path (a check from the raid frame or `/readycheck`, not « Appel » or « Buffs »), weren't noted | The report's « unknown » rule across a zone, and its automatic post in an instance (#205). | the report's next raid nights |
| **M2b**, what the second raid night left open (the rest: Measured, below): `preempted` true, and the order of the events when a second ready check starts during the first | Nothing waits for it: the leader's panel (#205, RAID-HELPERS.md 13) doesn't read `preempted`. | two clients in a group, if a feature needs it |
| **M17** A guildmate in the game's own group finder. In a search's results: is `numGuildMates` filled, does it count the leader, do the leader's and members' names match the roster, is any of it secret. Through Quick Join (`C_SocialQueue`): is the system on, is its tab ruled out (`DisableQuickJoin`), and does it list a guildmate's group without a search. Names of non-leaders are readable in results (GlassPearls' LFGWhoProbe, 71139). | #171: mark Blizzard's rows, or rebuild Quick Join's list for the guild. Neither: closed. | chercheur procedure |
| **M18** Our own "Request to Join" for a finder listing. Blizzard's Quick Join opens `LFGListApplicationDialog`, whose addon Forever leaves out (`ExcludeLoadGameType: camelot`). Do `C_SocialQueue.RequestToJoin` or `C_PartyInfo.RequestInviteFromUnit` reach the group's leader, and is the listing's dungeon readable without a search? | #171: Retail's Quick Join, friends and guildmates both (the owner, 2026-12-30). | rejoindre procedure |
| **M19** `CHAT_MSG_LOOT` in a raid under master loot: does every client get the line for what the master looter takes, from how far, in which of the client's words, plain, and how long after the kill. | #324: the boss loot window lists what was taken before anyone with the addon opened the corpse. | Butin.lua, by itself in a raid instance |
| **B9** A 40-line addon whisper of 250 bytes between the owner's two clients, through ChatThrottleLib at BULK and through a raw pacer (one line per 0.5 s): lines arrived, duplicates, order, how long | The `BD` answer (F9). | murmure procedure (A sends), `/fp partout recu` (B) |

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

**comptes** (#5, the owner's two clients, two WoW accounts of one Battle.net account, both
with characters in the guild). Deploy `-Probe` on both. On client A, `/fp partout moi <Name>,
<Name>` names every guild character of the OTHER account(s) (his own names, saved); this account's
come from the probe's own record of each character it loaded on, and Parse Partout's
`craftersOwn`. Then `/fp steps partout comptes`: a scan with both online; the other client logged
out, then switched to another character (each with the presence events seen); a `/reload`, a
character switch on A and a cold start, each scanned right away and once the roster is complete;
the cost per batch. Then the same on client B, naming A's characters. Each scan, out of combat,
saves under its label in `PartoutProbeDB.comptes.samples`: per owner character, the account
predicate's answer, the club's `isSelf` and `bnetAccountId` (its shape, equal to the logged-in
character's), and for an online one Battle.net's answer (BattleTag, account id and GUID equal to
ours: booleans). For everyone else, counts only. No BattleTag, account id, other player's name or
GUID is saved or logged (`test_probe.lua` checks it). Nothing is sent. From load, whatever the
procedure, it also counts what chat lines carry for #63 (A6, A7): listen only, counts by chat
type and context, `/fp partout chat`.

**banque** (#189, one client at a guild vault: the owner's bank alt in the Parse Orange guild,
then a Parse Partout character at Parse Partout's). Deploy `-Probe`, stand at the vault, out of
combat, `/fp steps partout banque`. The probe logs every bank event in order (with the tab count
and the shown tab) and reads the client's slots: per tab its flags (whether it has a name, never
the name), occupied, linked, link missing, secret and random-suffix counts, the distinct ids and a
fingerprint of its sorted `id:count` entries. The steps: the open (B1); a read before anything is
asked; a cold and a warm sweep, each viewable tab asked with `QueryGuildBankTab` one at a time
(B2, B3); the owner's yes/no on the window; a slow sweep while the owner clicks tabs, Log and
Info, and one while they move an item (B4); a sweep during which the owner closes and reopens
the vault (B4); the cost (B8); a read after the close (B5). It never calls
`SetCurrentGuildBankTab`. Since rev 2 (Codex on #191):
- `GUILDBANKBAGSLOTS_CHANGED` carries no tab and comes without a query too, so an event is never
  taken as the answer. A tab counts as **loaded** only when its own contents change after its
  query (`changed`, the time to that change). An event that changes nothing of it is only counted
  (`events`, `nextEvent`: the time to the next observed event), and the tab waits to 3 s: an
  **unchanged** tab is ambiguous, already loaded or never loaded. The timing run needs every tab
  holding an item and a bank not opened since login. A sweep where the owner acts (clicks, a moved
  item, the reopen) is marked so: a change there isn't evidence of a load.
- A sweep belongs to the open that started it: the window's close, or another open, ends it at
  once, so it never asks again or takes the new window's events.
- Each run of the procedure keeps its own results, so a second vault's run keeps the first's.
Saved in `PartoutProbeDB.banque` (`events`, and `runs[<run>]` with `where`, `reads`, `sweeps`,
`cost`): no guild, tab or character name, no item link (`test_probe_banque.lua` checks it).
Rev 1's run #1161 saved `reads` and `sweeps` at the top level.

**murmure** (#189, the owner's two clients with the probe). On A, `/fp partout cible <Name>`
names B's character (the owner's own, saved on A only), then `/fp steps partout murmure`: 40 lines of 250
bytes by WHISPER on the test prefix through ChatThrottleLib at BULK (each callback's time), then
40 through a raw pacer, one per 0.5 s (B9). B counts what arrives per run and mode (arrived,
duplicates, after a higher line, not 250 bytes, how long), never the sender: `/fp partout recu`.
Never GUILD or a channel. `/reload` both.

**raidseul** (#194, docs/RAID-HELPERS.md section 5; the owner's two clients, in a party, THIS
one the leader). Every world entry is recorded on both clients, procedure or not: three readings
(M0) at `PLAYER_ENTERING_WORLD`, the next frame and `LOADING_SCREEN_DISABLED`. The procedure reads
durability in town (M1) and the weapon enchants once an oil or stone is on (M4). A ready check, a
10 s countdown and its cancel are each called from the panel's Run, with the call's own return
and any blocked action recorded, then a step of their own waits up to 10 s for their event (M6).
A secure "Skull on target" button (`/tm 8`) shows out of combat. Then a dungeon: a PARTY message
from a click; an engineer's repair bot used inside, its cast recognised (the summon spells
22700, 1307385 and 1324661, from the client's SpellEffect, effect 28 for NPCs 14337, 254695 and
277849; never 22704 or 1263034, which craft the item; and each bot item's own use spell from
`C_Item.GetItemSpell`: items 18232, 279949, 287961) and announced on PARTY from the spell event's handler, counted only on a `Success`
result (M6b); a leave and a rejoin; one more message. A `/reload` inside and one in combat each
have a reading step that waits for that session's reload entry with its readings in, and is
passed over when the reload was skipped. Addon messages are only on PARTY, on the test prefix, in
three forms (`RP inside <n>`, `RP rejoined <n>`, `RP bot <spell> <n>`). The receiver keeps their
parsed fields and only counts anything else. Names and GUIDs are logged by shape. `/fp partout
raid` reports what a client recorded; the bot's `<n>` matches the sender's `SENT` line.
Beside the procedure, always on, a passive watcher (M6c) reads every nameplate as it appears,
the target and the mouseover: a repair bot's NPC id from a plain GUID is saved with how it
was seen, and per instance type only counts of creatures and secret GUIDs, never a name or a
GUID. So that zero sightings mean something, two witnesses (Codex on #219): a group member's bot
summon, and `/fp steps partout bot`, where the owner presses Seen at a bot and reads each source
on it on purpose: the mouseover by typing `/fp partout bot` with the cursor on it, the target
and every nameplate shown by a Read press. Each read's shape is recorded (the bot, a secret GUID,
or inconclusive: another NPC, a player, nothing) and judged once. Its tests: `tests/test_probe_raid.lua`.

**outils** (#206, M13; the owner's two clients in ONE raid group, in town, THIS one the leader
first, a hostile mob near to hold them in combat: Forever has no training dummy). The probe shows its own bar, built as docs/RAID-HELPERS.md
section 8.2 binds the real one: Skull and Cross (`*type1` raidtarget, `action` set,
`shift-action1` clear), Effacer (left clear, right clear-all), Suivante (left set, no `type2`,
both edges, `useOnKeyDown` false, its `PostClick` advancing skull, cross, moon, square on a left
release out of combat and resetting on a right one). Its driver is `[@raid1,exists] show;
hide`. Each mark step counts `RAID_TARGET_UPDATE` and blocked actions from its own start (by
record number, never time: an event and the next step share a frame) and reads the target's
mark by shape; questions ask what the eyes saw. In combat, `SetAlpha(0.5)` on the bar and its
shown state half a second in. A 5 s countdown left to finish: its click, then a step that
watches 8 s from the click (or to a cancel event) and passes only once a start was recorded.
Then the permission walk: this client hands the lead to the other character (only the leader
can promote, Blizzard's UnitPopup), then this one a plain member, assistant, everyone
assistant, demoted in combat, each with a mark, a clear-all, a ready check and a countdown from
clicks; the three permission reads and the roster and leader events at each step; the client's
`UI_ERROR_MESSAGE`. Demoted in combat, the set and the clear-all (`SetRaidTarget` and `RemoveRaidTargets`, two protected calls) are separate steps, a cross left on the mob so a refused clear-all shows. A Run step completes as its handler returns, before the server answers, so
each click is followed by a question whose check reads what came after the click (the click is
its baseline). Another player's countdown cancelled from here, its start counted from the
step's own start. `START_PLAYER_COUNTDOWN`'s `timeRemaining` is its second argument
(`initiatedBy, timeRemaining, totalTime`, 71542). Last, removed from the raid in combat (the bar must hide) and
invited back (it must show). The bar goes as the panel leaves the last step (not on a Back).
`/fp partout outils` reports. Its tests: `tests/test_probe_outils.lua`.

**signaux** (#236, M14; the owner's two clients in a group, a party is enough, near a hostile mob,
out of combat). It measures whether a ping can go out without a target. The answer decides the
raid tools bar's « Sans cible » setting.

How the probe is built:
- **Panel:** two buttons, « Ping here » and « On me ».
- **« Ping here »:** a secure button with no action of its own. A `SecureHandlerWrapScript`
  pre-body on its `OnClick` shows a full-screen secure action button: the layer, at
  `FULLSCREEN_DIALOG`, `*type1` macro. It acts on the left release only.
- **The layer's click:** its own wrap hides it after its action. A right click hides it and
  cancels the action. The pre-body must return a message, or the post-body never runs
  (`SecureHandlers.lua`, `Wrapped_Click`).
- **On the release:** the layer takes only the release, so it sets `useOnKeyDown` false. The
  client acts on the press by default, so a layer without it would never ping.
- **The layer's macro:** first `/ping [@cursor] 1`, the mode Blizzard says passes through all UI to
  the world. Then `/ping [@mouseover,exists] 1; [@cursor] 1`, set out of combat between steps.
- **« On me »:** `/ping [@target,exists][@player] 3`.

What each step records and asks:
- **Records:** a `PreClick` on the layer records the button, `UnitExists("mouseover")` and
  `("target")`, and whether in combat. The layer's shows and hides are recorded with the combat
  state. `C_Ping.GetCooldownInfo()` is read 0.2 s after each ping, every field shown, along with
  the client's `UI_ERROR_MESSAGE`. Each sample is read once, after a left click only, and keeps
  its open window in ms (`window`) and its click's record (`origin`). The cooldown step's
  summary counts every sample by its attempt, not only the last.
- **Questions** ask what the eyes saw on both clients:
  - a ping on the ground;
  - a right click cancels;
  - a click on an NPC, with each macro: on the unit or the ground?
  - « On me »;
  - the same in combat: the layer must be shown in combat, not before, and the click made with
    no target;
  - five fast pings: the cooldown. Then (rev 2) four more, counted: yes if all four appeared,
    else the count in the Note box.
- The panel goes as the panel leaves the last step. `/fp partout signaux` reports.

Its tests: `tests/test_probe_signaux.lua`.

**marqueurs** (#241, #242, M15; the owner's two clients in a group, a party is enough, this one
the leader, near NPCs and a hostile mob, out of combat). It measures the two ways the owner
asked to mark (2026-12-19), before either is built on the raid tools bar:
- **#241:** a mark on the unit under the mouse, by a key. A click on the bar can't reach that
  unit (M14), and `SetRaidTarget` is protected.
- **#242:** ground markers, by two clicks, like the pings' layer.

Already measured elsewhere, so not again:
- `[@mouseover]` in a secure macro run by a key over a unit (GlassRaidFrames' hover key);
- the `raidtarget` action on the target (M13).

How the probe is built:
- **The key:** while the procedure runs, `F9` is an override binding (`SetOverrideBindingClick`,
  set and cleared out of combat) that clicks the probe's hidden secure button,
  `PartoutProbeMarqueKey`. Its `PreClick` records the mouseover and the target at the release.
  Its action, set out of combat between steps:
  - `/tm [@mouseover,exists][] 8`, the skull on the mouseover, else the target;
  - then `/tm [@mouseover,exists][] !8`, the never-toggle form;
  - then the `raidtarget` action with `unit` `mouseover`, the square, `set`.
- **« Sol »:** as signaux's « Ping here », its wrap shows a full-screen layer whose left
  release runs `/wm [@cursor] <n>`, for markers 1, 8, then 9.
- **« Effacer »:** `/cwm all`.
- **After each:** `IsRaidMarkerActive(1..10)` is read 0.5 s after each ground click and after
  « Effacer ». `RAID_TARGET_UPDATE`, `UI_ERROR_MESSAGE` and blocked actions are recorded.

What it asks: the skull on the NPC under the mouse, then on the target, the toggle, the `!`
form, the square, the skull in combat; a ground marker where clicked, a second of another
look, whether a ninth exists, one in combat, and « Effacer » clearing them. The panel and the
key go as the procedure leaves its last step. `/fp partout marqueurs` reports.
**marqueurscible** repeats only the target steps, in clearer words.

**marqueursclic** (M15c, 23 steps; the same group, near a hostile mob) measures the design a
review proposed for #242's rework, as two Forever addons ship it: the game's own secure
actions on two buttons.
- **« Crâne »:** left, the `raidtarget` action with `toggle` (Blizzard's code compares
  `GetRaidTargetIndex`, secret for a marked unit, in secure code); right, the `worldmarker`
  action with `toggle`, which calls `PlaceRaidMarker(8)` with no position: the client's own
  placement, or `ClearRaidMarker(8)` when it's down.
- **« Effacer »:** left, `clear`; Shift-left, `clear-all`; right, `worldmarker` `clear` with no
  number, every ground marker.
- **Shift + the key:** `/wm [mod:shift,@cursor] 8`, else `/tm [nomod:shift,@mouseover,exists][nomod:shift] 8`,
  on `F9`'s override alone: does Shift-F9 reach it?
- **Recorded:** each click, its button and Shift, and what is down at every
  `RAID_TARGET_UPDATE` (`IsRaidMarkerActive`, read again then: a ground marker placed by the
  client lands after the click).

It asks: the skull on, then off, the targeting circle and the marker where clicked, the
removal, Esc cancelling, Shift + key, « Effacer »'s clicks, and all of it in combat.

Its tests: `tests/test_probe_marqueurs.lua`.

**appel** (#205, M16, 14 steps; the owner's two clients in a party, this one the leader, out of
an instance and of combat) measures what the ready check's report in raid chat needs. The
probe's « Appel » button reads every member's helpful auras by index (counts by shape; each
plain aura's spell id and icon, never a name; the food found by Method Raid Tools' food icons),
posts three test lines (« [PartoutProbe] appel 1/3 »…) on PARTY, or RAID in a raid, inside the
click, starts a ready check, then posts one line from `READY_CHECK` (on the client that started
it: the path for a check started elsewhere), one from a one-second timer (a queue's path) and
one from `READY_CHECK_FINISHED`. Its own lines heard back are counted (a secret text counted,
never read), and the other client says which it saw. Four rounds: side by side; the other Well
Fed and buffed; 200 yards away or in the next zone; converted to a raid. A Stop hides the
button. Its tests: `tests/test_probe_appel.lua`.

**Butin.lua** (#324, M19; both of the owner's accounts in the raid if possible). No procedure and nothing to arm: it sends
nothing, so in a raid instance each client records by itself, a `/reload` included. Kept: each line about a rare item or
better (its id, count, which family of client formats, one item and a stack sharing their words, whether its receiver is the player, in sight, in range, the seconds since the
last kill), the others counted; each loot window's rare items with their creature GUIDs; the pulls and ends, with the addon's
version. Never a player's name or GUID. `/fp partout butin` lists it. The two clients' records, compared, say
whether the one that never opened the corpse was told everything. Its tests: `tests/test_probe_butin.lua`.

**raidsoir** (#194, M2, M3, M5, M8 to M12; a raid night, both of the owner's accounts in the
raid). **Passive**: nothing to run during the night. Entering a raid instance unarmed (never a
dungeon) opens the one-step procedure `raidsoir` on each client, 3 s after the loading screen,
unless another procedure is running (then a console line says `/fp partout soir on`): **Arm**,
or Skip for not tonight. It asks again at the next raid entry; an Arm pressed after leaving the
raid (a dungeon since the prompt opened) arms nothing. A `/reload` disarms; so does a dungeon or
a battleground, while the open world (a trip out to repair) keeps it armed. A disarm ends the
encounter it was in (its timers and 30 s snapshots never carry over to a later arm).
Armed, the watcher records the ready checks (each member's status by `raidN`, then a snapshot:
`C_Secrets.ShouldAurasBeSecret()`, the player's and one other member's auras by index, `boss1`'s
and the target's debuffs with Judgement of Wisdom found by id (20186, 20268, 20352 to 20355,
25757, 25758, the client's SpellName at 71542), roles, power type and power max counted by
plain, secret or raised, the porting guide's alpha path on each member (a colour curve, alpha 0
at 0 and 1 at 0.01, into `UnitPowerPercent`, the result's `GetRGBA` alpha straight into
`SetAlpha` on a texture of ours: the alpha's shape and whether it took; a secret colour is said
and never indexed or compared), each member's class, power type, alpha and `SetAlpha`'s result
counted together (`byClass`; a class and power bucket with mixed results says nothing about a
healer without a targeted read), the main hand's temporary enchant), each ready check's start and
end kept apart (M2b: `preempted`, the initiator's shape only, the newest 80), each encounter's start and end (snapshots 5 s
in, then every 30 s until its end; one `RS boss <id> <n> <tag>` on RAID 10 s in, and one `RS kill`
or `RS wipe` 5 s after its end (M8b), each send kept with its result,
`InChatMessagingLockdown()` and where the client was, the newest 80 (a receipt keeps where too: a
player can release and zone out first, so M8b counts only a send and a receipt both in the raid); an
earlier end cancels the first, a new pull the second; RAID echoes to its sender (NodeRadar) and both clients send, so the session's
random tag tells a receipt `self` or `peer`, and only that word is saved), each end's list of
boss units (#256, M10b: the argument absent, nil, secret, raised or a table; for each entry, each
field's shape and its value when plain, the names of its keys when none is a documented one; the
newest 40 ends, kept apart from the 300 records, which roll over in a night),
`ADDON_RESTRICTION_STATE_CHANGED`, a player's `UNIT_DIED` (its GUID's kind only),
`INCOMING_RESURRECT_CHANGED`, `RESURRECT_REQUEST`, every member's dead or alive polled once a
second in combat (the transitions), and the loot window by shape (the link's, the source GUID's
kind, the loot method). `/fp partout soir healer` reads a healer the owner targets whole (in the
raid, role, class, power type and max, the alpha path; no unit or name saved), optional. Nothing
asks the owner what happened: the night's Warcraft Logs report (the shared tool) gives the
kills, wipes, deaths, battle resurrections and who healed, matched to the record by encounter
and time; only counts, encounter ids and classes go into the findings. 80 snapshots and 300
records are kept. `/fp partout soir` reports. Its tests: `tests/test_probe_soir.lua`.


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

**couverture** (#6, one client; P2 measured click by click, after the onglet run). Over Lister,
Parcourir and Qui in turn: the owner clicks all over our page where Blizzard's controls sit, and a
click watcher logs the frame that takes each click inside the page's area and where the keyboard
focus goes. A step passes with at least five clicks, all ours (the eye counted apart). Then the
hover on the close button, the selected tab clicked again, `/who` (`WHO_LIST_UPDATE` counted, the
three pages' shown state logged then and a second later, a screenshot), and Browse's two dropdowns
(shown or not), one left open across `/fp partout page`. Every wait counts from its own step.

**lister** (#6, one client, PR C's board deployed). P2 over Lister on the shipped board: the board
shown over Lister (tab 1, a category picked), then the same click watcher, a click on any frame of
Parse Partout's page or band counting as ours; at least five, then whether any of Lister's
controls reacted.

**groupes** (#6, the owner's two clients; A runs the panel, B only needs the probe). A GUILD ping
finds B (its pong's sender, kept in memory). The invite from a click (P4); the group read (P7);
`SendTell` from a click, then a whisper and a party line by hand (P5); on B, the probe's page
while A lists the group and edits the listing (P2); a promotion back and forth and a raid
(P7); leaving. Then B sends `/fp partout advert` and logs out at once: A logs each roster read
until B reads plainly offline, up to 10 min (P8).

**instance** (#6, the owner's two clients; A inside a 5-player dungeon, B outside). A whisper
typed in the box `SendTell` opens, outside then inside, known sent by A's own
`CHAT_MSG_WHISPER_INFORM` (counted only; P5). The lockdown, combat and roles inside; GUILD and WHISPER pings each way, with the pongs; a ping in combat; the
lockdown's end after leaving, timed from entering the world (P6, P11). An addon message with a
secret value is counted and logged by shape.

**armurerie** (#36, one client, out of combat; a character with a profession for the last step).
Deploy the dummy pack first: `python Tools\PartoutProbe\dummy_pack.py <dir>`, then
`pwsh Tools\deploy.ps1 -ProbeOnly -Pack <dir>\ParsePartout_Armory` (Parse Partout's dev copy
must be deployed too: the pack depends on it). `<dir>` is anywhere but the AddOns folder: the
deploy refuses a source that is, or overlaps, the installed pack. Its data is invented (ids from 900001, random
recipes, as many as the real guild's) and its pictures are a synthetic test picture: a gold band
on top, a red column on the left, PP in a white ring, a checker row. The pack's state; a load of
a name that isn't there; the pack disabled for the character, a load, then enabled again; the
load itself, timed and weighed (A1). A refusal passes only when the calls ran, and the disabled
case only when the enable state read 0 before the load and above 0 after. The six pictures, square and round, a screenshot and a
question (A2). An invented guildmate's tooltip with the portrait inside, then beside, a
screenshot each, and what clears it (A3). The profession names (A4). The player's own Armory id
and professions (A5): the step fails without a profession id in the player's club row, since
there would be nothing to compare.

**chargement** (#36, one client, out of combat, after a `/reload`): the armurerie procedure's
first four steps alone, the load-on-demand ones (A1), for what run #855 left open. The
disabled case passes the character as its GUID, as Blizzard's AddOn list does
(`Blizzard_AddOnList/AddonList.lua:16`), and asks no load unless the enable state reads 0, so
the next step's load is the session's first. The load step fails a load that isn't the first.

Both: take the pack out afterwards with `pwsh Tools\deploy.ps1 -RemovePack`:
`Remove-Probe.ps1` doesn't, since it is a separate addon.

**publier** (#6, PR C's final pass; one client, a dev build, out of combat, in Parse Partout).
Nothing is measured here: each step sets up one state of the publishing form through the addon's
own paths, and the next step waits for the redraws, logs the form as drawn (our strings, the
finder's effective scale) and takes a screenshot. The states: a Deadmines group full, a spot
open, too many (in French, then in English on the longest dungeon of five), Publier's tooltip; the
lead passed and taken back; an edited listing that ends, then posted as new; raids of 10, 19, 20
and 24 on Zul'Gurub and of 24, 39, 40 and 40 with six unknown on Molten Core, with the unknown
and estimated tooltips; Autre without an instance and 11 damage; an 80-letter note; too many and
the raid of 40 at effective scales of 0.8 and 1.0. Nothing is sent or invited (the demo). It
switches the addon's language and the finder's scale, and puts both back at the end or on Stop
(the language found is kept in `PartoutProbeDB.publier`, so a `/reload` on the way loses
nothing). `tests/test_probe_publier.lua` walks it on the stub finder and checks each state's
snapshot.

**tableau** (#6, the V3 comparison carried from PR C to PR D's in-game run; one client, a dev
build, out of combat, in Parse Partout). Hands-free: each setup runs on arriving at its step, and
the next one waits for the redraws, logs the board as drawn (the rows' kinds, the mode, the
scroll, the tooltip's first line) and takes a screenshot. The states, by V3 frame: 1 browsing
(`/pp demo`), 2 applying (the first joinable listing's inline form), 15 a long board (scrolled to
the end), 17 long texts (the longest note's tooltip), 9 publishing (`groupe`), the `quatre` demo's
form, 10 the leader (`groupe` published, three applicants), 11 a raid (`raid` published on
Molten Core with no minimum, five applicants) and the availability panel (its instance's menu
measured inside the panel, `GetLeft` / `GetRight`); in French and English (the addon's language:
an English client keeps its own instance and class names), at effective scales 0.64, 0.8 and 1.0:
54 shots, about 5 s each. Nothing is sent or invited (the demo). The language and the finder's
scale are put back at the end or on Stop (the language found is kept in
`PartoutProbeDB.tableau`). `tests/test_probe_tableau.lua` walks it on the stub finder.

**chef** and **candidat** (#6, PR D's acceptance run; the owner's two accounts, both in Parse
Partout with the probe, solo; the live board). A (`chef`) leads, B (`candidat`) applies; each
step waits on what its own client has, so the panels keep in step without talking. A: a listing;
B's application gives one line (the [Voir] links the board made) and the button's count; the
sound (asked); the button's tooltip line; [Voir] with the right button, then the button's
left-click, each at B's row (the panel's pin) with the count gone; B's second application gives
no second line; Shift-left-click the board, a plain left-click with nothing new the directory;
the combat refusal (optional); Refuser; a one-spot listing; B's availability and a whisper from
its row (`CHAT_MSG_WHISPER_INFORM`); Inviter (the invited row has no Inviter); the join filling
the listing and lowering B's availability; Republier sending nothing; the switch off clearing
every count, then on; a last listing, then A logs out. B: A's listing counted until the board
shows it; the application, withdrawn and made again; the refusal and the invite counted as
answers; a `/reload` (what B needs after it is kept in `PartoutProbeDB.alertes`) and A's listing
back by the query; the availability, lowered on joining; A's listing ended by A's switch, hidden
once A reads offline, gone at its expiry. The log holds our strings, GUIDs and the board's ids.
`tests/test_probe_alertes.lua` drives each procedure's waits with the other client's messages;
the group, the `/reload` and the logoff are left to the game.

**chef2** and **candidat2** (#6, the rerun of what the first pass of chef and candidat didn't see,
below; the same two clients). Each step that needs the other client idle says what that client's
panel must show first. A: a one-spot listing, B's application, Refuser once B's finder is closed;
B's availability seen; a new one-spot listing, B applies, Inviter, the join filling it (an
auto-accepted invite is fine); posting again while leading the group (while the form is open, its
state is logged: Publier enabled or not, its explanation, its error); the switch off, then on;
leaving the group, a last listing, the logoff. B: the refusal counted with the finder closed (an
answer that came while the finder was open is reported, not waited for); the answer seen; the
availability panel measured in game, then raised (its error line logged if it refuses); the join
lowering it; A's listing while leading, ended by A's switch; out of the group, A's last listing,
hidden once A reads offline; its expiry, optional (7 min).

**artisans** (#8, `docs/CRAFTERS.md` section 8; one client, a character with two professions or
more, out of combat; deploy `-ProbeOnly`). First, before the auction house is opened this
session: the `AUCTION_*` names, `C_Item.GetItemClassInfo` and `GetItemSubClassInfo` for the
classes the auction tree uses; 24 crafted items unlikely to be cached, and one id no item has:
`GetItemInfoInstant` and `GetItemInventoryTypeByID` at once, then `ITEM_DATA_LOAD_RESULT` (answers
synchronous or not, failures, the slowest); four enchantment spell names. Then in the profession
window: a test tab of ours under the lowest native tab, and a test page over Blizzard's pages, one
level above the highest frame under them. Each path shows our page, then selects a native page,
and must dismiss it; the step logs every signal that fired (OnMouseUp on each native tab, with
Blizzard's left-button and pointer-over test; OnShow on both pages and the window;
`TRADE_SKILL_SHOW`, `TRADE_SKILL_CLOSE`, `SKILL_LINES_CHANGED`, `TRADE_SKILL_LIST_UPDATE`): the
selected tab again, the overview tab (again too), another profession's tab, the same profession
cast while its page shows, another cast, a tradeskill link's click; Off (our page closed as the
kill switch would: the checkmark back on the native tab underneath); Esc and a reopen; optionally a
profession learned. With the taint log on: Blizzard's controls under our page (yes/no), then the
window used normally (yes/no, and no blocked action). The drawer: the overview tab's anchor moved
200 px, through a refresh of the tabs (a cast), and put back as found. The crafters index built
three times from the Armory pack Parse Partout accepted (time and memory). Combat with the window
and our page open (yes/no, no blocked action). `/fp partout artisans` logs the tabs and pages now.
`tests/test_probe_artisans.lua` drives the paths on a stub window.

**`artisans2`** (`/fp steps partout artisans2`, the same file) is the rest of it after run #645: the four paths whose steps ended before our tab was clicked (each step now says to click our tab first), our page and WhatsTraining's (its page's `OnShow` closes ours; the question is whether ours closes its), the covers over the rank bars on both pages (yes/no, with a screenshot), and Blizzard's controls under our page with the taint log on. Our test tab now goes under the lowest tab **of the chain** only, never one anchored to the window. Each path step names its own action: a dismissal by another way out (a tab clicked during a cast step, Esc during the link's) is recorded as inconclusive, its signals counted from our page's show. The profession is checked too: the tab clicked, or the one shown after a cast, against the one under our page when it opened (the same or another, as the step says), and the link step needs the link's own click (`EventRegistry`'s `ChatFrame.OnHyperlinkClick`, fired for every chat link; `SetItemRef` fires for `addon:` links only). The taint log's writes are read back, and a step that fails to set it stays for Retry.

**Core invites (#107), `Invitations.lua`** (docs/CORE-INVITE.md section 9). The owner's two
clients, A (runs the panel) and B (the probe only); out of combat and instances. **Nothing is
ever sent where the guild reads** (the owner, 2026-12-07): the file's one sender refuses any chat
type but PARTY, RAID and WHISPER, a whisper to anyone but B or the offline alt, and a line
without the probe's mark; invites go only to B, the offline alt, the third character and a
made-up name (`tests/test_probe_invitations.lua` checks each). B is taken from its whisper
"test" while the first step waits; `/fp partout alt <First Surname>` names the owner's offline
character and `/fp partout tiers <First Surname>` a consenting third one, in memory only. Lines
are logged as the global they match, names as labels ("B [2 words]", "the offline alt").
Their lifecycle is a contract agreed with Codex (#110, four rounds), stated at the top of the
file: a timer belongs to the collection step after its button (any exit from it, Done included,
cancels a send not yet made); an arm (the convert, the reinvite, "inv", the auto-answer, the
wait for "test") belongs to one step and ends with it; every measurement record carries an
evidence generation, advanced at each procedure's start and on Stop or Back, and every
measurement wait has a check that re-reads it, so a step reached by Back and finished by hand
fails without fresh evidence. Skip never abandons (on a question it skips the answer); a skipped
Invite or Warn button clears its send. Stop or Back cancels every timer, ends every arm, sets the
earlier evidence aside and puts the taint log back.
- **invitations** (M1, M2, M4): an invite from a timer 5 s after a click, the convert from B's
  join, a reinvite from `GROUP_ROSTER_UPDATE` when B leaves. The timer button refuses (Retry)
  while B is in the group. Each M1 path is checked by B's join after that very send; when B
  didn't join, a click invite follows, and the event convert fires only on B's join after this
  attempt's timer invite or that fallback. M2 and the grouped M4 case run only with B in the
  group. Then the system lines: B already in the group, declined, the made-up name, the offline
  alt, an invite left to expire, a second invite while one is pending, and a pending invite
  across A's `/reload`. The decline wait ends only on B's `ERR_DECLINE_GROUP_S`; the expiry wait
  on B's `ERR_DECLINE_GROUP_S`, `ERR_JOINED_GROUP_S` or `ERR_RAID_MEMBER_ADDED_S`, or B joining
  after that invite; else each runs its whole window (90 s, 4 min), and the verdict says which
  ended it. "After the send" is by line number, not time.
- **avertir** (M3): from one click a PARTY line and 10 whispers to B; then paced from a timer;
  then a whisper to the offline alt. B's probe counts the marked lines it receives (`RECEIVED`).
- **inv** (M6): from B's alt, then its main, a "test" whisper (who B is now), then "inv",
  answered from the handler with an invite.
- **social** (M5): one client. A test tab of ours under the Social window's pooled tabs and a
  test page over its content, then the paths that must close it, then the taint log on while
  Blizzard's Raid page is used. The placement checks measure the live geometry, read only; the
  counts' baselines are of the current attempt. The taint log: the value before is saved only
  when readable, before any write; each write is read back, its step held for Retry; the
  exercise runs only with the log reading 1 and a saved value; Taint off with nothing saved is a
  no-op; a saved value is restored on Stop, Back, a skipped Taint off and the probe's next load
  (a `/reload` mid-exercise). Its counts (rebuilds, `FeatureAvailabilityChanged`, open requests)
  end the procedure; the session reads `Logs\taint.log`.
- **suggestions** on A and **suggerer** on B (M7): the suggestion needs a consenting third
  character C (asked by whisper, never in guild chat). The owner has none (2026-12-08): with no
  C named (Skip on the third's step), every step that needs C is passed over, and B's rights in
  a party, a raid and as assistant are still read. B suggests C from a click (the popup decides), then
  from a timer with A's auto-answer armed (only a SUGGEST whose GUID is C's roster GUID, the
  queue's head, once per event); B's panel waits for its timed suggestion to go before moving on.
  Optionally a fourth character D's suggestion behind it: C's is held until a later
  confirmation, then answered once; the head read right after is the verdict ("a distinct
  non-C confirmation was pending right after C's answer"; a failed answer or C still at the head
  is negative; an unreadable head is inconclusive; the queue can only be read at its head, so
  D's identity is the owner's answer). B's rights in a party, a raid and as assistant.

**raidhelper** (#111, the plan's section 9; one client, out of combat, nothing sent). R1 runs on
arrival: 17 made-up cases through `C_EncodingUtil.DeserializeJSON` (the six malformed ones must
be refused, by a raise or nil, never half read; the quoted ids, the object and the escapes must
come back exact; the escapes case holds `\u` escapes, built from a backslash variable so no
editor turns them into the characters), then a 60 KB made-up export, timed. R2: `SetText` at
three sizes on arrival; then a window of two boxes opens, the top one holding the made-up export
(its one pipe doubled, as a box stores it) selected: the owner copies it and pastes it into the
bottom one, and the step compares what came back with the source, as is, with its pipe doubled,
or once `||` is read as `|`; the typing events, and the longest of the two frames after each
typed or pasted change (so a stall while the owner copies or waits isn't counted). Then `a|b ä`
typed outside the game and pasted: named only when it's that sample, as is or with its pipe
doubled; anything else (an export still on the clipboard) is logged as its length and pipe
counts. R3: a real export pasted, decoded, logged by shape only (`analyze`: key names, types,
digit counts, className and specName counts, the names' accents and pipes as counts); a failed
decode is logged as "it raised" or the type returned, never the decoder's message, which may
quote the paste. Nothing pasted is saved; the boxes are emptied as the procedure leaves them,
and the window closes on Stop and at the end. Its tests, `tests/test_probe_raidhelper.lua`,
check that no name, id or decoder message reaches the log.

**fiche** (#134, the Armory sheet; one client, out of combat, nothing sent, the chat box never
touched). F1-F4 run on arrival. F1 reads the nine class trees (`TREES`: their display groups,
SkillLines and node counts, from the Trait tables at 71346, #134 step 0) and requests the sample
spells F2 reads. F3 asks `C_TooltipInfo.GetTraitEntry` for rank 1 and the last rank of two
talents per class (the priest's Wand Specialization too) and saves their lines in
`PartoutProbeDB.fiche.ranks`. F4 parses each equipped link (the shirt and the tabard left out),
rebuilds it from the id, the enchant and the bonuses, and compares the names and the tooltip
lines (`C_TooltipInfo.GetHyperlink`); the fields go to `PartoutProbeDB.fiche.items`, with the
character's name, to compare offline with its Battle.net answer. F5 opens a window of the 27
backgrounds (quarter size, Classic's four parts), the branches, the arrows and a talent button
with its rank border; F6 shows the item with the most to rebuild (a suffix, an enchant) in two
tooltips, rebuilt and equipped, and previews the rebuilt link in the dressing room; F7 hangs a
grey 330 px panel right of the side tabs' outer edge (the rightmost shown child of the frame
whose left is past its right), on the guild window, then on Parse Partout's. Each window closes
as its step is left. Its tests, `tests/test_probe_fiche.lua`.

**fiche2** (#134): F3 again, once the text has loaded. It asks for every sample's spell
(`C_Spell.RequestLoadSpellData`), waits until each rank 1 and last rank have a description (a
line longer than the blank name and "Passive"; 30 s at most), then compares them and saves the
lines in `PartoutProbeDB.fiche.ranks2`.

**chercheur** (#171, M17, 9 steps; the owner's other account's character listed in the finder, then a
guildmate who isn't a group's leader if one can be had). The owner searches, the probe only reads:
`C_LFGList`'s results on hand, and `C_SocialQueue`'s groups before any search, after the other
character lists itself (polled for a minute) and in combat. Counts only: never a name, a GUID, a title
or a comment. It never searches, applies, asks to join, invites or writes in chat. `/fp partout
chercheur` reads both now. Its tests: `tests/test_probe_chercheur.lua`.

**rejoindre** (#171, M18, 10 steps; the owner's other character alone and listed). It reads that listing
without a search, then sends the two candidate requests, one per click, and asks what the other client
showed. **A request only ever goes to a group whose every member and leader is the player's own
character**, by this account's records or the addon's own evidence, never a guild note's link; checked again at the click; never while grouped or in combat.

## Measured

### Our own "Request to Join" (#171): rejoindre, M18 (2026-12-30, 71619)

Run #1373, the owner's two clients, the other character alone and listed. **Both ways reach the leader.**

- **The listing reads without a search:** `HasSearchResultInfo` true for the queue's `lfgListID`,
  `GetSearchResultInfo` gives its one activity, and `GetActivityFullName` its name. The queue's own `activityID` is nil.
- **`C_SocialQueue.RequestToJoin(group, tank, healer, damage)`** returned true, from an addon's click. The leader's
  client showed that the asker "has requested to join your group through Quick Join", under the asker's
  **Battle.net name** (the two accounts are Battle.net friends). Left alone, it timed out.
- **`C_PartyInfo.RequestInviteFromUnit(name, tank, healer, damage)`**: the leader saw "has requested to join your group"
  under the asker's **character name**. Accepted, the asker was in the group.
- Not measured: the first way accepted, the name a guildmate who is no Battle.net friend sees through it, a listed
  group of several, a leader who isn't the listed player's own character, `autoAcceptQuickJoinRequests`.

### A guildmate in the group finder, and Quick Join (#171): chercheur, M17 (2026-12-30, 71619)

Run #1370, one client, the owner's other character listed alone in the finder. Counts only.

- **Quick Join works though it says it is off.** `IsSystemSupported` and `IsSystemEnabled` false, the rule
  `DisableQuickJoin` active, the guild club's box (`socialQueueingEnabled`) false; yet `GetAllGroups()` gave 1 group
  before that character listed itself and 2 after, with no search from this client, and `GetAllGroups(true, true)` 5
  groups, 7 members, every one in the roster. `SOCIAL_QUEUE_UPDATE` fires. Nothing was secret, out of combat.
  A switched-off system may stop any day.
- **Not known yet: the guild, or friends?** Quick Join also lists friends, and that run didn't tell them apart. A
  member's `clubId` was always nil, which says nothing: Blizzard's own code knows a guildmate by `IsGuildMember`.
  `/fp partout chercheur` now counts the guildmates who are no friend, and the listings readable without a search.
- **The finder's results name guildmates.** `numGuildMates` filled and never secret: 1 on the guildmate's listing (so
  it counts the leader), 0 on 24 others, the same as the names matched with the roster on all 25. Every leader (25)
  and member (28) had a readable name.
- Not measured: a guildmate who isn't the leader, combat.

### The third raid night (#194): raidsoir, M2b M8b M10b again (2026-12-30, 71619)

One of the owner's clients, a 20-player raid under master loot, 20:18 to 21:36: three bosses killed (3347, 3348, 3349)
and five wipes, eight ends in all. The other client recorded nothing. Everything measured is as on 2026-12-22:

- **M10b, `encounterUnitStatus`: empty again**, a plain table with no entry at all 8 ends (27 of 27 over the two nights).
- **M8b:** the 8 RAID messages sent 10 s into a fight returned **11**, the lockdown true, no echo; the 8 sent 5 s after
  the end returned **0**, each with its echo. **Still not measured:** another client's receipt.
- **M2b:** `preempted` false at all 10 ends read (one check had begun before a `/reload` and the watcher armed again,
  so its start is missing).
- **A check's end past its time isn't rare:** of the 9 checks seen whole, three ended after their 35 s, at 35.4, 35.9 and
  **37.4 s** (one of 19 on 2026-12-22, at 38.5 s).
- **The auras:** plain at the ready checks, the first index raised in the boss snapshots kept.

Beside the probe, the owner on #213's first real raid: the loot window showed at the kills.

### The second raid night (#194): raidsoir, M2b M8b M10b (2026-12-22, 71619)

One of the owner's clients, a member without the lead, a 20-player raid, 19:28 to 23:08: eleven
bosses killed and eight wipes, nineteen ends in all. The other client recorded nothing.

- **M10b (#256), `encounterUnitStatus`: there, and always empty.** All 19 `ENCOUNTER_END`s had six
  arguments, the sixth a plain table (`issecrettable` false) with no entry and no key, at the 11
  kills and the 8 wipes alike. So it gives neither a boss's NPC id nor its health at a wipe.
  The encounter's id stays the only plain key of a boss's fight. The end came in combat at 9 kills of
  11 and at 5 wipes of 8: the combat state tells neither from the other.
- **M8b, a RAID addon message between pulls: it goes through.** 5 s after each end, all 19 sends (11
  kills, 8 wipes) returned **0**, `InChatMessagingLockdown()` false, out of combat, and each one's echo
  came back within a second, the client still in the raid. The 19 sent 10 s into the fights returned
  **11**, the lockdown true, with no echo, as on 2026-12-20. **Not measured:** another client's
  receipt (the echo is the server's, so the message was accepted).
- **M2b, the ready check's end: `preempted` is plain, and false at a normal end.** 19 checks,
  `READY_CHECK`'s initiator a plain string and its time 35 each time, one `READY_CHECK_FINISHED` each.
  **Not seen:** a second check during a first, so never `preempted` true, nor the order of the events
  then. The leader's panel doesn't read it.
- **A check's end can come after its time.** The 19 lasted 5.5 to 29.5 s, but for one of **38.5 s**,
  3.5 s past the 35 it announced. A deadline of one's own has to leave more than that.
- **As on 2026-12-20:** at the last ten checks one member `ready` and 19 `waiting` at the start, nil for
  all at the end, every aura read plain; in all 60 boss snapshots kept, the first aura index raised and
  the alpha path took on every member.

### The raid night (#194): raidsoir, M2 M3 M5 M8 to M12, and M6c's counts (2026-12-20, 71542)

One of the owner's clients, a 10-player raid (map 3052, difficulty 243), 20:24 to the `/reload` at
22:26: two bosses killed (3487, 3485), then five wipes on 3490. The watcher keeps 300 records, so
the first boss has only its snapshots; the module's `/fp` log covers the rest from 21:04. The
client's own combat log is the ground truth: **the player deaths match on all six pulls recorded
whole** (0, 12, 10, 10, 11 and 10).

- **M8, a RAID addon message at a boss: refused.** Two separate observations:
  - **The sends.** Six pulls, one RAID message 10 s into each, from the one client that recorded:
    result **11** (`AddOnMessageLockdown`) every time, and no echo on that client (RAID echoes to
    its sender). The other client didn't record, so nothing says what it received. No other
    channel was tried.
  - **The restriction.** The Chat restriction (`ADDON_RESTRICTION_STATE_CHANGED` type 5) turned on
    with `ENCOUNTER_START`, before combat, and off with `ENCOUNTER_END`, never at a ready check or
    in trash combat.

  **Not measured:** any send between the pulls. That a message gets through before a pull, after a
  wipe or after a kill is inferred from the restriction being off, not seen (M8b, the next raid
  night).
- **M2, the ready check.** The fields the watcher read were plain: `READY_CHECK`'s time left, and
  `READY_CHECK_CONFIRM`'s unit and answer. It drops `READY_CHECK`'s initiator and doesn't read
  `READY_CHECK_FINISHED`'s argument, `preempted` in the 71542 dump: both are unmeasured, and a
  results panel needs `preempted` for a second check that cuts the first one short.
  `GetReadyCheckStatus(raidN)` is plain for all ten: at `READY_CHECK` one
  `ready` and nine `waiting`, at `READY_CHECK_FINISHED` already nil for everyone, so
  the answers have to be kept as they come. A member of the player's own subgroup
  confirms twice, as `partyN` and as `raidN`. Everyone answered ready in the six checks logged;
  `notready` is shown by GlassRaidFrames from the same call (the owner, in game).
- **M3, auras at the ready check: readable.** `ShouldAurasBeSecret()` false and every aura plain,
  the player's (13 to 18) and another member's (17 to 22), at each check, between pulls, with the
  Map restriction (type 4) on. In all 53 snapshots of a boss fight it's true and the first
  index read raises, the player's own included. The main hand's temporary enchant is readable in
  both.
- **M5, healers and mana.** `UnitGroupRolesAssigned(raidN)` is plain, in combat too: 2 TANK, 2
  HEALER, 6 DAMAGER, the same all night (the combat log has two main healers; the probe doesn't
  tie a role to a player). `UnitPowerType` is plain (a druid's follows the form). `UnitPowerMax`
  is plain for the player only, secret for the nine others. The alpha path (`UnitPowerPercent`
  with a colour curve, its alpha into `SetAlpha`) took on every member, in and out of combat,
  the alpha secret: a mana bar or a fade can be drawn, never compared.
- **M9, deaths and returns.** `UNIT_DIED` carries a plain Player GUID for a member, and
  `UnitIsDeadOrGhost(raidN)` polled once a second in combat sees the death and the return. Each
  Rebirth at a boss (21:28, 22:00) gave `INCOMING_RESURRECT_CHANGED` true, then false, and the
  return, the event on `partyN` and `raidN` both. Three returns had no resurrection in the combat log and
  no incoming event (one was a shaman's, 10 s after the death: Reincarnation, by inference): the
  poll sees every return, the event only a cast one. Nothing says who cast it.
- **M10, the encounter's events.** The id, the name and `success` are plain at a kill and at a wipe
  (`ENCOUNTER_END`'s `encounterUnitStatus` wasn't read): `success` 1 (still in combat)
  and 0 (out of combat, about 6 s after `PLAYER_REGEN_ENABLED` at the longest). `ENCOUNTER_START` comes about 3 s
  before the player's combat. No `BOSS_KILL`.
- **M11, Judgement of Wisdom: unreadable.** The combat log has it on enemies in every pull (20355),
  while the target's debuffs raised at the first index in every boss snapshot with a target.
  `boss1` was never seen as a readable existing unit.
- **M12, the loot.** Under master loot (method 2), a killed boss's corpses gave `LOOT_READY`,
  `LOOT_OPENED` and a second `LOOT_READY`, `GetLootSlotLink` a plain string and
  `GetLootSourceInfo` a plain Creature GUID. A slot without a link answers nil. One client only:
  the second one didn't record.
- **M6c, every creature GUID read in an instance was secret.** Since the watcher was added, reads of
  a non-player unit (one for each nameplate, target or mouseover, so the same NPC can count several
  times): raids **1,345 secret of 1,345**, dungeons **2,631 of 2,631**, the open world **0 of
  3,797**. Tonight's `UNIT_DIED` for trash was secret too, one for each creature death in the
  combat log from 22:20 to 22:25. So none of the NPCs read there could be known by its id. No
  bot was witnessed, so nothing shows whether a friendly one would be exempt; #196 goes by the
  engineer's own announcement instead (the owner, 2026-12-20). Another member's
  cast is mostly secret there (5,211 of 6,391 in raids).

### Marks by key and ground markers (#241, #242): the marqueurs procedure, M15 (2026-12-19, 71542)

Run #879, the owner's two clients in a raid group of two, this one the leader, outside a town.
All 34 steps ran. Nothing was blocked, and Bugsy recorded nothing.

**Ground markers (#242) work on Forever:**
- **Two clicks:** « Sol », then a left click on open ground, placed the marker there, through
  the layer, with `/wm [@cursor] <n>`. Both clients saw them.
- **In combat:** the same (marker 2), nothing blocked.
- **How many:** 1 and 8 each placed a marker of its own look. `/wm [@cursor] 9` placed nothing,
  with no client message, and `IsRaidMarkerActive(9)` stayed false. So 8 markers, as in the
  client's source.
- **Clearing:** `/cwm all` cleared every one, on both clients.
- **Reading them:** `IsRaidMarkerActive(i)` read plain booleans, in combat too.
- **`RAID_TARGET_UPDATE` fires for a ground marker** placed or cleared, not only for a mark on
  a unit.

**A mark on the unit under the mouse, by key (#241):**
- **`/tm [@mouseover,exists][] 8` from a key works:** with the mouse on an NPC and no target, a
  press of the override-bound key put the skull on it. The release's `PreClick` read
  `UnitExists("mouseover")` true.
- **In combat too:** the skull went on the mob under the mouse, nothing blocked. The player had
  that mob targeted (`target true`), so `[@mouseover,exists]` came first.
- **The skull moves:** marking a second NPC took it off the first (two `RAID_TARGET_UPDATE`).
- **The `raidtarget` action with `unit` `mouseover`** from the key put the square on the NPC
  under the mouse.
- **With nothing under the mouse and no target,** `/tm` raised the client's own error (1061,
  "You can't do that right now."), nothing blocked.
- Steps 6 to 12 ran with no target (`target false` at every press), so their answers say
  nothing about the target. Their wording didn't say clearly that the NPC had to be selected
  (its portrait shown) with nothing under the mouse. Rev 2 says so, and **marqueurscible**
  (M15b, below) measured those three.

**M15b, marqueurscible** (run #883, the same group, an NPC selected and nothing under the
mouse at every press):
- **The target fallback works:** `/tm [@mouseover,exists][] 8` put the skull on the selected
  NPC (one `RAID_TARGET_UPDATE`).
- **A second press doesn't toggle:** the skull stayed, with no `RAID_TARGET_UPDATE` and no
  client message. `/tm` calls `SetRaidTarget`, which sets; the toggle is
  `SetRaidTargetIcon`'s, the game's `RAIDTARGETn` keys.
- **So the `!` form changes nothing:** two presses of `!8`, the skull stayed, no update.
- **For #241:** a key places a mark and never takes it off. Taking one off is « Effacer »'s
  job (the `RAIDTARGETNONE` key, or `/tm 0`).

**M15c, marqueursclic** (run #888, 2026-12-19, 71542, the same group, near a hostile mob; 23
steps, every answer yes, no action blocked, no client message). Steps 4 to 12 used the bar's
own skull (PR #244 at e6039d1) instead of the panel's « Crâne »: the panel recorded no click
there (its five FAIL checks), while the mark and ground marker updates came. The bar's skull
carries the panel's very attributes (`*type1` `raidtarget` `toggle` `*marker1` 8, `*type2`
`worldmarker` `toggle` `*marker2` 8), so those steps measured the bar itself; steps 18 and 21
recorded the panel's own buttons.
- **`raidtarget` `toggle` works:** a left click put the skull on the selected NPC, a second
  took it off (the secret `GetRaidTargetIndex` compared in secure code, as M13 found for
  `set`).
- **`worldmarker` `toggle` works:** a right click brought up the game's ground-targeting
  circle, and a click on the ground placed the skull's ground marker (`IsRaidMarkerActive(8)`
  true). A second right click took it up with no circle. Esc during the circle cancelled:
  nothing placed, no update.
- **In combat both work** (the panel's « Crâne », `combat` true): the mark on the mob and the
  ground marker where clicked.
- **« Effacer »:** right, `worldmarker` `clear` with no number, took every ground marker up;
  Shift-left, `clear-all`, every mark.
- **Shift + an override key reaches it:** with F9 overridden and Shift-F9 bound to nothing,
  Shift-F9 ran F9's button with `IsShiftKeyDown()` true, and `/wm [mod:shift,@cursor] 8` put
  the skull's ground marker under the mouse, with no circle; the `/tm [nomod:shift…]` line
  marked nothing. (A key the player bound with Shift to something else would run that
  instead: the client's own rule.)

### The ready check's report in chat (#205): the appel procedure, M16 (2026-12-19, 71542)

Run #901, the owner's two clients grouped in the open world, out of combat, this one the leader.
Five clicks on the probe's « Appel »: four in a raid group, the last in a party (the group was
already a raid at the start, so step 11 was run the other way round; step 12's check, which
wanted RAID, failed on that alone). No action was blocked and the client gave no error message.

- **Every line got through, from every path:**
  - the three sent inside the click;
  - the one sent from `READY_CHECK`;
  - the one from a one-second timer;
  - the one from `READY_CHECK_FINISHED`.

  - **On the sending client:** each line was heard back, in RAID (« Raid Leader ») and in
    PARTY, every round's `end` line included. Step 7's check reads `end heard false`, but
    that was an early snapshot: Next was pressed at 512156.5, before `READY_CHECK_FINISHED` at
    512180.8, and the `end` line was sent and heard at 512181.1 (Codex on #247).
  - **On the other client:** the owner saw all six RAID lines of the first round (step 5: the
    group was a raid from the start, though step 1 asked for a party). Step 11 asked to
    convert to a raid; the owner turned the raid into a party instead, so step 12's round went
    out on PARTY, and step 13's Yes, to a prompt that still says RAID, is the answer after that
    PARTY round.

  **The timings** (the sender's log, 0.1 s precision): each `READY_CHECK` came about 0.2 s
  after its « Appel » click, and its `start` line went out in that callback, not inside the
  click; the separate timer's `late` line went out about 1 s after the click; step 7's `end`
  was sent at 512180.8 (`READY_CHECK_FINISHED`) and heard at 512181.1.

  So out of an instance, a group line sent from `READY_CHECK` gets through **on the client
  that started the check**, measured with the check started by the « Appel » click. That the
  same holds for a check started by a key, the raid frame or `/readycheck` is an
  extrapolation: the event isn't the click's own call stack, but those paths weren't run.
  **Not measured: sending in answer to a check another client started.** Run #901's two checks with
  `mine=false` sent no `start` line, since the probe sends it only after its own click. The
  report (#205) never sends then.
- **`C_ChatInfo.InChatMessagingLockdown()` was false** and **`C_Secrets.ShouldAurasBeSecret()`
  false** at every click.
- **`READY_CHECK`'s first argument is a name.** `UnitIsUnit("player", it)` answered true on the
  client that started the check.
- **The other member's auras read plainly, by index:**
  - at every click, with no secret aura and no secret spell id;
  - side by side, far away, and with `UnitIsVisible` false.

  Its name and class token read plainly. `UnitInRange` returned a **secret** for both units,
  this one included, so range is never a test.
- **Forever's Well Fed is spell 1249521**, icon 133943. That icon isn't in Method Raid Tools'
  food icon list, so food is found by spell id. The 71542 SpellName table has **30 « Well Fed »
  ids** (19705 to 19711, 24799, 24870, 25694, 25941, then twenty from 1225778 to 1319310), and
  a generator can list them.
- **The buffs seen:**
  - 21564, Prayer of Fortitude, which Method Raid Tools' vanilla list has;
  - this client's own 10952 (Inner Fire), 15473 (Shadowform), 16609 and 22888 (world buffs);
  - the other client's 2383 (Find Herbs), 13032 (Ice Barrier) and 1326891 (Frigid Power).

So the report can be posted from the click and from `READY_CHECK`, out of an instance. Inside a
raid instance the owner saw it work (2026-12-20), without noting which of the two posted it: the
`READY_CHECK` path is still to be seen there (M16b). There the report reads `InChatMessagingLockdown()`
before each line and sends nothing while it is true, as Method Raid Tools does.

### A ping without a target (#236): the signaux procedure, M14 (2026-12-19, 71542)

Run #873, the owner's two clients in a party, outside a town, near a hostile mob. All 21 steps
ran and all 7 checks passed, with no action blocked and no client message.

- **A cursor ping goes through our layer.** The left release on the full-screen secure layer
  ran `/ping [@cursor] 1`, and an Attack ping showed on the ground where the owner clicked, on
  both clients. The layer hid itself after (the wrap's post-body, with the pre-body's
  message).
- **A right click cancels:** no ping, and the layer was gone.
- **A unit can't be pinged through the layer.** A click on an NPC's body put the ping on the
  ground under it, with `[@cursor]` alone and with `[@mouseover,exists]` first: the
  `PreClick` read `UnitExists("mouseover")` false both times. A mouse-enabled layer stands
  between the cursor and the world, so the world's mouseover is empty. A unit is pinged by
  targeting it (the bar's `[@target,exists]`).
- **`[@target,exists][@player]` pings the player:** « On me » with no target put the On My Way
  ping on the owner's character, on both clients.
- **In combat:** the layer was shown by the snippet with the lockdown on, the ping went out,
  and nothing was blocked. The click was made **with a target** (`target true` at the click,
  record #48), though the step asked for none. `[@cursor]` doesn't read the target, so this
  shows the layer and its cursor ping work in combat. Whether combat differs with no target
  wasn't measured: rev 2's check requires no target at the click.
- **Cooldown: there is one.** Six pings tried in about 7 s (records #54 to #79). After the 3rd
  (2.3 s after the 1st, 1.2 s after the 2nd), `C_Ping.GetCooldownInfo()` read a **3-second window**
  (`startTimeMs = 502906640`, `endTimeMs = 502909640`), still open after the 4th (1.4 s later).
  It was closed again after the 5th and 6th. The client raised no `UI_ERROR_MESSAGE`. Whether
  the 4th ping, inside the window, appeared isn't known: the question asked whether all of them
  showed or some failed, and « Yes » answers neither (Codex on #237). The first run's summary
  showed only the last sample, which read zero. Rev 2 ties each sample to the left click that
  made it (a cancel makes none), counts every one by its attempt, and asks yes or no whether
  each ping appeared, with four more counted pings. **Open until a rev 2 run.**

So the bar's « Sans cible » setting can offer « cliquer un endroit » (a ground ping), « sur
vous » and « rien ». The cooldown is the client's: a ping clicked inside the window does nothing
our bar can change, and the bar adds no limit of its own.

### The raid tools bar (#206): the outils procedure, first run (2026-12-18, 71542)

Run #844 on the leader, the owner's other account in the same raid group of two, outside a town
with hostile mobs; all 54 steps. Bugsy recorded nothing for the probe or Parse Partout.
- **The marks, Blizzard's `raidtarget` action.** `set` on an unmarked target placed the mark;
  `set` again with the same mark kept it (0 `RAID_TARGET_UPDATE`: the secret
  `GetRaidTargetIndex` is compared in secure code without raising); `set` with another mark on a
  marked target replaced it; Shift (`shift-action1` `clear`) and « Effacer »'s left click cleared
  the target's; its right click (`clear-all`) cleared every mark. **No `/tm` fallback is needed.**
  After a set, `GetRaidTargetIndex("target")` reads secret; after a clear, plain nil.
- **In combat** (a mob hitting the leader): skull, cross, skull again and Effacer all marked
  (11 updates, nothing blocked), the bar stayed shown under its `[@raid1,exists]` driver, and
  `SetAlpha(0.5)` on the bar took (0.502). The owner read that half alpha as "the bar is
  disabled in combat": dimming tells a player the bar is off, so the bar dims only for a
  missing permission, never for combat.
- **« Suivante ».** `PostClick` ran on both edges of each click (3 up, 3 down for 3 clicks), one
  mark per click on the release, skull, cross then moon (the owner: yes); `SetAttribute("marker")`
  from `PostClick` out of combat took; a right release reset it. In combat its `PostClick` held
  (no advance), as designed. Step 15 failed on 2 mark updates where none were wanted, its
  reset itself right (cursor 1): most likely step 14's marks being cleared, as its question
  asked, after its answer (the log kept only the last 150 records).
- **Permission.** Handing the lead to the other character left this one **assistant** (the
  leader becomes an assistant, `GROUP_ROSTER_UPDATE` and `PARTY_LEADER_CHANGED` once each).
  « Tout le monde est assistant » makes `UnitIsGroupAssistant("player")` true (with
  `IsEveryoneAssistant()` true): the bar needs only the leader and assistant reads. Every
  promotion, demotion and that toggle fired `GROUP_ROSTER_UPDATE`, in combat too, and the reads
  stayed plain in combat. As assistant and as everyone assistant: marks, a ready check, a
  countdown and cancelling **another player's** countdown (`DoCountdown(0)`) all worked.
  `DoReadyCheck()` returns nothing; its popup shows only on the other clients, never the
  initiator's (`READY_CHECK` still fires there).
- **Demoted in combat** (a plain member): the set, the clear-all, the ready check and the
  countdown were all refused **silently**: no mark change, no `ADDON_ACTION_BLOCKED`, no
  `UI_ERROR_MESSAGE`; only `DoCountdown(10)` says so, returning **false** (`DoReadyCheck()`
  nil). The owner: the mark stayed. So the bar greys « Appel » and « Pull » from the reads
  itself: a refused click shows nothing.
- **The countdown.** `START_PLAYER_COUNTDOWN`'s `timeRemaining` (its second argument) was a plain
  number (5, 10), and a countdown left to run out fired **no** `CANCEL_PLAYER_COUNTDOWN`
  (8 s watched): the bar's « Annuler » ends on its own, from the time left.
- **The group.** Removed from the raid in combat, the bar hid by its driver. Invited back, the
  check ran while the group was still a party (`IsInRaid` false): inconclusive (still open).

### Raid helpers (#194): the raidseul procedure, first run (2026-12-17, 71427)

Runs #814 to #817 on the leader (a priest), the owner's other account in the party; in
Orgrimmar, then Ragefire Chasm (instance id 389). All 24 steps ran but the repair bot
(step 16), skipped.
- **M0, the gate's moment.** At `PLAYER_ENTERING_WORLD`, `IsInInstance()` and `GetInstanceInfo()`
  were already right: `party` and 389 on the way in, after a `/reload` inside and after a
  `/reload` in combat; `none` on the way out. `LOADING_SCREEN_DISABLED` came before the next
  frame's reading each time. **A `/reload` in combat: at `PLAYER_ENTERING_WORLD`
  `InCombatLockdown()` was false and `UnitAffectingCombat("player")` true; at
  `LOADING_SCREEN_DISABLED` and on the next frame both were true.** So the gate reads combat as
  either one (RAID-HELPERS.md 3.2), and needs no second, delayed read. Durability read 10 slots
  at every reading, in combat too.
- **M1, durability.** `GetInventoryItemDurability` on slots 1-19: 10 plain pairs, none secret,
  9 slots without durability (nil, nil).
- **M4, weapon enchants.** With a Minor Mana Oil on the main hand,
  `C_PaperDollInfo.GetTemporaryEnchantmentInfo(16)` returned a plain table (enchant 2624, about
  29 min left, no charges, `hasExpirationTime` true); slot 17 nil. `GetWeaponEnchantInfo()` gave
  the same values. Out of combat in town; a boss's ready check (M3) is still open.
- **M6, the leader's tools.** From the panel's click, `C_PartyInfo.DoReadyCheck()` (returns
  nothing), `DoCountdown(10)` (true) and `DoCountdown(0)` (true, cancels) all ran with no blocked
  action. Both clients got `READY_CHECK` (initiator name, 35 s), `READY_CHECK_CONFIRM` (the unit
  and its answer, plain), `READY_CHECK_FINISHED`, `START_PLAYER_COUNTDOWN` (the initiator's GUID
  and name, 10 and 10, `informChat` true) and `CANCEL_PLAYER_COUNTDOWN`; the other client showed
  the countdown and its stop. The secure `/tm 8` button placed the skull out of combat (the
  owner: yes). After it, `GetRaidTargetIndex("target")` read a **secret** on the leader (the
  porting guide's known rule for a marked unit), plain nil once cleared.
- **M6b, without the bot.** Inside the dungeon, two PARTY messages on the test prefix (`result`
  0, Success) reached the other client, the second after the leader left the party and was
  invited back. The sender receives its own PARTY message too: a handler skips the player's own.
  `GROUP_LEFT` and `GROUP_JOINED` both fired inside the instance on both clients, category 1, a
  party GUID each time. The repair bot's own cast wasn't measured: the owner has no bot to
  cast. #196 then went by sight (M6c), until the raid night of 2026-12-20 closed that way.
- Step 9's text said "Press Run" where the button reads Cancel (the owner's note): fixed in
  rev 3. Step 6 was ended by hand once; the log has `READY_CHECK_FINISHED` on both clients.

### Core banks (#189): the banque procedure, first run (2026-12-17, 71427)

Run #1161, the owner's bank alt at the Parse Orange guild's vault (a core's bank guild: "another
guild" in the record), rank index 2. One viewable tab (deposit only), 16 occupied slots, 10 ids.
- **B1:** the interaction manager's GuildBanker show fires; `GUILDBANKFRAME_OPENED` doesn't.
  `GUILDBANK_UPDATE_TABS` came before it, and `GetNumGuildBankTabs()` was already 1 at the show.
  `GUILDBANKBAGSLOTS_CHANGED` followed the open by itself at 0.03 s and 0.28 s.
- **B2:** after `QueryGuildBankTab(1)`, the next `GUILDBANKBAGSLOTS_CHANGED` came 0.10 s later (cold)
  and 0.27 s later (warm). That is only the time to the next observed event: the tab's
  fingerprint never changed (it was loaded at the open), and the event carries no tab, so whether
  the query was answered is **unverified**. A tab the window isn't showing: **still open** (one
  tab only).
- **B3:** every occupied slot linked, no secret, no count unreadable; the fingerprint the same
  before anything was asked, cold, warm and after the close. No random-suffix item there.
- **B4:** `GetCurrentGuildBankTab()` 1 before, after and 2 s after every sweep; the owner saw
  nothing go wrong while clicking Log and Info. **Other tabs and a moved item: still open** (one
  tab only).
- **B5:** after the close the slots still read, the same fingerprint.
- **B6:** `GetGuildBankMoney()` readable, not secret.
- **B7:** `GetGuildInfo`'s rank index equals the roster row's (2), in a core's bank guild.
- **B8:** a whole read of one tab: 0.36 ms, 18 KB.
- A quick close and reopen: each open its own show, then `GUILDBANKBAGSLOTS_CHANGED` at 0.24 s.

**Deferred: a tab the window isn't showing (B2, B4).** Neither guild has a second tab yet
(2026-12-17: the guild is still saving for one), so nothing could be read off screen. What the
plan relies on meanwhile:
- the reference addon EllesmereUIBags_Alts (Mainline) reads a guild bank the same way: every
  viewable tab queued and asked with `QueryGuildBankTab`, one at a time
  (`References/Addons/BagsInventory/EllesmereUIBags_Alts/.../Collect/GuildBank.lua`);
- Blizzard's Mainline window, which Forever uses, only redraws the tab it shows on
  `GUILDBANKBAGSLOTS_CHANGED` (`Blizzard_GuildBankUI.lua`, `OnEvent`);
- until that run shows how to tell a tab loaded, the recorder takes no snapshot of a bank with
  more than one viewable tab (CORE-BANK.md section 5), so an unfilled cache is never recorded
  as an empty tab; it never selects a tab.
Run the banque procedure again, **at rev 2 or later**, once a guild has two viewable tabs, every
tab holding an item, the bank not opened since login. Rev 1's event attribution can't serve as
that evidence: it took any `GUILDBANKBAGSLOTS_CHANGED` as the queried tab's answer, and a sweep
could run on across a reopen. PR B's in-game checklist carries the run.

### Core banks (#189): the murmure procedure, B9 (2026-12-17, 71427)

The first run (#1164) was started on the client where no target was typed: every line left
without one (result 6, `TargetRequired`, 40 times; ChatThrottleLib's callbacks said not sent) and
nothing arrived. Since rev 2 the procedure waits for the target on the sending client.

Run #1167, from the owner's second account to a character on the first (two Parse Partout
characters, both online), 40 lines of 250 bytes by WHISPER on the test prefix:
- **ChatThrottleLib at BULK, nothing else queued:** 40 of 40 arrived, none duplicated, in order,
  each 250 bytes; every callback said sent. The first lines left at once (its burst), then about
  one line every 0.45 s: the last at 24.4 s, the receiver's span 23.7 s.
- **A raw pacer, one line per 0.5 s:** 40 of 40, in order, whole; result 0 each time; 19.6 s.
- **For the plan:** a maximum-size answer takes about 24 s through ChatThrottleLib alone, inside
  the 60 s assembly limit (section 6). Two answers at once (G2's cap) share its 800 B/s: about
  48 s, still inside, with little margin; the cap of two stays.

### Alts (#5): the comptes procedure (2026-12-17, 71427)

Two clients, two WoW accounts of one Battle.net account, enUS, 517 guild members (43 to 45
online). Runs #783 to #787 (account A: three characters, a `/reload`, a character switch, a cold
start) and #1148 to #1152 (account B: the same, two characters), each with the other client
logging out, then switching to another guild character. Every check passed. Equalities only were
saved: no BattleTag or account id.
- **A1: `C_AccountInfo.IsGUIDRelatedToLocalAccount` is "this is me".** True for the logged-in
  character at every sample, from right after login (before the roster) to the cold start. False
  for every other character of the **same** WoW account (the first one, once switched away) and of the
  other account, online or not, and for all ~511 other members (0 trues). It finds no alt: #5
  drops it.
- **A2: Battle.net sees the other account's character only while it is online.**
  - Both online: `GetAccountInfoByGUID` gives our BattleTag (equal to `BNGetInfo()`'s), our
    `bnetAccountID`, and `gameAccountInfo.playerGuid` equal to the GUID asked, in both directions.
  - Logged out (30 s) or switched away from: nil. The new character answers within the minute;
    the old GUID gets nothing, never the new character's data.
  - Right after login, before the roster: the other account's online character already answers
    (tag equal, `playerGuid` match), but our own `GetAccountInfoByGUID` is still nil, so our
    account id isn't there to compare; `BNGetInfo()`'s BattleTag is (a 13-character string).
  - Everyone else: 3 answers among the online members, 0 with our BattleTag.
- **A3: the events.** Per logout or switch: `BN_FRIEND_INFO_CHANGED` 6 to 25,
  `BN_INFO_CHANGED` 1, `BN_FRIEND_ACCOUNT_ONLINE` 1 on the switch only (not on a logout to the
  character screen), `GUILD_ROSTER_UPDATE` 9 to 19. `CLUB_MEMBER_PRESENCE_UPDATED`,
  `CLUB_MEMBER_UPDATED` and `BN_FRIEND_ACCOUNT_OFFLINE` never fired.
- **A4: the club adds nothing.** `isSelf` is true for the logged-in character only;
  `bnetAccountId` is nil for every member, the owner's characters included.
- **A5: the cost.** Worst batch of 100 calls: 0.06 to 0.07 ms for the predicate, 0.07 ms for
  Battle.net; about 0.001 ms a call. A full scan of 517 members allocated about 120 KB (the club
  read included).
- **A6 and A7, first counts** (listening from load since 2026-12-16, part of it under the
  version before the "roster unknown" fix, so its off-roster counts are rough; still open):
  - Outside combat, every chat line's sender GUID was plain (guild 15 + 43 in a raid instance,
    raid 162, raid leader 101, party 9, whisper 28, say 27).
  - **In combat in a raid, 11 of 20 guild lines had a secret GUID**; raid (6) and whisper (1)
    lines stayed plain. No dungeon yet.
  - The online and offline lines: never a GUID; the name always exactly one roster member
    (164 online, 214 offline lines); the online line always has a player link, the offline one
    never.

### The Armory sheet (#134): the fiche procedure, first run (2026-12-10, 71346)

Run #1091, one client (enUS), a level 53 mage, out of combat. Screenshots looked at, then removed.
Offline, the saved fields were compared with the same character's Battle.net answers.
- **F1, the trees:** all nine class trees are exactly the tables': three display groups each, in
  the tables' order, with the tables' SkillLines and node counts (the rogue's 1111 included), read
  from a mage. `GetGroupDisplayInfoByTreeID` names them as Battle.net does ("Shadow Magic",
  "Elemental Combat", "Feral Combat"). The definitions can be generated from the tables.
- **F2, spells:** all 19 sample talents of every class have a name and an icon through `C_Spell`.
- **F3, rank tooltips: rank-specific, once their text has loaded.**
  `C_TooltipInfo.GetTraitEntry(entry, rank)` gave 5 of 19 talents a description, each
  different at rank 1 and the last rank ("33% chance" and "100%"; "10%" and "50%"). The other 14
  gave only a blank line and "Passive": the text wasn't loaded yet (the mage's own talents
  were). Where it was loaded, **it is Battle.net's text word for word** for the same rank
  (Improved Cone of Cold rank 3, Winter's Chill rank 5). Waiting for the text: the fiche2
  procedure.
- **F3 again, fiche2 (run #1094): the first and last ranks' text, once asked for.**
  - It asks for the 19 sample spells (`C_Spell.RequestLoadSpellData`).
  - Within 3 s every tooltip at rank 1 and at the last rank had its description, and **all 19
    differ by rank**. The sample is 19 talents with 2 to 5 ranks, at those two ranks only:
    **an intermediate rank (2 of 3, 3 of 5) and a single-rank talent weren't asked** (Codex on
    #135). Examples:
    - Enrage: "2% increased Physical damage" at rank 1, "10%" at rank 5;
    - Wand Specialization: "13%" at rank 1, "25%" at rank 2, Battle.net's text.
  - **So the drawer reads a node's tooltip from the client, at the inspected rank** (measured for
    the first and last ranks; the others are expected to behave alike, and the drawer's checklist
    looks at one of each):
    - after asking for its spell, redrawn when the text arrives;
    - an unlearned node at rank 1, as Blizzard's frame does.
  - The pack stores no description. The plan's fallback (the name and `rank/max`) shows for
    **any rank whose tooltip has no description**: text that hasn't arrived yet, or a rank
    outside this sample that the client wouldn't describe.
- **F4, items rebuilt from Battle.net's fields:** all 17 equipped items rebuilt from
  `item:id:enchant:` + ten empty fields + the bonus count and bonuses have the equipped item's
  name and the same tooltip lines (`C_TooltipInfo.GetHyperlink`). Battle.net's answer had the
  same id, `PERMANENT` enchantment and `bonus_list` in 13 of 17 slots. The other 4 were
  different items: its snapshot predated the character's last level and gear.
  - Battle.net's `/specializations` lists **only the trees with points**: Fire, at 0, is absent.
  - It gave this character one group.
- **F5, textures:** the 27 Classic backgrounds (four quarters each), `UI-TalentBranches`,
  `UI-TalentArrows` and `TalentFrame-RankBorder` all render, and so does a desaturated icon.
- **F6:** the rebuilt link's tooltip beside the equipped one's: same name with its suffix
  ("…of Magic"), same enchant line, same stats. "Binds when equipped" replaces "Soulbound", and
  there is no durability line, as for any link. The client's link from `C_Item.GetItemInfo` is a
  whole item link, and the dressing room shows it.
- **F7, docking:**
  - **The guild window:** 7 side tabs, their outer edge 32 px past the frame. A 330 px panel
    hung there fits on a 4K screen at UI scale 0.64, under the window's height, with every tab
    visible.
  - **Parse Partout's window:** no side tabs, and the panel fits on its right.

### The guild crafters (#8): the artisans procedure, first run (2026-12-04, 71139)

Run #645 (rev 2: rev 3's list of what draws over our page and its side-tab log were deployed
during the run, not loaded), one client, a level 47 with Tailoring 175, Enchanting 250, First
Aid, Fishing and Cooking; AltStable and WhatsTraining loaded, Skilled not. Screenshots looked at,
then removed.
- **C5, names without the auction house:** the auction house not loaded, all 20 `AUCTION_*`
  globals present, and 93 subclass names from `C_Item.GetItemSubClassInfo` for the tree's 11
  classes. The tree's labels need no Locale fallback.
- **C6, items nobody had seen:** all 24 crafted items (made by recipes learned at 275 and more)
  placed at once by `GetItemInfoInstant`, and **all 24 named at once by `GetItemNameByID`** seven
  minutes into the session, without a request. The four enchantment spell names too. Only the id
  no item has was requested: `ITEM_DATA_LOAD_RESULT` failed in 94 ms. So names are there from the
  start for the catalogue's items; the plan's name loading (Codex F10) stays as the fallback for
  one that isn't.
- **C1, the tab:** our test tab went under another addon's tab. The window held six native tabs
  (the overview and five professions, each `skillLine` read) and two others (the screenshots):
  AltStable's Skills tab, hung under the last native tab, and **WhatsTraining's** ("?",
  `INV_Misc_QuestionMark`, its default icon), which its source anchors to the window's bottom
  right (its "right" setting, `BOTTOMLEFT` on the window's `BOTTOMRIGHT`, 0, 10), outside the
  chain: it stayed put when the drawer moved the chain, and so did the probe's tab hung under it.
  WhatsTraining builds its own page in this window too (`WhatsTraining\Crafting\Crafting.lua`): the
  owner saw its page once, with its tab selected. It closes its page from the native tabs'
  `OnMouseUp` and from its own tab only; it knows one other addon's tabs (ForeverCore's
  `ProfessionTabs`, not installed here), so nothing closes it when another addon's page shows.
- **C2, the paths measured:** our page dismissed by the selected profession's tab again
  (`OnMouseUp`, then `TRADE_SKILL_SHOW` and `OnShow` of the crafting page), by the overview tab
  (`OnShow` of the book page), by the overview tab again while selected (`OnMouseUp` only: no page
  shows, so the hook is what catches it), and, outside the steps, by `TRADE_SKILL_SHOW` and by
  `TRADE_SKILL_CLOSE` (Esc; also in combat). Off gave the checkmark back to the profession's tab
  ("only that one": yes). Closed with Esc and reopened: our page not there.
  **Not measured:** another profession's tab, a cast of the shown profession and of another
  (steps 8-10 ended with Done before our tab was clicked), and a tradeskill link's click (our page
  stayed; whether the click did anything is not known).
- **C3, what draws over our page:** our page at level 609 (the highest under the pages 608) still
  had **the rank bars over it** (the screenshots, the owner's note): the crafting page's
  (`RankBar`, HIGH) and, on the overview, the professions' status bars. WhatsTraining covers each bar's rectangle with a frame of its own
  at HIGH, its level the bar's + 10, clipped and painted like its page, so the window's portrait
  and border stay above. Its page sits 10 levels under the window's `PortraitContainer`. Blizzard's
  controls under our page and the window used after: answered "not sure" (the questions were
  unclear); no blocked action, taint log on.
- **C4, the drawer:** `ProfessionsOverviewTab` moved 200 px and the native tabs and AltStable's
  with it; Blizzard's refresh (a profession shown) kept our anchor; put back as found. A tab
  anchored to the window and not to the chain (WhatsTraining's, and our test tab under it) stays
  at the window's edge, over the drawer.
- **C7, the index's cost:** the real pack, 399 characters, 1,367 recipe spells, 30,841 pairs:
  **about 10 ms** (9.5 to 10.2) but **4,838 KB**, one `{ id, skill }` table per pair. Flat lists
  per spell (`{ id, skill, id, skill, ... }`) are the core's shape, measured again there.
- **C8, combat:** combat began with the window and our page shown; Esc in combat closed both
  (`TRADE_SKILL_CLOSE`); no error, no blocked action.

**Run #647** (2026-12-05, 71139, `artisans2` rev 1, the same client and character, AltStable and
WhatsTraining loaded). Screenshots looked at, then removed.
- **The tab:** six covers built (the crafting page's `RankBar` and the overview's five status
  bars); our tab under AltStable's, the lowest of the chain. WhatsTraining's "?" (outside the
  chain) was left alone. The side-tab log: the six natives' icons, AltStable's (134400) and
  WhatsTraining's.
- **Another profession's tab:** dismissed. **`TRADE_SKILL_SHOW` comes before our `OnMouseUp`
  hook**: Blizzard's own handler opens the profession first, then the hooked script runs.
  Either one closes our page.
- **A tradeskill link's click:** our page dismissed by `TRADE_SKILL_SHOW` (the linked profession
  opens), the click itself heard on `ChatFrame.OnHyperlinkClick`.
- **WhatsTraining's tab with our page shown:** ours dismissed (`WhatsTrainingCraftingPage`'s
  `OnShow`).
- **Our tab with WhatsTraining's page shown: its page stays, above ours.** The screenshot shows
  its recipe list over our page, with only our HIGH covers coming through it. WhatsTraining
  closes its page from the native tabs and its own tab only (its source), and its page and list
  sit above our level (the page at its `PortraitContainer`'s level - 10, the list + 1000).
- **The covers:** no rank bar over our page on the crafting page nor on the overview (the
  screenshots, the owner).
- **Blizzard's controls under our page:** the wheel and clicks over the recipe list did nothing
  to it (the owner); taint log on, read back `1` then `0`; no blocked action.
- **The casts:** not measured. Steps 3 and 4 recorded a tab's click (`mouseup Professions1Tab`,
  then `Professions2Tab` with its `TRADE_SKILL_SHOW`), each marked inconclusive by its rule. A
  cast's `TRADE_SKILL_SHOW` or `TRADE_SKILL_CLOSE` dismisses our page; a cast that fires neither
  changes nothing under it. So it goes to the UI's in-game checklist, not to another probe run.

### The Armory pack (#36): the chargement procedure

Run #857, build 71139, the same client and dummy pack, after a `/reload`. Every step passed.
- **A1, the rest.** `DisableAddOn(pack, UnitGUID("player"))` set the enable state to 0;
  `LoadAddOn` then returned `false, "DISABLED"` and defined nothing; `EnableAddOn` with the GUID
  put it back to 2.
- **The first load:** **37.7 ms** (`debugprofilestop` around `LoadAddOn`), 3,576 KB right after
  (as in #855), **1,768 KB** after `collectgarbage("collect")`.

**Run #863** (2026-12-04, build 71139, the same client), **the real pack**: the first build of
`Tools\armory_pack.py` (PR B, #58), 395 characters with professions, 30,529 recipes, a 255 KB
`Data.lua`, 394 portraits. Every step passed: found and load on demand, `MISSING` for a wrong
name, `DISABLED` while disabled (and enabled again), then the first load: **14.6 ms**, **2,050
KB** right after, **1,518 KB** after a collect.

### The Armory pack (#36): the armurerie procedure

Run #855, build 71139, an `enUS` client, the dummy pack (400 invented characters, 45,513
recipes, a 343 KB `Data.lua`), out of combat. Three screenshots, read and deleted.
- **A1, in part.** Before any load, `GetAddOnInfo` gives the pack `loadable` false with the
  reason `DEMAND_LOADED`, `IsAddOnLoadOnDemand` true, not loaded, enable state 2, and it still
  says `loadable` false, `DEMAND_LOADED` once loaded. `LoadAddOn` on a name that isn't there
  returns `false, "MISSING"`. `LoadAddOn` on the pack returns `true, nil`, and again
  `true, nil` once loaded. Loaded, the pack weighs **3,576 KB** (`GetAddOnMemoryUsage`, before
  any collect). **Not measured here:** the disabled case and the first load's time. The probe
  passed `UnitName("player")` to `DisableAddOn`, which the porting guide already says changes
  nothing: the state stayed 2 and that step's "refused" load loaded the pack, so the next step
  timed a second load (0.2 ms). The step said so and failed (the review fix); the chargement
  procedure measured both (above).
- **A2, the portraits.** Square, all draw upright and sharp: the 64x64 24-bit TGA, the same
  with RLE, the 128x128 TGA with texcoords to its 84 px corner, the 84x84 TGA. Round
  (`SetMask` with `TempPortraitAlphaMask`): the 64x64 files are right; **the 128 with
  texcoords and the 84x84 draw smeared stripes** (the owner's note and the screenshot). The
  client **ignores the extension**: `t64.blp` got `t64.tga`'s file id (-10423), so the BLP
  wasn't seen. A loose file gets a negative file id. **A missing file:** `SetTexture` returns
  true, `IsObjectLoaded` is true, `GetTextureFileID` and `GetTextureFilePath` are nil, and
  nothing draws.
- **A3, the tooltip.** The portrait inside `GameTooltip`, top right with `SetPadding`, stays
  clear of the text (the owner: yes; screenshot); beside it, off the left edge, also draws.
  `OnTooltipCleared` fires once on each of: `SetOwner` to a new owner, `ClearLines`, `Hide`,
  and the portrait is hidden after each.
- **A4, in English.** `C_TradeSkillUI.GetTradeSkillDisplayName` names all 12 SkillLine ids,
  known or not: Alchemy, Blacksmithing, Leatherworking, Herbalism, Mining, Tailoring,
  Engineering, Enchanting, Skinning, Cooking, First Aid, Fishing.
- **A5, the join.** The owner's character: the GUID's last field as hex is its Armory id, found
  in the Armory's guild roster. The club's `profession1ID`/`profession2ID` (two primaries) and
  the five skills `C_SkillInfo.GetSkillLineInfoByID` reads (rank and maximum) equal the
  Armory's `/professions` exactly. The club's `professionRank` reads 1 for both (skills 256 and
  198): not the skill.

### The Armory reader (#59): the lecteur procedure

Run #637 (2026-12-04, build 71139, an `enUS` client at UI scale 0.64), `main` at 8abf13c and the
real pack (the day's build: 401 characters, 397 portraits), before v1.2.0. Four screenshots,
read and deleted.
- **The tooltip.** Seven guildmates hovered in the Annuaire, each with its portrait: all 8 lines,
  158 px high, padding right 48, bottom 0 (none short enough for the bottom padding, which
  `test_armory` covers). The portrait round, sharp, in the top right corner, clear of the text
  (the owner: yes). The lines: the professions with their skill, then "77 recipes".
- **The padding reset.** The next tooltip, someone else's: padding 0, 0.
- **The footer.** "Armory: Dec 4"; `/pp erreurs`' state line "pack of Dec 4 loaded".
- **Options.** The switch "Armory data", on, with its hint (the owner: yes). The page itself
  ran past the bottom of the Options frame (its Groups section; the group board's fix).
- **A4 in this client's language:** every SkillLine id named. French names need a `frFR`
  client; the reader takes them from the client.
- Step 2's check failed on the probe's own mistake: it read `Armory.Shown()`, which starts the
  load and returns nothing. It now reads `Armory.Data()`.

### The group board (#6): PR D's acceptance run, first pass (2026-12-04, 71139)

One client in English at UI scale 0.64 (tableau), then the owner's two accounts (chef on A,
candidat on B), both in Gadgetzan, GuildSpy on.
- **tableau**: 49 of 49 checks; the 48 shots reviewed: nothing overlaps or is cut in any state,
  language or scale, truncated names and notes end in an ellipsis and are whole in their
  tooltips. A tooltip keeps the UI's scale when the procedure scales only the finder (the
  procedure's method, not the board). The availability panel wasn't among its states, and its
  instance's menu ran about 38 units past the finder (the owner's screenshot): it now has its own
  field column, from its widest label, and the menu runs to the panel's right edge
  (`test_groupes_ui`); tableau's `available` state measures it.
- **Measured on A**: B's application gives one line with [Voir] and the button's count; the
  ready-check sound (asked); the button's tooltip line; [Voir] with the right button and the
  button's left-click each open the board at B's row with the count cleared; an application
  withdrawn and made again gives no second line; Shift-left-click opens the board, a left-click
  with nothing new the directory; in combat a [Voir] click leaves the finder closed with its line;
  Refuser; Inviter, the invited row without Inviter; B's join fills a one-spot listing and lowers
  B's availability; Republier, then Annuler, posts nothing; the switch off leaves no count on the
  button or the tab (whether one showed before the click wasn't recorded, so its clearing isn't
  established in game: `test_groupes_alerts` covers it, and the step now records the badges
  before the click and says when there was nothing to clear).
- **Measured on B**: A's listing counted on the button until the board shows it; the application
  withdrawn and made again; after a `/reload` the board refilled by the query; A's whisper from
  B's availability row received.
- **Not seen, rerun as chef2 / candidat2**: B's refusal count (B's finder was most likely open
  when it came, and what is shown is seen); A's count for B's second application (it came while
  A's board was still open: the line came); B's availability (live on neither client; no error in
  Bugsy; the panel's error line wasn't recorded); A posting again while leading after the filled
  listing (no listing reached B; the stub posts it through the form); B's view of the switch, the
  logoff and the expiry (B's panel finished before A's last steps). B's invite count: B accepts
  invites automatically and joined within a second; the count is the refusal's code path.

### The group board (#6): PR D's acceptance run, the rerun (2026-12-04, 71139)

chef2 on A, candidat2 on B (c673e3b), the same clients; Bugsy clean on both.
- **B's refusal** counted on the button with B's finder closed throughout, then seen on its row.
- **The availability panel in game** (English, 0.64): the instance's menu 174 wide, its right
  end 8 inside the panel (e661cf0 holds). B's availability went live and reached A; nothing
  logged a refusal. The first pass's missing availability didn't come back.
- **Inviter → a join** (auto-accepted) filled A's one-spot listing. **B's availability lowered**:
  both checks ran the instant B was in the group and failed, but A's board 37 s later read
  "Available players (0)". The lowering waits for GroupesLive's 1 s group debounce, and A hears
  the `LX` after that: the probe's timing, not the board's. The join steps now wait for it, up
  to 10 s, before their checks judge.
- **Posting again while leading** (a party of two): Publier enabled with nothing to explain,
  the listing posted and reached B 8 s later. The step was finished by hand with the finder
  still open (its wait asks it closed). The first pass's "no listing reached B" didn't come back.
- **The switch** ended the listing on B, and on again. **A's logoff**: B hid A's last listing
  about 20 s after A left the group and posted it, A having logged out between. Its expiry was
  skipped (7 min; unit-tested).
- **Seen by the owner, not caught by a check**: a red refusal under an inline application ran
  across its row (it hung from the row's corner with no width). It now has its own line under the
  roles (`test_groupes_ui`). And posting made no sound where the game's finder does: the board
  now plays the finder's own (GROUPES.md, "Alerts and counts").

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
    come from the client table instead: the shared `wago.py get GroupFinderActivity --locale frFR`
    (wow-dev-tools #110) gives all 114 at 71139, in `References/Forever/db/frFR/`.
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

### The group board (#6): the onglet procedure

Build 71139, 2026-12-03, the same character and client.

- **P2, the tab and the layers.**
  - Our `LargeSideTabButtonTemplate` tab sits under `WhoListingTab` (x 458 to 513, y -231 to
    -286), 2 px below it like Blizzard's own. No other addon's tab was there.
  - The finder is MEDIUM, level 1. The highest frame level under Blizzard's pages is 515, so
    our page goes at 516.
  - The eye is HIGH, level 2 (x -7 to 57, y 10 to -54). Who's search box (x 56 to 311, y -40
    to -60) and its button (x 305 to 341, y -33 to -69) are HIGH, level 3. The close button is
    MEDIUM, level 510 (x 430 to 458, y 3 to -25).
- **P2, the band.**
  - Over the Who page, the frame under the cursor where Who's search box sits is the band's edit
    box (HIGH, 519).
  - The band's edit box, Enter, check box, button and dropdown all work, and Who's box never
    took the focus.
  - 2 px of Who's box showed between the eye and the band, which started at x 58. It now starts
    at x 56, where Who's box does.
- **P2, the page.**
  - Showing our page cleared the focus of a covered Blizzard edit box.
  - The mouse wheel goes to our page, and Esc closes the finder with our page.
  - Every click on a Blizzard side tab hid our page (selections 1, 2 and 3).
  - The finder's eye is static without an active listing
    (`SetStaticMode(not C_LFGList.HasActiveEntryInfo())`), so a click doesn't animate it.
- **P3, opening the finder from our code.** These all opened the finder with our page:
  - a cold first open from a button click;
  - a cold open from a slash command after a `/reload`;
  - a warm open;
  - a pending open finished by the key;
  - the [Voir] link, with the finder open or closed.

  After each, Blizzard's search, a result's menu, listing and delisting still worked, with no
  `ADDON_ACTION_BLOCKED` and no error in Bugsy. In combat, `ShowUIPanel` returns but the finder
  doesn't show. The taint log file wasn't written: `Logs/taint.log` still dated from
  2026-11-18. So this rests on Blizzard's actions working, not on the log.
- **Not measured by this run** (the couverture procedure measures them):
  - whether a click on our page reaches Blizzard's controls beneath, over Lister and Parcourir.
    The answers were "yes", but the first came while our page wasn't shown.
  - the selected tab clicked again, and `/who`. Their waits passed on an earlier step's state.
  - a Browse dropdown left open across the switch: the owner saw no dropdown on Parcourir.

### The group board (#6): the groupes procedure

Build 71139, 2026-12-03, the owner's two accounts, both in the guild, GuildSpy loaded on A.

- **P4, the invite.** `C_PartyInfo.InviteUnit("First Surname")` from a button's click raised no
  error. B got `PARTY_INVITE_REQUEST` 0.2 s later and joined: an addon on B accepted guild
  invites automatically.
- **P7, the group.**
  - A got three `GROUP_ROSTER_UPDATE`s, 0.2 to 0.5 s after the invite. Each client got one
    `PARTY_LEADER_CHANGED` when the group formed.
  - `UnitGUID("party1")` is readable and equals the roster's GUID, and `GetUnitName("party1",
    false)` gives two words. In a raid, `raid1` (the player) and `raid2` read the same way.
  - Not measured: whether promoting B fires `PARTY_LEADER_CHANGED`. The step's wait passed on
    the group forming's event. The board reads `UnitIsGroupLeader` on that event and on
    `GROUP_ROSTER_UPDATE` alike.
- **P5, the whisper box.** `ChatFrameUtil.SendTell(B)` from a click raised no error and opened
  the chat box on a whisper to B. No whisper from that box reached B; it isn't known whether
  Enter was pressed. A whisper typed by hand and a party line, right after, were both sent, so
  the chat box still worked. The instance procedure (rev 3) tests the box again.
- **P2 on B.** When A listed the group, B's finder got `LFG_LIST_ACTIVE_ENTRY_UPDATE`, and
  Blizzard selected Parcourir (a native selection). Our page hid, as the plan's hook does.
  Later updates selected nothing.
- **P8, a logoff.** B sent its advert and logged out at once. A's reads of the roster:
  - 13.6 s later: online (Parse Partout's read at 14.6 s);
  - 17.0 s later: offline (Parse Partout's read at 18.0 s: the row present, `online false`).

  No read in between had a secret flag or a missing row. Not measured: GuildSpy off. Parse
  Partout then asks for the roster every 60 s and reads it 5 s later, but the server may still
  report the character online: the board hides on the first newer read that reports it plainly
  offline, so neither 17 s nor 60 s is a guarantee.

### The group board (#6): the instance procedure

Build 71139, 2026-12-03, the owner's two clients. A in a 5-player dungeon (`IsInInstance()`:
`true, "party"`), B outside; the two characters were grouped, which the procedure doesn't need.

- **P6, chat lockdown.** `C_ChatInfo.InChatMessagingLockdown()` was false inside: at zone-in, and
  in combat with trash. Every send returned 0, and every message arrived plain (not secret) in
  about 0.3 s:
  - GUILD from inside, answered from outside;
  - WHISPER from inside, answered from outside;
  - GUILD and WHISPER from outside to the inside;
  - GUILD from inside in combat.
- **Not measured:** a boss encounter. The step timing the lockdown's end passed at once, since
  there was no lockdown.
- **P11 inside.** `UnitGetAvailableRoles("player")` is plain inside, in and out of combat.
- **P5, the whisper box (rev 3, outside).** `ChatFrameUtil.SendTell(B)` from a click opened the box;
  the owner typed `test` and pressed Enter, and A's `CHAT_MSG_WHISPER_INFORM` fired 5 s later: the
  whisper left. In the groupes run, nothing had been typed in the box. Not repeated inside: there
  was no lockdown there (P6).

### The group board (#6): the couverture procedure

Build 71139, 2026-12-03, one client. P2's cover, measured click by click.

- **Nothing reaches Blizzard's controls through our page.**
  - Over Parcourir: 42 clicks inside the page's area, in two steps (the first meant for Lister).
    Over the Who page: 16 more. Every click went to our page or our band, except 6 on the eye.
  - Not one reached a Blizzard frame, and no Blizzard edit box took the keyboard.
  - The clicks covered the band where Browse's two dropdowns (x 70 to 370, y -43 to -68) and
    Who's search box sit, the strip under the eye, the list and the bottom row.
  - Lister wasn't clicked over here: its step showed our page over Parcourir. It was measured
    later, on the shipped board (the lister procedure, below).
- **The band** now starts at x 55, covering Who's search box from its left edge (x 56).
- **The eye** stays clickable through the band's gap; a click on it does nothing without a
  listing (onglet run).
- **The close button** lights up on hover.
- **The tab selected under our page, clicked again** (Parcourir's, with our page over Parcourir)
  hid our page: a native selection 2. Every side-tab click hid it.
- **`/who` while our page shows.** `WHO_LIST_UPDATE` fired, then a native selection 3 hid our
  page. Blizzard then shows Browse with `selectedTab` 3 and the Who page hidden, still a second
  later: Blizzard's own Browse/Who mismatch (porting guide), not ours.
- **A Blizzard dropdown across the switch.** After `/fp partout page`, no Blizzard menu was open
  over our page. The owner saw the switch close the view, so nothing native stays clickable
  above the board.

### The group board (#6): the lister procedure

Build 71139, 2026-12-03, one client (enUS), PR C's board deployed (a97c93c). P2 over Lister, on
the shipped board itself (rev 2: the probe builds no tab of its own and counts a click on any
frame of Parse Partout's page or band as ours).

- **Nothing reaches Lister's controls through the board.** The board was shown over Lister (tab
  1, a category picked, so its list, comment box and buttons were up).
  - 14 clicks: 12 on the board, 1 on the eye, 1 outside the finder; none on a Blizzard frame, and
    no Blizzard edit box took the keyboard. The owner saw none of Lister's controls react.
  - The clicks covered the band (its filters, the strip under the eye, x 157-385, y -37 to -71)
    and the list (x 56-304, y -92 to -435), frame levels 516-521.
  - Lister's bottom row lies under the board's own footer buttons, which the step asked to
    avoid: a click there goes to the board by construction.
- **So the cover holds over all three Blizzard pages** (Parcourir and Qui: the couverture
  procedure). P2 is closed.

### The group board (#6): the publier procedure

Build 71139, 2026-12-04, run #867, one client (enUS, the addon in French then English, level 47,
UI scale 0.64), PR C at d6da12c. Every state of the final pass, set up from the probe's buttons,
logged and screenshotted (25 shots, read and then deleted).

- **Every state draws as its step expected**, in the log's snapshots and the screenshots: a
  dungeon of five full (no sentence, Publier off, its tooltip "Groupe complet"), a spot open, too
  many in French and in English (the heading, the explanation on two lines, nothing cut, Post's
  tooltip the heading), the lead passed (amber, the leader named, every control greyed but
  Annuler) and taken back, an edited listing that ends (the restored line, the edit and its roles
  set by hand kept, Publier once the lead is back), raids of 10, 19, 20 and 24 on Zul'Gurub and of
  24, 39, 40 and 40 with six unknown on Molten Core (two-digit counts in their slots, the
  template's roles trimmed to the free spots), the unknown mark's tooltip (six names) and an
  estimated count's (no click line), Autre with 11 damage, an 80-letter note (cut with "…" in the
  preview only), too many and the raid of 40 at effective scales of 0.8 and 1.0. The owner saw
  nothing out of place.
- **The demo's default is the level's**: at 47, Blizzard's filter (`LFGUtil_GetFilteredActivities`)
  also drops a dungeon above its `maxLevelSuggestion`, so the menu offers no Deadmines. The run
  forced it, and the instance menu showed its placeholder over a form on Deadmines: a state no
  player reaches, since the menu is the only way to choose. The probe now picks a dungeon of five
  the menu offers, and logs the menu's text. Blizzard keeps its own active listing's activity in
  that list; ours doesn't, so a player who outlevels the dungeon while editing their listing would
  see the placeholder (not changed: rare, the listing itself is unaffected).
- Krol'dok Stronghold (1986, a Forever dungeon) is the longest name of five the menu offers at 47,
  in English.

### `memoire`: Parse Partout's memory (PR #82, 2026-12-05, build 71309)

**Run #1079 (2027-01-01, rev 2, main at 19f1088, before the audit's fixes), before collecting / kept:**
start 10.8 / 10.7 MB; idle 2 min 50.3 / 10.7 MB (23 roster reads, `Roster.ReadClient` 36.3 MB);
crafters' page used 42.4 / 18.6 MB; open 1 min 45.6 / 18.6 MB; Annuaire used 46.1 / 18.6 MB.

**Run #1082 (2027-01-01, rev 3, the audit's fixes at bc2afc3), before collecting / kept.** 577 in the
club and in the roster, none missing from either:

| Stage | #1079, before | #1082, after |
|---|---|---|
| Idle 2 min, no window | 50.3 / 10.7 MB, garbage 39.6 | 16.9 / 10.8 MB, garbage 6.1 |
| - roster reads, their allocation | 23, 36.3 MB | 16, 4.4 MB; the club scanned twice, 3.1 MB |
| Chat question, page never opened | (rev 2: no such step) | 16.0 / 12.7 MB, nothing placed |
| Crafters' page open 1 min | 45.6 / 18.6 MB, garbage 27.1 | 28.0 / 18.8 MB, garbage 9.2 |
| Filtered and sorted, 1 min | - | 68.6 / 19.2 MB |
| Pick, close and open again, twice | - | kept 18.9, then 18.6 MB: no growth |

The steps that depend on what the player does (the crafters' page used, the Annuaire) don't compare
between runs. Two costs the audit had not listed showed: each row's tooltip built all its crafters to
name those online (36 MB over 1,174 rows scrolled past), and a sort by crafters read the counts at
each comparison (769,086 reads in a step). Both fixed after the run, neither measured in game since.

**Rev 3 (docs/MEMORY-AUDIT.md):** each phase also counts the club's scans, the items
placed, the people built and the redraws; each of our other addons has its own figure; and it adds
the local part of a chat question, the filtered and sorted list for a minute, and the same open,
pick and close cycle twice. Run **rev 3 on both builds**, the one before the audit's fixes (19f1088) and the one after: rev 2
counts neither the club's scans nor the new steps. Install it once, `pwsh Tools\deploy.ps1
-ProbeOnly` from the newer checkout, then swap only the addon, `pwsh Tools\deploy.ps1` without
`-Probe` from a worktree of each commit, with a `/reload` after each.

The owner's memory display read 94.7 MB, then 111.6 MB, for Parse Partout. Measured with each
module function wrapped (inclusive allocation per call, the collector stopped for the call) and
the client's figure read before and after a full collection:

| Stage | Before collecting | Kept (after a full collection) | Garbage |
|---|---|---|---|
| Start | 7.6 MB | 5.5 MB | 2.0 MB |
| Idle 2 min, no window | 66.1 MB | 5.5 MB | 60.6 MB |
| Crafters' page used | 160.2 MB | 11.4 MB | 148.8 MB |
| Its page open 1 min | 43.6 MB | 11.4 MB | 32.2 MB |
| Annuaire used | 16.6 MB | 12.9 MB | 3.6 MB |

- **No leak.** What Parse Partout keeps is 5.5 MB, 11-13 MB once the crafters' catalogue and the
  Annuaire are built. The big figure is garbage: tables thrown away, freed when Lua's incremental
  collector gets to them. A full collection takes 240-390 ms with every addon loaded.
- **Idle churn, about 30 MB a minute: the roster.** `Roster.Update` ran 18 times in 121 s (a
  GUILD_ROSTER_UPDATE every ~7 s in a 443-member guild, the 60 s level poll included). Each one
  re-reads every member (`Roster.ReadClient`, ~1.6 MB) and rebuilds the directory model
  (`Directory.Build`, ~1.9 MB: `Directory.Words`, `LinkOf`, `NoteTeam` per member), whether or
  not anything changed. Issue #89: a read that changed nothing now keeps the rows and the model,
  and one where only presence moved patches the model; the guild club's per-member read
  (`API.ClubProfessions`) still runs every time. Measured again below (runs #903 and #905).
- **The crafters' page.** Its first show builds the catalogue (~44 MB thrown away once, 1.1 MB
  kept, offline). Open, each roster update redraws it (`CraftersPanel.Redraw` ~2.3 MB: the list's
  rows and counts, the drawer). Sorting folded names in the comparators made 205,000
  `Directory.Key` calls in 71 s; the crafters' order now sorts on keys computed once (d4648d3).

**After #89 (PR #91), runs #903 and #905** (2026-12-05, build 71309, the same 443-member guild).
Run #903 is the procedure on the build before #91, run #905 on `main` 3566366:

| | before (#903) | after (#905) |
|---|---|---|
| Idle 2 min: garbage | 56.7 MB | **23.5 MB** |
| `Roster.Update` | 53.3 MB, 16 reads | 23.8 MB, 20 reads |
| `Directory.Build` | 26.4 MB, 16 builds | **none** |
| `Roster.ReadClient` | 25.2 MB (1.6 MB a read) | 23.2 MB (1.2 MB a read) |
| Crafters' page open 1 min: garbage | 63.6 MB | **22.9 MB** |
| Kept after a full collection | 5.6 MB | 5.8 MB |

- **Idle, the model was never rebuilt.** Of the 20 reads, 15 changed nothing and 5 changed only
  presence (the 5 `Levels.Reached` calls are the reads that notified `rows`).
- **What's left idle is the read itself**, about 1.2 MB a read, mostly the guild club's
  `C_Club.GetMemberInfo` tables (443 a read, allocated by the client): #93.
- **The crafters' page open** still redraws on each read that changed nothing
  (`CraftersPanel.Redraw` 11.4 MB over 9 reads), though only the incomplete read's age changes
  with time. #92: since, such a read redraws only the drawer, and only while the read is
  incomplete.
- No Parse Partout or PartoutProbe error in Bugsy.

**After #92 (PR #96), runs #907 and #909** (2026-12-05, build 71309, the same guild). Run #907
measured v1.3.0 (the CurseForge app had installed the release over the branch), run #909 the
branch, `crafters-same-read` cf86638. With the crafters' page open 1 min:

| | v1.3.0 (#907) | #92 (#909) |
|---|---|---|
| Roster reads | 4 | 7 |
| Reads that changed something (`CraftersLive.Changed`) | 1 | 3 |
| `CraftersPanel.Redraw` | 4 (5.7 MB) | **3** (6.3 MB) |
| Garbage | 12.8 MB | 15.5 MB |

- **A page redraw now follows only a read that changed something**: 3 redraws for 3 changed
  reads, none for the 4 unchanged ones (the list was complete, so not even the drawer). Run
  #907 redrew on every read. The same held after the profession window closed: 2 redraws, 2
  changed reads (#907: 5 redraws for 5 reads).
- The garbage didn't drop because this minute had more changed reads (presence moving): a
  changed read costs about 2.1 MB of redraw, which is the counts changing, not churn.
- Run #909's crafters step also showed #97 (the drawer's thumb held still: 1,996
  `CraftersPanel.ClipDrawer` calls, against 361 in #907).
- No Parse Partout or PartoutProbe error in Bugsy.

### Core invites (#107): the social procedure, M5 (2026-12-08, build 71309)

Run #675, one client (A), the owner's English client at 3840x2160 with Use UI Scale off (effective scale 0.64), PartoutProbe `fea509b`
(the social procedure is the same in `ec0d013`). Every check passed.
- **The tab:** under the Social window's 4 pooled side tabs, 3.0 px below the lowest (our slot
  at -354 from the window's top, each tab 55 high). The same after Esc and `O` again (the window
  reopened). The screenshots show it in line with Blizzard's tabs.
- **The page:** level 8, over Blizzard's content at 7. It covers the whole content area (the
  owner: yes), and the window's tabs stay clickable. The window's title stays Blizzard's
  ("Friends") under our page: ours to draw if the plugin wants its own.
- **What closes it:** a pooled tab's click, the selected one included (ours hides, the page
  under it shows); another pooled tab; the Raid key, through `OpenToTabRequested` with tab 4 (the
  window went to its Raid page: yes); one Esc closes the whole window (yes).
- **The taint log** (`taintLog` 1, then back to 0, each read back): Blizzard's Raid page used
  under ours (its buttons, Raid Info) wrote **no line**: `Logs	aint.log` is unchanged since
  2026-12-04, and that session shows the client writes it live (its lines' times match the file's).
- **The counts:** the window shown 3 times, pooled clicks 3, placements 3, open requests 1;
  no rebuild while shown and no `FeatureAvailabilityChanged`. Each show's `Reset()` rebuilds the
  pool, and the tab was in its slot after each, but **a rebuild while the window shows** (the
  callback, e.g. Quick Join's list changing) **isn't measured**: nothing in the session caused
  one. The plugin places its tab on that callback too (CORE-INVITE.md section 5).
- No Parse Partout or PartoutProbe error in Bugsy.

### Core invites (#107): the avertir procedure, M3 (2026-12-08, build 71309)

Run #676 on A, #985 on B: the owner's two accounts, A and B in a party, PartoutProbe `ec0d013`.
Read from both accounts' logs and B's chat (the owner's screenshot).
- **From one click, a PARTY line then 10 whispers** (`SendChatMessage`, synchronously): all 11
  calls returned without an error, and no system line came back on A (no throttle notice). B got
  the party line and **only 5 of the 10 whispers**, numbers 1, 2, 5, 6 and 8, within 0.3 s. A saw
  5 `CHAT_MSG_WHISPER_INFORM`, one per whisper delivered: **the other 5 were dropped silently**,
  with no error, no system line and no inform.
- **From a timer, the PARTY line then a whisper every 0.2 s:** all 10 arrived on B, in order,
  and A saw 10 informs. Sending from a timer works for both chat types: no click is needed.
- **So:** core invites' warnings take CORE-INVITE.md 6.2's (b), the whispers paced from a timer
  (0.2 s apart measured for 10), never a burst in the click. The only sign that a whisper left is
  its `CHAT_MSG_WHISPER_INFORM`; a dropped one gives nothing to catch.
- **A whisper to an offline character: not measured.** The "offline alt" named was B's own
  character, online, so the whisper reached B. The probe now refuses an alt that is B or is
  online in the roster (`hasAlt`), and its first step says "a character that is NOT logged in".
- No Parse Partout or PartoutProbe error in Bugsy.

### Core invites (#107): the invitations procedure, first run, M1 M2 M4 (2026-12-08, build 71309)

Run #677 on A, the owner's two accounts. **B accepted every invite by itself**, 0.5 s after it:
GlassPearls' Social pearl ("Accept group invites from people you know", on by default) was on
on both accounts. So the cases that need B not to answer are left for a rerun with it off.
- **M1, an invite from a timer** (`C_PartyInfo.InviteUnit` 5 s after the click): it went, and B
  joined after it. **From `GROUP_ROSTER_UPDATE`** (B left; A invited again from the event, no
  click): it went too, and B joined. Neither needs a click.
- **M2, the convert from `GROUP_ROSTER_UPDATE`** (`C_PartyInfo.ConvertToRaid`, no click) on B's
  join: a raid 0.21 s after the call, with `ERR_PARTY_CONVERTED_TO_RAID`.
- **M4, the lines measured** (by the global they match):
  - the invite sent: "You have invited %s to join %s", which the probe's matcher names
    `ERR_ARENA_TEAM_INVITE_SS` (the first global of that shape): the plugin matches the group's
    own global, never a shape;
  - B joining: `ERR_JOINED_GROUP_S`, then `ERR_SET_LOOT_GROUP` and `ERR_SET_LOOT_THRESHOLD_S`;
  - B already in the group: `ERR_ALREADY_IN_GROUP_S`, 0.2 s after the call;
  - a made-up name: `ERR_BAD_PLAYER_NAME_S`, 0.3 s after.
- **Not measured, B accepting by itself:** the decline (`ERR_DECLINE_GROUP_S`), the invite left
  to expire, a second invite while one is pending (the second met B already in the group), and a
  pending invite across A's `/reload`: measured in the rerun below. The owner also saw an invite popup on B while it was
  already in the group, a step before: its cause isn't known (Social's accept, a second invite).
- **Not measured, no alt named:** the offline alt's invite.
- No Parse Partout or PartoutProbe error in Bugsy.

### Core invites (#107): the invitations procedure, the rerun (2026-12-08, build 71309)

Runs #680 and #681 (A's `/reload`) on A, PartoutProbe `70a11db`, B with GlassPearls' Social
automation off: B answered each invite by hand. M1 and M2 again as in run #677 (the timer's and
the event's invites both went; the raid 0.23 s after the convert from the event).
- **Declined:** `ERR_DECLINE_GROUP_S` naming B, 2.8 s after the invite (B's click).
- **Left unanswered:** B's popup went away by itself, and A got **`ERR_DECLINE_GROUP_S`** naming
  B **60.5 s** after the invite. **An expired invite reads on A exactly as a decline**: the same
  line, only the time differs. The expiry is about 60 s.
- **A second invite while one is pending:** `ERR_ALREADY_IN_GROUP_S` naming B, 0.2 s after the
  call, and B still had **one** popup. The line can't tell "pending from us" from "in another
  group".
- **Across A's `/reload`:** an invite sent before the reload stays live. B accepted it after A's
  loading screen and joined A's group (a party).
- **Not measured:** the offline alt's invite (no alt named in this run: `/fp partout alt` holds
  the name in memory only, so a `/reload` after it forgets it), and B in **another** group (needs
  a third character, which the owner doesn't have).
- No Parse Partout or PartoutProbe error in Bugsy.

### Core invites (#107): the inv procedure, M6 (2026-12-08, build 71309)

Run #682 on A, outside an instance; B whispered from an alt in the guild, then from its main.
Both passes the same:
- **`CHAT_MSG_WHISPER`'s payload is plain:** the text (3 characters, "inv"), the sender (a plain
  "First Surname", 16 and 17 characters) and the 12th argument, the GUID (20 characters): none
  secret. This answers the owner procedure's open row "A whisper's payload outside an instance".
- **Matched and resolved:** "inv" read as the whole word; the GUID found the roster row, and that
  row's name was the whisper's sender.
- **An invite from the whisper's handler** (an event, no click) went without an error, and each
  of B's characters got it (the owner declined both).
- No Parse Partout or PartoutProbe error in Bugsy.

### Core invites (#107): the probe closed (2026-12-08)

The owner closed the core invites' probe after M6: "we'll test it live". **Not run:** M7, the
`suggestions` and `suggerer` procedures (no third character; B's rights in a party, a raid and as
assistant weren't read either). **Left open:** a whisper and an invite to a character that isn't
logged in (M3, M4), and a target already in another group (M4). Each is checked live, in the
plugin's in-game checklist (CORE-INVITE.md section 9, "Closed"). PartoutProbe was taken out of the
owner's client (`Remove-Probe.ps1`).
