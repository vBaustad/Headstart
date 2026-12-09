"""Smoke test of Gear for sims (Headstart_Options/SimExport.lua) in Lua 5.1 (lupa).

    python tools/smoke_simexport.py      (exit code 1 on any failure; tools/smoke.py runs it too)

The text is read by WoWSims' addon import (wowsims/forever ui/features/import-export/importers/addon.ts) and by
the BiS page, so its shape is pinned here: JSON that parses, the 17 slots in WoWSims' order with null for an empty
one, a random suffix as the link's bonus ID, the enchant, only names WoWSims knows (an unknown race or profession
makes its whole import fail), the bags' gear and nothing else, and the bank only once it has been read while open.
Controls: each check is also run on a text that is wrong in its way, and must fail there.
"""
import copy
import json
import os
import sys

import lupa.lua51 as lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAKE = r'''
NOW, BANKER, EVENTS = 1765300000, false, {}
function time() return NOW end
function date(f, t) return f == "%Y%m%d" and "20261209" or "18:02" end
function UnitClass() return "Rogue", "ROGUE", 4 end
RACE = { "Human", "Human", 1 }
function UnitRace() return RACE[1], RACE[2], RACE[3] end
function UnitLevel() return 60 end
function UnitName() return "Critical", "Stabbington" end
FACTION = "Alliance"
function UnitFactionGroup() return FACTION end
PROFS = { 1, 2 }
PROFINFO = { [1] = { "Engineering", 0, 300, 300, 0, 0, 202 }, [2] = { "Cooking", 0, 225, 300, 0, 0, 185 } }
function GetProfessions() return PROFS[1], PROFS[2] end
function GetProfessionInfo(i) local p = PROFINFO[i] return p[1], p[2], p[3], p[4], p[5], p[6], p[7] end
C_AddOns = { GetAddOnMetadata = function(a, k) return a == "Headstart" and k == "Version" and "0.13.0" or nil end }
Enum = { BagIndex = { ReagentBag = 5, CharacterBankTab_1 = 6, CharacterBankTab_9 = 14, AccountBankTab_1 = 15, AccountBankTab_8 = 22 },
    PlayerInteractionType = { Banker = 8 } }
C_PlayerInteractionManager = { IsInteractingWithNpcOfType = function(k) return k == 8 and BANKER end }
local function L(id, rest, name) return "|cff1eff00|Hitem:" .. id .. rest .. "|h[" .. name .. "]|h|r" end
WORN = {
    [1] = L(10189, "::::::::60:1488::1:1:12751:1:28:5239:::::", "Swashbuckler's Cap of the Bandit"),
    [3] = L(12927, ":2606:::::::60:1488::1::1:28:5239:::::", "Truestrike Shoulders"),
    [15] = L(13340, ":849:::::::60:1488::1::1:28:5239:::::", "Cape of the Black Baron"),
    [16] = L(13984, ":1900:::::::60:1488::1:2:6655:1500:1:28:5239:::::", "Darrowspike"),
    [18] = L(18323, "::::::-39:123:60:1488:::::::::", "Satyr's Bow"),
}
function GetInventoryItemLink(unit, slot) return unit == "player" and WORN[slot] or nil end
-- what is in a bag slot: { link, quality, equip slot, item level (nil: not loaded yet), bound }
BAGS = {
    [0] = { { L(12936, "::::::::60:1488::1::::::::", "Battleborn Armbraces"), 3, "INVTYPE_WRIST", 63, true },
            { L(2589, "::::::::60::::::::::", "Linen Cloth"), 1, "", 5 },
            { L(6795, "::::::::60::::::::::", "White Swashbuckler's Shirt"), 1, "INVTYPE_BODY", 1 } },
    [1] = { { L(15062, "::::::::60:1488::1::::::::", "Devilsaur Leggings"), 3, "INVTYPE_LEGS", 58 },
            { L(9999, "::::::::60:1488::1:1:12760::::::", "Ring of the Bear"), 2, "INVTYPE_FINGER", nil },
            { L(3000, "::::::::60::::::::::", "Old Green Gloves"), 2, "INVTYPE_HAND", 30 },
            { L(3001, "::::::::60::::::::::", "Grey Sword"), 0, "INVTYPE_WEAPON", 58 },
            { L(14156, "::::::::60::::::::::", "Bottomless Bag"), 3, "INVTYPE_BAG", 60 } },
    [6] = { { L(12587, "::::::::60:1488::1::::::::", "Eye of Rend"), 3, "INVTYPE_HEAD", 63 } },
    [15] = { { L(11815, "::::::::60::::::::::", "Hand of Justice"), 3, "INVTYPE_TRINKET", 58 } },
}
INFO = {}
for _, bag in pairs(BAGS) do for _, s in ipairs(bag) do INFO[s[1]] = s end end
C_Container = {
    GetContainerNumSlots = function(bag) return BAGS[bag] and #BAGS[bag] or 0 end,
    GetContainerItemLink = function(bag, slot)
        if bag >= 6 and not BANKER then return nil end      -- (the bank's contents: only while it is open)
        local s = BAGS[bag] and BAGS[bag][slot] return s and s[1] end,
    GetContainerItemInfo = function(bag, slot) local s = BAGS[bag][slot] return s and { quality = s[2], isBound = s[5] == true } end,
}
C_Item = {
    GetItemInfoInstant = function(link) local s = INFO[link] return tonumber(link:match("item:(%d+)")), "", "", s and s[3] or "" end,
    GetItemInfo = function(link) local s = INFO[link] if not (s and s[4]) then return nil end return "x", link, s[2], s[4] end,
}
-- Headstart's talents, as Talents.lua gives them: ranks by node, the class's trees
YR = { TalentClassID = function() return 4 end,
    TalentRanksNow = function() return { [1] = 5, [2] = 3, [3] = 5, [4] = 3, [5] = 2 } end,
    TalentTrees = { [4] = { tabs = { "Assassination", "Combat", "Subtlety" },
        nodes = { [1] = { 0, 5, 1 }, [2] = { 0, 5, 2 }, [3] = { 0, 5, 2 }, [4] = { 0, 5, 2 }, [5] = { 0, 5, 3 } } } } }
HeadstartNS = YR
-- just enough of a frame for the window: a name of a method (CamelCase) does nothing unless set here
local function Frame()
    local f = { scripts = {}, hooks = {}, shown = false }
    function f:SetScript(k, fn) self.scripts[k] = fn end
    function f:HookScript(k, fn) self.hooks[k] = self.hooks[k] or {} table.insert(self.hooks[k], fn) end
    function f:Show() self.shown = true for _, fn in ipairs(self.hooks.OnShow or {}) do fn(self) end end
    function f:Hide() self.shown = false for _, fn in ipairs(self.hooks.OnHide or {}) do fn(self) end end
    function f:IsShown() return self.shown end
    function f:SetText(t) self.text = t end
    function f:GetText() return self.text end
    function f:SetShown(v) self.shown = v and true or false end
    function f:RegisterEvent(e) EVENTS[e] = (EVENTS[e] or 0) + 1 end
    function f:UnregisterEvent(e) EVENTS[e] = nil end
    function f:HighlightText() self.marked = true end
    return setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
end
FRAMES = {}
function CreateFrame() local f = Frame() FRAMES[#FRAMES + 1] = f return f end
LATER = {}
C_Timer = { After = function(s, fn) LATER[#LATER + 1] = fn end }
YR.Style = { C = { text = { 1, 1, 1, 1 }, sub = { 1, 1, 1, 1 }, muted = { 1, 1, 1, 1 }, field = { 0, 0, 0, 1 } }, FONT = "f",
    Window = function() local w = Frame() w.subtitle = Frame() WIN = w return w end,
    Text = function() return Frame() end, ScrollArea = function() return Frame() end,
    Button = function(_, _, fn) local b = Frame() b.click = fn return b end,
    Fill = function() end, Border = function() end }
'''

KNOWN_RACES = {"bloodelf", "dwarf", "gnome", "human", "nightelf", "orc", "tauren", "troll", "undead",
               "highorderskyborne", "windshaperskyborne"}        # ui/sim/proto/names.ts raceNames
KNOWN_PROFS = {"Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Herbalism", "Inscription", "Leatherworking",
               "Mining", "Skinning", "Tailoring"}               # englishProfessionNames
ITEM_KEYS = {"id", "enchant", "random_suffix", "bonus"}
ORDER = [1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18]


def run():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(FAKE)
    src = open(os.path.join(ROOT, "Headstart_Options", "SimExport.lua"), encoding="utf-8").read()
    lua.eval("function(c, n) return assert(loadstring(c, n)) end")(src, "SimExport.lua")()
    g = lua.globals()
    YR = g.YR
    bad = 0

    def check(ok, what):
        nonlocal bad
        print(("ok  " if ok else "FAIL"), what)
        bad += not ok

    text = YR.SimExportText()
    try:
        d = json.loads(text)
    except ValueError as e:
        check(False, f"the text is JSON ({e}): {text[:200]}")
        return 1
    check(True, f"the text is JSON ({len(text)} letters)")

    # each check is a function of the parsed text, so a control can feed it a wrong one
    def who(x):
        return (x.get("flavor") == "forever" and x.get("class") == "rogue" and x.get("level") == 60
                and x.get("name") == "Critical" and x.get("version") == "Headstart 0.13.0")

    def known_names(x):
        race = x.get("race")
        return ((race is None or race.lower().replace(" ", "") in KNOWN_RACES)
                and all(p.get("name") in KNOWN_PROFS for p in x.get("professions", [])))

    def slots(x):
        items = x["gear"]["items"]
        return len(items) == 17 and all(i is None or set(i) <= ITEM_KEYS for i in items)

    def worn(x):
        items = x["gear"]["items"]
        head, shoulder, back, mh, ranged = (items[ORDER.index(s)] for s in (1, 3, 15, 16, 18))
        return (head == {"id": 10189, "random_suffix": 12751} and shoulder == {"id": 12927, "enchant": 2606}
                and back == {"id": 13340, "enchant": 849} and mh == {"id": 13984, "enchant": 1900, "bonus": [1500, 6655]}
                and ranged == {"id": 18323, "random_suffix": -39}
                and sum(i is not None for i in items) == 5)

    def bags(x):
        return sorted(i["id"] for i in x["bags"]["items"]) == [9999, 12936, 15062]

    check(who(d), "who: flavor forever, the class as WoWSims spells it, level, the first name alone (not the surname), our version")
    check(d.get("race") == "Human" and d.get("professions") == [{"name": "Engineering", "level": 300}],
          f"race, and the main profession only - Cooking would make WoWSims' import fail ({d.get('race')}, {d.get('professions')})")
    check(known_names(d), "every race and profession name is one WoWSims knows")
    check(slots(d), "17 slots, each an item of id/enchant/random_suffix/bonus or null")
    check(worn(d), "worn, in WoWSims' order: a suffix green's bonus ID as random_suffix, the enchant, two bonus IDs as"
          " bonus (smallest first), the old suffix field kept, empty slots null")
    check(bags(d), "bags: gear green or better (a bound one too, and one the game hasn't loaded yet); not cloth, a shirt,"
          " a bag, a grey, or a green 30 levels down")
    nine = [i for i in d["bags"]["items"] if i["id"] == 9999]
    check(nine == [{"id": 9999, "random_suffix": 12760}], f"a green in a bag keeps its suffix ({nine})")
    check(d.get("trees") == [5, 11, 2] and d.get("spec") == "combat", f"talent points by tab, and the tab with most ({d.get('trees')}, {d.get('spec')})")
    check("bank" not in d and "bankSeen" not in d, "the bank not read yet: no bank in the text (not an empty one)")

    # the controls: each check fails on a text wrong in its way
    def wrong(change):
        x = copy.deepcopy(d)
        change(x)
        return x
    controls = [
        (who, lambda x: x.update(name="Critical Stabbington"), "a name with the surname"),
        (known_names, lambda x: x["professions"].append({"name": "Cooking", "level": 1}), "Cooking"),
        (known_names, lambda x: x.update(race="Skyborne"), "the race as the game spells it"),
        (slots, lambda x: x["gear"]["items"].pop(), "16 slots"),
        (worn, lambda x: x["gear"]["items"].__setitem__(3, x["gear"]["items"].pop(4)) or x["gear"]["items"].insert(4, None), "back and chest swapped"),
        (bags, lambda x: x["bags"]["items"].append({"id": 2589}), "linen cloth in the bags"),
    ]
    for fn, change, what in controls:
        check(not fn(wrong(change)), f"control: the check fails on a text with {what}")

    # a Horde Skyborne, a race WoWSims hasn't got, no professions
    lua.execute('RACE = { "Skyborne", "Skyborne", 96 } FACTION = "Horde" PROFS = {}')
    x = json.loads(YR.SimExportText())
    check(x.get("race") == "Windshaper Skyborne" and x.get("professions") == [], f"Skyborne by faction, no professions ({x.get('race')})")
    lua.execute('RACE = { "Vulpera", "Vulpera", 77 }')
    check("race" not in json.loads(YR.SimExportText()), "a race WoWSims doesn't know: left out")
    lua.execute('RACE = { "Human", "Human", 1 } FACTION = "Alliance" PROFS = { 1, 2 }')

    # the window: opened away from the bank, then the bank opened while it is open (the event, as the game sends it)
    check(YR.SimExportShow() is True, "the window opens")
    box = g.WIN.box
    check(box.text == YR.SimExportText() and box.marked is True, "the text is in its box, marked for Ctrl+C")
    box.text = "typed over"
    box.scripts.OnTextChanged(box, True)
    check(box.text == YR.SimExportText(), "anything typed into the box is put back")
    check(g.EVENTS["BANKFRAME_OPENED"] == 1, "while the window is open, the bank opening is listened for")
    check(g.YippSetupCharDB is None or g.YippSetupCharDB.simBank is None, "away from the bank: nothing read of it")
    lua.execute("BANKER = true")
    ears = [f for f in g.FRAMES.values() if f.scripts.OnEvent]
    check(len(ears) == 1, f"one frame listens ({len(ears)})")
    ears[0].scripts.OnEvent(ears[0], "BANKFRAME_OPENED")
    check(g.YippSetupCharDB is None or g.YippSetupCharDB.simBank is None, "not at once: the bank's tabs come in a moment later")
    lua.execute("LATER[#LATER]()")
    y = json.loads(box.text)
    check([i["id"] for i in y.get("bank", {}).get("items", [])] == [12587]
          and [i["id"] for i in y.get("accountBank", {}).get("items", [])] == [11815] and y.get("bankSeen") == 1765300000,
          f"half a second on, the bank is read into the box: this character's tabs, the account's apart, and when"
          f" ({y.get('bank')}, {y.get('accountBank')})")
    lua.execute("BANKER = false")
    z = json.loads(YR.SimExportText())
    check(z.get("bank") == y.get("bank"), "the bank shut again: what was read is kept for the next text")
    check(sorted(i["id"] for i in z["bags"]["items"]) == [9999, 12936, 15062], "the bank's gear isn't counted as the bags'")
    g.WIN.Hide(g.WIN)
    check(g.EVENTS["BANKFRAME_OPENED"] is None, "the window shut: the bank is no longer listened for")
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
