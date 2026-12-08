-- CoreLead.lua: what Parse Partout calls on the plugin, PP.CoreLead (#107,
-- docs/CORE-INVITE.md section 2). PR B's frame: Refresh() reads the gate and
-- keeps the mode; the tab, the page and the runs come with PR C and D.

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local Gate = PP.CoreLeadGate
local CoreLead = {}
PP.CoreLead = CoreLead

-- nil (inert), "lead" or "raider"; the raider's team.
local mode, team

-- The switch, the rank or the roster changed: the plugin reads the gate
-- itself (section 3). Authority is lost with the switch off, another guild,
-- or a complete read where the player's row has no mode; an incomplete read
-- changes nothing.
function CoreLead.Refresh()
    if not (Gate.Enabled() and PP.Roster.Home()) then
        mode, team = nil, nil
    elseif PP.Roster.CompleteRows() then
        mode, team = Gate.Mode()
    end
end

function CoreLead.Mode() return mode, team end
