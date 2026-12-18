-- Contract.lua: the raid plugin's first file (docs/RAID-HELPERS.md section
-- 3.1). It checks Parse Partout's PLUGIN_API, the one integer every plugin
-- shares, before anything else and sets this plugin's own ns.ok only when it
-- matches; every other file starts `if not ns.ok then return end` (a return
-- ends only its own file: the TOC still runs the others). A mismatch records
-- one /pp erreurs reason and installs nothing: no event, no frame, no PP.Raid.

local _, ns = ...
ns.API_VERSION = 1

local PP = rawget(_G, "ParsePartout")
ns.ok = type(PP) == "table" and PP.PLUGIN_API == ns.API_VERSION
if not ns.ok and type(PP) == "table" and type(PP.API) == "table" and PP.API.Fail and PP.API.Text then
    PP.API.Fail("raid api", PP.API.Text("RAID_API_MISMATCH"))
end
