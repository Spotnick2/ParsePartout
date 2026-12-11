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
