# The crafters in chat, and the `!pp` commands (#136, #90)

The plan for two issues that share one line of text:

- **#136:** from the crafters' list and drawer, Shift-click links the item into the chat box, and a
  button puts "who can make it" into the chat box. **The player presses Enter**, so the addon sends
  nothing.
- **#90:** a guildmate without the addon types `!pp craft [item]` (or `!pp artisan [item]`) in guild
  chat, and **exactly one** Parse Partout client answers with a **whisper** to that guildmate,
  using the same line.

#136 ships first (PR A): it builds the line. #90 follows (PR B).

Reviewed with Codex (gpt-6.3-astra, high) to consensus in five rounds, 2026-12-15: findings F1 to F14,
all resolved.

## 1. Decisions (the owner, 2026-12-15)

- **The trigger:** `!pp craft` or `!pp artisan`, either word in any language, followed by an
  item or enchantment link. `!pp` names the addon, like its slash command `/pp`. A plain `?[item]`
  was rejected because PriceAnswer users would also whisper prices for it (#90, the 2026-12-05
  comment).
- **Answering is on by default**, under the crafters' switch, with its own setting on the
  Artisans page.
- **No guild chat from the addon, ever.** The answer is a whisper to the asker. Coordination goes
  over the addon channel (`ParsePartout` prefix, GUILD), which players don't see.
- **One answer, never two.** This is the requirement that matters most. "Best effort, two can
  cross" (Hello's rule, #3) isn't enough here. Zero answers in a rare failure is acceptable. The
  guarantee is bounded by how late a guild addon message can arrive (section 5.1).
- **No probe** (the owner: no endless probe, no guild chat). Sending a whisper from a timer is
  measured (M3, 2026-12-08, build 71309: 10 whispers paced 0.2 s apart all arrived; a burst of 10
  in one click lost 5 silently). Our own GUILD addon message is echoed to us (porting guide, "A
  guild addon message is echoed to its sender"). The claim order across clients isn't measured,
  and the rule doesn't need it (section 5.4).
- **Reference:** RankSentinel (MIT, `References/Addons/Combat/RankSentinel`, `Cluster.lua`) keeps
  a group to one whisperer with a "lead" every client agrees on: `LEAD` broadcasts, the last one
  wins, a joiner asks with `JOIN`, `NOTIFY` records what was said. We borrow the idea (one
  decision every client reaches alike), not the election: a guild has no group leader to fall
  back on, and a lead that logs out silently leaves questions unanswered until someone notices.

## 2. The line (pure, `Crafters.lua`)

`Crafters.Line(head, people, counts, text, maxBytes)` returns one string, or nil when nothing fits
(the caller then does nothing):

```
[Potion de soins majeure] : 3 en ligne : Aline Dubois (300), Bastien Roy (295), Chloé Morin (290, alt). 12 dans la guilde.
[Major Healing Potion]: 3 online: Aline Dubois (300), Bastien Roy (295), Chloé Morin (290, alt). 12 in the guild.
[Potion de soins majeure] : personne en ligne. 12 dans la guilde.
[Potion de soins majeure] : personne dans la guilde ne connaît la recette.
```

- **Its inputs:**
  - `head`: `{ link, name }`. `link` is the client's own hyperlink, or nil when the client has
    none yet. `name` is the catalogue's plain name, used when there's no link, or when the link
    doesn't fit.
  - `people` and `counts`: from `Live.People(row)`, a new small helper (Codex S2). It returns what
    `C.People(C.CraftersOf(row, index), peopleDeps())` already computes for the list's counts:
    one entry per person, merged across every recipe that makes the item.
  - `text`: a function from a locale key to text, `PP.LComm` on the client. Every line the guild
    reads, its fallbacks included, is in the communications' language.
- **Each online person** is named by the character a whisper reaches (`e.target.name`):
  - **online** (`e.state == "online"`): that character's own skill, `e.skills[target.guid]`, as
    the drawer shows it (Codex F11: never the person's best when another character holds it);
  - **on an alt** (`e.state == "alt"`): the person's best, `e.skill`, then "alt", or "alt ?" when
    the alt link is a guess (`e.guess`, the drawer's gold "?").
- **In order:** online first, then on an alt, in the drawer's order. Unknown and offline people
  are only counted.
- **The player's own characters** are named like anyone else's. The line is a fact list for
  others to read.
- **The byte budget** (Codex F7), checked on every branch:
  - `maxBytes` is what's left for the line: 255 for the chat box, `255 - #suffix` for a whisper
    answer (section 5.6).
  - Everything is counted in bytes: the whole hyperlink with its invisible markup, the escaped
    names, the separators, the localized text, the counts and any "+N".
  - Names are added whole, and the ones that don't fit become "+N", so a UTF-8 character is never
    split. Nothing is ever cut out of a hyperlink or out of the finished string.
  - **When even the head with the counts doesn't fit,** the line drops the link for the plain
    name. If that still doesn't fit (a name over about 200 bytes, which no item has), the
    function returns nil.
- **Escaping:** a `|` in a roster name is written `||`, so no name can open a chat escape. The
  link is the client's own, never the asker's text. `Wire.Esc` is never applied to the visible
  line.
- **Tests:** pure, in `tests/test_crafters.lua`:
  - both languages, none online, nobody;
  - the named character's own skill against the person's best;
  - alt and "alt ?";
  - the byte cap with accented names, "+N", the no-link and too-long-link fallbacks, nil;
  - a `|` in a name.

## 3. #136: Shift-click and "Partager" (PR A)

- **The gestures** (Codex F9), on a list row and on the drawer's icon:
  - **Shift** (`IsModifiedClick("CHATLINK")`) inserts the link with `ChatFrameUtil.InsertLink`,
    the client's native Shift-click destinations included (the recipe search box when focused).
  - **Ctrl** (`IsModifiedClick("DRESSUP")`), for an item, calls `DressUpLink(link)`.
  - Either gesture is consumed even when nothing happens (no link yet, an enchantment has no
    preview), so it never selects a row or toggles a favourite. A plain click is unchanged.
  - Not through `HandleModifiedItemClick`: its `EXPANDITEM` branch can open another profession's
    window.
  - The drawer's icon becomes a `Button` (today a `Frame` with hover scripts only).
- **The link** (Codex F10):
  - an item: `C_Item.GetItemInfo(id)`'s second value, secret-checked; nil while the item isn't
    loaded, and then the gesture does nothing (a name on screen doesn't prove the link is ready);
  - an enchantment: `C_Spell.GetSpellLink(row.enchant)`, a spell link, which may differ from the
    profession window's recipe link (`C_TradeSkillUI.GetRecipeLink`).
- **Partager / Share,** once per item: a secondary button in the drawer's header, at the right
  of the profession line (`GroupesPanel.SecondaryButton`), never in a per-recipe section (an item
  can have several recipes; Codex S2). It shows whenever the pack is there, including when only
  the player's own characters know the recipe. When nobody does, it's hidden.
  - **Its destination** (Codex F8): never `InsertLink`, which could fill the macro editor, the
    recipe search box or the auction house's search.
    - When a chat edit box is active (`ChatFrameUtil.GetActiveWindow()`), the line is inserted
      at the end of the draft (after a space, the caret moved after it; never at the caret, where
      `Insert` would split the draft: Codex on #156), only if the draft and the line together fit in
      255 bytes. Otherwise nothing is inserted
      and a chat note says so (« La ligne ne tient pas dans le message en cours »).
    - With no box active, `ChatFrameUtil.OpenChat(line, DEFAULT_CHAT_FRAME)` opens the main chat
      frame's box with it. The explicit frame sidesteps `CHAT_FOCUS_OVERRIDE`.
  - The player picks the channel and presses Enter. The addon sends nothing.
  - Its tooltip: « Mettre dans la discussion qui peut le fabriquer » / "Put who can make it into
    the chat box". The button's text and tooltip use `PP.L`; the line uses `PP.LComm`.
- **Compat** (Codex F12): every client call above (`IsModifiedClick`, the link getters,
  `InsertLink`, `GetActiveWindow`, `OpenChat`, `DressUpLink`) goes through `ParsePartout.API`,
  with each returned value secret-checked before use.
- **No new setting:** these are clicks, under the `crafters` switch.
- **Tests,** in `test_crafters_ui`:
  - Shift and Ctrl on a row and on the icon, for an item and for an enchantment, a link not loaded
    yet: consumed, nothing else happens;
  - the plain click unchanged;
  - Partager with no box open, with a short draft, with a draft too long, with the recipe search
    box focused (left untouched);
  - an item with two recipes shows one button.

## 4. #90: the `!pp` commands (PR B)

`!pp craft` is the first of a family: `!pp info` (the addon's download links) and others can
follow (the owner, 2026-12-15). So the reading, the claim and the one-answer rule are a **shared
core**, `Ask.lua`. The crafters' question is its first command, `CraftersAsk.lua`.

### 4.1 The core, `Ask.lua` (pure, every client call injected)

- **Read:** `CHAT_MSG_GUILD` only, never a public channel.
  - The message, the sender and the GUID (arg 12) go through `API.IsSecret` first. A secret drops
    the line.
  - A line is a command when it starts with `!pp`, any case, then one or more spaces, then a
    word, then the rest (`Ask.Parse(text)` returns the word and the rest).
  - Anything else is ignored, and ordinary chat never triggers anything.
  - An unknown word is ignored too: no answer, no claim.
- **A command** registers its words (in both languages) and three functions:
  - `key(rest)`: what it asks about, a short string, or nil to ignore the line;
  - `enabled()`: whether this client may answer it (its own switch, its data);
  - `answer(key)`: the text of the answer.
- **Who may answer any command:** in Parse Partout (`Roster.Home()`, and the live guild at
  output); the asker exactly one roster member whose GUID equals the event's 12th argument
  (non-empty, not secret); out of combat, out of an instance, and no chat lockdown (`API.ChatLockdown`); the
  command's `enabled()`. A question heard then is dropped, never queued. A player never answers
  their own question by whisper (the asker GUID equals `API.PlayerGuid()`); the local answer below
  is the only way.
- **With every command off** (each one's switch), the core registers no chat event (it
  registers through `API.RegisterEvents`) and sends nothing: off is inert.
- **The asker runs Parse Partout and can answer it themselves** (`enabled()` true on their
  client): their own client claims at once and, if it wins (it does whenever its claim is in the
  window, section 5.3), prints the answer in their own chat after the window. Nobody whispers
  them.

### 4.2 The first command, `CraftersAsk.lua`: `!pp craft`, `!pp artisan`

- **The words:** `craft` and `artisan`, either one in any language.
- **`key(rest)`:** the first complete hyperlink in the rest (`|H...|h[...]|h`, its closing
    delimiters required; an escaped `||Hitem:` isn't a link), `item:<id>` → `i<id>`,
    `enchant:<id>` or `spell:<id>` → `e<id>`, the id normalized to a plain integer. A name typed
    without a link is section 4.3's. The answer uses our own link for the key, never the
    asker's markup (Codex S3).
  - The parser is pure. Its tests cover link shapes, a missing link, a name without a link, an
    escaped pseudo-link, and text after the link.
- **`enabled()`:** `craftersAnswer` (on by default) and `crafters` on, and the Armory pack loaded
  and in date.
- **`answer(key)`:** `Crafters.Line` (section 2) for the catalogue's row. A key the catalogue
  doesn't have gives « [objet] ne figure pas dans le catalogue des recettes. » / "[item] isn't in
  the recipe catalogue." (the catalogue leaves some recipes out, so "not craftable" would be a
  guess, Codex S3).

### 4.3 A name typed without its link (2026-12-26)

Guildmates type the name (`!pp craft Ironwood blade`) and got silence. A question without a link is now read as a
**full name, in French or in English**, whatever the client's language.
- **`CraftersNames.lua`**, generated by `Tools/crafters_names.py [--check]`: each catalogue key's two names, the items' from
  the item names plugin's files (hotfixes included), the enchantments' from SpellName. In the main addon, since the
  plugin is opt-in and has only the other language.
- **Compared folded** (`CA.Fold`): letters and digits alone, no case, accents, signs or spaces, so
  « d'Agilité », « d agilite » and « dagilite » are one. No partial match.
- **The claim's key is `n<folded name>`**, not the item found: clients with different lists still make one question of it.
- **Unknown, or shared by two items** (six names, « Radiant Gloves »): the one whisper says so and asks for the link. The
  asker's text is never repeated.
- A `|` in it (a broken link, another kind's) or more than 80 letters and digits: ignored.
- A client from before this ignores typed names, and answers links as ever.
- A new library revision goes red in `test_crafters.lua` until the file is generated again.

### 4.4 The second command: `!pp info` (#168)

The addon's two pages, Parse Partout's and the Armory pack's, in one whisper, in the communications' language.
In `AskLive.lua` (`InfoCommand`), on the same core and the same rules.
- **The words:** `info` and `infos`; what follows them is ignored, so the key is always `1`.
- **`enabled()`:** always. Every client can answer, so more of them race than for `!pp craft`; the hashed delays and
  the first claim heard keep it to one answer (`test_ask` runs 40 clients).
- **Its switch:** `infoAnswer`, on by default, on the options' main page, apart from the crafters'. Guild chat stops
  being read only once both commands are off.
- A client from before it ignores the word and its claims.

## 5. One answer (PR B, the heart of it)

### 5.1 What is guaranteed, honestly

Two answers can't be ruled out by any finite wait. A claim held up long enough looks like no claim
at all (Codex F1). So the guarantee is **bounded**:

- **One answer at most,** provided every claim is received and handled by every listening
  client within **D = 1.5 s** of being sent, event dispatch included, and isn't lost. Guild addon
  messages normally arrive in well under a second.
- **The guarantee also assumes** that a guild chat line is received and handled within 2 s of
  being posted, event dispatch included (the 62 s of 5.2 rest on it).
- **Two answers need** a claim delayed past 1.5 s, or a lost claim, or a guild chat line delayed
  past 2 s (a repeat near the 60 s boundary, or an original line delivered more than 60 s late,
  which would look like a new question). When that happens, the asker
  gets two whispers. That's the accepted residual risk.
- **No answer** is the outcome for every other failure: a loading screen, a `/reload`, a client
  that leaves, a whisper that doesn't arrive. The owner accepts zero answers; two is what the
  design avoids.

The strict alternative, one fixed character answering for everyone, was rejected: when that
character is offline, busy or without the pack, nobody answers at all (Codex, "Option A").

### 5.2 The question's id

Every client derives the same id from the same chat line: `q = <asker GUID>:<command>:<key>`, the
command by its first registered word (so `craft` and `artisan` are one). The asker GUID is the
event's 12th argument, checked against the roster (section 4.1). The same asker asking the same
thing within 60 s is the same question, already settled. Clients keep claims and hold off for
**62 s**, not 60. The extra 2 s cover a repeat that reaches one client a little later than another
at the 60 s boundary (Codex F14). A repeat just after 60 s may then get no answer; asking again
works.

### 5.3 Claims and the window

1. **A claim heard is remembered,** even before the question: a `PA <q>` received while the
   command is **listening** marks `q` as claimed for 62 s (Codex F5, F14). Listening means the
   command's switches are on (`craftersAnswer` and `crafters`) and the client is in Parse
   Partout, whether or not it can answer right now (pack not loaded yet, combat, an instance).
   **Able to answer** is `enabled()` (section 4.1). Switches off, the command neither listens nor
   records: off stays inert. A client whose guild line arrives
   after someone's claim never starts an attempt of its own.
2. **A question heard,** by an eligible client with no claim known for `q`, starts a timer. Its
   delay comes from a hash of `(q, own GUID)`, from 0.3 to 3.0 s in 30 ms steps. The asker's own
   client, when it can answer, uses delay 0.
3. **The timer fires:** if no claim is known for `q`, the client sends `PA <q>` through
   `Comm.Send`, with a `still()` that drops it from ChatThrottleLib's queue the moment a claim for
   `q` is heard, the question expires, or the client stops being eligible (Codex F3). A send
   that fails or is dropped ends the attempt. Being enqueued never counts as having claimed.
4. **Our own echo is kept for `PA`:** `Comm.lua` drops every GUILD echo of ours today (line 111).
   `PA` becomes the one kind it lets through (Codex F2). `HI`, `VQ`, `VR` and the board keep
   today's behaviour. Only a client whose own `PA` came back can win.
5. **The window:** the first `PA` for `q` a client receives, its own echo included, opens a
   **W = 3.1 s** window. Every valid claim for `q` received inside it is collected.
   - A claim is valid when its sender resolves to exactly one roster member (`Roster.Lookup`),
     never from a payload field.
   - **A claim whose sender doesn't resolve** (a roster read missing that member, an ambiguous
     name) still marks `q` as claimed, cancels any unsent attempt of ours, and **makes us yield**
     for `q` whatever else the window holds. The unresolved sender never wins (Codex F13: two
     clients with different rosters would otherwise see different claimants and both win). Same
     rule as an unknown protocol number (5.5).
   - A client still waiting on its timer cancels it at the first claim, and its queued claim is
     dropped (step 3).
6. **The winner,** when the window closes: the asker, if the asker is among the claimants (the
   sender's roster GUID equals the asker GUID in `q`; no flag in the payload, Codex F4).
   Otherwise, the lowest GUID among the claimants.
7. **Only the winner outputs,** after the window: a whisper, or, when the winner is the asker, the
   line printed in their own chat. **No client outputs anything before its window closes,** the
   asker included (Codex F4: a local line printed at once was a second, independent answer).
8. **Settled:** `q` stays claimed for 62 s (5.2), whoever won, in memory only.

### 5.4 Why W = 3.1 s bounds it

Let the earliest claim leave at time T. Any other client either sends its claim by T + D, or
hears the first claim first and is suppressed (steps 1 and 3). Every claim sent then reaches
every client by T + 2D. With W > 2D, each client's window, opened at the first claim it received
(at or after T), still holds every claim when it closes. W = 3.1 s is strictly more than 2 x 1.5 s,
so a claim due on the same frame as a window's end can't decide it (Codex F1). A client that can't
resolve a claimant yields (5.3 step 5), so every client still able to win sees the same set of
claimants and picks the same winner. Relative timers only; clocks never need to agree.

### 5.5 Lifecycle (Codex F5, F12)

- **A generation counter** ends every attempt at a loading screen (`PLAYER_LEAVING_WORLD`), a
  switch turned off (the command's own or `crafters`), or a guild change. A timer or a queued
  claim from an older generation does nothing, and an attempt is never resumed.
- **Before outputting,** the winner checks again: still eligible, still in Parse Partout (the
  live guild, not only `Roster.Home()`'s last read), out of combat, out of an instance, no chat
  lockdown, the same generation. Otherwise nobody answers.
- **A 62 s holdoff whenever the claims heard may be incomplete** (Codex F5): at login, after a
  `/reload`, after each loading screen, and whenever a command starts listening (a switch turned
  on, joining the guild). During it, a client neither claims nor answers, but records every claim
  it hears. A command already listening when its data arrives (the pack loads) needs no holdoff:
  it kept its claims. Nothing about askers is saved.
- **Mixed versions:** a client older than #90 knows neither `PA` nor the command, so it never
  answers. `PA` carries a protocol number (`PA 1 <q>`). A claim with a number we don't know still
  marks `q` as claimed (step 1) but makes us yield whatever the window holds: we can't know its
  rule, and zero answers beats two.

### 5.6 The answer and its pacing (Codex F6)

- **The text:** the command's `answer(key)` with the budget `255 - #suffix`, then the suffix
  " (Parse Partout)" (16 bytes), in the communications' language.
- **The whisper:** to the sender exactly as `CHAT_MSG_GUILD` gave it (measured: a whisper to the
  sender string as received is delivered, FOREVER-PROBE.md's annuaire procedure).
  - It is sent with `C_ChatInfo.SendChatMessage` through a Compat wrapper, never ChatThrottleLib.
    CTL lets ordinary chat out at once in a burst, and `Comm.Send`'s queue guard reads the
    addon-message layout.
  - Our whispers are paced at least 0.2 s apart (M3; `CoreInvite.PACE`).
- **The limit:** at most 6 answers a minute, all commands together, reserved when a client wins
  (not when it hears the question), so seven questions pending at once can't all pass. A win
  over the limit ends silently: nobody answers that question.
- **No retry,** for a whisper or a claim: an uncertain outcome is never sent again.
- **No answer for the asker's own whisper or the answer's line:** only `CHAT_MSG_GUILD` is read,
  and the answer never goes to GUILD.

## 6. Settings, strings, docs

- `craftersAnswer`, on by default: « Répondre aux « !pp artisan » de la guilde » / "Answer the
  guild's "!pp craft" questions", on the Artisans page under the switch.
  - Its hint names the trigger and says the answer is a whisper, sent by one Parse Partout user
    only.
  - Off: nothing is read, claimed or sent.
- Every string is in `Locale.lua`, French first. The line's keys are read with `PP.LComm`.
- The README (both languages) and `docs/CRAFTERS.md` gain a section; the CHANGELOG too.
- `/pp erreurs` gains no line. The answering's state shows only as a tooltip in the options.
- `!pp info` has its own switch, `infoAnswer`, on the main page (section 4.4).

## 7. Tests (PR B)

`tests/test_ask.lua` runs the core with every client call injected (Hello's and Groupes'
pattern), with an invented command: two or three simulated clients on one fake GUILD bus that
delivers in an order the test picks.
- `Ask.Parse`: `!pp` in any case, the spacing, an unknown word, a line not starting with `!pp`;
- one question, one claim, one whisper;
- two claims in flight, delivered in opposite orders to the two clients: one whisper (the window);
- Codex F1's timeline (A at 0.30 s, B at 0.60 s, 0.34 s transit): one output;
- Codex F3's queued claim: dropped from the queue when A's claim is heard, never sent;
- a claim received before the question: no attempt;
- no self-echo: that contender stays silent;
- the asker with the addon: a local line, no whisper, whatever the order; their claim delayed or
  failed: still one output;
- a loading screen or the switch turned off during the window or with a claim queued: that
  client stays silent, and the attempt never resumes;
- the 62 s holdoff after login, a `/reload`, a loading screen, and a switch turned on: no claim,
  claims heard still recorded;
- Codex F5's timeline: B off while A answers, B on, the same question again within 60 s: no second
  answer;
- the pack loading after a claim was heard (listening, not able): no attempt for that question;
- Codex F13: asymmetric roster lookups (B can't resolve A): one output at most;
- Codex F14: B turned on 0.5 s after the question, the repeat at 59.9 s reaching B at 60.8 s: no
  second answer;
- a claim with an unknown protocol number: we yield;
- the same question within 60 s: nothing; after 62 s: answered;
- every command off: no event registered; combat; an instance; a secret line, sender or GUID; a
  sender not in the roster;
- the 6-a-minute limit across two commands, and seven questions pending at once: at most six
  answers;
- the whispers paced 0.2 s apart;
- the answer's bytes with the suffix.

The uniqueness assertions count **local prints and whispers together** (Codex: counting only
whispers would miss the asker's local line).

`tests/test_crafters_ask.lua` covers the first command: its key from each link shape, `enabled()`
on the switch and the pack, an uncraftable item, nobody knows it, both languages.

Every test is mutation-checked.

## 7b. As built (PR B)

Where the code differs from the text above, and why:
- **The asker is found by the GUID** (`Roster.ByGuid`, the event's 12th argument), not by the
  sender's name: the server gives the GUID, and the guild chat sender's form isn't measured.
  The whisper goes to that roster row's name, the one Chuchoter uses (measured: a whisper to
  "First Surname" routes, porting guide).
- **No echo flag:** a client is among a window's claimants only through its own echo (the
  sender of a claim is the server's), so "its own echo came back" is already "it is a
  claimant".
- **`prepare(key)`,** a command's optional hook, runs before `enabled()` when a question is
  heard: the crafters' loads the Armory pack out of combat (the page's `Armory.Shown`) and asks
  for the item, so a client that never opened the page can answer 3 s later.
- **`Comm.KEEP_ECHO`** lists the kinds whose GUILD echo reaches their handler: `PA` only.

## 8. Not in this plan

- `!pp info` and other commands: each its own issue, on the core.

- Answering in `PARTY` or `RAID`.
- Listing offline crafters by name.
