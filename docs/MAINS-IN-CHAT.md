# Mains in chat (#63, step E of #5)

**Status:** plan v2, Codex consensus in 2 rounds (2026-12-17, gpt-6.3-astra, high, evidence mode): F1 to F6 found, all accepted below; nothing posted anywhere.

When a guildmate speaks on an alt, chat says whose alt it is:

> [Ombrelune Vaillefer (Garance)] : on part dans 5 ?

The owner asked for it on 2026-12-04 (#63), and made it step E of #5 on 2026-12-16, after
#5's links (C) and choice of main (D). It is **off by default**.

## 1. Facts it rests on

- **Who is an alt of whom.** The directory's model (`Roster.Model()`): `personOf[guid]` is the
  person, `p.main` its main. A character `c ~= p.main` is an alt.
  - An addon household (#5, C2) carries `c.linkSource = "addon"`, and its main is the one the
    player chose.
  - A note link is either explicit (`Main: X`, `Alt de X`, with a whole name) or a guess
    (`c.linkGuess`).
  - The model exists only in Parse Partout (`Roster.Home()`), once a complete read has come in.
- **The sender-name filter** (`ChatFrameUtil.AddSenderNameFilter`, ChatFrameFilters.lua:4-55;
  called last in `ChatFrameUtil.GetDecoratedSenderName`, ChatFrameUtil.lua:1076-1127):
  - It is called as `(event, decoratedName, arg1..arg14, discordInfo)` (F6), where arg12 is
    the sender's GUID, and it returns the new name or nil. A nil, or an error, keeps the name as it was.
  - Blizzard skips the filter when the decorated name can't be accessed.
  - The name goes inside the player link's brackets; the link itself (arg2) is never touched,
    so a click still whispers the alt.
  - It has a matching `RemoveSenderNameFilter`.
  - Forever's chat is Retail's (porting guide, "Chat frames"), and GlassChat's `Levels.lua`
    (#71) uses this exact route for "[60:Name]", measured.
  - Emotes print the name without brackets, and a Battle.net line names an account, so both are
    skipped, as GlassChat does.
- **Secret values (probe A6, 71427).** Outside combat every sender GUID was plain, in every chat
  type. In combat in a raid, 11 of 20 guild lines had a secret GUID; raid and whisper lines
  stayed plain. A secret GUID leaves the line as Blizzard wrote it.
- **Presence lines (probe A7).** "X has come online" and "X has gone offline" (`CHAT_MSG_SYSTEM`,
  `ERR_FRIEND_ONLINE_SS` and `ERR_FRIEND_OFFLINE_S`) never carry a GUID, but their name was
  always exactly one roster member (164 online and 214 offline lines). The online line has a
  player link; the offline one doesn't. A message filter (`ChatFrameUtil.AddMessageEventFilter`)
  can rewrite their text, with `RemoveMessageEventFilter` to undo it.

## 2. What it shows

- **Only an alt, never a main, never the player's own lines.**
- **Sure links only:** an addon household, or an explicit note naming a whole name. A guessed
  link (`c.linkGuess`) shows nothing, because a wrong main printed in chat is worse than none.
  No setting for that. A person whose root is itself unlinked (`p.unlinked`: its own note names
  someone missing) shows nothing either (F3). The rule, in full:
  `c = model.charOf[guid]`, `p = model.personOf[guid]`; nothing unless `c` and `p` exist,
  `guid ~= API.PlayerGuid()`, `c ~= p.main`, not `c.linkGuess`, not `p.unlinked`; then `p.main`
  (a household's chosen or automatic main; never `p.lead` or `p.teamChar`).
- **The format, a radio group with a live preview of an invented line:**
  - `first` (the default): `Ombrelune Vaillefer (Garance)`, the main's first name;
  - `full`: `Ombrelune Vaillefer (Garance Brisefer)`;
  - `short`: `Ombrelune (Garance)`. The alt's name is shortened only where its full name
    appears as plain text in the decorated name (`find(..., 1, true)`, the decorated string
    spliced around the match, so colours and GlassChat's level prefix stay); if another filter
    changed it, the main is just appended.
- First names come from the character's own `c.name` (its first word), never from `c.first`,
  which is folded for matching (`Éloïse` would read `eloise`) (F5).
- The main is in its class colour, closed with its own `|r`, so it reads as a player:
  `|cff69ccf0Ombrelune Vaillefer|r (|cffc79c6eGarance|r)`.

## 3. Where

- **Every chat line with a sender** through the one sender-name filter, on an explicit list of
  events (F1's review, question 1): `CHAT_MSG_GUILD`, `_OFFICER`, `_WHISPER`, `_WHISPER_INFORM`,
  `_PARTY`, `_PARTY_LEADER`, `_RAID`, `_RAID_LEADER`, `_RAID_WARNING`, `_INSTANCE_CHAT`,
  `_INSTANCE_CHAT_LEADER`, `_SAY`, `_YELL`, `_CHANNEL`. Everything else returns nil: emotes
  (no brackets), Battle.net lines (an account), achievements, system lines, channel notices.
  A Discord-backed guild line is left as Blizzard builds it.
- **An outgoing whisper** (`_WHISPER_INFORM`): A6 didn't record that event (the probe listened
  to `CHAT_MSG_WHISPER` only), so the in-game check verifies that its GUID is the recipient's
  and the line shows the recipient's main; if it isn't, the line stays as it is, with no
  fallback by name (F6).
- **A scope setting:** « Partout » (the default) or « Guilde et officiers seulement ». The
  owner's issue says "any communication really", so one switch covers all, and this choice
  narrows it for players who want less.
- **The presence lines:** their own setting, on under the switch.
  - The name is found with two patterns built once from the client's own format strings,
    `ERR_FRIEND_ONLINE_SS` and `ERR_FRIEND_OFFLINE_S` (in the client's language, whatever Parse
    Partout's), `CoreInvite.LinePattern`'s method copied, not the plugin required, with a
    position capture `()` to splice at.
  - The name must be exactly one roster member (`Roster.Lookup`), **and equal that character's
    own name** (case aside, accents kept): a non-guild friend "Eloise Brume" never matches a
    guildmate "Éloïse Brume" (F2). Then the rule of section 2, by its GUID.
  - Only on a current model: `Roster.Model()` with no `why` (the newest read complete), so the
    name and the model are the same read (review, question 6).
  - The main goes after the link's closing `|h` on the online line, after the name on the
    offline one; the rest of the localized sentence is kept.
  - **Never in a dedicated whisper window** (F1): Blizzard puts a system line into one only when
    its text is exactly the original online or offline line (ChatFrameOverrides.lua:393-409),
    so the filter returns `false` (no change) on a frame with `privateMessageList`.
  - The message filter's contract (F4): it returns `false` alone for no change, and
    `false, newText, arg2, ..., arg14` for a change, never a bare string (that discards the
    line) or a short tuple (Blizzard reads arg4 after it).

## 4. Code

- **`ChatMains.lua`**, pure, loadable alone in tests:
  - `MainOf(model, guid, selfGuid)` gives the main's character or nil (section 2's rule);
  - `Decorate(name, alt, main, format)` builds the name;
  - `Presence(text, patterns, lookup)` rewrites a presence line, or returns nil.
- **`ChatMainsLive.lua`**:
  - the filters, registered when the switch turns on (or at login with it on) and removed when
    it turns off: off is inert, with no filter registered;
  - outside Parse Partout, or before a complete read, the filters return nil;
  - every value it reads (the event, the name, the GUID, the frame's `privateMessageList`, the
    text) is checked with `API.IsSecret` before any other use, the GUID too even when the name
    is plain (A6: 11 of 20 guild lines in raid combat); a secret GUID gives nil, never a lookup
    by the visible name; nothing is saved;
  - two stable callbacks (the registries find a filter by its function), and one function that
    adds or removes both to match the settings.
- **Settings**, through `PP.Settings`:
  - `chatMains` (off by default), the kill switch;
  - `chatMainsWhere` (`all` or `guild`);
  - `chatMainsPresence` (on);
  - `chatMainsFormat` (`first`).
- **Options:** a new page, « Discussion » / "Chat" (since #285, a panel of « Alts et discussion » /
  "Alts and chat"). The switch comes first and its finer
  settings sit under it, greyed out while it is off. Under the format's radios, the preview: one
  invented guild line in the guild's chat colour, redrawn on each choice.
- **Locale:** French first, then English. The preview's names are invented.
- **Cost:** a filter runs once per chat frame per line. The lookup is two table reads by GUID
  once the model is built (`Roster.Model()` builds it lazily after a change); nothing is
  allocated when there is nothing to add. No cache of our own.

## 5. Tests

- `tests/test_chat_mains.lua`:
  - the pure core: each format, a main speaking, the player's own alt, a guess, an unlinked
    root (F3), an unknown GUID, an accented first name in a coloured name with a level prefix
    (F5), a name changed by another filter, the presence lines in French and English, a
    non-guild friend differing only by accents (F2);
  - live, with `ChatFrameUtil`'s two registries stubbed as Blizzard's (the message filter's
    discard flag and argument tuple, F4): on registers, off removes, on again the same result,
    the scope setting, outside the guild, an incomplete newest read, a secret GUID with a plain
    name, a dedicated whisper frame left alone (F1), the remaining arguments kept;
  - the Options page and its preview.
- Mutation-checked.

## 6. In game

On the owner's two accounts, an alt speaking in guild, whisper (both ways: an outgoing whisper
to the other account's alt shows its main, F6), party and say, alone and with GlassChat's levels
on; a login and a logout line, in a chat tab and in a dedicated whisper window; the Options
preview, in French and English.

## 7. Not in it

- #42's chat icon, which will use the same filter later.
- Nicknames or guild titles.
- A tooltip line.

## 8. As built (2026-12-17)

One change from section 3 (Codex on #184): the sender-name filter, too, works only on a current
model (`Roster.Model()` with no `why`). The plan let it use the last complete model, but an alt
who left the guild just before an incomplete read would then still show its former household's
main. During an incomplete read a line keeps the plain name.

As planned, with three guards left out of `ChatMainsLive.lua` because the code around them
already does their work (each was found by a mutation test):
- the Parse Partout check: `Roster.Model()` holds a model only for Parse Partout and drops it on
  a guild change;
- the switch check in the sender-name filter: the filter is registered only while the switch is on;
- a "registered already" check in `Sync`: Blizzard's registries find a filter by its function.

The secret-GUID guard stays, although the stub can't exercise it: the stub's secret value isn't
a string, and on the client a secret string is one.

## 9. Joining and leaving (the owner, 2026-12-22)

Under the presence lines' setting, no setting of their own.
- **A leave or a kick** (`ERR_GUILD_LEAVE_S`, `ERR_GUILD_REMOVE_SS`, in the client's language): the
  main goes into the client's own line, after the name of the member gone; a kick's second name is
  the officer's. The order of the line and the roster's update isn't measured, so both work: a read
  that drops an alt holds their main for 10 s.
- **A join** (`ERR_GUILD_JOIN_S`): nobody knows a newcomer's main at that moment, neither the roster
  nor their addon. Their name is held for 30 min, for the session, and a line of ours says « Nouveau
  dans la guilde : X est un alt de Y » at the first complete read whose link is sure (section 2's
  rule: an addon household or an explicit note), or right after the join's line when the roster
  already has it. A link that only comes after the 30 min is never said. A main joining says nothing.
- In game: an alt that leaves, one that is kicked, one that joins with the addon, one whose note is
  written after. The kick and leave lines were only read as strings so far (GuildSpy's probe).
