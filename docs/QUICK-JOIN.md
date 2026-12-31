# Quick Join (Rejoindre), #171

The guildmates and friends listed in the game's group finder right now, without a search, and a button to ask to
join them. **Just like Retail** (the owner, 2026-12-30), friends and guildmates both, with a toast the player is asked about.

Status: plan, reviewed with Codex (gpt-6.3-astra) to consensus in three rounds, 2026-12-30. For the release after v1.17.0.

## 1. What is measured, and what Blizzard ships

`docs/FOREVER-PROBE.md`, M17 (run #1370) and M18 (run #1373), 1.60.1.71619:
- `C_SocialQueue` gives data although `IsSystemSupported()` and `IsSystemEnabled()` are false and the game rule
  `DisableQuickJoin` is active. `GetAllGroups()` went from 1 to 2 when another character listed itself, without a
  search. All 7 members seen were guildmates; nothing was secret (out of combat). `SOCIAL_QUEUE_UPDATE` fires, 15 times
  in 50 s.
- From a queue's `lfgListID`: `C_LFGList.HasSearchResultInfo` true, `GetSearchResultInfo(id).activityIDs` filled,
  `GetActivityFullName` names it. The queue's own `activityID` is nil. All without a search.
- `C_PartyInfo.RequestInviteFromUnit(name, tank, healer, damage)` from an addon's click: the leader's client asks, with
  the asker's **character name**; accepted, the asker joined. `C_SocialQueue.RequestToJoin` also reaches the leader,
  shown under the asker's **Battle.net name**; it was not accepted in the test.

From the source (`wow-ui-source`, forever 71619; Retail's `Blizzard_QuickJoin` is identical):
- Blizzard's panel can't be shown as it is: for a finder listing its button calls `LFGListApplicationDialog_Show`, and
  its tooltip `LFGListUtil_SetSearchEntryTooltip`. Both are in `Blizzard_GroupFinder`, which Forever leaves out
  (`ExcludeLoadGameType: camelot`).
- The tab wears the game's eye, its `-inactive` atlas when not selected, and its count centred under it (2 px higher than Blizzard's, off the selected border); the rows are the
  game's cards (`friends-card-quickJoin`), as `QuickJoinSocialView.xml`. Size and age on a row are ours.
- Its row art is there: atlases `friends-card-quickJoin`, `friends-card-quickJoin-selected`, `socialqueuing-icon-group`,
  `friends-icon-tab-quickjoin`.

**Not measured:** a guildmate who is no friend (the owner accepts either answer); a group of several; secrecy in combat
or in an instance; whether an edit or a relist keeps the `lfgListID` and the group's GUID; **a request through a member who
isn't the leader** (section 9); whether the leader sees the roles sent.

## 2. What the player gets

- **A side tab on the Social window** (`SocialUIFrame`), where Retail has it: the `friends-icon-tab-quickjoin` icon, the
  number of groups on it, the tooltip « Rejoindre (2) ».
- **The page**, titled « Rejoindre »: one row per group. Left, the names we know in it (class colour for a guildmate,
  the friends' colour for a friend); the group icon; right, the activity's name. Newest listing first. Empty:
  « Aucun ami ni membre de la guilde n'est dans la recherche de groupe. »
- **Hover:** the activity, the leader and their level, the comment, how long it has been listed, the members (class and
  role) up to 10, else the role counts.
- **Right-click:** a menu with « Chuchoter à … » only, one per person known, as Retail's. The game's full player menu would offer its own
  request to join, a second way in past the 60 s below.
- **Select a row, then « S'inscrire »** (Retail's flow), which asks to join through a player we know in the group
  (section 5). Then « Demandé » on the row for `HOLD` = 60 s. Disabled with the reason beside it when the player is in a group.
- **The toast**, if they say yes: the page asks once, the first time it opens (section 6).

## 3. Files

In the main addon, not a plugin: it is small, and sends nothing until a click.

| File | Role |
|---|---|
| `SocialTab.lua` | the host of our side tabs on `SocialUIFrame`: slots, levels, what closes a page. Taken out of `CoreInviteTab.lua` |
| `QuickJoin.lua` | the core, pure: groups in, rows out; the seen set and what to toast; the request's checks. Every client call injected |
| `QuickJoinLive.lua` | the client's reads and events, coalesced; the kill switch; the request |
| `QuickJoinPanel.lua` | the page, the rows, the tooltip |
| `QuickJoinToast.lua` | the toast |
| `QuickJoinDemo.lua` | `/pp demo rejoindre` (dev builds): invented groups, nothing sent |

**`SocialTab.lua`:** `CoreInviteTab.lua` places its tab in the slot under Blizzard's last pooled tab. A second tab of ours
needs that same slot, so one file owns the slots: `SocialTab.Add{ key, order, icon, tip, build, shown, draw }`. Quick Join first, raid
invites under it. One page of ours at a time. The rules are unchanged: no field of Blizzard's written, no method
hooked, the pool recounted a frame after each rebuild. The raid invites' plugin loads later than the main addon, and
adds its tab when it does: placed at once if the window is open, and `CoreLead.Refresh()` still places it again when
its mode changes. Two tabs, one page, placement and closing: nothing more general. `PP.PLUGIN_API` goes from 2 to 3, and
**both** plugins' `Contract.lua` with it, CoreLead's and Raid's: they check the same integer, and one left behind would
install nothing.

**If Blizzard turns its own on** (`C_SocialQueue.IsSystemSupported()` and `IsSystemEnabled()`, the Social window's own
test), ours steps aside: `Live.Native()`, read at activation, at each window show and at
`SOCIAL_UI_SOCIAL_QUEUE_SYSTEM_STATUS_UPDATED`. Our page and toast close, and what waits is dropped.

## 4. The read

`Live.Read()` builds plain tables, in one pass, each client value checked for secret before any use:
1. `GetAllGroups()` (Blizzard's defaults: joinable, with a queue). Absent, raising or secret: no data.
2. Per group, `GetGroupInfo` (can join, `leaderGUID`), `GetGroupMembers`, `GetGroupQueues`. Kept: a group whose
   first queue is `lfglist`. A battleground or another queue isn't shown in this version.
3. The player's own group is left out: any member with the player's GUID, or `hasSelf`.
4. The listing: `HasSearchResultInfo(id)`, then `GetSearchResultInfo(id)`: activities, `numMembers`, `age`, `comment`,
   `isDelisted` (dropped). `GetSearchResultLeaderInfo(id)`: the leader's name, class, level. The comment is a protected
   string (`kstring`): only compared with "" (Blizzard's own test) and handed to a font string, never joined, measured or saved.
5. Without the listing's info, the row stays with the names and « Recherche de groupe », and no button.

**The people we know** (`known`: GUID, full character name, tie), each name bound to the member's GUID:
- a guildmate: `Roster.ByGuid`;
- a Battle.net friend: `C_BattleNet.GetGameAccountInfoByGUID(guid)`, its `characterName`, only when its `playerGuid` is
  that GUID. **Never the Battle.net account name**;
- a character friend: the friends list's entry with that GUID.

Whether those two give the surname isn't measured: a name without one is shown, but never asked through or whispered
(« first names aren't unique », below), and the row says why.

Nothing else: `GetPlayerInfoByGUID` gives the first name only on Forever (the porting guide), and first names aren't
unique. A group where nobody is known is left out of the rows until a read knows someone.

A secret in a group drops that group from this read. If the whole read is secret, the page says « Indisponible pour
le moment » and the count hides: never an old list with a live button. The finder's readers are secret
during the chat lockdown (a raid boss), and no queue event says it is over: a read that met a secret owes one more, at
`PLAYER_REGEN_ENABLED` or a restriction's `Inactive` (`Roster.lua`'s `liftsSecret`).

**When:** a read at activation (toast on), at each show of the Social window, and before each request. Then the
events (`SOCIAL_QUEUE_UPDATE`, `LFG_LIST_SEARCH_RESULT_UPDATED`, `GROUP_ROSTER_UPDATE`), registered only while the Social
window is shown, or always when the toast is on. They mark the data dirty; one read runs `SETTLE` =
0.5 s later. Nothing polls, except the page's « il y a N min », redrawn each 30 s while shown.
With `SOCIAL_QUEUE_UPDATE` refused, the toast has only the other events to learn from; the page still reads at each show and click.

## 5. The request

« S'inscrire » calls **`RequestInviteFromUnit(name, tank, healer, damage)`**, not `RequestToJoin`: the leader sees a
character name, it doesn't rest on a system Blizzard has switched off, and it is the one measured to the end.

**Through whom:** a person of `known` (section 4), the leader when they are one, else the first by name. Never a name
from the finder's results, which come from another source than the GUIDs. The row keeps that person's GUID.

At the click, a fresh read, then all of: the row's group is still there and can be joined, with the same listing id;
the person asked is still a member, under the same GUID, with a name; the player is in no group; no request to that
group (its GUID, whatever its listing) in the last `HOLD`. A failed check sends nothing and redraws with the reason. One
click, one `pcall`, never repeated by itself, by another person or by another function. If the game wants a
confirmation, it asks itself.

**The roles sent** are what the class can play (`GroupesLive.MyRoles()`, whatever the board's switch), as the board does;
unknown, none is passed. Retail asks in a dialog;
Forever has none, and nobody has seen whether the leader is shown them.

The call returns nothing, so the row only says « 4 joueurs · Demandé », the footer « Invitation demandée via Armel
Corbeau. » and the tooltip counts the seconds down (« Vous pourrez refaire une demande dans 38 s. »). The client has no event for a refusal: after `HOLD`, a timer
redraws and the row is selectable again. `HOLD` outlives a redraw or a closed page. Joining any group clears it all. The
invitation that comes back is the game's own window.

## 6. The toast

« M'avertir quand un ami ou un membre de la guilde se met en recherche de groupe », with « Avec un son » under it (off).

**The question** (the owner, 2026-12-30: ask at the first use rather than ship it off and unseen). The first time the page
opens, a band at its top, above the list, which stays usable:

> **Notifications de groupe**
> Une alerte quand un ami ou un membre propose ou rejoint un groupe.
> Modifiable dans Options > Parse Partout > Groupes.
> [ Activer ]  [ Non merci ]

- No toast before a « Activer ». Either answer closes the band for good, for the account.
- Closing the window is not an answer: the band is there at the next opening. No popup, no sound, no reminder in chat.
- The option set on its own page first is an answer too: the band never shows, and leaves if it is showing.
- « Activer » starts the toast there and then; the listings already on the page don't toast.

The toast's rules:
- **What is new:** a **listing just made**: a group's GUID not in the session's seen set, or a seen group whose listing has
  another id **and** was made after the last one (Retail tells each new queue id; whether an edit changes the id on Forever
  isn't measured, but it keeps the age). A seen group stays seen until it is absent from complete reads for 10 min. A read
  that is unavailable or met a secret changes nothing.
- **Posted while we listen:** a new group is told only if its listing's `age` is under 120 s **and** no greater than the time
  since the login, the last loading screen or the option's turning on. So a listing older than a `/reload` stays silent
  however late the client learns of it.
- **Details that come late:** the client can give a group's GUID before its listing or its members' names (section 4). Such
  a group is **pending**, not seen: each later read (`LFG_LIST_SEARCH_RESULT_UPDATED` asks for one) tries again, and it is
  judged by the rule above once its age and a person we know can both be read. Told or refused, it is then seen. Still
  without them 120 s after its first sighting, or gone from the data, it is dropped in silence.
- **Told late:** the 120 s hold at the telling too, so a listing held through a long fight is dropped. One whose details vanish while it
  waits is pending again.
- **When the toast is turned on** (« Activer » or the option), every group GUID already in the data is seen at once, details or
  not: nothing that was there toasts later. A login or a loading screen needs no such step, the age rule covers it.
- **When:** `DELAY` = 5 s after it is first seen, if a fresh read still has it. Held in combat and loading screens, then
  checked again. Dropped, and marked seen, in a group or an instance.
- **How often:** at most one a minute; several waiting are one toast, « et 2 autres ».
- **The look:** Retail's own toast over the chat box (the owner, 2026-12-30, instead of the board's glass): the social button
  becomes a group button with the number of groups, a bar beside it, then it is the social button again (0.4 s fades), with the
  `quickjoin-*` atlases, the light and the sound of `QuickJoinToast.xml`. Blizzard's `QuickJoinToastButton` is there on
  Forever (the owner's screenshot, GlassChat dressing it), only its toast is silent. Ours is one frame laid over it, never
  a change to it or its skin; where it is hidden, on Blizzard's chat alerts (`ChatAlertFrame`).
  One line: « Armel Corbeau propose « Stratholme » +2 activités », or « +1 autre groupe » when several came together.
  **Whose name:** Retail's order, a Battle.net friend, a friend, a guildmate, then alphabetical; the request still goes through
  the leader when we know them (section 5). **What it says:** « propose » only of the leader, on a new listing; « a rejoint » only of someone
  we saw join; else just « Bastien Lune · Stratholme ». Too long for the bar, it loses « +2 activités » first. The others we know are in the row's tooltip, on hover (no Retail "+3", the owner). It fades after 10 s, never
  under the pointer. A click opens the page with that group picked; in combat, with the window closed, it says so and stays.
- **Someone joining** (the owner, 2026-12-30; Retail doesn't): a friend or a guildmate who appears in a group we already saw, with
  room, is told: « Armel Corbeau a rejoint « Stratholme » ». Each group's member GUIDs are kept for the session, so nobody
  is told twice, nor a leave and a return. Who arrived is kept until told or 120 s old, also while the listing's details
  can't be read; at the telling, the first to come among those still there is named. In a group found less than 5 s ago nobody
  « a rejoint »: its members may still be coming in. An **older listing we only discover** is told as « Bastien Lune · Stratholme »: they
  may have joined it a while ago. Both only after 60 s of listening (login, loading screen, turning on): before, the client may
  still be filling in what was there. **One toast per group in 10 min**, whatever it says: a raid filling up with guildmates is
  one toast. Not when it is full (`GetActivityInfoTable().maxNumPlayers`, the largest of its activities) or they have left
  by then. Not measured: how fast the client tells of a member's joining.
- **Kept from Retail or not** (its code read by GPT and checked in `wow-ui-source`, `live` 71586): Retail ranks groups by a score
  and shows them one after the other, with no fixed gap; ours are merged, one a minute, and held in combat (the owner).
- **On hover:** the page's own tooltip (activities, leader, age, « 4/5 joueurs » when the activity's size is known, each member's
  level and role icon as in the group finder's own; **where they are**, for the people we know, from the roster and the friends lists, and the
  leader, from the listing: the client tells no other member's place, and we never send a /who. One line each, as « Bastien Lune · Orgrimmar · Niv. 60 »
  and the icon, a dash for a place not told; in a raid, beside the leader and the people we know), then in green « Cliquez pour voir le groupe. »: the click never asks for anything.
- **It never gets in the way:** it moves when Battle.net's toast or the social button comes or goes, and lets the pointer
  through in quick keybind mode, where the social button takes its key by the hover.
- **Not while the page is open:** what appears then is seen, and never told.
- It is not the board's toast (#75): that one is for what guildmates post on our board.

## 7. Settings

On the page « Groupes », its own panel « Rejoindre »:
- `quickJoin`, « Voir les amis et les membres en recherche de groupe », **on** by default: the kill switch.
- `quickJoinToast`: **unset until answered**, which counts as off. `true` or `false` once the player answers or ticks the
  option, and a `false` is saved. So it has no entry in `DEFAULTS`: saved values equal to the default are dropped at the
  login, a « Non merci » among them, and the question would come back.
- `quickJoinSound`, **off**.

**Off is inert.** One check, `Live.On()` (the setting, and not native), guards every entry: the tab, `/pp rejoindre`, a
click, the toast's click, a deferred open. Turning it off, or native coming on, closes the page and the toast,
unregisters the events, clears the selection, the seen set and what waits, and moves a generation number that every
timer carries (the settling read, `DELAY`, the pacing, `HOLD`'s redraw, the restriction's owed read), so an old timer
does nothing, even after off then on. The tab host stays for the raid invites.

It works outside Parse Partout too, for friends. Nothing is saved but the settings, and nothing is sent to the guild.
`/pp rejoindre` (`/pp join`) opens the page. `/pp erreurs` says what the reads gave (reads, groups, hidden ones, requests,
the last refusal), for the live testing of section 9.

## 8. Risks

- **Blizzard cuts the data.** The list is empty, which can't be told from nobody listed. Nothing breaks.
- **1.60.2** changes the Social window (gamepad navigation, 71567): the tab host is checked again then.
- **Taint:** our own frames only. `RequestInviteFromUnit` worked from an addon's click out of combat (M18); in combat it
  is unmeasured, so the button is disabled there.

## 9. Delivery

**No probe run before PR B** (the owner, 2026-12-30: tested live, and fixed as we go; the addon's audience is small enough).
So « S'inscrire » is offered on every listed group, whoever leads it. What only live use will tell: whether a request sent
through a member who isn't the leader reaches the leader, whether a relist keeps the group's GUID and resets `age`, and
how precise `age` is. If the first turns out not to work, a group whose leader we don't know loses the button and keeps
its row and « Chuchoter ».

1. **PR A** (built 2026-12-30), `SocialTab.lua` and the three `PLUGIN_API` numbers: a pure refactor; the raid invites tab behaves as before.
2. **PR B** (built 2026-12-30): the core, the live side, the page, the request, the settings, the demo.
3. **PR C** (built 2026-12-30): the toast and its question, together: the question never ships before what it turns on.

Each with its tests (the core's in `tests/test_quick_join.lua`, the client's in `tests/test_quick_join_ui.lua`), mutated;
README, CHANGELOG, both languages. PR C's include: a new group whose details arrive on a later read toasts once; the same
group already there at the « Activer », its details arriving after, never does; details past 120 s, silent.

**In game before the release:** two clients, the other character listed: the row, the tooltip, « S'inscrire » accepted,
then declined; a listed group of two; in combat with the window open; both our tabs together; the toast once, not
again after a `/reload`; the question answered « Non merci », then a full exit of the game: it doesn't come back.
