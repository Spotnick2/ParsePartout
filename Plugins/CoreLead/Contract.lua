-- Contract.lua: the plugin's first file (docs/CORE-INVITE.md section 2, "The
-- contract"). It checks Parse Partout's PLUGIN_API before anything else and
-- sets ns.ok only when it matches; every other file of the plugin starts
-- `if not ns.ok then return end` (a return ends only its own file: the TOC
-- still runs the others). A mismatch records one /pp erreurs reason and
-- installs nothing: no hook, no event, no PP.CoreLead.

local _, ns = ...
ns.API_VERSION = 1

local PP = rawget(_G, "ParsePartout")
ns.ok = type(PP) == "table" and PP.PLUGIN_API == ns.API_VERSION
if not ns.ok and type(PP) == "table" and type(PP.API) == "table" and PP.API.Fail and PP.API.Text then
    PP.API.Fail("corelead api", PP.API.Text("COREINV_API_MISMATCH"))
end
