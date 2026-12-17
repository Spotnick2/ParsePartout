-- The core invites' run (#107, docs/CORE-INVITE.md sections 4, 6 and 10):
-- CoreInvite.lua's injected core on a fake clock, group and client. The
-- people, the start and its refusals, the warnings paced from a timer, the
-- countdown, the batches (the party's room, the convert, the raid's room,
-- Passer en raid), the results by GUID and by line, pending invites outliving
-- runs, the hold across a /reload, inv from a person on an alt, combat, the
-- end and its states, Réinviter and Inviter les restants. Every name is
-- invented.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- The plugin's file needs ns.ok (its contract); Directory gives the model.
local env = newPureEnv()
rawset(env, "pcall", pcall)     -- standard Lua, not a client API: the core isolates each client call
local function loadIn(file, ns)
    local chunk = assert(loadfile(file))
    setfenv(chunk, env)
    chunk("ParsePartout_CoreLead", ns)
end
loadIn("Directory.lua", {})
loadIn("Plugins/CoreLead/CoreInvite.lua", { ok = true })
local PP = env.ParsePartout
local CI, Directory = PP.CoreInvite, PP.Directory

--------------------------------------------------------------------------------
-- The guild: Parse Orange's lead and its people, all invented.
--------------------------------------------------------------------------------
local n = 0
local function row(name, rank, note, online)
    n = n + 1
    local rankIndex = ({ ["Core Lead"] = 3, Raider = 4, Member = 5 })[rank]
    return { name = name, guid = string.format("Player-1-%08X", 0xD00 + n), rank = rank, rankIndex = rankIndex,
             level = 60, class = "WARRIOR", note = note, online = online }
end
local ROWS = {
    row("Aline Dubois", "Core Lead", "Lead Orange", true),       -- the player
    row("Bram Tilleul", "Raider", "Orange", true),
    row("Cora Vallon", "Raider", "Orange", true),
    row("Dino Pré", "Raider", "Orange", true),
    row("Élie Morin", "Raider", "Orange", true),
    row("Fay Lunel", "Raider", "Orange", true),
    row("Gus Brodeur", "Raider", "Orange", true),
    row("Hugo Lavoie", "Raider", "Orange", false),               -- offline
    row("Iris Caron", "Raider", "Orange", false),                -- on her alt
    row("Iris Seconde", "Member", "Alt de Iris Caron", true),
    row("Jade Roy", "Core Lead", "Lead Orange", true),           -- another lead of the team
    row("Noé Carde", "Raider", "Bleu", true),                    -- another team
}
local G = {}
for _, r in ipairs(ROWS) do G[r.name] = r.guid end
local model = Directory.Build(ROWS)

--------------------------------------------------------------------------------
-- The fake client
--------------------------------------------------------------------------------
local W
local function world()
    W = { clock = 0, wall = 1765000000, timers = {}, combat = false, lockdown = false, hold = nil,
          settings = { delay = 5, whisper = true, guild = true, swap = true },
          group = { inGroup = false, isRaid = false, isLeader = false, isAssistant = false, size = 1, guids = {} },
          guild = {}, whispers = {}, invites = {}, converts = 0, fails = {}, changes = 0,
          raise = { guild = false, whisper = {}, invite = {} }, convertWorks = true }
end
local function after(s, fn) W.timers[#W.timers + 1] = { at = W.clock + s, fn = fn } end
local function advance(s)
    local target = W.clock + s
    while true do
        local best, bi
        for i, t in ipairs(W.timers) do if t.at <= target and (not best or t.at < best.at) then best, bi = t, i end end
        if not best then break end
        table.remove(W.timers, bi)
        W.wall = W.wall + (best.at - W.clock)
        W.clock = best.at
        best.fn()
    end
    W.wall = W.wall + (target - W.clock)
    W.clock = target
end
local function deps()
    return {
        now = function() return W.clock end,
        clock = function() return W.wall end,
        after = after,
        group = function()
            local g = {}
            for k, v in pairs(W.group) do g[k] = v end
            g.guids = {}
            for k, v in pairs(W.group.guids) do g.guids[k] = v end
            return g
        end,
        inCombat = function() return W.combat end,
        lockdown = function() return W.lockdown end,
        settings = function() return W.settings end,
        text = function(key, ...) return PP.L and PP.L(key, ...) or table.concat({ key, ... }, "|") end,
        guildLine = function(text)
            if W.raise.guild then error("guild refused") end
            W.guild[#W.guild + 1] = text
        end,
        whisper = function(name, text)
            if W.raise.whisper[name] then error("whisper refused") end
            W.whispers[#W.whispers + 1] = { name = name, text = text, at = W.clock }
        end,
        invite = function(name)
            if W.raise.invite[name] then error("invite refused") end
            W.invites[#W.invites + 1] = { name = name, at = W.clock }
        end,
        convert = function()
            W.converts = W.converts + 1
            if W.convertWorks then W.group.isRaid = true end
        end,
        hold = function() return W.hold end,
        setHold = function(t) W.hold = t end,
        fail = function(k, err) W.fails[#W.fails + 1] = k end,
        changed = function() W.changes = W.changes + 1 end,
    }
end
-- The text stub: the key and its arguments, joined.
PP.L = nil

local core
local function fresh(opts)
    world()
    for k, v in pairs(opts or {}) do W[k] = v end
    core = CI.New(deps())
end
local function people() return CI.People(model, "orange", G["Aline Dubois"]) end
local function tickedDefault(ppl)
    local t = {}
    for _, e in ipairs(ppl) do if core.TickedByDefault(e) then t[e.shown.guid] = true end end
    return t
end
local function invitedNames()
    local out = {}
    for _, i in ipairs(W.invites) do out[#out + 1] = i.name end
    return table.concat(out, ", ")
end
local function rowOf(name)
    local run = core.Shown()
    for _, r in ipairs(run and run.rows or {}) do if r.name == name then return r end end
end
local function join(name)
    W.group.inGroup = true
    W.group.isLeader = true
    W.group.guids[G[name]] = true
    W.group.size = W.group.size + 1
    core.GroupChanged()
end
local function whisperedTo(name)
    for _, w in ipairs(W.whispers) do if w.name == name then return w end end
end

--------------------------------------------------------------------------------
-- The people (section 4)
--------------------------------------------------------------------------------
fresh()
local ppl = people()
local byName = {}
for _, e in ipairs(ppl) do byName[e.main.name] = e end
check(byName["Aline Dubois"] == nil, "the player's own person is left out")
check(byName["Jade Roy"] ~= nil, "the team's other lead is in")
check(byName["Noé Carde"] == nil, "another team's raider isn't")
eq(#ppl, 9, "nine people: seven raiders, Iris, the other lead")
eq(byName["Bram Tilleul"].where, "main", "a main online: main")
eq(byName["Hugo Lavoie"].where, "offline", "offline: offline")
eq(byName["Iris Caron"].where, "alt", "on an alt: alt")
eq(byName["Iris Caron"].shown.name, "Iris Seconde", "  the row shows the alt")
check(byName["Iris Caron"].guids[G["Iris Seconde"]] and byName["Iris Caron"].guids[G["Iris Caron"]], "  both GUIDs kept")
eq(byName["Iris Caron"].key, G["Iris Caron"], "  the person's key is the main's GUID")
check(core.TickedByDefault(byName["Bram Tilleul"]), "a main online is ticked")
check(not core.TickedByDefault(byName["Iris Caron"]), "a person on an alt isn't")
check(not core.TickedByDefault(byName["Hugo Lavoie"]), "nor one offline")
-- Frozen: a later change to the model doesn't move them.
model.personOf[G["Bram Tilleul"]].main.online = false
eq(byName["Bram Tilleul"].where, "main", "  a snapshot: the model changing later moves nothing")
eq(byName["Bram Tilleul"].main.online, true, "  its characters are copies")
model.personOf[G["Bram Tilleul"]].main.online = true

-- The role rule (section 13).
check(CI.CanInvite({ inGroup = false }), "solo: may invite")
check(CI.CanInvite({ inGroup = true, isLeader = true }), "the leader: may invite")
check(CI.CanInvite({ inGroup = true, isRaid = true, isAssistant = true }), "a raid's assistant: may invite")
check(not CI.CanInvite({ inGroup = true, isAssistant = true }), "a party's assistant (no such thing): may not")
check(not CI.CanInvite({ inGroup = true }), "a member: may not")

--------------------------------------------------------------------------------
-- A run from solo: guild line in the click, whispers paced, the countdown,
-- four invites, the convert once two are in, the rest in the raid.
--------------------------------------------------------------------------------
fresh()
ppl = people()
local ok = core.Start("orange", ppl, tickedDefault(ppl))
check(ok, "the start")
eq(#W.guild, 1, "the guild line, inside the click")
eq(W.guild[1], "COREINV_MSG_GUILD|SECTION_orange|5", "  with the team and the delay")
eq(#W.whispers, 0, "  no whisper inside the click")
advance(0)
eq(#W.whispers, 1, "the first whisper from a timer")
advance(0.2)
eq(#W.whispers, 2, "  the next 0.2 s later")
advance(2)
-- Seven ticked (six raiders + Jade), one notice (Iris on her alt).
eq(#W.whispers, 8, "seven warnings and one swap notice")
eq(whisperedTo("Iris Seconde").text, "COREINV_MSG_SWAP|SECTION_orange", "  the notice to the alt")
eq(whisperedTo("Bram Tilleul").text, "COREINV_MSG_WHISPER|SECTION_orange|5", "  the warning")
check(whisperedTo("Hugo Lavoie") == nil, "  nothing to the offline person")
eq(core.Current().phase, "countdown", "the warnings out: the countdown")
eq(#W.invites, 0, "  nothing invited during it")
advance(5)
eq(#W.invites, 4, "the countdown over, solo: four invites (the party's room)")
eq(W.converts, 0, "  no convert solo")
check(W.hold and W.hold >= W.wall + 89, "the hold: the invite's time + 90 s")
check(core.Pending(G["Bram Tilleul"]), "  the invites pending")
-- One joins: a party of two, more wait: the convert, once.
join(W.invites[1].name)
check(not core.Pending(G[W.invites[1].name]), "the one who joined: no longer pending")
eq(W.converts, 1, "a party of two with more waiting: the convert")
-- The convert worked; the raid's roster event: the rest invited, the pending counted.
core.GroupChanged()
eq(#W.invites, 7, "a raid: every waiting row invited")
eq(W.converts, 1, "  the convert asked once")
for _, i in ipairs(W.invites) do
    if not W.group.guids[G[i.name]] then join(i.name) end
end
local run = core.Shown()
check(run.phase ~= "ended", "everyone joined, notices out: the run lives on (6.8)")
advance(300)
eq(run.phase, "ended", "the time limit ends it")
eq(run.why, "time", "  by time")
eq(rowOf("Bram Tilleul").state, "joined", "  the rows joined")

--------------------------------------------------------------------------------
-- No notices: the run ends once every row settles.
--------------------------------------------------------------------------------
fresh()
W.settings.swap = false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(1)
eq(#W.whispers, 2, "swap off: no notice")
advance(5)
eq(invitedNames(), "Bram Tilleul, Cora Vallon", "two invited")
join("Bram Tilleul")
join("Cora Vallon")
eq(core.Shown().phase, "ended", "every row joined, no notices: ended")
eq(core.Shown().why, "done", "  done")

-- Everyone joins during the warnings: the run ends only once they're out.
fresh()
W.settings.swap = false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(0)
join("Bram Tilleul")
join("Cora Vallon")
check(core.Shown().phase ~= "ended", "everyone joined during the warnings: not ended yet")
advance(1)
eq(core.Shown().why, "done", "  ended once the warnings are out")

--------------------------------------------------------------------------------
-- A full party: the convert first, with no invite.
--------------------------------------------------------------------------------
fresh()
W.settings.swap, W.settings.delay = false, 0
W.group = { inGroup = true, isRaid = false, isLeader = true, size = 5, guids = { a = true, b = true, c = true, d = true } }
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })
advance(1)
eq(W.guild[1], "COREINV_MSG_GUILD_NOW|SECTION_orange", "delay 0: the guild line without seconds")
eq(whisperedTo("Bram Tilleul").text, "COREINV_MSG_WHISPER_NOW|SECTION_orange", "  and the whisper")
eq(W.converts, 1, "a full party: the convert at once")
eq(#W.invites, 0, "  no invite before the raid")
advance(6)
check(not core.Current().convertClick, "  the raid there 5 s later: no Passer en raid")
core.GroupChanged()
eq(#W.invites, 1, "the raid seen: invited")

-- The convert never seen: Passer en raid after 5 s.
fresh()
W.settings.swap, W.settings.delay = false, 0
W.convertWorks = false
W.group = { inGroup = true, isRaid = false, isLeader = true, size = 4, guids = { a = true, b = true, c = true } }
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(1)
eq(invitedNames(), "Bram Tilleul", "a party of four: one seat, one invite")
eq(W.converts, 1, "  the convert asked for the other")
core.GroupChanged()
eq(W.converts, 1, "  a roster event before the raid: not asked again")
check(not core.Current().convertClick, "  no button yet")
advance(5)
check(core.Current().convertClick, "no raid 5 s later: Passer en raid")
W.group.size, W.group.guids.c = 3, nil
core.GroupChanged()
eq(#W.invites, 1, "  a seat freed while it waits: nothing invited before the click")
W.convertWorks = true
check(core.ConvertClick(), "its click")
eq(W.converts, 2, "  converts")
core.GroupChanged()
eq(invitedNames(), "Bram Tilleul, Cora Vallon", "  and the run goes on")

-- Passer en raid showing, then the raid appears anyway (a late convert, or
-- Blizzard's UI): the next roster event goes on, no click (Codex on #120).
fresh()
W.settings.swap, W.settings.delay = false, 0
W.convertWorks = false
W.group = { inGroup = true, isRaid = false, isLeader = true, size = 5, guids = { a = true, b = true, c = true, d = true } }
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
advance(6)
check(core.Current().convertClick, "Passer en raid")
W.group.isRaid = true
core.GroupChanged()
eq(invitedNames(), "Bram Tilleul", "a raid seen while it waits: invited")
check(not core.Current().convertClick, "  the button gone")

-- A party of three with one invite out: room 5 - 3 - 1 = 1, then the convert.
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
W.group = { inGroup = true, isRaid = false, isLeader = true, size = 3, guids = { a = true, b = true } }
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })
advance(1)
eq(#W.invites, 1, "one invited into a party of three")
core.Cancel()
core.Start("orange", ppl, { [G["Cora Vallon"]] = true, [G["Dino Pré"]] = true, [G["Élie Morin"]] = true })
advance(1)
eq(invitedNames(), "Bram Tilleul, Cora Vallon", "a party of three, one pending: room for one more")
eq(W.converts, 1, "  and the convert for the rest")
check(not core.Pending(G["Dino Pré"]), "  never a 5th party invite before the raid")

--------------------------------------------------------------------------------
-- The start's refusals
--------------------------------------------------------------------------------
fresh()
ppl = people()
W.combat = true
eq(select(2, core.Start("orange", ppl, tickedDefault(ppl))), "combat", "in combat: refused")
W.combat = false
W.group = { inGroup = true, isLeader = false, size = 3, guids = {} }
eq(select(2, core.Start("orange", ppl, tickedDefault(ppl))), "rights", "a group someone else leads: refused")
eq(#W.guild + #W.whispers, 0, "  nothing sent")
W.group = { inGroup = true, isRaid = true, isAssistant = true, size = 10, guids = {} }
check(core.Start("orange", ppl, tickedDefault(ppl)), "a raid's assistant: runs")
eq(select(2, core.Start("orange", ppl, tickedDefault(ppl))), "running", "a second start while one runs: refused")
core.Cancel()
fresh()
W.settings.swap = false
eq(select(2, core.Start("orange", ppl, {})), "empty", "nothing ticked, no notice: refused")
W.settings.swap = true
check(core.Start("orange", ppl, {}), "nothing ticked but a notice: an all-alt start is allowed (6.8)")
core.Cancel()
fresh()
W.lockdown = true
eq(select(2, core.Start("orange", ppl, tickedDefault(ppl))), "lockdown", "the chat locked with warnings on: refused")
W.settings = { delay = 5, whisper = false, guild = false, swap = false }
check(core.Start("orange", ppl, tickedDefault(ppl)), "  every warning off: allowed")
core.Cancel()
fresh()
W.group = { inGroup = true, isRaid = true, isLeader = true, size = 36, guids = {} }
local why, room = select(2, core.Start("orange", ppl, tickedDefault(ppl)))
eq(why, "room", "seven ticked, four seats: refused")
eq(room, 4, "  with the room")

--------------------------------------------------------------------------------
-- Results by line (6.5), pending invites outliving runs (6, Codex F6)
--------------------------------------------------------------------------------
fresh()
W.settings.swap, W.settings.delay = false, 0
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(1)
eq(#W.invites, 2, "two invited")
core.SystemLine("declined", "Bram Tilleul")
eq(rowOf("Bram Tilleul").state, "failed", "a decline line naming an invited row: failed")
eq(rowOf("Bram Tilleul").reason, "declined", "  declined or expired")
check(not core.Pending(G["Bram Tilleul"]), "  the pending entry gone")
core.SystemLine("notfound", "Cora Vallon")
eq(rowOf("Cora Vallon").state, "invited", "the whisper-failure format after the invite: left alone")
core.SystemLine("declined", "Zed Inconnu")
eq(rowOf("Cora Vallon").state, "invited", "a line about someone not in the run: nothing")
core.SystemLine("full")
eq(core.Shown().lines[1], "full", "a line naming nobody: kept for the page, once")
core.SystemLine("grouped", "Cora Vallon")
eq(rowOf("Cora Vallon").reason, "grouped", "already in a group: failed, grouped")
check(core.Pending(G["Cora Vallon"]), "  the seat still reserved (a duplicate invite gives the same line)")
join("Cora Vallon")
eq(rowOf("Cora Vallon").state, "joined", "a seen GUID beats any line")

-- A decline frees a seat solo: the waiting row invited at once, no event.
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true, [G["Dino Pré"]] = true,
    [G["Élie Morin"]] = true, [G["Fay Lunel"]] = true })
advance(1)
eq(#W.invites, 4, "solo, five ticked: four out")
core.SystemLine("declined", "Cora Vallon")
eq(#W.invites, 5, "a decline frees the seat: the fifth invited at once")
-- ERR_ALREADY_IN_GROUP_S frees nothing: a solo run with four out never asks a fifth.
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
core.Start("orange", people(), { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true, [G["Dino Pré"]] = true,
    [G["Élie Morin"]] = true, [G["Fay Lunel"]] = true })
advance(1)
core.SystemLine("grouped", "Cora Vallon")
eq(#W.invites, 4, "an already-in-a-group line: no fifth invite")
check(core.Pending(G["Cora Vallon"]), "  the seat kept")
advance(CI.PENDING_EXPIRY)
eq(#W.invites, 5, "  freed by the expiry")

-- The raid's room counts pending invites from an earlier run.
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
W.group = { inGroup = true, isRaid = true, isLeader = true, size = 30, guids = {} }
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(1)
core.Cancel()
W.settings.delay = 5
core.Start("orange", ppl, { [G["Dino Pré"]] = true, [G["Élie Morin"]] = true, [G["Fay Lunel"]] = true,
    [G["Gus Brodeur"]] = true, [G["Jade Roy"]] = true })
W.group.size = 35                      -- five others joined the raid during the countdown
advance(6)
eq(#W.invites, 5, "a raid of 35 with two pending: three seats, three invites")

-- A cancel and a new run: the pending invite counted, its target never invited twice.
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })
advance(1)
core.Cancel()
eq(rowOf("Bram Tilleul").state, "noanswer", "cancelled after the invite: no answer")
check(core.Pending(G["Bram Tilleul"]), "  still pending (6)")
eq(core.Status(byName["Bram Tilleul"]), "pending", "a new list shows them pending")
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true, [G["Dino Pré"]] = true,
    [G["Élie Morin"]] = true, [G["Fay Lunel"]] = true })
advance(1)
eq(invitedNames(), "Bram Tilleul, Cora Vallon, Dino Pré, Élie Morin",
    "the pending target not invited again; the party's room counts it")
-- A loading screen ends the run and keeps the table.
core.LoadingScreen()
eq(core.Shown().why, "loading", "a loading screen ends the run")
check(core.Pending(G["Dino Pré"]), "  the pending table kept")

-- Four pending expiring solo with no roster event: the waiting row invited once (F12).
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true, [G["Dino Pré"]] = true,
    [G["Élie Morin"]] = true, [G["Fay Lunel"]] = true })
advance(1)
eq(#W.invites, 4, "solo: four out, one waits")
advance(CI.PENDING_EXPIRY)
eq(#W.invites, 5, "the four expire with no event: the fifth invited")
eq(W.invites[5].name, "Fay Lunel", "  the waiting one")
advance(1)
eq(#W.invites, 5, "  exactly once")

-- A late decline clears a no-answer row's pending entry; Réinviter after.
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })
advance(1)
core.Cancel()
local r = rowOf("Bram Tilleul")
check(not core.CanRetry(r), "no answer with the invite pending: no Réinviter yet")
core.SystemLine("declined", "Bram Tilleul")
check(not core.Pending(G["Bram Tilleul"]), "a late decline clears the pending entry")
eq(r.state, "noanswer", "  the ended row stays no answer")
check(core.CanRetry(r), "  then Réinviter")
check(core.Retry(r), "Réinviter: a new run of that row")
eq(#W.invites, 2, "  invited at once, no warning")
eq(#W.whispers + #W.guild, 0, "  nothing sent")
check(core.Current().retry, "  a retry run")
eq(core.Whisper("inv", G["Cora Vallon"], "Cora Vallon"), false, "inv during a Réinviter retry: ignored (F2)")
join("Bram Tilleul")
eq(r.state, "joined", "  and joined")

-- The old run's timers do nothing to a new run (one run, an id).
fresh()
W.settings.swap = false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })
advance(0.1)
core.Cancel()
eq(rowOf("Bram Tilleul").state, "notinvited", "cancelled during the warnings: not invited")
W.settings.delay = 10
core.Start("orange", ppl, { [G["Cora Vallon"]] = true })
advance(6)
eq(#W.invites, 0, "the old run's countdown fires into the new one: nothing")
advance(6)
eq(invitedNames(), "Cora Vallon", "the new run's own countdown: its row")

--------------------------------------------------------------------------------
-- Warnings that fail (6.2)
--------------------------------------------------------------------------------
-- The guild line off: a whisper raising makes its row not warned, never invited.
fresh()
W.settings.swap, W.settings.guild = false, false
W.raise.whisper["Cora Vallon"] = true
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(10)
eq(rowOf("Cora Vallon").state, "notwarned", "its whisper raised, no guild line: not warned")
eq(invitedNames(), "Bram Tilleul", "  never invited")
join("Bram Tilleul")
eq(core.Shown().why, "done", "the others joined: the run ends (the not warned row settled)")
eq(rowOf("Cora Vallon").state, "notinvited", "  not invited")
check(core.Remaining()[G["Cora Vallon"]], "Inviter les restants ticks it")
core.Start("orange", ppl, core.Remaining())
W.raise.whisper["Cora Vallon"] = false
advance(1)
eq(whisperedTo("Cora Vallon") and whisperedTo("Cora Vallon").name, "Cora Vallon", "  and warns it again")
-- The same with the guild line out: the row stays waiting, invited.
fresh()
W.settings.swap = false
W.raise.whisper["Cora Vallon"] = true
core.Start("orange", ppl, { [G["Cora Vallon"]] = true })
advance(10)
eq(invitedNames(), "Cora Vallon", "the guild line out: the guild line warned it, invited")
-- The whisper-failure line before the invite, guild line off: not warned.
fresh()
W.settings.swap, W.settings.guild = false, false
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true })
advance(1)
core.SystemLine("notfound", "Cora Vallon")
advance(10)
eq(invitedNames(), "Bram Tilleul", "a whisper-failure line before the invite: not warned, never invited")
-- A whisper-failure line for a row never whispered (both warnings off: a
-- manual whisper of the leader's failing): ignored (Codex on #120).
fresh()
W.settings.swap, W.settings.whisper, W.settings.guild = false, false, false
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
advance(1)
core.SystemLine("notfound", "Bram Tilleul")
advance(10)
eq(invitedNames(), "Bram Tilleul", "a notfound line for a row with no warning whisper: still invited")
-- Whispers off, the guild line raising, swap notices out: the ticked rows
-- weren't warned, never invited; the notices still go (Codex on #120).
fresh()
W.settings.whisper = false
W.raise.guild = true
check(core.Start("orange", people(), { [G["Bram Tilleul"]] = true }), "the guild line raising with a notice to send: the start goes on")
eq(rowOf("Bram Tilleul").state, "notwarned", "  the ticked row not warned")
advance(10)
eq(#W.invites, 0, "  never invited")
eq(whisperedTo("Iris Seconde").text, "COREINV_MSG_SWAP|SECTION_orange", "  the notice sent")
check(core.Whisper("inv", G["Iris Caron"], "Iris Caron"), "  and inv still answered")
eq(invitedNames(), "Iris Caron", "  its whisperer invited")

-- The guild line raising: the whispers still go; alone, the run ends with nobody invited.
fresh()
W.settings.swap = false
W.raise.guild = true
check(core.Start("orange", ppl, { [G["Bram Tilleul"]] = true }), "the guild line raising: the start goes on")
eq(W.fails[1], "corelead guild", "  recorded")
advance(10)
eq(invitedNames(), "Bram Tilleul", "  the whisper warned, invited")
fresh()
W.settings.swap, W.settings.whisper = false, false
W.raise.guild = true
eq(select(2, core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })), "guild", "the guild line alone raising: refused")
advance(10)
eq(#W.invites, 0, "  nobody invited")
eq(rowOf("Bram Tilleul").state, "notinvited", "  not invited")

--------------------------------------------------------------------------------
-- inv (6.8)
--------------------------------------------------------------------------------
fresh()
W.settings.delay = 5
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true })
advance(1)
eq(core.Whisper("inv", G["Noé Carde"], "Noé Carde"), false, "inv from outside the run's people: ignored")
eq(core.Whisper("salut", G["Iris Caron"], "Iris Caron"), false, "other text: ignored")
eq(core.Whisper(nil, G["Iris Caron"], "Iris Caron"), false, "a secret text (nil): ignored")
eq(core.Whisper("inv", nil, "Iris Caron"), false, "a secret GUID (nil): ignored")
check(core.Whisper(" INV ", G["Iris Caron"], "Iris Caron"), "inv from the person's main, during the countdown: a row")
eq(#W.invites, 0, "  not invited before the countdown's end")
eq(core.Whisper("inv", G["Iris Seconde"], "Iris Seconde"), false, "  their alt then: the person is claimed")
eq(core.Whisper("inv", G["Bram Tilleul"], "Bram Tilleul"), false, "a ticked person: claimed already")
advance(5)
eq(invitedNames(), "Bram Tilleul, Iris Caron", "the countdown over: the whisperer invited")
check(core.Whisper("inv", G["Hugo Lavoie"], "Hugo Lavoie"), "a late inv")
eq(invitedNames(), "Bram Tilleul, Iris Caron, Hugo Lavoie", "  invited at once, no event needed (M6)")
core.Cancel()
eq(core.Whisper("inv", G["Gus Brodeur"], "Gus Brodeur"), false, "after the end: ignored")
-- Swap off: no notice, no listening.
fresh()
W.settings.swap = false
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
eq(core.Whisper("inv", G["Iris Caron"], "Iris Caron"), false, "swap off: inv ignored")
-- An alt pending from run A, the main whispering in run B (F3): ignored.
fresh()
W.settings.delay, W.settings.whisper, W.settings.guild = 0, false, false
ppl = people()
core.Start("orange", ppl, { [G["Iris Seconde"]] = true })
advance(1)
eq(invitedNames(), "Iris Seconde", "the alt ticked and invited (run A)")
core.Cancel()
model = Directory.Build(ROWS)        -- a roster rebuild between the runs
core.Start("orange", CI.People(model, "orange", G["Aline Dubois"]), { [G["Bram Tilleul"]] = true })
eq(core.Whisper("inv", G["Iris Caron"], "Iris Caron"), false, "run B: the main of a person pending on their alt: ignored")
core.Cancel()

-- An all-alt core: a late invite at 4:50 ends the run at 6:50.
fresh()
W.settings.delay = 0
ppl = people()
core.Start("orange", ppl, {})
advance(290)
check(core.Whisper("inv", G["Iris Caron"], "Iris Caron"), "an inv at 4:50")
advance(100)
check(core.Current() ~= nil, "  the run lives past 5 min")
advance(21)
eq(core.Shown().phase, "ended", "  ended at 6:50")
eq(rowOf("Iris Caron").state, "noanswer", "  its invited row: no answer")
-- A cancel before the first notice leaves.
fresh()
core.Start("orange", people(), {})
core.Cancel()
advance(1)
eq(#W.whispers, 0, "cancelled before the first notice: nothing sent")

--------------------------------------------------------------------------------
-- Combat, rights, authority, the deadline
--------------------------------------------------------------------------------
fresh()
W.settings.swap = false
ppl = people()
core.Start("orange", ppl, { [G["Bram Tilleul"]] = true, [G["Cora Vallon"]] = true, [G["Dino Pré"]] = true })
advance(0)
W.combat = true
advance(10)
eq(#W.whispers, 1, "combat: the warnings pause")
W.combat = false
core.CombatEnded()
advance(0.5)
eq(#W.whispers, 3, "  and resume after it")
W.combat = true
advance(10)
eq(#W.invites, 0, "the countdown ends in combat: nothing invited")
W.combat = false
core.CombatEnded()
eq(#W.invites, 3, "  invited at the combat's end")

-- Leadership passed during the countdown: the run ends at its batch.
fresh()
W.settings.swap = false
W.group = { inGroup = true, isRaid = true, isLeader = true, size = 10, guids = {} }
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
advance(1)
W.group.isLeader = false
advance(10)
eq(#W.invites, 0, "rights lost during the countdown: nothing invited")
eq(core.Shown().why, "rights", "  the run ended")

fresh()
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
core.AuthorityLost()
eq(core.Shown().why, "authority", "authority lost: ended")

-- The deadline: a convert never seen and nobody clicking.
fresh()
W.settings.swap, W.settings.delay = false, 0
W.convertWorks = false
W.group = { inGroup = true, isRaid = false, isLeader = true, size = 5, guids = { a = true, b = true, c = true, d = true } }
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
advance(CI.RUN_LIMIT + 1)
eq(core.Shown().why, "time", "3 minutes and nothing invited: ended")
eq(rowOf("Bram Tilleul").state, "notinvited", "  not invited")

--------------------------------------------------------------------------------
-- The hold across a /reload (6)
--------------------------------------------------------------------------------
fresh()
W.settings.swap, W.settings.delay, W.settings.whisper, W.settings.guild = false, 0, false, false
core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
advance(1)
local h1 = W.hold
eq(h1, W.wall - 1 + 90, "an invite: its time + 90 s")
advance(10)
core.Cancel()
core.Start("orange", people(), { [G["Cora Vallon"]] = true })
advance(1)
check(W.hold > h1, "a later one pushes it")
local h2 = W.hold
W.hold = h2
-- Never pulled back: an invite whose +90 is earlier than the saved value.
local saved = W.wall + 500
W.hold = saved
core.Cancel()
core.Start("orange", people(), { [G["Dino Pré"]] = true })
advance(1)
eq(W.hold, saved, "an earlier one never pulls it back")
-- After a load: refused before it, with the seconds left; allowed after.
local wall = W.wall
local hold = W.wall + 40
world()
W.wall, W.hold = wall, hold
W.settings.swap = false
core = CI.New(deps())
local okH, whyH, left = core.Start("orange", people(), { [G["Bram Tilleul"]] = true })
check(not okH and whyH == "hold" and left == 40, "after a /reload: refused with the seconds left (40)")
eq(math.ceil(core.HoldLeft()), 40, "  HoldLeft")
advance(41)
check(core.Start("orange", people(), { [G["Bram Tilleul"]] = true }), "  allowed once it's past")

--------------------------------------------------------------------------------
-- A raider's Tout inviter (the UX pass, section 7): the same run, quiet: no
-- guild line, no whisper, no notice to an alt, no delay, whatever the lead's
-- settings; the warning count of a lead's run, for the footer.
--------------------------------------------------------------------------------
fresh()
ppl = people()
check(core.Start("orange", ppl, tickedDefault(ppl), true), "a quiet start")
eq(#W.guild, 0, "  no guild line")
advance(0)
advance(0)
eq(#W.whispers, 0, "  no whisper, no notice to the one on an alt")
eq(core.Current().notices, 0, "  no notice counted")
check(#W.invites > 0, "  the invites at once, no countdown")
eq(core.Current().delay, 0, "  no delay")
fresh()
ppl = people()
core.Start("orange", ppl, tickedDefault(ppl))
local cur = core.Current()
local nWarn = cur.warnTotal
check(nWarn > 1, "a lead's run: its warnings counted (" .. nWarn .. ")")
eq(cur.warned, 0, "  none sent inside the click")
advance(0)
eq(cur.warned, 1, "  one from the timer")
advance(5)
eq(cur.warned, nWarn, "  all of them")

--------------------------------------------------------------------------------
-- The messages, in both languages, under 255 bytes (section 7)
--------------------------------------------------------------------------------
local L = loadPure("Locale.lua")
local S = L.Locale.STRINGS
for _, lang in ipairs({ "fr", "en" }) do
    local team = S[lang].SECTION_orange
    for _, k in ipairs({ "COREINV_MSG_GUILD", "COREINV_MSG_WHISPER" }) do
        local s = S[lang][k]:format(team, 10)
        check(#s <= 255, lang .. " " .. k .. " fits a chat line")
    end
    for _, k in ipairs({ "COREINV_MSG_GUILD_NOW", "COREINV_MSG_WHISPER_NOW", "COREINV_MSG_SWAP" }) do
        check(#S[lang][k]:format(team) <= 255, lang .. " " .. k .. " fits a chat line")
    end
end
eq(S.fr.COREINV_MSG_GUILD:format("Parse Orange", 5), "Invitations pour Parse Orange dans 5 s : quittez vos groupes.",
    "the guild line, as section 7 writes it")
eq(S.fr.COREINV_MSG_SWAP:format("Parse Orange"),
    "Invitations pour Parse Orange : connecte ton perso principal et chuchote-moi « inv » pour une invitation.",
    "the swap notice, as section 7 writes it")

--------------------------------------------------------------------------------
-- Addon households (#5, docs/ALTS.md section 3, F16): the entry's character
-- is the one naming the team, its key the household's lowest GUID, and a
-- pending invite is found by GUID when a relink changes the key.
--------------------------------------------------------------------------------
local CB = row("Cora Banque", "Member", "", false)
local ROWSH = {}
for _, r in ipairs(ROWS) do ROWSH[#ROWSH + 1] = r end
ROWSH[#ROWSH + 1] = CB
local function household(main, ...)
    local m = {}
    for _, g in ipairs({ ... }) do m[#m + 1] = g end
    table.sort(m)
    return { list = { { main = main, members = m } } }
end
local function entryOf(list, guid)
    for _, e in ipairs(list) do if e.guids[guid] then return e end end
end
local mH = Directory.Build(ROWSH, household(CB.guid, G["Cora Vallon"], CB.guid))
local eH = entryOf(CI.People(mH, "orange", G["Aline Dubois"]), G["Cora Vallon"])
eq(eH.main.guid, G["Cora Vallon"], "a household: the entry's character is the Orange raider, not the bank alt shown as main")
eq(eH.where, "main", "  online on it: ticked by default")
eq(eH.key, G["Cora Vallon"], "  its key, the lowest GUID")
check(eH.guids[CB.guid], "  the bank alt among its GUIDs")
local mH2 = Directory.Build(ROWSH, household(G["Cora Vallon"], G["Cora Vallon"], CB.guid))
eq(entryOf(CI.People(mH2, "orange", G["Aline Dubois"]), G["Cora Vallon"]).key, eH.key,
   "  another display main: the same key")
fresh()
W.settings.delay, W.settings.whisper, W.settings.guild = 0, false, false
core.Start("orange", CI.People(mH, "orange", G["Aline Dubois"]), { [G["Cora Vallon"]] = true })
advance(1)
eq(invitedNames(), "Cora Vallon", "the household's raider invited")
core.Cancel()
local mH3 = Directory.Build(ROWSH, household(CB.guid, G["Bram Tilleul"], G["Cora Vallon"], CB.guid))
local eH3 = entryOf(CI.People(mH3, "orange", G["Aline Dubois"]), G["Cora Vallon"])
eq(eH3.key, G["Bram Tilleul"], "a relink adds a lower GUID: the key changes")
eq(core.Status(eH3), "pending", "  the invite still out is found by GUID: no second invite")
local eOff = entryOf(CI.People(Directory.Build(ROWSH, household(CB.guid, G["Hugo Lavoie"], CB.guid)), "orange",
    G["Aline Dubois"]), G["Hugo Lavoie"])
eq(eOff.where, "offline", "a household all offline: offline")
eq(eOff.shown.guid, G["Hugo Lavoie"], "  shown on its raider, never the bank alt")

done("test_core_invite")
