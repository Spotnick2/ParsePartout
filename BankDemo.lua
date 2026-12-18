-- BankDemo.lua: /pp demo banque (dev builds), the bank window on invented
-- snapshots of real client items (#189, docs/CORE-BANK.md 7.1): a guild bank
-- and a core's, to look at the layout without a full bank. Nothing of it is
-- stored, sent or announced, and it ends when the window closes.

ParsePartout = ParsePartout or {}
local PP = ParsePartout
local Demo = {}
PP.BankDemo = Demo

-- Real Classic items (id, count): cloth and bars, elements, potions and
-- elixirs, food, recipes, gear (two suffixes of one cloak), and a few odds.
local CORE = {
    { "2589", 187 }, { "2592", 94 }, { "4306", 260 }, { "4338", 143 }, { "14047", 412 },
    { "12359", 80 }, { "12360", 6 }, { "7068", 24 }, { "7076", 11 }, { "7080", 9 },
    { "12808", 7 }, { "12803", 15 }, { "13446", 38 }, { "13510", 3 }, { "13457", 22 },
    { "13452", 14 }, { "12451", 9 }, { "2459", 30 }, { "14530", 120 }, { "13931", 40 },
    { "12217", 18 }, { "13813", 25 }, { "13491", 1 }, { "12682", 1 }, { "14094:12745", 1 },
    { "14094:12746", 1 }, { "12936", 1 }, { "13072", 1 }, { "8411", 6 }, { "11382", 2 },
}
local GUILD = {
    { "2589", 40 }, { "2770", 120 }, { "2771", 64 }, { "2772", 35 }, { "3858", 20 },
    { "118", 15 }, { "858", 12 }, { "929", 20 }, { "4605", 40 }, { "5761", 3 },
    { "2318", 80 }, { "4234", 45 }, { "8170", 60 }, { "5498", 4 }, { "5500", 2 },
}

local function snapOf(bank, src, items, money, ageHours, rank)
    local t = { v = 1, bank = bank, src = src, at = GetServerTime() - ageHours * 3600, by = "Player-0-00000000",
                byName = PP.L("BANK_DEMO_RECORDER"), rank = rank, money = money, items = {} }
    for _, it in ipairs(items) do t.items[it[1]] = it[2] end
    return t
end

function Demo.Start()
    local core = snapOf("core:orange", "Parse Orange", CORE, 5800000, 3, 2)
    local guild = snapOf(PP.Bank.GUILD, PP.Directory.GUILD_NAME, GUILD, 1234567, 200, 3)
    local list = {
        { key = "guild#3", snap = guild, id = { hash = "demo" }, holders = 0 },
        { key = "core:orange", snap = core, id = { hash = "demo" }, holders = 0 },
    }
    if not PP.BankPanel.ShowDemo(list) then PP.API.Print(PP.L("BANK_WINDOW_COMBAT")) end
end
