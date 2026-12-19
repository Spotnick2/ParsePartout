-- Raid.lua: the raid plugin's framework (docs/RAID-HELPERS.md section 3.3).
-- Each feature registers with ns.Feature{ key, Enable(ctx), Disable() };
-- where it runs is the gate's (RaidGate.FEATURES), never repeated here.
--
-- PP.Raid.Refresh(), called by the gate at every world entry and switch
-- change, reads the context (the instance type and GetInstanceInfo's id) and
-- the switches: a feature that should run gets Enable(ctx); one that
-- shouldn't gets Disable(); one that runs and whose context changed (raid A
-- to raid B with no "outside" seen between) gets Disable() then Enable(ctx),
-- so every entry is an entry. Enable is never called twice in a row, nor
-- Disable.
--
-- An activation number per feature, raised at each Enable and Disable. A
-- delayed thing a feature starts (a timer, an alert waiting for combat's end)
-- keeps the number it started with and does nothing once it changed:
-- ns.Current(key, act).

local _, ns = ...
if not ns.ok then return end

local PP = ParsePartout
local API = PP.API
local Gate = PP.RaidGate

local features = {}    -- [key] = { spec, on, ctx, act }
local order = {}       -- the keys, in registration order

function ns.Feature(spec)
    assert(type(spec.key) == "string" and type(spec.Enable) == "function" and type(spec.Disable) == "function")
    features[spec.key] = { spec = spec, on = false, ctx = nil, act = 0 }
    order[#order + 1] = spec.key
end

-- Whether `act` is still the feature's current activation, and it is on.
function ns.Current(key, act)
    local f = features[key]
    return f ~= nil and f.on and f.act == act
end

-- The feature's current activation number.
function ns.Activation(key)
    local f = features[key]
    return f and f.act or 0
end

local function call(f, name, ...)
    local ok, err = pcall(f.spec[name], ...)
    if not ok then API.Fail("raid " .. f.spec.key, err) end
end

local function disable(f)
    f.act = f.act + 1
    f.on, f.ctx = false, nil
    call(f, "Disable")
end

local function enable(f, ctx)
    f.act = f.act + 1
    f.on, f.ctx = true, ctx
    call(f, "Enable", ctx)
end

local Raid = {}

function Raid.Refresh()
    local kind, id = Gate.Context()
    for _, key in ipairs(order) do
        local f = features[key]
        local want = Gate.Runs(key, kind)
        if want then
            if not f.on then
                enable(f, { kind = kind, id = id })
            elseif f.ctx.kind ~= kind or f.ctx.id ~= id then
                disable(f)
                enable(f, { kind = kind, id = id })
            end
        elseif f.on then
            disable(f)
        end
    end
end

-- A setting or the language changed: each feature on with an Apply (one
-- feature's, or every one's) takes it. Refresh calls nothing for a feature
-- that stays on in the same context.
function Raid.Apply(key)
    for _, k in ipairs(order) do
        local f = features[k]
        if f.on and f.spec.Apply and (key == nil or key == k) then call(f, "Apply") end
    end
end

-- The keys of the features on now, for /pp erreurs.
function Raid.Active()
    local on = {}
    for _, key in ipairs(order) do
        if features[key].on then on[#on + 1] = key end
    end
    return on
end

PP.Raid = Raid
