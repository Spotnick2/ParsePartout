-- The manifest, the pinned build and the embedded material.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

-- Interface 16001, the version token, every listed .lua file exists and every
-- line is listed once (the library's XML line too).
Kit.checkToc(TOC)
local toc = io.open(TOC):read("*a")
check(toc:find("## SavedVariables: ParsePartoutDB", 1, true), "saved variables declared")
-- The publishers read this from the packaged TOC: CurseForge's webhook
-- (RELEASING.md section 1). A wrong ID uploads to another project.
check(toc:find("\n## X%-Curse%-Project%-ID: 1787925\r?\n"), "the CurseForge project ID")
-- The icon is our own texture, and it ships (deploy and the CI allowlist take Media\*.tga).
check(toc:find("\n## IconTexture: Interface\\AddOns\\ParsePartout\\Media\\Logo%s*\n"), "the logo is the TOC icon")
check(io.open("Media/Logo.tga", "rb") ~= nil, "Media/Logo.tga exists")
-- The embedded material loads before any of our files: Glass.lua calls
-- LibStub("LibGlass-1.0") at file scope.
eq(tocLines()[1], LIBGLASS_XML, "LibGlass-1.0 loads first")
-- The vendored libraries, committed (the CI allowlist ships every file git
-- has under Libs\): ChatThrottleLib (v32, Public Domain) before the transport
-- that uses it, then the minimap button's, each after the one it needs:
-- LibStub, CallbackHandler-1.0, LibDataBroker-1.1, LibDBIcon-1.0.
local VENDORED = {
    "Libs\\ChatThrottleLib\\ChatThrottleLib.lua",
    "Libs\\LibStub\\LibStub.lua",
    "Libs\\CallbackHandler-1.0\\CallbackHandler-1.0.lua",
    "Libs\\LibDataBroker-1.1\\LibDataBroker-1.1.lua",
    "Libs\\LibDBIcon-1.0\\LibDBIcon-1.0.lua",
}
for i, line in ipairs(VENDORED) do
    eq(tocLines()[i + 1], line, "TOC line " .. (i + 1))
    check(io.open((line:gsub("\\", "/")), "rb") ~= nil, "  vendored: " .. line)
end
check(io.open("Libs/ChatThrottleLib/ChatThrottleLib.lua"):read("*a"):find("local CTL_VERSION = 32", 1, true),
      "ChatThrottleLib v32")
-- Each library's notice ships beside it (LibDataBroker-1.1 publishes none: LICENSE).
for _, lib in ipairs({ "LibStub", "CallbackHandler-1.0", "LibDBIcon-1.0" }) do
    check(io.open("Libs/" .. lib .. "/LICENSE.txt", "rb") ~= nil, lib .. "'s licence is vendored with it")
end
eq(tocFiles()[#VENDORED + 1], "Compat.lua", "Compat is the first of our own files")
eq(tocFiles()[#tocFiles()], "ParsePartout.lua", "the bootstrap loads last")
-- The pure modules load before the code that builds on them.
local at = {}
for i, f in ipairs(tocFiles()) do at[f] = i end
for _, pair in ipairs({ { "Wire.lua", "Comm.lua" }, { "Version.lua", "Versions.lua" }, { "Wire.lua", "Groupes.lua" }, { "Directory.lua", "Roster.lua" },
                        { "Roster.lua", "Comm.lua" }, { "Roster.lua", "Levels.lua" }, { "Levels.lua", "Accounts.lua" }, { "Accounts.lua", "Annuaire.lua" }, { "Comm.lua", "Drawers.lua" }, { "Annuaire.lua", "Window.lua" },
                        { "Groupes.lua", "GroupesLive.lua" }, { "Comm.lua", "GroupesLive.lua" }, { "Roster.lua", "GroupesLive.lua" },
                        { "GroupesLive.lua", "FinderTab.lua" },
                        { "FinderTab.lua", "GroupesPanel.lua" }, { "GroupesData.lua", "GroupesPanel.lua" }, { "GroupesPanel.lua", "GroupesForm.lua" },
                        { "GroupesForm.lua", "GroupesDemo.lua" }, { "GroupesLive.lua", "GroupesNotify.lua" },
                        { "GroupesNotify.lua", "GroupesToast.lua" }, { "GroupesToast.lua", "Options.lua" },
                        { "Crafters.lua", "CraftersLive.lua" }, { "CraftersData.lua", "CraftersLive.lua" }, { "CraftersSlots.lua", "CraftersLive.lua" }, { "CraftersNeeds.lua", "CraftersLive.lua" }, { "Roster.lua", "CraftersLive.lua" },
                        { "Armory.lua", "CraftersLive.lua" }, { "CraftersLive.lua", "CraftersTab.lua" }, { "CraftersTab.lua", "CraftersPanel.lua" },
                        { "Annuaire.lua", "CraftersPanel.lua" }, { "CraftersPanel.lua", "Options.lua" },
                        { "Roster.lua", "CoreLeadGate.lua" }, { "CoreLeadGate.lua", "Options.lua" } }) do
    check(at[pair[1]] and at[pair[2]] and at[pair[1]] < at[pair[2]], pair[1] .. " loads before " .. pair[2])
end

-- The core leads' plugin's TOC (#107): load-on-demand, after Parse Partout, our version token,
-- no saved variables of its own.
local PLUGIN_DIR, PLUGIN_TOC = "Plugins/CoreLead/", "ParsePartout_CoreLead.toc"
Kit.checkToc(PLUGIN_TOC, { dir = PLUGIN_DIR })
local ptoc = io.open(PLUGIN_DIR .. PLUGIN_TOC):read("*a")
for _, line in ipairs({ "## Interface: 16001", "## Dependencies: ParsePartout", "## LoadOnDemand: 1",
                        "## Version: @project-version@", "## IconTexture: Interface\\AddOns\\ParsePartout\\Media\\Logo" }) do
    check(ptoc:find("\n" .. line:gsub("%p", "%%%0") .. "\r?\n") or ptoc:find("^" .. line:gsub("%p", "%%%0")), "plugin TOC: " .. line)
end
check(not ptoc:find("SavedVariables", 1, true), "  no saved variables: its settings are Parse Partout's")
check(ptoc:find("\n## Notes%-frFR: "), "  its French notes")
-- Packaged as its own folder, beside ParsePartout.
local pkgmeta = io.open(".pkgmeta"):read("*a")
check(pkgmeta:find("\nmove%-folders:\r?\n  ParsePartout/Plugins/CoreLead: ParsePartout_CoreLead\r?\n"),
    ".pkgmeta moves the plugin to its own folder")

loadAddon()

-- Every texture the material names ships with the library.
local root = libGlassRoot()
for size, S in pairs(ParsePartout.Glass.SIZES) do
    for _, key in ipairs({ "mask", "rim", "dark", "shadow" }) do
        if S[key] then
            local f = root .. "/Media/" .. S[key] .. ".tga"
            check(io.open(f, "rb") ~= nil, size .. " texture exists: " .. f)
        end
    end
end
-- The Pearl material (LibGlass r11), and MEDIA points into the embedded copy,
-- where the packager puts it.
eq(ParsePartout.Glass.preset, "pearl", "the Pearl material")
eq(ParsePartout.Glass.MEDIA, "Interface\\AddOns\\ParsePartout\\Libs\\LibGlass-1.0\\Media\\", "MEDIA is the embedded copy's")
for _, k in ipairs({ "Apply", "Font", "Inset", "ContentLevel" }) do
    check(ParsePartout.Glass[k] ~= nil, "the instance has Glass." .. k)
end

done("test_toc")
