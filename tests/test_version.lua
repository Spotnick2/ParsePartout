-- Version.lua and Wire.lua (#18): versions, the guild's marker, the version
-- list's statuses, and the message format. Loaded pure.
dofile("tests/wow_stubs.lua")
dofile("tests/harness.lua")

local PP = loadPure("Version.lua", "Wire.lua")
local V, Wire = PP.Version, PP.Wire

-- Numeric components, not text.
eq(V.Compare("1.10.0", "1.9.0"), 1, "1.10.0 sorts after 1.9.0")
eq(V.Compare("1.9.0", "1.10.0"), -1, "and 1.9.0 before 1.10.0")
eq(V.Compare("v0.2.0", "0.2.0"), 0, "a leading v is ignored")
eq(V.Compare("1.4", "1.4.0"), 0, "1.4 = 1.4.0")
eq(V.Compare("0.2.0-beta1", "0.2.0"), -1, "a beta sorts before its release")
eq(V.Compare("0.2.0", "0.2.0-beta1"), 1, "and the release after its beta")
eq(V.Compare("0.2.0-alpha2", "0.2.0-beta1"), -1, "alpha before beta")
eq(V.Compare("0.2.0-beta2", "0.2.0-beta10"), -1, "beta numbers compare as numbers")
eq(V.Compare("dev", "0.2.0"), nil, "dev is unparseable")
eq(V.Compare("v0.1.0-5-g1a2b3c4", "0.2.0"), nil, "an untagged packager build is unparseable")
eq(V.Parse("1..2"), nil, "a double dot is refused")
eq(V.Parse(""), nil, "empty is refused")

-- The marker in the Guild Information text.
eq(V.Marker("Bienvenue !\nAnnuaire=1.4.2\nDiscord: x"), "1.4.2", "Annuaire=1.4.2")
eq(V.Marker("annuaire = v0.2.0"), "0.2.0", "any case, spaces, a leading v")
eq(V.Marker("ParsePartout=0.3.0"), "0.3.0", "ParsePartout= also works")
eq(V.Marker("x ParsePartout=0.3.0 Annuaire=0.2.0"), "0.3.0", "the first marker wins")
eq(V.Marker("MonAnnuaire=9.9.9"), nil, "a whole word only")
eq(V.Marker("Annuaire=bientôt"), nil, "a value that isn't a version")
eq(V.Marker("Rien ici"), nil, "no marker")
eq(V.Marker(nil), nil, "no text")

-- What another client may send as its version.
eq(V.Safe("0.2.0-beta1"), "0.2.0-beta1", "a version passes")
eq(V.Safe("1.0|cff"), nil, "a pipe is refused")
eq(V.Safe(string.rep("1", 33)), nil, "over 32 bytes is refused")

-- Statuses and order.
local reports = {
    G1 = { n = "Nox Sauge", v = "1.4.1", t = 100 },
    G4 = { n = "Max Tilleul", v = "1.4.1", t = 50 },
    G5 = { n = "Sly Trivium", v = "1.4.0", t = 40 },
}
local names = { G1 = "Nox Sauge", G2 = "Sami Sorbet", G3 = "Sly Trivium", G4 = "Max Tilleul", G6 = "Ana Ok", G5 = "Sly Trivium" }
local chk = {
    snapshot = { G1 = true, G2 = true, G3 = true, G6 = true, G7 = true, G8 = true },
    replies = { G1 = "1.4.1", G2 = "v1.4.1", G6 = "1.4.2", G8 = "1.4.1" },
    over = true,
}
local online = { G1 = true, G2 = true, G3 = true, G6 = true }   -- G7 went offline before the deadline
names.G7, names.G8 = "Gone Away", "Zed Off"   -- G8 answered, then logged off
local rows = V.Rows({ target = { v = "1.4.2", verified = true }, check = chk, reports = reports,
                      online = online, names = names })
local function line(r) return r.name .. ":" .. r.status .. ":" .. tostring(r.version) end
local got = {}
for _, r in ipairs(rows) do got[#got + 1] = line(r) end
eq(table.concat(got, " | "),
    "Nox Sauge:outdated:1.4.1 | Sami Sorbet:outdated:v1.4.1 | Zed Off:outdated:1.4.1 | Sly Trivium:noanswer:nil | Ana Ok:current:1.4.2 | "
    .. "Max Tilleul:cached:1.4.1 | Sly Trivium:cached:1.4.0",
    "outdated first, then no answer, then up to date, then cached reports; an offline non-answer is dropped")
local chase = {}
for _, r in ipairs(V.ToChase(rows)) do chase[#chase + 1] = r.name .. ":" .. r.status end
eq(table.concat(chase, ", "), "Nox Sauge:outdated, Sami Sorbet:outdated, Sly Trivium:noanswer",
    "À relancer: confirmed outdated and online, then online without an answer")

-- Before the deadline: pending, not "no answer".
chk.over = false
local early = V.Rows({ target = { v = "1.4.2", verified = true }, check = chk, reports = reports, online = online, names = names })
for _, r in ipairs(early) do if r.name == "Sly Trivium" and r.online then eq(r.status, "pending", "before the deadline: pending") end end
eq(#V.ToChase(early), 2, "nothing pending is chased, nor an outdated character now offline")

-- No verified target: versions only, never "à mettre à jour".
chk.over = true
local unverified = V.Rows({ target = { v = "1.4.2", verified = false }, check = chk, reports = reports, online = online, names = names })
for _, r in ipairs(unverified) do
    check(r.status ~= "outdated" and r.status ~= "current", "unverified target: " .. r.name .. " is " .. r.status)
end
-- No check yet: cached reports only.
local idle = V.Rows({ reports = reports, online = online, names = names })
eq(#idle, 3, "no check: the three cached reports")
eq(idle[1].status, "cached", "cached")

--------------------------------------------------------------------------------
-- Wire
--------------------------------------------------------------------------------

local text = Wire.Encode("VQ", "ab12cd")
eq(text, "PP1\tVQ\tab12cd", "a query")
local kind, fields = Wire.Decode(text)
eq(kind, "VQ", "its kind back")
eq(fields[1], "ab12cd", "its field back")
local tricky = "a\tb|c%d\ne"
local k2, f2 = Wire.Decode(Wire.Encode("VR", tricky, 7))
eq(f2[1], tricky, "tab, pipe, percent, newline cross intact")
eq(f2[2], "7", "a number crosses as text")
check(not Wire.Encode("VR", tricky):find("|", 1, true), "no raw pipe on the wire")
eq(Wire.Encode("VR", string.rep("x", 255)), nil, "a message over 255 bytes is never built")
eq(Wire.Encode("vr", "x"), nil, "a kind is capitals")
eq(Wire.Decode("GSA\t1\tH"), nil, "another addon's message is not ours")
eq(Wire.Decode("PP2\tVQ\tx"), nil, "another format version is not ours")
eq(Wire.PREFIX, "ParsePartout", "the prefix")

done("test_version")
