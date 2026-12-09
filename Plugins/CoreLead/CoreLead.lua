-- CoreLead.lua: what Parse Partout calls on the plugin, PP.CoreLead (#107,
-- docs/CORE-INVITE.md section 2). Refresh() reads the gate and keeps the
-- mode; a change of mode or of the raider's team is an authority change
-- (section 3): any run ends, the row feedback goes, the page is rebuilt.
-- The run is live (CoreInviteLive) in both modes: a raider's Tout inviter is
-- a run too (the UX pass).

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local Gate = PP.CoreLeadGate
local CoreLead = {}
PP.CoreLead = CoreLead

-- nil (inert), "lead" or "raider"; the raider's team; the team the page is
-- for, a lead's from their note or their pick (Codex on #125).
local mode, team, effective

-- The switch, the rank or the roster changed: the plugin reads the gate
-- itself (section 3). Authority is lost with the switch off, another guild,
-- or a complete read where the player's row has no mode; an incomplete read
-- changes nothing.
function CoreLead.Refresh()
    local was, wasTeam = mode, effective
    if not (Gate.Enabled() and PP.Roster.Home()) then
        mode, team, effective = nil, nil, nil
    elseif PP.Roster.CompleteRows() then
        mode, team = Gate.Mode()
        -- A lead's note may name another team now: the same change as a
        -- raider's (Codex on #125: the page moved, the run kept sending).
        effective = mode and PP.CoreInviteTab.TeamFor(mode, team) or nil
    end
    if mode ~= was or effective ~= wasTeam then
        PP.CoreInviteTab.Reset()
        -- An authority change ends a run going, with its line: a new mode,
        -- or a run for a team that's no longer this player's (never the run
        -- of the team they now have: Codex on #125).
        local cur = PP.CoreInviteLive.Core().Current()
        if was ~= nil and (mode ~= was or (cur and cur.team ~= effective)) then PP.CoreInviteLive.EndRun() end
    end
    PP.CoreInviteLive.SetActive(mode ~= nil)
    PP.CoreInviteTab.Refresh()
end

function CoreLead.Mode() return mode, team end

-- /pp meneur: the page. Prints why when it can't open.
function CoreLead.Open() return PP.CoreInviteTab.Open() end
