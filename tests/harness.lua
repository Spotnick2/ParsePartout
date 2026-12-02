-- harness.lua: the addon loader and Parse Partout's test helpers. dofile it
-- after wow_stubs.lua. check / eq / done are WowTestKit's (tests/kit.lua).
-- GlassMail's harness, trimmed.

TOC = "ParsePartout.toc"

-- Every file line of the TOC, in load order (our .lua files and the embedded
-- library's .xml).
function tocLines() return Kit.tocLines(TOC) end

-- Lua files listed in the TOC, in load order.
function tocFiles() return Kit.tocFiles(TOC) end

-- The embedded library comes from a checkout, not from Libs\ (gitignored,
-- filled by the packager): $LIBGLASS, else ..\LibGlass. No checkout fails the
-- run loudly; a silently skipped library would test nothing.
LIBGLASS_XML = "Libs\\LibGlass-1.0\\LibGlass-1.0.xml"
LIBS = {
    [LIBGLASS_XML] = { env = "LIBGLASS", dir = "../LibGlass", xml = "LibGlass-1.0.xml" },
}

-- TOC lines the harness doesn't load: a test double stands in for each.
DOUBLES = {
    ["Libs\\ChatThrottleLib\\ChatThrottleLib.lua"] = "ChatThrottleLib (WoW.newCTL, wow_stubs.lua)",
    -- LibStub is the real one, from LibGlass; the minimap's libraries are fakes
    -- (WoW.fakeLibs, wow_stubs.lua), set up once LibGlass has loaded.
    ["Libs\\LibStub\\LibStub.lua"] = "LibStub (LibGlass-1.0's own copy)",
    ["Libs\\CallbackHandler-1.0\\CallbackHandler-1.0.lua"] = "CallbackHandler-1.0 (unused by the fakes)",
    ["Libs\\LibDataBroker-1.1\\LibDataBroker-1.1.lua"] = "LibDataBroker-1.1 (WoW.newLDB, wow_stubs.lua)",
    ["Libs\\LibDBIcon-1.0\\LibDBIcon-1.0.lua"] = "LibDBIcon-1.0 (WoW.newLDBI, wow_stubs.lua)",
}

-- Blizzard's guild window as far as the Annuaire's tab uses it (GuildSpy's
-- test model, from CommunitiesFrame.lua:1078-1135): the side tabs, the list,
-- the two methods it hooks. Any write of a field by the addon fails.
function newCommunitiesFrame()
    local cf = CreateFrame("Frame", "CommunitiesFrame", UIParent)
    cf.CommunitiesList = CreateFrame("Frame", nil, cf)
    local above
    for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab", "GuildPreferredPlaySettingsTab" }) do
        cf[key] = CreateFrame("CheckButton", nil, cf)
        cf[key]:Hide()
        -- Anchored as CommunitiesFrame.xml does: the Chat tab on the frame's
        -- right edge, each next one under the one before.
        if above then
            cf[key]:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -20)
        else
            cf[key]:SetPoint("TOPLEFT", cf, "TOPRIGHT", 0, -36)
        end
        above = cf[key]
    end
    cf.guildSelected = true
    cf.displayMode = "ROSTER"
    local modeTab = { CHAT = "ChatTab", ROSTER = "RosterTab", GUILD_BENEFITS = "GuildBenefitsTab", GUILD_INFO = "GuildInfoTab" }
    -- As CommunitiesFrameMixin:UpdateCommunitiesTabs: show the guild's tabs
    -- (only the chat and roster for a community), check the current mode's.
    function cf:UpdateCommunitiesTabs()
        for _, key in ipairs({ "ChatTab", "RosterTab", "GuildBenefitsTab", "GuildInfoTab" }) do
            self[key]:SetShown(self.guildSelected or key == "ChatTab" or key == "RosterTab")
            self[key]:SetChecked(false)
        end
        self[modeTab[self.displayMode]]:SetChecked(true)
    end
    -- As SetDisplayMode: returns early on the same mode, else updates the tabs.
    function cf:SetDisplayMode(mode)
        if self.displayMode == mode then return end
        rawset(self, "displayMode", mode)
        self:UpdateCommunitiesTabs()
    end
    -- What a tab click does: RightSideTabMixin checks it, then SetDisplayMode;
    -- then the OnClick script's hooks.
    function cf:clickTab(key, mode)
        local t = self[key]
        t:SetChecked(true)
        self:SetDisplayMode(mode)
        local hooks = t:GetScript("OnClick")
        if hooks then hooks(t, "LeftButton", false) end
    end
    -- Another club selected (a community, not the guild).
    function cf:selectClub(isGuild)
        rawset(self, "guildSelected", isGuild)
        self:UpdateCommunitiesTabs()
    end
    local mt = getmetatable(cf)
    setmetatable(cf, { __index = mt.__index, __newindex = function(_, k)
        error("the addon wrote CommunitiesFrame." .. tostring(k), 2)
    end })
    return cf
end

function libRoot(line)
    local L = LIBS[line]
    local root = (os.getenv(L.env) or L.dir):gsub("\\", "/"):gsub("/$", "")
    local f = io.open(root .. "/" .. L.xml, "rb")
    if not f then
        error(L.xml .. " checkout not found at " .. root .. ": clone it there or set " .. L.env, 0)
    end
    f:close()
    return root
end
function libGlassRoot() return libRoot(LIBGLASS_XML) end

-- The Lua files a library's XML loads, as paths, in order.
function libScripts(line)
    local L, root = LIBS[line], libRoot(line)
    local f = assert(io.open(root .. "/" .. L.xml, "rb"))
    local xml = f:read("*a"):gsub("<!%-%-.-%-%->", "")   -- listed in a comment is not loaded
    f:close()
    local files = {}
    for file in xml:gmatch('<Script%s+file="([^"]+)"') do
        local path = root .. "/" .. file:gsub("\\", "/")
        local src = io.open(path, "rb")
        if not src then error(L.xml .. " at " .. root .. " is missing " .. file, 0) end
        src:close()
        files[#files + 1] = path
    end
    if #files == 0 then error(L.xml .. " at " .. root .. " lists no Script files", 0) end
    return files
end

-- Load the addon the way the client does: every TOC file with (name, ns), the
-- library's XML expanded in place, then ADDON_LOADED, PLAYER_LOGIN,
-- PLAYER_ENTERING_WORLD (initial login).
function loadAddon(opts)
    opts = opts or {}
    local ns = {}
    for _, line in ipairs(tocLines()) do
        local files = { line }
        if DOUBLES[line] then
            files = {}
        elseif LIBS[line] then
            files = libScripts(line)
        elseif not line:match("%.lua$") then
            error("the harness can't load TOC line " .. line, 0)
        end
        for _, file in ipairs(files) do
            assert(loadfile((file:gsub("\\", "/"))))("ParsePartout", ns)
        end
        if line == LIBGLASS_XML then WoW.fakeLibs(LibStub) end
    end
    if opts.db then ParsePartoutDB = opts.db end
    WoW.fire("ADDON_LOADED", "ParsePartout")
    WoW.fire("PLAYER_LOGIN")
    WoW.fire("PLAYER_ENTERING_WORLD", opts.initialLogin ~= false, false)
    WoW.tick()
    return ParsePartout
end

-- ForeverProbe, the probe host (..\ForeverProbe, or $FOREVERPROBE), loaded
-- into these stubs the way the client does: every TOC file with (name, ns),
-- then its ADDON_LOADED. GlassMail's loader. It is private and local, so CI
-- sets FOREVERPROBE_OPTIONAL=1 and a probe test exits as SKIPPED there;
-- locally a missing checkout is an error, never a silent skip.
function loadForeverProbe()
    local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
    local toc = io.open(root .. "/ForeverProbe.toc", "rb")
    if not toc then
        if os.getenv("FOREVERPROBE_OPTIONAL") == "1" then
            io.write("SKIPPED: ForeverProbe isn't here (private, local only); the probe tests run locally\n")
            os.exit(0)
        end
        error("ForeverProbe checkout not found at " .. root .. ": clone it there or set FOREVERPROBE", 0)
    end
    local files = {}
    for line in toc:read("*a"):gmatch("[^\r\n]+") do
        if line:match("%.lua$") and not line:match("^#") then files[#files + 1] = root .. "/" .. line end
    end
    toc:close()
    for _, file in ipairs(files) do assert(loadfile(file))("ForeverProbe", {}) end
    WoW.fire("ADDON_LOADED", "ForeverProbe")
    return ForeverProbe
end

-- PartoutProbe (Tools\PartoutProbe), after the host: its TOC's files with
-- ("PartoutProbe", ns), then its ADDON_LOADED. Returns its test seam.
function loadPartoutProbe()
    local dir = "Tools/PartoutProbe/"
    local toc = assert(io.open(dir .. "PartoutProbe.toc", "rb"))
    local ns = {}
    for line in toc:read("*a"):gmatch("[^\r\n]+") do
        if line:match("%.lua$") and not line:match("^#") then assert(loadfile(dir .. line))("PartoutProbe", ns) end
    end
    toc:close()
    WoW.fire("ADDON_LOADED", "PartoutProbe")
    return ns._test
end

-- Pure modules (Wire, Version, Directory) are loaded with every global but a
-- few Lua builtins forbidden, reads AND writes (except the addon's own table):
-- "pure" is then enforced, not claimed. GuildSpy's harness.
local PURE_ALLOWED = { "math", "string", "table", "type", "setmetatable", "error", "tostring",
                       "tonumber", "next", "ipairs", "pairs", "assert", "select" }
function newPureEnv()
    local env = {}
    for _, k in ipairs(PURE_ALLOWED) do env[k] = _G[k] end
    return setmetatable(env, {
        __index = function(_, k)
            if k == "ParsePartout" then return nil end   -- the file's own `X = X or {}`
            error("a pure file read the global '" .. tostring(k) .. "'", 2)
        end,
        __newindex = function(t, k, v)
            if k ~= "ParsePartout" then error("a pure file wrote the global '" .. tostring(k) .. "'", 2) end
            rawset(t, k, v)
        end,
    })
end

-- Loads pure files into one forbidden-globals environment; returns its ParsePartout.
function loadPure(...)
    local env = newPureEnv()
    for i = 1, select("#", ...) do
        local chunk = assert(loadfile(select(i, ...)))
        setfenv(chunk, env)
        chunk("ParsePartout", {})
    end
    return env.ParsePartout
end

-- Chat lines printed since the last call.
local seenChat = 0
function newChat()
    local lines = {}
    for i = seenChat + 1, #WoW.chat do lines[#lines + 1] = WoW.chat[i] end
    seenChat = #WoW.chat
    return lines
end

function chatHas(pattern)
    for _, line in ipairs(WoW.chat) do
        if line:find(pattern) then return true end
    end
    return false
end
