-- Dock.lua: a drawer that slides out of a window's edge (#134), what the
-- crafters' recipe drawer (#8, CraftersTab.lua) and the Armory sheet's drawer
-- share. Only the pieces both use: its clip frame (nothing of the drawer shows
-- past the clip's edge while it slides), a panel of the game's own kind
-- (DefaultPanelTemplate) with a dark background and its close button, and the
-- slide (AltStable's dock.Slide: easing out, a click mid-way turns it round).
-- Where the clip hangs, what the drawer holds and what moves with it are each
-- host's own.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local API = PP.API
local Dock = {}
PP.Dock = Dock

Dock.SLIDE = 0.2          -- s: AltStable's dock.TIME, the windows' own

--------------------------------------------------------------------------------
-- What rides the drawer: a window's side tabs (AltStable's Carry, #607)
--------------------------------------------------------------------------------

local function points(fr)
    local out = {}
    for i = 1, tonumber(fr:GetNumPoints()) or 0 do out[i] = { fr:GetPoint(i) } end
    return out
end

-- A point beside a right edge, not under its corner: its own side LEFT, on
-- the RIGHT, at the same height (TOPLEFT on TOPRIGHT, LEFT on RIGHT,
-- BOTTOMLEFT on BOTTOMRIGHT). AltStable's Beside (Codex on AltStable #608).
function Dock.Beside(p, rp)
    if type(p) ~= "string" or type(rp) ~= "string" then return false end
    local side, onto = p:match("^(%u-)LEFT$"), rp:match("^(%u-)RIGHT$")
    return side ~= nil and side == onto
end

-- `region` has a point beside `of`'s right edge.
function Dock.OnEdge(region, of)
    for _, p in ipairs(points(region)) do
        if p[2] == of and Dock.Beside(p[1], p[3]) then return true end
    end
    return false
end

-- Each of `f`'s children hung beside its right edge (side tabs; those hanging
-- from them follow), except `skip`'s, hung beside `onto`'s instead: only the
-- frame each such point hangs from changes, its shape and offsets kept.
-- Returns what was moved, for Dock.GiveBack.
function Dock.Carry(f, onto, skip)
    local carried = {}
    for _, c in ipairs({ f:GetChildren() }) do
        if not (skip and skip[c]) and Dock.OnEdge(c, f) then
            local pts = points(c)
            carried[c] = pts
            c:ClearAllPoints()
            for _, p in ipairs(pts) do
                c:SetPoint(p[1], (p[2] == f and Dock.Beside(p[1], p[3])) and onto or p[2], p[3], p[4], p[5])
            end
        end
    end
    return carried
end

-- Each put back as found, unless its owner has placed it since: then it no
-- longer hangs on `onto`.
function Dock.GiveBack(carried, onto)
    if not carried then return end
    for region, pts in pairs(carried) do
        local ours = false
        for _, p in ipairs(points(region)) do if p[2] == onto then ours = true end end
        if ours then
            region:ClearAllPoints()
            for _, p in ipairs(pts) do region:SetPoint(p[1], p[2], p[3], p[4], p[5]) end
        end
    end
end

-- A dock on `parent` (the clip's parent), hidden. opts:
--   width: the drawer's width;
--   bg: { r, g, b, a } inside the panel's frame;
--   inset: { left, top, right, bottom } of that background in a templated panel;
--   onClose: the close button's click.
-- Returns { clip, panel, close, panelled, SetX, Slide, StopSlide, X, Forget }.
function Dock.New(parent, opts)
    local d = {}
    local runner = CreateFrame("Frame")
    local x

    local clip = CreateFrame("Frame", nil, parent)
    clip:SetClipsChildren(true)
    clip:Hide()
    local panel, panelled = API.SafeFrame("Frame", clip, "DefaultPanelTemplate", "NineSlice")
    panel:SetWidth(opts.width)
    panel.bg = panel:CreateTexture(nil, "BACKGROUND", nil, 1)
    panel.bg:SetColorTexture(unpack(opts.bg))
    if panelled and opts.inset then
        local P = opts.inset
        panel.bg:SetPoint("TOPLEFT", panel, "TOPLEFT", P.left, P.top)
        panel.bg:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", P.right, P.bottom)
    else
        panel.bg:SetAllPoints(panel)
    end
    panel:EnableMouse(true)
    local close = API.SafeFrame("Button", panel, "UIPanelCloseButtonDefaultAnchors")
    close:SetScript("OnClick", function() if opts.onClose then opts.onClose() end end)
    panel.close = close
    d.clip, d.panel, d.close, d.panelled = clip, panel, close, panelled

    -- The panel at `v` in its clip: 0 out, minus its width in.
    function d.SetX(v)
        x = v
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", clip, "TOPLEFT", v, 0)
        panel:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT", v, 0)
    end

    function d.StopSlide() runner:SetScript("OnUpdate", nil) end

    -- To `target`, easing out, from wherever it is; `done` at the end.
    function d.Slide(target, done)
        d.StopSlide()
        local from, elapsed = x or target, 0
        if from == target then
            d.SetX(target)
            if done then done() end
            return
        end
        runner:SetScript("OnUpdate", function(_, dt)
            elapsed = elapsed + (tonumber(dt) or 0)
            local p = math.min(1, elapsed / Dock.SLIDE)
            d.SetX(from + (target - from) * (1 - (1 - p) * (1 - p)))
            if p >= 1 then
                d.StopSlide()
                if done then done() end
            end
        end)
    end

    function d.X() return x end
    -- Its place forgotten (put away): the next open starts from where it's set.
    function d.Forget() x = nil end
    return d
end
