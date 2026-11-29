"""Smoke test: Headstart and its window against a fake WoW API, in Lua 5.1 (lupa), then every suite with a fake game
of its own (each "import smoke_..." below) and the scripts apart.

    python tools/smoke.py      (exit code 1 on any failure)

(Its routes' tests - the scan, the run log, death skips, the splits, the route pages, group play - went with the routes
on 2026-11-18: the owner, "fjern routes".)
"""
import re
import os
import sys

import lupa.lua51 as lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(r'''
FRAMES, TICKERS, NOW, CLOCK = {}, {}, 0, 1000
-- frames: any method this fake doesn't define is a no-op that returns another fake (textures, font strings);
-- only a method (a capital first letter) is made up: a field the addon never set is nil, as in the game
local Frame = {}
Frame.__index = function(_, k)
    local v = rawget(Frame, k)
    if v ~= nil then return v end
    if type(k) == "string" and k:match("^%u") then return function() return setmetatable({ ev = {} }, Frame) end end
end
function Frame:Show() self.hidden = false end
function Frame:Hide() self.hidden = true end
function Frame:IsShown() return not self.hidden end
function Frame:SetText(t) self.text = t end
function Frame:GetText() return self.text or "" end
for _, k in ipairs({ "GetStringWidth", "GetHeight", "GetWidth", "GetVerticalScroll", "GetVerticalScrollRange",
    "GetFrameLevel", "GetLeft", "GetTop" }) do
    Frame[k] = function() return 20 end
end
function Frame:IsMouseOver() return false end
function Frame:HasFocus() return false end
function Frame:SetShown(on) self.hidden = not on end
-- (fn: the last script set, for Fire; scripts: each by its name, for a test to call one)
function Frame:SetScript(name, fn) self.fn = fn local s = rawget(self, "scripts") or {} rawset(self, "scripts", s) s[name] = fn end
function Frame:RegisterEvent(e) self.ev[e] = true end
function Frame:UnregisterEvent(e) self.ev[e] = nil end
function Frame:UnregisterAllEvents() self.ev = {} end
function Frame:RegisterUnitEvent(e) self.ev[e] = true end
function CreateFrame(_, name) local f = setmetatable({ ev = {} }, Frame) table.insert(FRAMES, f) if name then _G[name] = f end return f end
function Fire(event, ...) for _, f in ipairs(FRAMES) do if f.ev[event] and f.fn then f.fn(f, event, ...) end end end
C_Timer = { NewTicker = function(_, fn) local t = { fn = fn, Cancel = function(self) self.dead = true end } table.insert(TICKERS, t) return t end,
            After = function() end }   -- until the tests make it run at once (below)
function RunTickers() for _, t in ipairs(TICKERS) do if not t.dead then t.fn() end end end
function GetTime() return NOW end
function InCombatLockdown() return false end
function IsShiftKeyDown() return false end   -- (a part that asks it must not fail for want of it)
function StopCinematic() end
C_UnitAuras = { GetAuraDataByIndex = function() return nil end }   -- no buffs: the camp HUD rests
SHOTS = 0
function Screenshot() SHOTS = SHOTS + 1 end   -- the QoL screenshot at a ding
function GetInventoryItemDurability() return nil end
function GetInventoryItemID() return nil end
function GetInventoryItemTexture() return nil end
function GetInventoryItemCooldown() return 0, 0, 1 end   -- (the trinket bar, on screen now a new frame is shown)
function UnitExists() return false end   -- Quick group's bar: no target
function UnitIsGroupLeader() return false end
function UnitIsGroupAssistant() return false end
function GetInventoryItemLink() return nil end
KNOWN_SPELLS = KNOWN_SPELLS or {}
function IsPlayerSpell(id) return KNOWN_SPELLS[id] == true end
-- WoW's bit library, which plain Lua 5.1 hasn't got
bit = bit or {
    lshift = function(a, n) return a * 2 ^ n end,
    band = function(a, b)
        local r, p = 0, 1
        while a > 0 and b > 0 do
            if a % 2 == 1 and b % 2 == 1 then r = r + p end
            a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
        end
        return r
    end,
}
function time() return CLOCK end
function date() return "today" end
function floor(x) return math.floor(x) end
strsplit = function(_, s) local a, b = s:match("^(%S*)%s*(.*)$") return a, b ~= "" and b or nil end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
SlashCmdList = {}
PRINTS = {}
function print(m) table.insert(PRINTS, m) end
function UnitFullName() return "Tester", "Realm" end
function GetRealmName() return "Realm" end
function UnitClass() return "Paladin", "PALADIN", 2 end       -- (and the class ID, as the game gives it)
function UnitHealth() return 80 end
function UnitHealthMax() return 100 end
function UnitPower() return 40 end
function UnitPowerMax() return 100 end
function UnitPowerType() return 0, "MANA" end
function UnitRace() return "Dwarf", "Dwarf" end
function UnitLevel() return 1 end
GUID = "Player-A"
HOOKS = {}
Minimap = CreateFrame()
UIParent = CreateFrame()
function ReloadUI() RELOADED = true end
function RequestTimePlayed() ASKED_PLAYED = (ASKED_PLAYED or 0) + 1 end
UISpecialFrames, StaticPopupDialogs = {}, {}
function HasAction() return false end
function GetNumMacros() return 0, 0 end        -- (no macros: Character setup's first look keeps the bars, and none)
tinsert = table.insert
function StaticPopup_Show(which) POPUP = which end
GameTooltip = setmetatable({}, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })   -- (a method, as the frames: a field is nil)
function hooksecurefunc(a, b, c) if c then HOOKS[b] = c else HOOKS[a] = b end end
-- bags (BAGS[bag * 100 + slot] = { itemID, stackCount }) and a vendor window
BAGS = {}
C_Container = { UseContainerItem = function() end, GetContainerNumSlots = function() return 16 end, GetContainerItemInfo = function(bag, slot) return BAGS[bag * 100 + slot] end, GetContainerItemLink = function(bag, slot) local b = BAGS[bag * 100 + slot] return type(b) == "table" and b.hyperlink or nil end,
    GetContainerItemID = function(bag, slot) local i = BAGS[bag * 100 + slot] return i and i.itemID end }
MerchantFrame = { shown = false, IsShown = function(self) return self.shown end }
DONE = {}
-- the party: SENT collects addon messages; IN_GROUP / PARTY_NAMES say who is in it
SENT = {}
IN_GROUP = false
PARTY_NAMES = {}
C_ChatInfo = { SendChatMessage = function() end, RegisterAddonMessagePrefix = function() return true end,
               SendAddonMessage = function(prefix, msg, channel) table.insert(SENT, { prefix, msg, channel }) end }
function IsInGroup() return IN_GROUP end
function UnitInParty(n) return PARTY_NAMES[n] or false end
function UnitInRaid() return false end
function Ambiguate(n) return n end
function strsplit(sep, s, pieces)        -- pieces: at most that many, the last one the rest (as the game's does)
    local out, i = {}, 1
    while true do
        local j = s:find(sep, i, true)
        if not j or (pieces and #out + 1 >= pieces) then out[#out + 1] = s:sub(i) break end
        out[#out + 1] = s:sub(i, j - 1)
        i = j + 1
    end
    return unpack(out)
end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
PUSHED = {}
function QuestLogPushQuest() table.insert(PUSHED, SELECTED_QUEST) end
ACCEPTED_OFFER = 0
function AcceptQuest() ACCEPTED_OFFER = ACCEPTED_OFFER + 1 end
NPC_IS_PLAYER = false
function UnitIsPlayer(u) return u == "npc" and NPC_IS_PLAYER end
ONQUEST = {}
function GetMoney() return MONEY or 0 end
LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_SELF = "You receive loot: %sx%d.", "You receive loot: %s."
ERR_SKILL_UP_SI = "Your skill in %s has increased to %d."
function GetMerchantItemLink(i) return "|cffffffff|Hitem:2901::::|h[Mining Pick]|h|r" end
REGISTERED = {}
RXPGuides = { RegisterGuide = function(text) table.insert(REGISTERED, text) end }
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function UnitGUID() return GUID end
XP = 0
function UnitXP() return XP end
function UnitXPMax() return 400 end
COMBAT = false
function UnitAffectingCombat() return COMBAT end
UnitOnTaxi = UnitOnTaxi or function() return false end
UnitIsAFK = UnitIsAFK or function() return false end
IsSwimming = IsSwimming or function() return false end
IsResting = IsResting or function() return false end
IsMounted = IsMounted or function() return false end
IsInInstance = IsInInstance or function() return false end
UnitPosition = UnitPosition or function() return nil end
GetRealZoneText = GetRealZoneText or function() return "Teldrassil" end
IsInRaid = IsInRaid or function() return false end
GetNumGroupMembers = GetNumGroupMembers or function() return 0 end
function UnitIsDeadOrGhost() return false end
function UnitIsGhost() return false end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function GetZoneText() return "Dun Morogh" end
UNKNOWNOBJECT = "Unknown"
function GetBuildInfo() return "1.60.1", "70009" end
function UnitName() return "Sten Stoutarm" end
UnitFactionGroup = function() return "Alliance" end
C_Map = { GetBestMapForUnit = function() return 1426 end,
          GetPlayerMapPosition = function() return { GetXY = function() return 0.2993, 0.712 end } end }
-- the server: quest 179 and 96628 exist, 5 does not, 99999 never answers
local KNOWN = { [179] = { "Dwarven Outfitters", 1, 80, 35 }, [96628] = { "The Adventurer", 5, 450, 0 } }
LOG = {}          -- the quest log: { questID, complete }
C_QuestLog = {
    RequestLoadQuestByID = function(id) if id ~= 99999 then ASKED = ASKED or {} table.insert(ASKED, id) end end,
    GetTitleForQuestID = function(id) return KNOWN[id] and KNOWN[id][1] end,
    GetQuestDifficultyLevel = function(id) return KNOWN[id] and KNOWN[id][2] or 0 end,
    GetQuestTagInfo = function() return nil end,
    GetSuggestedGroupSize = function() return 0 end,
    GetQuestObjectives = function(id) return id == 179 and { { text = "Tough Wolf Meat: 0/8", type = "item", numRequired = 8 } } or {} end,
    IsQuestFlaggedCompleted = function(id) return DONE[id] or false end,
    IsOnQuest = function(id) return ONQUEST[id] or false end,
    GetNumQuestLogEntries = function() return #LOG end,
    GetInfo = function(i) return { questID = LOG[i][1], isHeader = false } end,
    IsComplete = function(id) for _, q in ipairs(LOG) do if q[1] == id then return q[2] end end return false end,
}
function GetQuestLogRewardXP(id) return KNOWN[id] and KNOWN[id][3] or 0, KNOWN[id] and KNOWN[id][3] or 0 end
function GetQuestLogRewardMoney(id) return KNOWN[id] and KNOWN[id][4] or 0 end
function Answer() for _, id in ipairs(ASKED or {}) do Fire("QUEST_DATA_LOAD_RESULT", id, KNOWN[id] ~= nil) end ASKED = {} end
''')
YR = lua.table()
# The fake game's own rule, looked at before any test changes it (said in _apart): a method it doesn't define is made
# up, a field the addon never set is nil - and so a new frame is shown - as in the game. A made-up function for a nil
# field made the Talents tooltip fail here and nowhere else (2026-11-03).
HARNESS = lua.eval("""(function() local f = setmetatable({ ev = {} }, getmetatable(UIParent))
    return { field = f.mine == nil, method = type(f.SetAlpha) == "function", shown = f:IsShown(),
             tip = GameTooltip.owner == nil and type(GameTooltip.AddLine) == "function" } end)()""")


def _apart():
    """What runs apart from the tests here: the fake game's own rule, no frame named as a saved variable is,
    and the tests that are scripts of their own (Character setup's, the live move's). Returns how many failed."""
    import glob as _glob
    import subprocess as _sp
    n_bad = 0
    ok = HARNESS.field and HARNESS.method and HARNESS.shown and HARNESS.tip
    print(("ok  " if ok else "FAIL"), "the fake game: a method is made up, a field the addon never set is nil and a new "
          f"frame is shown, as in the game (field {HARNESS.field}, method {HARNESS.method}, shown {HARNESS.shown}, "
          f"tooltip {HARNESS.tip})")
    n_bad += not ok
    # A frame's name is a global, and so is a saved variable's: one name for both and the frame replaces
    # the saved table (or the game's Esc handling finds the table where it looks for the frame).
    saved, frames = set(), set()
    for toc in _glob.glob(os.path.join(ROOT, "**", "*.toc"), recursive=True):
        for line in open(toc, encoding="utf-8"):
            if line.startswith("## SavedVariables"):
                saved.update(n.strip() for n in line.split(":", 1)[1].split(","))
    for path in _glob.glob(os.path.join(ROOT, "**", "*.lua"), recursive=True):
        src = open(path, encoding="utf-8", errors="replace").read()
        frames.update(re.findall(r'S\.Window\("([^"]+)"', src))
        frames.update(re.findall(r'CreateFrame\("\w+",\s*"([^"]+)"', src))
    clash = sorted(saved & frames)
    print(("ok  " if not clash else "FAIL"), f"no frame is named as a saved variable is ({', '.join(clash) or 'none'})")
    n_bad += bool(clash)
    for script in ("smoke_setup.py", "smoke_live_move.py"):
        r = _sp.run([sys.executable, os.path.join(ROOT, "tools", script)], capture_output=True, text=True,
                    encoding="utf-8", errors="replace")
        fails = [l.strip() for l in r.stdout.splitlines() if l.strip().startswith("FAIL")]
        n = sum(1 for l in r.stdout.splitlines() if l.strip().startswith("ok"))
        print(("ok  " if r.returncode == 0 else "FAIL"), f"{script}: " + (f"{n} checks passed" if r.returncode == 0
              else ("; ".join(fails[:5]) or r.stderr.strip()[-300:])))
        n_bad += r.returncode != 0
    return n_bad


# every file the .toc loads, in its order
# (not the libraries in Libs/: LibStub, LibDataBroker and LibDBIcon are other people's, and need the game)
TOC = [l.strip().replace(chr(92), "/") for l in open(os.path.join(ROOT, "Headstart.toc"), encoding="utf-8")
       if l.strip().endswith(".lua") and not l.startswith("#") and not l.startswith("Libs")]
# and the window's addon (Headstart_Options, load on demand in the game), loaded after it
for sub in ("Headstart_Setup", "Headstart_Options"):
    TOC += [sub + "/" + l.strip().replace(chr(92), "/")
            for l in open(os.path.join(ROOT, sub, sub + ".toc"), encoding="utf-8")
            if l.strip().endswith(".lua") and not l.startswith("#")]
for f in TOC:
    chunk = lua.eval("function(c, n) return assert(loadstring(c, n)) end")(open(os.path.join(ROOT, f), encoding="utf-8").read(), f)
    chunk("Headstart", YR)
g = lua.globals()
g.YippRouteDB = lua.table()
g.Fire("ADDON_LOADED", "Headstart")
g.Fire("PLAYER_LOGIN")           # the login: every part that is wanted comes on

bad = 0
def check(ok, what):
    global bad
    bad += not ok
    print(("ok  " if ok else "FAIL"), what)

# Reward choices (a paladin's default order: two-hander, mail, shield, water, food): the first kind on
# offer; of two the more valuable; nothing listed -> the most valuable (or you, if set so); Shift or
# above the level limit -> you; a reward you picked by hand is taken again for that quest.
lua.execute(r'''
C_Timer.After = function(_, fn) fn() end
SHIFT, LEVEL, QUEST = false, 5, 100
function IsShiftKeyDown() return SHIFT end
function UnitLevel() return LEVEL end
function GetQuestID() return QUEST end
function GetTitleText() return "A Quest" end
-- id = { equipLoc, classID, subclassID, spell, sellPrice }
ITEMS = { [1] = { "INVTYPE_2HWEAPON", 2, 5, nil, 50 }, [2] = { "INVTYPE_CHEST", 4, 3, nil, 20 },
          [3] = { "INVTYPE_CHEST", 4, 2, nil, 99 }, [4] = { "", 0, 5, "Drink", 5 }, [5] = { "", 0, 5, "Food", 9 },
          [6] = { "INVTYPE_LEGS", 4, 3, nil, 40 }, [7] = { "INVTYPE_WEAPON", 2, 4, nil, 70 },
          [8] = { "INVTYPE_FINGER", 4, 0, nil, 30 },
          [9] = { "INVTYPE_BAG", 1, 6, nil, 25 }, [10] = { "INVTYPE_BAG", 1, 2, nil, 10 },    -- mining pack, herb bag
          -- Rascally Rodents (Northshire): Mining for Dummies, Wild Harvest, Pelt Collecting for Beginners
          [247840] = { "", 0, 8, nil, 12 }, [247841] = { "", 0, 8, nil, 10 }, [247846] = { "", 0, 8, nil, 10 } }
C_Item = { GetItemInfoInstant = function(id) local i = ITEMS[id] or { "", 12, 0 } return id, "", "", i[1], 0, i[2], i[3] end,
           GetItemNameByID = function(id) return ({ [769] = "Chunk of Boar Meat", [2886] = "Crag Boar Rib" })[id] end,
           GetItemCount = function() return 3 end,
           GetItemSpell = function(id) return ITEMS[id][4] end,
           GetItemInfo = function(id) return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, ITEMS[id][5] end }
CHOICES = {}
function GetNumQuestChoices() return #CHOICES end
QUALITY = {}
function GetQuestItemInfo(_, i) return "item" .. CHOICES[i], 0, 1, QUALITY[CHOICES[i]] or 1, true, CHOICES[i] end
function GetQuestItemLink(_, i) return "item" .. CHOICES[i] end
function GetQuestReward(i) PICKED = i end
function Pick(...) CHOICES = { ... } PICKED = nil Fire("QUEST_COMPLETE") return PICKED end
''')
check(g.Pick(3, 2, 1) == 3, "two-hander over mail and leather")
check(g.Pick(3, 2, 6) == 3, "of two mail pieces, the one that sells for more")
check(g.Pick(5, 4) == 2, "water over food")
check(g.Pick(3, 8, 7) == 1, "nothing from the list on offer: the most valuable (leather, 99)")
lua.execute("YippRouteDB.rewardClasses.PALADIN.fallback = 'ask'")
check(g.Pick(3, 8, 7) is None, "... or nothing, if you'd rather choose")
lua.execute("YippRouteDB.rewardClasses.PALADIN.off.twohand = true")
check(g.Pick(1, 2) == 2, "two-hander turned off: mail")
lua.execute("YippRouteDB.rewardClasses.PALADIN.off.twohand = nil")
lua.execute("SHIFT = true")
check(g.Pick(1, 2) is None, "Shift held: you choose")
lua.execute("QUEST = 200; CHOICES = { 1, 2, 8 }")
g.HOOKS["GetQuestReward"](3)                           # you took the ring by hand
chosen = g.YippRouteDB.rewardClasses.PALADIN.chosen[200]
check(chosen is not None and chosen.item == 8, "a reward picked by hand is remembered for that quest")
lua.execute("SHIFT = false")
check(g.Pick(1, 2, 8) == 3, "... and taken again next time, over the two-hander")
lua.execute("LEVEL = 11")
check(g.Pick(1, 2) is None, "above the level limit: you choose")
lua.execute("YippRouteDB.rewardClasses.PALADIN.maxLevel = 12")
check(g.Pick(1, 2) == 1, "the level limit is a setting")
check(g.Pick(9, 10) is None, "a profession choice (mining pack or herb bag) is never made for you")
check(g.Pick(2, 9) is None, "... not even next to a piece of gear")
check(g.Pick(247840, 247841, 247846) is None, "Rascally Rodents' three profession books: you choose (it used to take Mining for Dummies)")
lua.execute("QUEST = 201; CHOICES = { 9, 10 }")
g.HOOKS["GetQuestReward"](2)                           # you took the herb bag by hand
check(g.Pick(9, 10) == 2, "but the one you picked by hand for that quest is taken again")
lua.execute("QUEST = 202; QUALITY = { [3] = 2 }")
check(g.Pick(3, 2, 1) is None, "a green among the rewards: you choose")
lua.execute("QUEST = 200; QUALITY = { [8] = 2 }")
check(g.Pick(1, 2, 8) == 3, "... unless you picked for that quest by hand before")
lua.execute("QUEST = 202; QUALITY = { [3] = 2 }; YippRouteDB.rewardClasses.PALADIN.greenStop = false")
check(g.Pick(3, 2, 1) == 3, "the green stop is a setting")
lua.execute("YippRouteDB.rewardClasses.PALADIN.greenStop = true; QUALITY = {}")
# RestedXP's automation: a green keeps its built-in reward pick out (Shift kept its quest automation out of a window for
# the routes until 2026-11-18)
lua.execute('''
LATER = {}
local after = C_Timer.After
C_Timer.After = function(_, fn) table.insert(LATER, fn) end
local function Panel() local p = { hooks = {} } function p:HookScript(_, fn) table.insert(self.hooks, fn) end return p end
GossipFrame, QuestFrameDetailPanel, QuestFrameRewardPanel = Panel(), Panel(), Panel()
RXP = RXP or {}
RXP.settings = { profile = { enableQuestAutomation = true, enableQuestRewardAutomation = true } }
YR_HOOK = true
''')
YR.HookQuestWindows(YR)
lua.execute("SHIFT = false; CHOICES = { 3, 2 }; QUALITY = { [3] = 2 }; for _, fn in ipairs(QuestFrameRewardPanel.hooks) do fn() end")
check(g.RXP.settings.profile.enableQuestRewardAutomation is False and g.RXP.settings.profile.enableQuestAutomation is True,
      "a green: RestedXP's built-in reward pick waits, the rest of its automation doesn't")
lua.execute("for _, fn in ipairs(LATER) do fn() end LATER = {}; QUALITY = {}; C_Timer.After = function(_, fn) fn() end")
check(g.RXP.settings.profile.enableQuestRewardAutomation is True, "... and is back on right after")
lua.execute("QUEST = 200")
lua.execute("LEVEL = 5")

# Reward settings per class. A friend's from before (one set for all) become the settings of the
# first class that asks - the one they were made on - untouched; other classes start from their own
# list, with the same limits and the profession choices (not gear) they made.
lua.execute('''SAVED_REWARDS = YippRouteDB.rewardClasses; YippRouteDB.rewardClasses = nil; YippRouteDB.rewardsTakenBy = nil
OLD_REWARDS = { maxLevel = 7, order = { "cloth", "water" }, off = {}, remember = true, fallback = "ask",
    chosen = { [300] = { item = 247840, name = "Mining for Dummies" }, [301] = { item = 1, name = "Axe" } } }
YippRouteDB.rewards = OLD_REWARDS''')
pal = YR.RewardSettings(YR, "PALADIN")
check(pal.maxLevel == 7 and pal.order[1] == "cloth" and pal.fallback == "ask" and pal.chosen[301] is not None,
      "old reward settings: the first class keeps them all")
war = YR.RewardSettings(YR, "WARRIOR")
check(war.order[1] == "twohand" and war.maxLevel == 7 and war.chosen[300] is not None and war.chosen[301] is None,
      "a warrior gets its own list, the same limit, and the profession book pick but not the axe")
war.maxLevel = 3
check(g.OLD_REWARDS.maxLevel == 7 and YR.RewardSettings(YR, "PALADIN").maxLevel == 7, "the old settings and the paladin's stay as they were")
lua.execute("YippRouteDB.rewardClasses = SAVED_REWARDS; YippRouteDB.rewards = nil")

# (The splits box starts off on a new install since the routes went, 2026-11-18: switched on here, as a player does.)
g.YippRouteDB.showSplits = True
YR.ApplyParts()
# Level splits: the time is the server's /played. A reaches level 2 after 100 s of play; B, a new
# character, after 50 s - 50 s ahead; C, already level 12, is timed from what the server says.
lua.execute("LVL = 1; function UnitLevel() return LVL end")
splits = g.YippRouteDB.splits
a = splits.runs["Player-A"]
check(a is not None and (g.ASKED_PLAYED or 0) >= 1, "login asks the server for /played")
g.Fire("TIME_PLAYED_MSG", 0, 0)
check(a.levels[1] == 0 and a.elapsed == 0, "the server's answer sets the clock and the level's start")
for _ in range(10):
    g.NOW += 10; g.RunTickers()
lua.execute("LVL = 2"); g.Fire("PLAYER_LEVEL_UP", 2)
check(abs(a.levels[2] - 100) < 1, f"A: level 2 at {a.levels[2]:.0f} s of play")
lua.execute('''GUID = "Player-B"; XP = 0; LVL = 1''')
YR.StartSplits(YR)
g.Fire("TIME_PLAYED_MSG", 0, 0)
for _ in range(5):
    g.NOW += 10; g.RunTickers()
lua.execute("LVL = 2"); g.Fire("PLAYER_LEVEL_UP", 2)
b = splits.runs["Player-B"]
check(abs(b.levels[2] - 50) < 1, f"B: level 2 at {b.levels[2]:.0f} s of play")
# the last few lines: the ding also brings the QoL reminders (trainer, talents) after this one
said = " / ".join(g.PRINTS[i] for i in range(max(1, len(g.PRINTS) - 3), len(g.PRINTS) + 1))
check("level 2 at" not in said, f"the time at a level isn't said in chat: the splits have it (below) ({said})")
# the table: the live row for level 3 on top, then level 2 - its own time 0:50 and total 0:50, green against A's 1:40
YR.ShowSplits(YR, True)
g.NOW += 1; g.RunTickers()
f = g.HeadstartSplitsFrame
row = lambda i: [f.rows[i][c].text for c in (1, 2, 3, 4)]
check("Level 3" in row(1)[0], f"live row: {row(1)}")
check(row(2)[0] == "|cff66ccffLevel 2|r" and row(2)[1] == "|cff40ff400:50|r" and row(2)[2] == "|cff40ff400:50|r"
      and row(2)[3] == "|cff40ff40-0:50|r", f"level 2 row, green: {row(2)}")
check(f.time.text.startswith("|cff66ccffTime:|r "), f"total time: {f.time.text}")
check(f.rows[2][5].text == "|cff40ff40-0:50|r", f"± level: level 2 alone was 50 s faster than A's: {f.rows[2][5].text}")
check(f.rows[0][5].text == "|cff999999± level|r", f"and its heading: {f.rows[0][5].text}")
xp_now = lua.eval("UnitXP('player')")
check(f.xph.text.endswith(f"   {xp_now}|cff999999 / 400|r"), f"XP/hr line ends with this level's XP of what it takes: {f.xph.text}")
lua.execute('''GUID = "Player-C"; XP = 900; LVL = 12''')
YR.StartSplits(YR)
g.Fire("TIME_PLAYED_MSG", 36000, 600)
c = splits.runs["Player-C"]
check(c is not None and c.elapsed == 36000 and c.levels[12] == 35400,
      "a levelled character is timed too: 10 h played, level 12 reached 10 min ago")
for _ in range(3):
    g.NOW += 10; g.RunTickers()
g.Fire("TIME_PLAYED_MSG", 36100, 700)
check(c.elapsed == 36100, "the server's /played wins over our own count (nothing lost to a crash)")
YR.ShowSplits(YR, False)
check(g.HeadstartSplitsFrame.hidden is True and g.YippRouteDB.showSplits is False, "splits can be turned off")
# The run to beat has a time for every level: a faster one first seen part-way (only a level-8 total)
# would leave every "vs best" cell empty.
lua.execute('''SAVED_RUNS = YippRouteDB.splits.runs
YippRouteDB.splits.runs = {
  partial = { name = "Late-Realm", levels = { [8] = 3485 }, elapsed = 9000 },
  full = { name = "Full-Realm", levels = { [1] = 0, [2] = 116, [3] = 506, [4] = 952, [5] = 1428, [6] = 1868, [7] = 2925, [8] = 3486 } },
  short = { name = "Short-Realm", levels = { [1] = 0, [2] = 100, [3] = 400 } } }''')
best = YR.SplitsBest()
check(best is not None and best.name == "Full-Realm", f"best run is the fully timed one, not a faster partial one: {best and best.name}")
# What to beat is the fastest at each level, not one run: a run that stopped at 11 was quicker to 10
lua.execute('''YippRouteDB.splits.runs = {
  far = { name = "Radaid", levels = { [1] = 0, [9] = 5000, [10] = 6137, [11] = 7000, [13] = 9000 } },
  quick = { name = "Munix", levels = { [1] = 0, [9] = 4800, [10] = 5337, [11] = 6900 } },
  skip = { name = "Missed a quest", noBest = true, levels = { [1] = 0, [10] = 100 } } }''')
fast = YR.SplitsFastest()
check(fast.levels[10] == 5337 and fast.levels[13] == 9000,
      f"level 10 against Munix's 5337, not the furthest run's 6137; 13 still Radaid's: {fast.levels[10]}, {fast.levels[13]}")
check(fast.segs[10] == 537 and fast.segs[11] == 863,
      f"± level: the fastest single level 9-10 (537) and 10-11 (Radaid's 863): {fast.segs[10]}, {fast.segs[11]}")
# Compare with: any run, your class, or your class and race (Dwarf and Gnome as one)
lua.execute('''YippRouteDB.splits.runs = {
  pal = { name = "Pal", class = "PALADIN", race = "Dwarf", levels = { [1] = 0, [10] = 6000 } },
  gnome = { name = "Gnome", class = "PALADIN", race = "Gnome", levels = { [1] = 0, [10] = 5900 } },
  rogue = { name = "Rogue", class = "ROGUE", race = "NightElf", levels = { [1] = 0, [10] = 4000 } },
  human = { name = "Human", class = "PALADIN", race = "Human", levels = { [1] = 0, [10] = 5000 } },
  old = { name = "Old", class = "PALADIN", levels = { [1] = 0, [10] = 3000 } } }
  UnitRace = function() return "Dwarf", "Dwarf" end''')
check(YR.SplitsFastest().levels[10] == 3000, "any run: the fastest of all (the default)")
g.YippRouteDB.splitsCompare = "class"
check(YR.SplitsFastest().levels[10] == 3000, "same class: the rogue is out, the old paladin run counts")
g.YippRouteDB.splitsCompare = "race"
check(YR.SplitsFastest().levels[10] == 5900, "class and race: a Gnome paladin counts for a Dwarf, a Human and an unplaced run don't")
# Class and start route: a Lean opener against Lean runs only, the route from the run (RestedXP's
# "01-06" or "1-6") or, for a run from before, from a routes addon's HeadstartRunRoutes
lua.execute('''YippRouteDB.splits.runs = {
  lean = { name = "Lean-Realm", class = "PALADIN", route = "01-06 Shadowglen (Lean)", levels = { [1] = 0, [5] = 1600 } },
  oldlean = { name = "OldLean-Realm", class = "PALADIN", levels = { [1] = 0, [5] = 1500 } },
  full = { name = "Full-Realm", class = "PALADIN", route = "1-6 Shadowglen (Launch)", levels = { [1] = 0, [5] = 1200 } },
  other = { name = "Rogue-Realm", class = "ROGUE", route = "1-6 Shadowglen (Lean)", levels = { [1] = 0, [5] = 1000 } } }
  HeadstartRunRoutes = { ["OldLean-Realm"] = "1-6 Shadowglen (Lean)" }
  KEPT_RXP, KEPT_LEVEL = RXP, UnitLevel
  RXP = { currentGuide = { name = "1-6 Shadowglen (Lean)" } }
  UnitLevel = function() return 3 end''')
g.YippRouteDB.splitsCompare = "route"
check(YR.SplitsFastest().levels[5] == 1500,
      "class and start route: a Lean run and an older one the routes addon names; not the Launch run, not another class")
lua.execute("RXP, UnitLevel, HeadstartRunRoutes = KEPT_RXP, KEPT_LEVEL, nil")
# One run I pick: that run alone, though faster ones of the same class are there (the stress test's run
# on launch day, against the beta runs copied along); the list names it and the pick keeps its log
g.YippRouteDB.splitsCompare, g.YippRouteDB.splitsPin = "pin", "lean"
check(YR.SplitsFastest().levels[5] == 1600, "one run picked: that run's times, not the faster ones")
run_list = YR.SplitsRunList()
labels = [run_list[i][2] for i in range(1, len(run_list) + 1)]
check(any("Lean" in l and "level 5" in l for l in labels) and len(labels) == 4, f"the runs to pick from: {labels}")
g.YippRouteDB.splitsPin = "gone"
check(YR.SplitsFastest() is None, "a picked run that is gone: nothing to compare with, no error")
g.YippRouteDB.splitsPin = None
g.YippRouteDB.splitsCompare = None
check(YR.SplitsStartInLog is not None, "the start route can be read from this character's own log (a run past 6)")
lua.execute("YippRouteDB.splits.runs = SAVED_RUNS")

lua.execute('GUID = "Player-A"; XP = 0')   # (the first character again, for what follows)
lua.execute("LVL = 1; function UnitLevel() return LVL end")   # (a level-1 character again, after the reward tests)
# the window builds
lua.execute("""SEEN_ICONS = {}
local F = getmetatable(CreateFrame())
local set = F.SetText
F.SetText = function(self, t)
    if type(t) == "string" and t:find("|T%d+:18") then SEEN_ICONS[#SEEN_ICONS + 1] = t end
    set(self, t)
end""")
YR.ToggleWindow(YR)
check(g.HeadstartWindow is not None and g.HeadstartWindow.hidden is False, "the window opens")
YR.ToggleWindow(YR, "settings")          # the settings page with the reward picker builds and fills
# a page built unseen (a search builds every page) starts nothing of its own: the swing timer's sample swings ran on
# your bars after a search, until the next fight (the review, 2026-10-21)
lua.execute("""local YR = HeadstartNS
    SWING_WAS, QOL_WAS = YR.SwingDB().on, YippRouteDB.qolOff
    YR.SwingDB().on, YippRouteDB.qolOff = true, nil
    local F = getmetatable(CreateFrame())
    rawset(F, "IsVisible", function() return false end)
    SAMPLES_BEFORE = YR.SwingPreviewing()
    YR.SettingsSearch("zzz")
    SAMPLES_UNSEEN = YR.SwingPreviewing()
    YR.SettingsSearch("")
    rawset(F, "IsVisible", nil)
    YR.SwingPreview(false)
    YR.SwingDB().on, YippRouteDB.qolOff = SWING_WAS, QOL_WAS""")
check(g.SAMPLES_BEFORE is False and g.SAMPLES_UNSEEN is False,
      f"a search builds the Combat bars page unseen: no sample swings on your bars ({g.SAMPLES_BEFORE}, {g.SAMPLES_UNSEEN})")
for key in ("camps", "group", "quests", "reminders", "trinkets", "xpbar", "character"):
    YR.ShowSettingsTab(YR, key)        # every page builds, and fills, without an error
YR.ShowSettingsTab(YR, "talents")         # (the talent window's page; talent builds are the Levelling tab's)
check(YR.WindowTab() == "interface", f"the Talent window page is on the Interface tab ({YR.WindowTab()})")
found = YR.SettingsSearch("talent build")
check(found is not None and len(found) >= 1 and found[1].key == "builds", "Talent builds is found by the settings search")
YR.SettingsGo(found[1])
check(YR.WindowTab() == "qol" and YR.WindowShowing("builds") and YR.SettingsSearching() is False,
      f"and picking it opens QoL's Talents page ({YR.WindowTab()})")
# Find a setting: by a word in its name or details, on any page; picking one opens its page
found = YR.SettingsSearch("durability")
labels = [found[i].label for i in range(1, len(found) + 1)] if found else []
check(any("Durability" in l for l in labels) and all(found[i].key for i in range(1, len(found) + 1)),
      f"the search finds Durability warning, and knows its page: {labels}")
_searching = YR.SettingsSearching()
YR.SettingsGo(found[1])
check(_searching is True and YR.SettingsSearching() is False and YR.SettingsLayout(found[1].key) is not None,
      "picking a result: the results go, and its page is there")
check(YR.SettingsSearch("") is None, "an empty search shows the page again")
# a tab at the top clears a search, as a page in the menu does (the review, 2026-10-21: QoL and Interface are one page,
# and the results stood over the other tab's)
YR.SettingsSearch("durability")
_searching = YR.SettingsSearching()
_tab = YR.TourTarget("interface")
_tab.scripts.OnClick(_tab)
check(_searching is True and YR.SettingsSearching() is False and YR.WindowTab() == "interface",
      f"searching on QoL, the Interface tab picked: its page, not the results ({YR.WindowTab()})")
check(len(YR.SettingsSearch("zzqqxx") or []) == 0, "nothing matches: an empty list, no error")
# A feature that is off is its head alone: its options are of no use while it is (the quiet ledger, 2026-10-21)
lua.execute("""local F = getmetatable(CreateFrame()) F.SetAlpha = function(self, a) self.alpha = a end""")
def _rows_shown(page, card):
    return [e.row.hidden is not True for e in YR.SettingsIndex().values() if e.key == page and not e.card and e.of and e.of.title == card]
g.YippRouteDB.questItems, g.YippRouteDB.cardsOpen = False, None
YR.ShowSettingsTab(YR, "quests")
YR.RefreshWindow(YR)
_shut = _rows_shown("quests", "Quest item buttons")
_V = YR.SettingsLayout("quests")
_qi = [cd for cd in _V.cards.values() if cd.title == "Quest item buttons"][0]
_qi.head.scripts.OnMouseUp(_qi.head)          # a click on its row
_open = _rows_shown("quests", "Quest item buttons")
_quiet = all(e.row.alpha == 0.45 for e in YR.SettingsIndex().values() if e.key == "quests" and not e.card and e.of and e.of.title == "Quest item buttons")
g.YippRouteDB.questItems = True
YR.RefreshWindow(YR)
_awake = all(e.row.alpha == 1 for e in YR.SettingsIndex().values() if e.key == "quests" and not e.card and e.of and e.of.title == "Quest item buttons")
check(len(_shut) > 0 and not any(_shut) and all(_open) and _quiet and _awake and g.YippRouteDB.cardsOpen["quests:Quest item buttons"] is True,
      f"Quest item buttons: its settings shut to begin with; a click on its row opens them - quiet while it is off, awake on - and that is kept ({len(_shut)})")
_qi.head.scripts.OnMouseUp(_qi.head)
check(not any(_rows_shown("quests", "Quest item buttons")) and g.YippRouteDB.cardsOpen["quests:Quest item buttons"] is None, "clicked again: shut")
g.YippRouteDB.questItems = None
YR.RefreshWindow(YR)
# A card whose feature is several settings has one main switch: off puts them to off and keeps them, on puts them
# back as they were - the first time, a start of its own (the owner, 2026-10-20: "everything can be switched on
# and off, each with its own main switch")
_kept = lua.eval("""(function()
    local M, out = HeadstartNS.CardMasters(), {}
    local inv = M.invites
    YippRouteDB.acceptInvites, YippRouteDB.whisperInvite, YippRouteDB.kept, YippRouteDB.cardOn = "anyone", "off", nil, nil
    if not inv[1]() then out[#out + 1] = "invites read as off with one of them on" end
    inv[2](false)
    if inv[1]() or YippRouteDB.acceptInvites ~= "off" then out[#out + 1] = "off: not off" end
    inv[2](true)
    if not inv[1]() or YippRouteDB.acceptInvites ~= "anyone" or YippRouteDB.whisperInvite ~= "off" then
        out[#out + 1] = "on again: not as it was (" .. tostring(YippRouteDB.acceptInvites) .. ")"
    end
    YippRouteDB.acceptInvites, YippRouteDB.whisperInvite, YippRouteDB.kept, YippRouteDB.cardOn = nil, nil, nil, nil
    inv[2](true)
    if YippRouteDB.acceptInvites ~= "friends" or YippRouteDB.whisperInvite ~= "friends" then out[#out + 1] = "first time on: no start" end
    inv[2](false)
    local ws = M.windowScale
    YippRouteDB.windowScale, YippRouteDB.kept, YippRouteDB.cardOn = nil, nil, nil
    ws[2](true)
    if not ws[1]() then out[#out + 1] = "window scale on, with nothing to change yet: reads off" end
    ws[2](false)
    if ws[1]() then out[#out + 1] = "window scale off: reads on" end
    YippRouteDB.acceptInvites, YippRouteDB.whisperInvite, YippRouteDB.kept, YippRouteDB.cardOn = nil, nil, nil, nil
    return table.concat(out, "; ") end)()""")
check(_kept == "", f"a card of several settings: off keeps them, on puts them back, the first time a start of its own ({_kept})")
# the features stand on All features in the order of their cards on the page - within a group
_order = {}
for e in YR.SettingsIndex().values():
    _order.setdefault(e.key, {"top": [], "cards": []})["cards" if e.card else "top"].append(e.label)
_feats = {}
for group in YR.HomeFeatures().values():
    for i in range(2, len(list(group.values())) + 1):
        f = group[i]
        if f.get and f.set and not f.plain and f.section != "On this page":
            _feats.setdefault((group[1], f.page), []).append(f.section)
_wrong = []
for (_group, page), sections in _feats.items():
    cards = [c for c in _order.get(page, {}).get("cards", []) if c in sections]
    seen = []
    for sec in sections:
        if sec not in seen:
            seen.append(sec)
    if cards and seen != cards:
        _wrong.append((page, seen, cards))
check(not _wrong, f"on every page the top switches are in the order of their cards: {_wrong}")
# the card of a feature that is off stands under the cards of the ones that are on
# One column, the cards in their place whether on or off (the quiet ledger: they moved under the ones that were on,
# and stood side by side)
def _heads_at(page):
    """{ card: (top, x) } of a page's cards as they stand."""
    return {e.of.title: (e.of.top + (e.of.shift or 0), e.of.x or 0) for e in YR.SettingsIndex().values()
            if e.key == page and e.card and e.of and e.label == e.of.title}
_sw = YR.SwingDB()
_was = (_sw.on, _sw.health, _sw.power, _sw.cast)
_sw.on, _sw.health, _sw.power, _sw.cast = True, None, None, None
YR.ShowSettingsTab(YR, "swing")
YR.RefreshWindow(YR)
_h1 = _heads_at("swing")
_sw.on, _sw.health = False, True
YR.RefreshWindow(YR)
_h2 = _heads_at("swing")
_order = lambda h: sorted(h, key=lambda k: -h[k][0])
check(_order(_h1) == _order(_h2) == ["Swing timer", "Health and power bars", "Cast bar"] and all(x == 0 for _, x in _h2.values()),
      f"Combat bars: one column, the cards in their own order whether on or off ({_order(_h2)})")
_L = YR.SettingsLayout("swing")
def _packed(L):
    """Every card right under the one before it: its top on that one's bottom edge (a card that is off: its head)."""
    cards = sorted(L.cards.values(), key=lambda cd: -(cd.top + (cd.shift or 0)))
    for a, b in zip(cards, cards[1:]):
        if b.top + (b.shift or 0) != a.top + (a.shift or 0) - (54 if a.shut else a.height):
            return False
    return True
check(_packed(_L), "one list: each card right under the one before it")
_health = [cd for cd in _L.cards.values() if cd.title == "Health and power bars"][0]
_health.head.scripts.OnMouseUp(_health.head)
_shut = {cd.title: cd.shut for cd in _L.cards.values()}
check(_shut == {"Swing timer": True, "Health and power bars": False, "Cast bar": True} and not any(_rows_shown("swing", "Swing timer"))
      and all(_rows_shown("swing", "Health and power bars")) and _packed(_L),
      f"one card opened: its settings under it, the cards under it moved down to make room ({_shut})")
_health.head.scripts.OnMouseUp(_health.head)
_sw.on, _sw.health, _sw.power, _sw.cast = _was
YR.RefreshWindow(YR)
# a feature's switch is in the head of its own card (a block of switches at the top of the page sent you looking)
_idx = [e for e in YR.SettingsIndex().values() if e.key == "trinkets"]
check(not any(e.label == "On this page" for e in _idx) and any(e.card and e.label == "Trinket buttons" for e in _idx),
      "no block of switches at the top of a page: each card has its own")
# Nothing folds by hand, and a page whose features are on has every setting in sight
_sw.on, _sw.cast = True, None
g.YippRouteDB.cardsOpen = None
YR.ShowSettingsTab(YR, "swing")
YR.RefreshWindow(YR)
_L = YR.SettingsLayout("swing")
_cast = [cd for cd in _L.cards.values() if cd.title == "Cast bar"][0]
_shut_before = not any(_rows_shown("swing", "Cast bar"))
_cast.frame.switch.scripts.OnClick(_cast.frame.switch)          # the cast bar switched on: its settings open
check(_shut_before and YR.SwingDB().cast is True and all(_rows_shown("swing", "Cast bar")) and len(_rows_shown("swing", "Cast bar")) >= 3
      and _packed(_L), f"a feature switched on: its settings open, to be seen as it starts ({len(_rows_shown('swing', 'Cast bar'))})")
found = YR.SettingsSearch("range text")
YR.SettingsGo(found[1])
check(found[1].row.hidden is not True and YR.SettingsSearching() is False, "the search leads to a setting of a feature that is on")
_sw.on, _sw.cast = _was[0], _was[3]
YR.SettingsSearch("")
YR.RefreshWindow(YR)
# Pixel-exact controls: at 2560 x 1440 and the game's own UI scale (0.64) a point is 1.2 screen pixels - the switch is
# then 48 x 24 pixels drawn from that size in its strip, the knob 20, the checkbox 22 (the owner, 2026-10-21: "feels so
# low resolution"). The strip's layout in Style.lua is read back from the TGA make_controls.py drew.
lua.execute("""
KEPT_PU = PixelUtil
PIXELS = 1440
PixelUtil = { GetPixelToUIUnitFactor = function() return 768 / PIXELS end }
local F = getmetatable(CreateFrame())
F.GetEffectiveScale = function() return 0.64 end
F.SetTexCoord = function(self, ...) self.tc = { ... } end
F.SetTexture = function(self, t) self.tex = t end
F.SetSize = function(self, w, h) self.w, self.h = w, h end
F.CreateTexture = function(self) local t = setmetatable({ ev = {} }, F) TEXTURES[#TEXTURES + 1] = t return t end
function PIXEL_CONTROLS()
    TEXTURES = {}
    local S = HeadstartNS.Style
    local sw = S.Switch(CreateFrame(), function() return true end, function() end)
    local ck = S.Check(CreateFrame(), function() return true end, function() end)
    return sw, TEXTURES[1], TEXTURES[2], ck, TEXTURES[3], TEXTURES[4], TEXTURES[5]
end
""")
_sw_b, _track, _knob, _ck_b, _line, _fill, _tick = lua.eval("{ PIXEL_CONTROLS() }").values()
_art = "Interface\\AddOns\\Headstart\\art\\"
def _strip_at(tex, name, size, wide, cw, ch, lo, edge=True):
    y = sum(k + 2 for k in range(lo, size))
    tc = list(tex.tc.values())
    ok = tex.tex == _art + name and all(abs(a - b) < 1e-9 for a, b in zip(tc, (0, size * wide / cw, y / ch, (y + size) / ch)))
    try:
        from PIL import Image
        img = Image.open(os.path.join(ROOT, "art", name + ".tga")).getchannel("A")
        row = lambda r: max(img.getpixel((x, r)) for x in range(cw))
        ok = ok and row(y - 1) == 0 and row(y + size) == 0 and max(row(r) for r in range(y, y + size)) > 0
        ok = ok and (not edge or (row(y) > 0 and row(y + size - 1) > 0))     # (a box or a pill: edge to edge)
    except ImportError:
        pass
    return ok
check(_strip_at(_track, "px_pill", 24, 2, 128, 1024, 16) and _strip_at(_knob, "px_knob", 20, 1, 64, 1024, 10)
      and round(_sw_b.w * 1.2, 6) == 48 and round(_sw_b.h * 1.2, 6) == 24 and round(_knob.w * 1.2, 6) == 20,
      f"1.2 pixels to a point: the switch 48 x 24 pixels and its knob 20, each its own size of its strip ({_sw_b.w}, {_knob.w})")
check(_strip_at(_line, "px_box_line", 22, 1, 64, 1024, 14) and _strip_at(_fill, "px_box_fill", 22, 1, 64, 1024, 14)
      and _strip_at(_tick, "px_tick", 22, 1, 64, 1024, 14, False) and round(_ck_b.w * 1.2, 6) == 22,
      f"and the checkbox 22 pixels ({_ck_b.w})")
lua.execute("PIXELS = 3800")       # (5.9 pixels to a point: no strip that size)
_sw_b, _track, _knob, _ck_b, _line, _fill, _tick = lua.eval("{ PIXEL_CONTROLS() }").values()
check(_track.tex == _art + "pill" and _knob.tex == _art + "knob" and _sw_b.w == 40 and _ck_b.w == 18 and _line.tex == _art + "box_line",
      "far more pixels to a point than the strips have: the large textures, 40 x 20 and 18")
lua.execute("""
PixelUtil = KEPT_PU
local F = getmetatable(CreateFrame())
F.GetEffectiveScale, F.SetTexCoord, F.SetTexture, F.SetSize, F.CreateTexture = nil, nil, nil, nil, nil
""")
# /hs journey: with nothing after it (the window), and a made-up journey at a level
for _words, _want in (("journey", None), ("journey test", "Level 50"), ("journey test 60", "Level 60"), ("journey test 999", "Level 60")):
    g.SlashCmdList.HEADSTART(_words)
    _unit = g.HeadstartJourneyWindow.unit.text
    check(g.HeadstartJourneyWindow.hidden is False and (_want is None or _want in _unit), f"/hs {_words}: the window, {_want or 'your own journey'} ({_unit})")
g.HeadstartJourneyWindow.Hide(g.HeadstartJourneyWindow)
# The beta's banner at the top of All features: there in a test client, hidden for a week when asked,
# never on the live game
YR.ShowSettingsTab(YR, "home")
check(YR.BetaClient() is False and g.HeadstartBetaBanner is not None and g.HeadstartBetaBanner.hidden is True,
      "the live game: no banner about the beta's settings")
lua.execute("function IsBetaBuild() return true end")
YR.RefreshWindow(YR)
check(YR.BetaClient() is True and g.HeadstartBetaBanner.hidden is False, "a beta client: the banner says its settings stay in the beta")
lua.execute("IsBetaBuild = nil KEPT_REALM = GetRealmName GetRealmName = function() return 'Classic Beta PvP 2' end")
check(YR.BetaClient() is True, "and a realm with Beta in its name says the same where the game doesn't")
lua.execute("GetRealmName = KEPT_REALM function IsBetaBuild() return true end YippRouteDB.betaNoteUntil = time() + 7 * 86400")
YR.RefreshWindow(YR)
check(g.HeadstartBetaBanner.hidden is True, "Hide for a week: gone for now")
lua.execute("YippRouteDB.betaNoteUntil = time() - 1")
YR.RefreshWindow(YR)
check(g.HeadstartBetaBanner.hidden is False, "and back when the week is over: it is about something still to do")
lua.execute("IsBetaBuild = nil YippRouteDB.betaNoteUntil = nil")
YR.RefreshWindow(YR)
# /headstart transfer: the window to move your settings with, and what this account's settings are as a text
g.SlashCmdList.HEADSTART("transfer")
_text = YR.TransferExport()
_back = lua.eval("function(t) local d, why = HeadstartNS.TransferRead(t) return { d = d, why = why } end")(_text)
check(g.HeadstartTransferWindow is not None and g.HeadstartTransferWindow.hidden is False and _text.startswith("HEADSTART-SETTINGS 1")
      and _back.d is not None and _back.d.settings > 3 and _back.d.db.runs is None,
      f"/headstart transfer: the window, and this account's settings written and read back ({len(_text)} letters, {_back.why})")
g.HeadstartTransferWindow.Hide(g.HeadstartTransferWindow)
YR.ShowSettingsTab(YR, "quests")
_G = YR.SettingsLayout("quests")
_wm = [cd for cd in _G.cards.values() if cd.title == "World marker"][0]
_G.SetOpen(_wm, True)
_open = _G.lift
_G.SetOpen(_wm, False)
_lift = _G.lift
check(_lift > _open and _G.tail is not None, f"what a page keeps under its cards comes up as a card above it shuts ({_open} to {_lift})")
check(True, "settings page with reward settings opens")
# the trainer data (New at your trainer, the bar planner) lists what a trainer teaches: Sinister Strike from its second
# rank (level 6), no talent's own ranks
_ts = open(os.path.join(ROOT, "Data", "TrainerSpells.lua"), encoding="utf-8").read()
_rogue = _ts[_ts.index("    ROGUE = function()"):_ts.index("    SHAMAN = function()")]
check('{ 1757, 6, "Sinister Strike", 2,' in _rogue and "Fist Weapon Specialization" not in _rogue and '"Stealth", 1,' in _rogue,
      "trainer data: a rogue is taught Sinister Strike 2 at level 6 and Stealth, and no rank of a talent")
_priest = _ts[_ts.index("    PRIEST = function()"):_ts.index("    ROGUE = function()")]
_hunter = _ts[_ts.index("    HUNTER = function()"):_ts.index("    MAGE = function()")]
check('"Holy Nova", 1,' not in _priest and '"Holy Nova", 2,' in _priest and _hunter.count('"Immolation Trap", 1,') == 1 and '"Bite"' not in _hunter,
      "trainer data: no rank that comes with a talent point (Holy Nova 1), one spell a rank (Immolation Trap), no pet abilities")
# a rank's two spells share a name: the one you learn costs something, whichever ID is lower (a rank that listed the
# effect's ID could never be known, so it was "new at your trainer" for good)
check('{ 14302, 26, "Immolation Trap", 2,' in _hunter and '{ 13813, 34, "Explosive Trap", 1,' in _hunter
      and '{ 19261, 20, "Touch of Weakness", 2,' in _priest,
      "trainer data: a trap's rank is the trap, not the effect that goes off (Immolation Trap 2, Explosive Trap 1, Touch of Weakness 2)")
# the QoL tab: the campfire icon, the flight timer, and the reward picker with a hand-picked reward listed
YR.RewardSettings(YR).chosen[123] = lua.eval('{ item = 1, name = "Sturdy Boots", title = "A Test Quest" }')
YR.ShowSettingsTab(YR, "quests")
check(YR.WindowTab() == "qol" and YR.SettingsLayout("quests") is not None,
      "the Quests page, the reward picker's, opens with a hand-picked reward on file")
YR.RewardSettings(YR).chosen[123] = None
# every page of the settings menu opens and refreshes (an old tab name still finds its page)
for key in ("camps", "group", "reminders", "character", "qol"):
    YR.ShowSettingsTab(YR, key)
check(True, "every settings page opens")
# three tabs: QoL, Interface and Character setup (the fourth, Routes, went with the routes on 2026-11-18)
check(YR.TourTarget("levelling") is None and YR.TourTarget("setup") is not None and YR.TourTarget("interface") is not None
      and not any(s.at in ("levelling", "automation") for s in YR.TourSteps().values())
      and YR.WherePageShown is None and YR.LibraryShown is None and YR.RouteSettingsLayout is None,
      "three tabs - QoL, Interface, Character setup - and nothing of the Routes tab left, in the window or the tour")
# Talents (QoL, Levelling): the trees and the order by level of the build in view; its switch follows that build here
YR.ToggleWindow(YR, "builds")
check(YR.WindowTab() == "qol" and YR.SettingsMenuGroups()["builds"] == "Levelling", "Talents is a QoL page, in the Levelling group")
_b = YR.BuildsShown()
_kept_build = g.YippSetupCharDB and g.YippSetupCharDB.talentBuild
YR.TalentFollow(None)
YR.RefreshWindow(YR)
_b.follow.scripts.OnClick(_b.follow)
_followed = YR.TalentFollowed()
check(_b.cells > 0 and _b.rows > 0 and _followed is not None and _followed.key == YR.BuildsShown().key,
      f"Talents: {_b.cells} talents on the trees, {_b.rows} lines by level; switched on, the build in view is followed")
YR.TalentFollow(_kept_build)
# ... your own build on the page: a click on a first-row talent adds a point, a right-click takes it off
_b.pick("own")
YR.RefreshWindow(YR)
_b = YR.BuildsShown()
_first = next((node for node, n in YR.TalentTrees[_b["class"]].nodes.items() if n[4] == 1 and n[6] is None), None)
_cell = _b.byNode[_first]
_cell.scripts.OnClick(_cell, "LeftButton")
_after = YR.BuildsShown()
_n1 = len(YR.TalentOwn(_b["class"]).points)
_cell.scripts.OnClick(_cell, "RightButton")
_n0 = len(YR.TalentOwn(_b["class"]).points)
check(_b.own is True and _b.clear.IsShown(_b.clear) and not _b.notice.IsShown(_b.notice) and _n1 == 1 and _after.rows == 1 and _n0 == 0,
      f"Talents, your own build: a click adds a point and it is in the order by level, a right-click takes it off ({_n1}, {_after.rows}, {_n0})")
_b.pick(YR.TalentBuildsOf(_b["class"])[1].key)
# One-pixel lines: at 1.2 pixels to a point, a border's edge is 1/1.2 of a point
lua.execute("""
KEPT_PU = PixelUtil
PixelUtil = { GetPixelToUIUnitFactor = function() return 768 / 1440 end }
local F = getmetatable(CreateFrame())
F.GetEffectiveScale = function() return 0.64 end
F.SetHeight = function(self, h) self.h = h end
F.SetWidth = function(self, w) self.w = w end
HAIR = HeadstartNS.Style.Border(CreateFrame())
PixelUtil = KEPT_PU
F.GetEffectiveScale, F.SetHeight, F.SetWidth = nil, nil, nil""")
check(abs(g.HAIR[1].h * 1.2 - 1) < 1e-9 and abs(g.HAIR[3].w * 1.2 - 1) < 1e-9, f"a border's edge is one screen pixel ({g.HAIR[1].h})")
# the menu's pages by their names, old ones included (the skins and the talent window had their own)
for key in ("start", "xpbar", "swing", "chat", "windows", "main", "rxpskin", "dmgskin", "skins", "talentwin"):
    YR.ShowSettingsTab(YR, key)
check(True, "Chat, Bars & windows, the two skins and the pages' old names open")
check(lua.eval('HeadstartNS.WindowTab()') == "interface", "the old names of the merged pages (the skins, the camps) open their page"
      " - the talent window's on the Interface tab")
for key, tab in (("home", "qol"), ("quests", "qol"), ("group", "qol"), ("general", "qol"), ("xpbar", "interface"), ("swing", "interface"),
                 ("windows", "interface"), ("talents", "interface"), ("skins", "interface"), ("invites", "qol"), ("talentwin", "interface")):
    YR.ShowSettingsTab(YR, key)
    check(YR.WindowTab() == tab, f"{key} opens on the {tab} tab ({YR.WindowTab()})")
found = YR.SettingsSearch("micro menu")
check(found is not None and len(found) >= 1 and all(found[i].key == "windows" for i in range(1, len(found) + 1)),
      "the bag bar and micro menu are on Bars & windows")
# a feature is found by the name a player would type, and by words that aren't in its name
for words, page in (("altoholic", "alts"), ("campfire", "journey"), ("flight timer", "journey"), ("dps details", "skins"),
                    ("skip cinematic", "general"), ("minimap button", "general"), ("accent colour", "general")):
    found = YR.SettingsSearch(words)
    check(found is not None and len(found) >= 1 and found[1].key == page, f"searching \"{words}\" finds the {page} page")
# All features: the first page, a card for everything, each leading to a section that is there
YR.ShowSettingsTab(YR, "home")
YR.SettingsSearch("")
missing = lua.eval("""(function()
    local YR = HeadstartNS
    local have, out = {}, {}
    for _, e in ipairs(YR.SettingsIndex()) do if e.card then have[e.key .. "/" .. e.label] = true end end
    for _, group in ipairs(YR.HomeFeatures()) do
        for i = 2, #group do
            local f = group[i]
            if not f.go and not have[f.page .. "/" .. f.section] then out[#out + 1] = f.name end
            if f.get then
                local was = f.get() and true or false
                f.set(not was)
                if (f.get() and true or false) == was then out[#out + 1] = f.name .. " switch" end
                f.set(was)
            elseif type(f.state()) ~= "string" then out[#out + 1] = f.name .. " state" end
        end
    end
    return table.concat(out, ", ") end)()""")
check(missing == "", f"every card on All features opens a section that exists, and its switch works ({missing})")
# its groups fold to their heading, say how many are on, and stay as you left them (the owner, 2026-10-20: "should
# there be some collapse here too?")
g.YippRouteDB.homeFolded = None
YR.RefreshWindow(YR)
_heads = list(YR.HomeHeads().values())
_auto = [h for h in _heads if h.name == "Levelling"][0]
_cards = list(_auto.cards.values())
_open = not _auto.shut and all(c.hidden is not True for c in _cards) and " of " in str(_auto.count.text)
_auto.fn(_auto)
_shut = _auto.shut is True and all(c.hidden is True for c in _cards) and g.YippRouteDB.homeFolded.Levelling is True
_auto.fn(_auto)
check(_open and _shut and not _auto.shut and all(c.hidden is not True for c in _cards) and g.YippRouteDB.homeFolded.Levelling is None,
      f"All features: a group starts open, a click on its heading folds it (remembered), again opens it ({_auto.count.text})")
# the boat timer: off as Headstart comes; on, at Ratchet's dock, it shows the boat there and when it leaves
check(not YR.Option("boatTimer"), "the boat timer starts off")
lua.execute("""KEPT_POS = UnitPosition
    local d = HeadstartNS.BoatData.ratchetBB.docks[2]
    function UnitPosition() return d[4], d[3], 0, d[2] end
    YippRouteDB.boatTimer = true
    HeadstartNS.BoatTimerApply()""")
_hud = g.HeadstartBoatTimer
check(_hud is not None and _hud.hidden is not True, "on, at Ratchet's dock: the timer shows the boat there")
lua.execute("YippRouteDB.boatTimer = nil HeadstartNS.BoatTimerApply() UnitPosition = KEPT_POS")
check(_hud.hidden is True, "and off again: gone")
# and the boats on the world map: each where it is, while the map is open
lua.execute("""
    WorldMapFrame = CreateFrame("Frame", "WorldMapFrame")
    WorldMapFrame.hidden = false
    BOAT_CANVAS = CreateFrame("Frame")
    function WorldMapFrame:GetMapID() return 1414 end
    function WorldMapFrame:GetCanvas() return BOAT_CANVAS end
    function WorldMapFrame:GetCanvasScale() return 1 end
    -- the map canvas's data providers, as the game keeps them
    MapCanvasDataProviderMixin = MapCanvasDataProviderMixin or {}
    CreateFromMixins = CreateFromMixins or function(...)
        local t = {}
        for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end
        return t
    end
    BOAT_PROVIDERS, BOAT_UPDATES = {}, {}
    function WorldMapFrame:AddDataProvider(p) BOAT_PROVIDERS[p] = true end
    function WorldMapFrame:RemoveDataProvider(p) p:RemoveAllData() BOAT_PROVIDERS[p] = nil end
    function WorldMapFrame:RegisterDataProviderOnUpdate(p) BOAT_UPDATES[p] = true end
    function WorldMapFrame:UnregisterDataProviderOnUpdate(p) BOAT_UPDATES[p] = nil end
    -- (a tenth of a second on at each frame's call: the map's every-frame call is looked at ten times a second)
    function BOAT_CALL(method) if method == 'OnUpdate' then NOW = NOW + 0.1 end for p in pairs(BOAT_PROVIDERS) do p[method](p) end end
    function BOAT_COUNT(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    C_Map = C_Map or {}
    KEPT_MAPPOS = C_Map.GetMapPosFromWorldPos
    BOAT_AT = 0.5
    C_Map.GetMapPosFromWorldPos = function(c, v, id)
        if id ~= 1414 then return id, { GetXY = function() return 1.5, 1.5 end } end
        return id, { GetXY = function() return BOAT_AT, 0.5 end }
    end
    CreateVector2D = CreateVector2D or function(x, y) return { x = x, y = y } end
    YippRouteDB.boatTimer = true
    HeadstartNS.BoatTimerApply()
    BOAT_CALL("OnShow")""")
check(YR.BoatMapPins() == 5,
      f"the boats on the world map: an Alliance player's four and Ratchet's, no zeppelins ({YR.BoatMapPins()})")
# (the other side's too was a setting until 2026-10-21: one still saved shows nothing more)
lua.execute("YippRouteDB.boatMapOther = true BOAT_CALL('OnUpdate')")
check(YR.BoatMapPins() == 5, f"an old 'the other side's too' saved: still your own side's ({YR.BoatMapPins()})")
lua.execute("YippRouteDB.boatMapOther = nil BOAT_CALL('OnUpdate')")
lua.execute("UnitFactionGroup = function() return 'Horde' end BOAT_CALL('OnUpdate')")
check(YR.BoatMapPins() == 4, f"a Horde player's: the three zeppelins and Ratchet's, no Alliance boats ({YR.BoatMapPins()})")
lua.execute("UnitFactionGroup = function() return 'Alliance' end BOAT_CALL('OnUpdate')")
check(lua.eval("BOAT_COUNT(BOAT_PROVIDERS) == 1 and BOAT_COUNT(BOAT_UPDATES) == 1"),
      "kept on the map as the game keeps its own icons: a data provider, run every frame the map is open")
# the map turned to a zone with no boat on it: gone at once, not on a timer
lua.execute("function WorldMapFrame:GetMapID() return 1411 end BOAT_CALL('OnMapChanged')")
check(YR.BoatMapPins() == 0, "the map turned to a map without them: gone at once")
lua.execute("function WorldMapFrame:GetMapID() return 1414 end BOAT_CALL('OnMapChanged')")
check(YR.BoatMapPins() == 5, "and back: there at once")
# a frame later the boats have moved on, and the pins with them
lua.execute("""local p = HeadstartNS.BoatMapPinFor("ratchetBB")
    function p:SetPoint(_, _, _, x) self.px = x end
    BOAT_CALL("OnUpdate") BOAT_X0 = p.px
    BOAT_AT = 0.6 BOAT_CALL("OnUpdate") BOAT_X1 = p.px""")
_x0, _x1 = lua.eval("BOAT_X0"), lua.eval("BOAT_X1")
check(_x0 is not None and _x1 is not None and _x1 > _x0, f"the next frame: moved along with the boat ({_x0} -> {_x1})")
# the map calls every frame; the boats are placed ten times a second (the performance audit, 2026-10-20)
lua.execute("""local p = HeadstartNS.BoatMapPinFor("ratchetBB")
    BOAT_PLACED = 0 function p:SetPoint(_, _, _, x) self.px = x BOAT_PLACED = BOAT_PLACED + 1 end
    for i = 1, 6 do BOAT_AT = 0.6 + i * 0.01 for p in pairs(BOAT_PROVIDERS) do p.OnUpdate(p) end NOW = NOW + 0.02 end""")
check(1 <= g.BOAT_PLACED <= 2, f"six frames in a tenth of a second: the boat placed once or twice, not six times ({g.BOAT_PLACED})")
# how big: grows as the map comes closer (zoomed in, or a zone rather than its continent), within bounds
lua.execute("""C_Map.GetMapWorldSize = function(id) return id == 1414 and 36800 or 5300, 1 end
    BOAT_SCALE = 1
    function WorldMapFrame:GetCanvasScale() return BOAT_SCALE end
    function BOAT_CANVAS:GetWidth() return 1002 end
    local p = HeadstartNS.BoatMapPinFor("ratchetBB")
    local function OnScreen() BOAT_CALL("OnCanvasScaleChanged") return p.size * BOAT_SCALE end
    BOAT_S1 = OnScreen()
    BOAT_SCALE = 3 BOAT_S2 = OnScreen()
    BOAT_SCALE = 1000 BOAT_S3 = OnScreen()
    BOAT_SCALE = 0.001 BOAT_S4 = OnScreen()
    BOAT_SCALE = 1""")
_s = [lua.eval(f"BOAT_S{i}") for i in range(1, 5)]
check(_s[1] > _s[0], f"zoomed in: bigger on screen, not smaller ({_s[0]:.1f} -> {_s[1]:.1f})")
check(abs(_s[2] - 80) < 0.01 and abs(_s[3] - 32) < 0.01, f"and never past a hand nor too small to see ({_s[2]:.1f}, {_s[3]:.1f})")
lua.execute("BOAT_CANVAS.GetWidth = nil BOAT_CALL('OnUpdate') C_Map.GetMapWorldSize = nil")
lua.execute("YippRouteDB.boatMap = false HeadstartNS.BoatTimerApply()")
check(YR.BoatMapPins() == 0, "On the world map switched off: none")
check(lua.eval("BOAT_COUNT(BOAT_PROVIDERS) == 0 and BOAT_COUNT(BOAT_UPDATES) == 0"),
      "and taken off the map: nothing run while it is off")
lua.execute("YippRouteDB.boatMap = nil YippRouteDB.boatTimer = nil HeadstartNS.BoatTimerApply() C_Map.GetMapPosFromWorldPos = KEPT_MAPPOS")
check(YR.BoatMapPins() == 0, "the boat timer off: none")
# Which combat bars show is each character's own; one that hasn't chosen starts from its class's last choice
lua.execute("""KEPT_CHARDB, KEPT_CLASS = YippSetupCharDB, UnitClass
    YippRouteDB.swingClass = nil
    UnitClass = function() return "Warrior", "WARRIOR", 1 end
    YippSetupCharDB = {}
    local s = HeadstartNS.SwingDB() s.on, s.power, s.cast = true, true, false
    WARRIOR_CHAR = YippSetupCharDB
    YippSetupCharDB = {}                                         -- another warrior, never chosen
    W2_ON, W2_POWER = HeadstartNS.SwingOwn("on"), HeadstartNS.SwingOwn("power")
    UnitClass = function() return "Mage", "MAGE" end
    YippSetupCharDB = {}                                         -- a mage, never chosen
    MAGE_ON = HeadstartNS.SwingOwn("on")
    local m = HeadstartNS.SwingDB() m.on, m.power = false, false
    YippSetupCharDB = WARRIOR_CHAR UnitClass = function() return "Warrior", "WARRIOR" end
    BACK_ON, BACK_POWER = HeadstartNS.SwingDB().on, HeadstartNS.SwingOwn("power")
    RAW_ON = rawget(YippRouteDB.swing, "on")""")
check(g.WARRIOR_CHAR.combatBars is not None and g.WARRIOR_CHAR.combatBars.on is True and g.RAW_ON is None,
      "the combat bars a character turns on are its own, not the account's")
check(g.W2_ON is True and g.W2_POWER is True, "another warrior that hasn't chosen: starts with the last warrior's choice")
check(g.MAGE_ON == lua.eval("YippRouteDB.swingShared and YippRouteDB.swingShared.on"),
      "a mage, no mage having chosen: starts from what the account had before")
check(g.BACK_ON is True and g.BACK_POWER is True, "and the mage turning them off leaves the warrior's as they were")
lua.execute("YippSetupCharDB, UnitClass = KEPT_CHARDB, KEPT_CLASS")

# World marker: the map pin in the world - the game works the spot out (its navigation region), Headstart draws on it
lua.execute("""KEPT_RXP_WP = RXP
    KEPT_MAP_WP = {}
    for k, v in pairs(C_Map or {}) do KEPT_MAP_WP[k] = v end
    WP = { set = nil, tracked = false, sets = 0 }
    NAV_REGION = CreateFrame("Frame") NAV_ON = false
    C_Navigation = { GetFrame = function() return NAV_ON and NAV_REGION or nil end, GetDistance = function() return 275.97 end,
        HasValidScreenPosition = function() return true end, WasClampedToScreen = function() return false end,
        GetTargetState = function() return 2 end }
    C_Map = C_Map or {}
    C_Map.SetUserWaypoint = function(p) WP.set = p WP.sets = WP.sets + 1 return true end
    C_Map.GetUserWaypoint = function() return WP.set end
    C_Map.ClearUserWaypoint = function() WP.set = nil end
    C_Map.CanSetUserWaypointOnMap = function() return true end
    C_Map.GetBestMapForUnit = function() return 1429 end
    C_Map.GetMapInfo = function() return { name = "Elwynn Forest" } end
    WP.quest = 0
    C_SuperTrack = { SetSuperTrackedUserWaypoint = function(on) WP.tracked = on end, IsSuperTrackingUserWaypoint = function() return WP.tracked end,
        SetSuperTrackedQuestID = function(q) WP.quest = q if q ~= 0 then WP.tracked = false WP.pin = nil end end,
        GetSuperTrackedQuestID = function() return WP.quest end,
        SetSuperTrackedMapPin = function(t, id) WP.pin = { t, id } WP.quest = 0 WP.tracked = false end,
        GetSuperTrackedMapPin = function() if WP.pin then return WP.pin[1], WP.pin[2] end end,
        ClearSuperTrackedMapPin = function() WP.pin = nil end,
        GetHighestPrioritySuperTrackingType = function() if WP.quest ~= 0 then return 0 end if WP.pin then return 6 end
            if WP.tracked then return 1 end return nil end }
    KEPT_ENUM_WP = Enum Enum = Enum or {} KEPT_STT_WP, KEPT_STMP_WP = Enum.SuperTrackingType, Enum.SuperTrackingMapPinType
    Enum.SuperTrackingType = { Quest = 0, UserWaypoint = 1, Corpse = 2, MapPin = 6 }
    Enum.SuperTrackingMapPinType = { AreaPOI = 0, QuestOffer = 1 }
    -- (as the game's: the map, a 2D position, and the height if given)
    UiMapPoint = { CreateFromCoordinates = function(map, x, y, z) return { uiMapID = map, position = { x = x, y = y }, z = z } end }""")
check(not YR.WorldMarkerShown(), "the world marker starts off: nothing drawn")
g.SlashCmdList.HEADSTART("way 45 62")
check(g.WP.set is not None and g.WP.set.uiMapID == 1429 and abs(g.WP.set.position.x - 0.45) < 1e-9 and abs(g.WP.set.position.y - 0.62) < 1e-9 and g.WP.tracked is True,
      "/headstart way 45 62: a map pin there, in the zone you're in, and tracked")
lua.execute("YippRouteDB.waypoint = true NAV_ON = true HeadstartNS.ApplyParts()")
check(YR.WorldMarkerShown() and "276 yd" in YR.WorldMarkerText(), f"turned on: the marker on the game's spot for it, with how far ({YR.WorldMarkerText()})")
lua.execute("""local m = HeadstartWorldMarker
    function m:SetAlpha(a) self.al = a end
    local near = C_Navigation.GetDistance
    C_Navigation.GetDistance = function() return 450 end m.fn(m, 1) WM_FAR = HeadstartNS.WorldMarkerGoal()
    C_Navigation.GetDistance = near
    YippRouteDB.waypointRange = 200 m.fn(m, 1) WM_NEAR = HeadstartNS.WorldMarkerGoal()        -- (a range of its own was a setting until 2026-10-21)
    YippRouteDB.waypointRange = nil""")
# a pin put on the map comes untracked (the map's own code): tracked here, a moment later
lua.execute("""KEPT_HAS_WP = C_Map.HasUserWaypoint C_Map.HasUserWaypoint = function() return WP.set ~= nil end
    KEPT_AFTER_WP = C_Timer.After C_Timer.After = function(_, fn) fn() end
    KEPT_MAPFRAME_WP = WorldMapFrame WorldMapFrame = nil              -- (the map shut)
    WP.tracked = false Fire('USER_WAYPOINT_UPDATED') WM_TRACKED = WP.tracked
    C_Map.HasUserWaypoint, C_Timer.After, WorldMapFrame = KEPT_HAS_WP, KEPT_AFTER_WP, KEPT_MAPFRAME_WP""")
check(g.WM_TRACKED is True, "a pin put with Ctrl+click on the map (untracked by the map): tracked, so the marker has a spot")
# one look for every spot: no beam, the mark over the spot (over a quest's "?"), the same in a jump
lua.execute("""local m = HeadstartWorldMarker
    WM_HAS_BEAM = rawget(m, 'beam') ~= nil
    WP.quest = 179 Fire('SUPER_TRACKING_CHANGED') m.fn(m, 1) WM_QUEST_MARK = m.mark:IsShown()
    WP.quest = 0 WP.tracked = true Fire('SUPER_TRACKING_CHANGED') m.fn(m, 1) WM_PIN_MARK = m.mark:IsShown()""")
check(not g.WM_HAS_BEAM and g.WM_QUEST_MARK is True and g.WM_PIN_MARK is True,
      "no beam: a quest's spot and a map pin's both a mark over the spot")
check(g.WM_FAR == 0 and g.WM_NEAR == 1 and YR.WorldMarkerRange() == 400,
      f"farther off than 400 yards: nothing drawn; within it (276 yards, an old range of 200 saved): drawn ({g.WM_FAR}, {g.WM_NEAR})")
lua.execute("WP.sets = 0 HeadstartWorldMarker.fn(HeadstartWorldMarker, 1)")
check(g.WP.sets == 0, "looking at the marker sets no pin (a height given to one was not used by the game)")
lua.execute("NAV_ON = false Fire('NAVIGATION_FRAME_DESTROYED')")
check(not YR.WorldMarkerShown(), "the game's spot gone (pin reached or taken away): the marker too")
lua.execute("NAV_ON = true Fire('NAVIGATION_FRAME_CREATED', NAV_REGION)")
check(YR.WorldMarkerShown(), "a new one: there again")
# the game's own marker (showInGameNavigation, Wowhead 2026-11-19): one mark on the spot - ours stays away while the
# game's is on; the Marker choice switches, and the setting goes back as it was when the world marker goes off
lua.execute("""KEPT_CVAR_WP = C_CVar
    CV = { showInGameNavigation = '0' }
    C_CVar = { GetCVarBool = function(n) return CV[n] == '1' end, SetCVar = function(n, v) CV[n] = tostring(v) return true end }
    local m = HeadstartWorldMarker
    m.fn(m, 1) WM_OURS = HeadstartNS.WorldMarkerGoal()
    CV.showInGameNavigation = '1' m.fn(m, 1) WM_THEIRS = HeadstartNS.WorldMarkerGoal()
    CV.showInGameNavigation = '0' YippRouteDB.navWas = nil
    WM_PICK = HeadstartNS.WorldMarkerUseGame(true) WM_SET, WM_WAS = CV.showInGameNavigation, YippRouteDB.navWas
    m.fn(m, 1) WM_GAME_GOAL = HeadstartNS.WorldMarkerGoal()
    YippRouteDB.waypoint = false HeadstartNS.ApplyParts()
    WM_BACK, WM_WAS2 = CV.showInGameNavigation, YippRouteDB.navWas
    YippRouteDB.waypoint = true HeadstartNS.ApplyParts()
    WM_AGAIN = CV.showInGameNavigation
    HeadstartNS.WorldMarkerUseGame(false) WM_OURS_AGAIN = CV.showInGameNavigation
    YippRouteDB.waypoint = false HeadstartNS.ApplyParts() YippRouteDB.waypoint = true HeadstartNS.ApplyParts()
    C_CVar = KEPT_CVAR_WP""")
check(g.WM_OURS == 1 and g.WM_THEIRS == 0, f"the game's own marker on: ours draws nothing, one mark on the spot ({g.WM_OURS}, {g.WM_THEIRS})")
check(g.WM_PICK is True and g.WM_SET == '1' and g.WM_WAS == '0' and g.WM_GAME_GOAL == 0 and g.YippRouteDB.waypointLook is None,
      "Marker: the game's - its setting on, what it was kept, ours away")
check(g.WM_BACK == '0' and g.WM_WAS2 is None and g.WM_AGAIN == '1' and g.WM_OURS_AGAIN == '0',
      f"the world marker off: the setting as it was; on again: the game's again; Headstart's picked: off ({g.WM_BACK}, {g.WM_AGAIN}, {g.WM_OURS_AGAIN})")
g.SlashCmdList.HEADSTART("way")
check(g.WP.set is None, "/headstart way alone: the pin taken away")
# following RestedXP's arrow: the pin on its step's spot, set again only when that moves
lua.execute("""RXP = { arrowFrame = { element = { zone = 1429, x = 40, y = 60 } } }
    function RXP.UpdateGotoSteps() end function RXP.UpdateMap() end
    YippRouteDB.waypointRXP = true HeadstartNS.ApplyParts()""")
check(g.WP.set is not None and abs(g.WP.set.position.x - 0.40) < 1e-9 and abs(g.WP.set.position.y - 0.60) < 1e-9, "Follow RestedXP's arrow: the pin on the arrow's spot")
lua.execute("WP.sets = 0 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 0, "RestedXP looking again at the same spot: not set again")
lua.execute("RXP.arrowFrame.element = { zone = 1429, x = 52, y = 47 } HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.52) < 1e-9, "the next step's spot: moved there")
# a step at an NPC is a pin like any other, RestedXP's spot (the owner, 2026-10-20: one thing, the same every time -
# the game's own spot for a quest came and went near the NPC and around a hand-in)
lua.execute("""KEPT_LOG_WP, KEPT_LOGIDX_WP, KEPT_AFTER_FOLLOW = LOG, C_QuestLog.GetLogIndexForQuestID, C_Timer.After
    LOG = { { 179, true } }
    C_QuestLog.GetLogIndexForQuestID = function(id) for i, q in ipairs(LOG) do if q[1] == id then return i end end return nil end
    local step = { elements = {} }
    step.elements[1] = { tag = "turnin", questId = 179, step = step }
    step.elements[2] = { tag = "accept", questId = 18, step = step }
    RXP.arrowFrame.element = { zone = 1429, x = 30, y = 70, step = step }
    WP.sets = 0 HOOKS.UpdateGotoSteps()""")
check(g.WP.quest == 0 and g.WP.pin is None and g.WP.sets == 1 and abs(g.WP.set.position.x - 0.30) < 1e-9,
      "a step that hands in and takes quests: RestedXP's spot as a map pin, nothing else tracked")
# the game took the pin away: on the way, put back (at most every three seconds); at the spot, arrived
lua.execute("""KEPT_POS_FOLLOW = UnitPosition function UnitPosition() return 0, 0, 0, 1 end      -- you at (0, 0)
    local e = RXP.arrowFrame.element e.wx, e.wy, e.instance = 200, 0, 1                         -- 200 yards on
    KEPT_HAS_FOLLOW = C_Map.HasUserWaypoint C_Map.HasUserWaypoint = function() return WP.set ~= nil end
    WP.set = nil WP.sets = 0 NOW = NOW + 10 HOOKS.UpdateGotoSteps()""")
check(g.WP.sets == 1 and g.WP.set is not None, "the game took the pin away on the way (200 yards off): put back")
lua.execute("WP.set = nil WP.sets = 0 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 0, "and not again within three seconds")
lua.execute("RXP.arrowFrame.element.wx = 5 WP.set = nil WP.sets = 0 NOW = NOW + 10 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 0, "taken away at the spot (5 yards off): you've arrived, it stays away")
lua.execute("""C_Map.HasUserWaypoint = KEPT_HAS_FOLLOW
    RXP.arrowFrame.element = { zone = 1429, x = 38, y = 78, step = { elements = {} } } WP.sets = 0 HOOKS.UpdateGotoSteps()""")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.38) < 1e-9, "the next step: its pin")
# a hearth step (RestedXP's .hs, "Hearth to Dolanaar"): no marker - the step before's pin taken away (the owner,
# 2026-10-16: a mark 200 yards off on a hearth step, "only confusing")
lua.execute("""KEPT_RXPC = RXPCData RXPCData = { currentStep = 2 }
    RXP.currentGuide = { steps = { { elements = {} }, { elements = { { tag = "hs", text = "Hearth to Dolanaar" } } } } }
    WP.sets = 0 HOOKS.UpdateGotoSteps()""")
check(g.WP.set is None and g.WP.sets == 0 and g.WP.pin is None and g.WP.quest == 0,
      "a hearth step: no marker, the step before's pin taken away")
lua.execute("WP.sets = 0 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 0 and g.WP.set is None, "and nothing put up again while it lasts")
lua.execute("RXPCData.currentStep = 1 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.38) < 1e-9, "hearthed, on the next step: its pin")
# where RestedXP has no spot, its arrow still holds the step before's: nothing shown (the owner, 2026-10-19: "the
# wrong place - I think I'm going one place and should be going another")
lua.execute("RXP.hideArrow = true WP.sets = 0 HOOKS.UpdateGotoSteps()")
check(g.WP.set is None and g.WP.sets == 0, "RestedXP hides its arrow (an .xp step, an instance): nothing shown, the pin taken away")
lua.execute("RXP.hideArrow = false HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.38) < 1e-9, "its arrow back: the pin back")
lua.execute("RXP.arrowFrame.element.completed = true WP.sets = 0 HOOKS.UpdateGotoSteps()")
check(g.WP.set is not None and g.WP.sets == 0,
      "its spot ticked off while its step goes on (come within RestedXP's radius of the NPC): the pin stays")
lua.execute("RXP.arrowFrame.element.step.completed = true HOOKS.UpdateGotoSteps()")
check(g.WP.set is None and g.WP.sets == 0, "the step done too (the arrow still holds it): nothing shown")
lua.execute("RXP.arrowFrame.element.completed = nil RXP.arrowFrame.element.step.completed = nil HOOKS.UpdateGotoSteps()")
# RestedXP tracks the arrow step's quest itself (a hand-in): the pin is shown again over it; a quest you track
# yourself (of no step of the arrow's) is left alone (the log, 2026-10-20: the marker jumped between the two)
lua.execute("""local step = RXP.arrowFrame.element.step
    step.elements = { { tag = "turnin", questId = 179, step = step } }
    KEPT_HAS_GUARD = C_Map.HasUserWaypoint C_Map.HasUserWaypoint = function() return WP.set ~= nil end
    NOW = NOW + 10 WP.tracked = false WP.quest = 179 Fire('SUPER_TRACKING_CHANGED')""")
check(g.WP.tracked is True, "RestedXP tracked the step's quest: the pin shown again")
lua.execute("NOW = NOW + 10 WP.tracked = false WP.quest = 4161 Fire('SUPER_TRACKING_CHANGED')")
check(g.WP.tracked is False, "a quest of no step of the arrow's (yours): left as it is")
lua.execute("WP.quest = 0 WP.tracked = true C_Map.HasUserWaypoint = KEPT_HAS_GUARD")
notes = YR.WorldMarkerNotes()
texts = [str(notes[i]) for i in range(1, len(notes) + 1)]
check(len(texts) <= 15 and any("hides its arrow" in t for t in texts) and any("the pin shown again" in t for t in texts)
      and any("a map pin where RestedXP points" in t for t in texts), f"/headstart way log: what was chosen and why, the last 15 ({texts[-3:]})")
g.SlashCmdList.HEADSTART("way log")
# the pin on the NPC where the game has it near RestedXP's spot: a quest to take (its giver on the world map), a
# quest that is done (where it is handed in); far off, RestedXP's spot (the owner, 2026-10-20: "the marker is far
# from the NPC")
lua.execute("""KEPT_QL, KEPT_SIZE, KEPT_ONMAP, KEPT_READY = C_QuestLine, C_Map.GetMapWorldSize, C_QuestLog.GetQuestsOnMap, C_QuestLog.ReadyForTurnIn
    GIVER = { x = 0.385, y = 0.785 }
    C_QuestLine = { GetQuestLineInfo = function(q, map) if q == 500 and map == 1429 then return GIVER end end }
    C_Map.GetMapWorldSize = function() return 4000, 4000 end
    local step = RXP.arrowFrame.element.step
    step.elements = { { tag = "accept", questId = 500, step = step } }
    NOW = NOW + 10 WP.sets = 0 RXP.arrowFrame.element.x = 38.01 HOOKS.UpdateGotoSteps()""")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.385) < 1e-9 and abs(g.WP.set.position.y - 0.785) < 1e-9,
      "a quest to take, its giver 28 yards from RestedXP's spot: the pin on the giver")
lua.execute("GIVER = { x = 0.45, y = 0.785 } NOW = NOW + 10 WP.sets = 0 RXP.arrowFrame.element.x = 38.02 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.3802) < 1e-9,
      "its giver 280 yards off (another of that name, or the guide means a spot on the way): RestedXP's spot")
lua.execute("""local step = RXP.arrowFrame.element.step
    step.elements = { { tag = "turnin", questId = 179, step = step } }
    READY = false
    C_QuestLog.ReadyForTurnIn = function(q) return READY end
    C_QuestLog.GetQuestsOnMap = function(map) return { { questID = 179, x = 0.379, y = 0.781 } } end
    NOW = NOW + 10 WP.sets = 0 RXP.arrowFrame.element.x = 38.03 HOOKS.UpdateGotoSteps()""")
check(abs(g.WP.set.position.x - 0.3803) < 1e-9, "a hand-in not done yet (its spot on the map is the objective): RestedXP's spot")
lua.execute("READY = true NOW = NOW + 10 WP.sets = 0 RXP.arrowFrame.element.x = 38.04 HOOKS.UpdateGotoSteps()")
check(g.WP.sets == 1 and abs(g.WP.set.position.x - 0.379) < 1e-9, "a hand-in that is done: the pin where the game has it handed in")
notes = YR.WorldMarkerNotes()
check("as the game has it" in str(notes[len(notes)]), f"and the log says so ({notes[len(notes)]})")
lua.execute("""C_QuestLine, C_Map.GetMapWorldSize, C_QuestLog.GetQuestsOnMap, C_QuestLog.ReadyForTurnIn = KEPT_QL, KEPT_SIZE, KEPT_ONMAP, KEPT_READY
    RXP.arrowFrame.element.x = 38 RXP.arrowFrame.element.step.elements = {} NOW = NOW + 10 HOOKS.UpdateGotoSteps()""")
# under the mouse the mark says what it stands for: the step's NPC and quests (the owner, 2026-10-20)
lua.execute("""TIP = {} GameTooltip = { SetOwner = function() end, AddLine = function(_, t) TIP[#TIP + 1] = t end, Show = function() end, Hide = function() end }
    KEPT_TITLE = C_QuestLog.GetTitleForQuestID C_QuestLog.GetTitleForQuestID = function(q) if q == 500 then return "Report to Goldshire" end end
    local step = { elements = {} }                  -- (a step of its own: RestedXP's steps don't change their lines)
    step.elements = { { targets = { "Marshal Dughan::240" } }, { tag = "accept", questId = 500, step = step }, { tag = "turnin", questId = 501, step = step } }
    KEPT_STEP_WM = RXP.arrowFrame.element.step RXP.arrowFrame.element.step = step
    NOW = NOW + 10 RXP.arrowFrame.element.x = 38.05 HOOKS.UpdateGotoSteps()
    KEPT_HAS_TIP = C_Map.HasUserWaypoint C_Map.HasUserWaypoint = function() return WP.set ~= nil end""")
YR.WorldMarkerTip()
tip = [str(g.TIP[i]) for i in range(1, len(g.TIP) + 1)]
check(len(tip) >= 3 and tip[0] == "Marshal Dughan" and "Take: Report to Goldshire" in tip[1] and "Hand in:" in tip[2],
      f"under the mouse: the step's NPC, the quest to take there by name, the one to hand in ({tip})")
check(lua.eval("rawget(HeadstartWorldMarker, 'hit')") is None and lua.eval("rawget(HeadstartWorldMarker, 'mouse')") is not True,
      "the mark takes no mouse: nothing of it stands between the mouse and the NPC (the owner: \"in the way of clicking the NPC\")")
# the NPC's own tooltip says it instead - unless Quests on NPC tooltips is on (it says it, marked route)
lua.execute("""TIP = {} KEPT_GT_WM = GameTooltip
    GameTooltip = { AddLine = function(_, t) TIP[#TIP + 1] = t end, Show = function() end,
        GetUnit = function() return "Marshal Dughan", "mouseover" end }
    KEPT_GUID_TIP, KEPT_ISPLAYER_TIP = UnitGUID, UnitIsPlayer
    function UnitGUID(u) if u == "mouseover" then return "Creature-0-1-2-3-240-0001" end return KEPT_GUID_TIP and KEPT_GUID_TIP(u) end
    function UnitIsPlayer(u) if u == "mouseover" then return false end return KEPT_ISPLAYER_TIP and KEPT_ISPLAYER_TIP(u) end
    KEPT_QT_WM = YippRouteDB.questTips YippRouteDB.questTips = false""")
YR.WorldMarkerUnitTip(g.GameTooltip)
tip = [str(g.TIP[i]) for i in range(1, len(g.TIP) + 1)]
check(len(tip) == 2 and "Take: Report to Goldshire" in tip[0] and "Hand in:" in tip[1],
      f"over the step's NPC itself: its tooltip has the quest to take there and the one to hand in, no second name ({tip})")
lua.execute("TIP = {} YippRouteDB.questTips = true")
YR.WorldMarkerUnitTip(g.GameTooltip)
check(len(g.TIP) == 0, "with Quests on NPC tooltips on: nothing added (it says it already, marked route)")
lua.execute("""TIP = {} YippRouteDB.questTips = false GameTooltip.GetUnit = function() return "Someone", "mouseover" end
    function UnitGUID(u) if u == "mouseover" then return "Creature-0-1-2-3-999-0001" end return KEPT_GUID_TIP and KEPT_GUID_TIP(u) end""")
YR.WorldMarkerUnitTip(g.GameTooltip)
check(len(g.TIP) == 0, "another NPC: its tooltip as it is")
lua.execute("""GameTooltip, UnitGUID, UnitIsPlayer = KEPT_GT_WM, KEPT_GUID_TIP, KEPT_ISPLAYER_TIP
    YippRouteDB.questTips = KEPT_QT_WM""")
# the step's NPC with a nameplate on the screen: the marker over the plate - right over its "?" - and it stays there
# as the game takes the pin away at the NPC (the owner, 2026-10-20)
lua.execute("""PLATE240 = CreateFrame("Frame") function PLATE240:IsVisible() return true end
    KEPT_NP = C_NamePlate C_NamePlate = { GetNamePlateForUnit = function(u) if u == "nameplate5" then return PLATE240 end end,
        GetNamePlates = function() return {} end }
    KEPT_GUID_WM, KEPT_ISPLAYER_WM = UnitGUID, UnitIsPlayer
    function UnitGUID(u) if u == "nameplate5" then return "Creature-0-1-2-3-240-0001" end return KEPT_GUID_WM and KEPT_GUID_WM(u) end
    function UnitIsPlayer(u) if u == "nameplate5" then return false end return KEPT_ISPLAYER_WM and KEPT_ISPLAYER_WM(u) end
    Fire('NAME_PLATE_UNIT_ADDED', 'nameplate5')""")
check(lua.eval("HeadstartNS.WorldMarkerOnPlate() == PLATE240") and YR.WorldMarkerShown(),
      "the step's NPC's nameplate comes: the marker over it (right over its quest icon)")
# Glimmer lights that NPC: the marker out of the way, and a moment after (the owner, 2026-10-22)
lua.execute("""KEPT_LIT = HeadstartNS.GlimmerLitGiver LIT = false function HeadstartNS.GlimmerLitGiver() return LIT, false, LIT and PLATE240 or nil end
    local guid, isPlayer = UnitGUID, UnitIsPlayer
    function UnitGUID(u) if u == "softinteract" then return "Creature-0-1-2-3-240-0001" end return guid(u) end
    function UnitIsPlayer(u) if u == "softinteract" then return false end return isPlayer(u) end""")
_before = YR.WorldMarkerHeldBack()
lua.execute("LIT = true")
_lit = YR.WorldMarkerHeldBack()
lua.execute("LIT = false NOW = NOW + 1")
_moment = YR.WorldMarkerHeldBack()
lua.execute("NOW = NOW + 1")
_after = YR.WorldMarkerHeldBack()
check(not _before and _lit and _moment and not _after,
      f"Glimmer lights the step's NPC: the marker out of the way, a moment more after, then back ({_before}, {_lit}, {_moment}, {_after})")
# and seen from the marker itself: its plate is the interact key's target's, Glimmer lighting givers - though Glimmer's
# own answer says not lit (as in the game, 2026-10-22)
lua.execute("""NOW = NOW + 5 SOFT = true KEPT_LIGHTS = HeadstartNS.GlimmerLightsGivers function HeadstartNS.GlimmerLightsGivers() return true end
    local gp = C_NamePlate.GetNamePlateForUnit KEPT_GP = gp
    C_NamePlate.GetNamePlateForUnit = function(u) if u == "softinteract" and SOFT then return PLATE240 end return gp(u) end""")
_seen = YR.WorldMarkerHeldBack()
lua.execute("SOFT = false NOW = NOW + 5")
_gone = YR.WorldMarkerHeldBack()
check(_seen and not _gone, f"its plate the interact target's, givers lit: out of the way, though Glimmer says not lit ({_seen}, {_gone})")
lua.execute("C_NamePlate.GetNamePlateForUnit = KEPT_GP HeadstartNS.GlimmerLightsGivers = KEPT_LIGHTS")
_now = str(YR.WorldMarkerNow())
check(_now.startswith("now: marker shown") and "the step's NPC has one true" in _now,
      f"/headstart way log says how it stands now, against Glimmer's light ({_now[:90]})")
lua.execute("HeadstartNS.GlimmerLitGiver = KEPT_LIT")
lua.execute("NAV_ON = false Fire('NAVIGATION_FRAME_DESTROYED')")
check(YR.WorldMarkerShown() and lua.eval("HeadstartNS.WorldMarkerOnPlate() == PLATE240"),
      "the game takes the pin away at the NPC: the marker stays over it")
lua.execute("Fire('NAME_PLATE_UNIT_REMOVED', 'nameplate5')")
check(not YR.WorldMarkerShown() and YR.WorldMarkerOnPlate() is None, "its plate gone, and no pin: nothing")
lua.execute("""NAV_ON = true Fire('NAVIGATION_FRAME_CREATED', NAV_REGION)
    C_NamePlate, UnitGUID, UnitIsPlayer = KEPT_NP, KEPT_GUID_WM, KEPT_ISPLAYER_WM""")
lua.execute("""C_QuestLog.GetTitleForQuestID = KEPT_TITLE C_Map.HasUserWaypoint = KEPT_HAS_TIP
    RXP.arrowFrame.element.x = 38 RXP.arrowFrame.element.step = KEPT_STEP_WM RXP.arrowFrame.element.step.elements = {}
    NOW = NOW + 10 HOOKS.UpdateGotoSteps()""")
# the taint log: what Headstart did to the action bars, with when (as BugGrabber keeps its errors); a burst is one
# line, counted; the last 40 kept (the owner, 2026-10-20: an "action blocked" on the bars, and nothing to tell why)
lua.execute("""KEPT_TAINT = YippRouteDB.taintLog YippRouteDB.taintLog = nil KEPT_TIME = time function time() return CLOCK_T end
    CLOCK_T = 1000 for _ = 1, 3 do HeadstartNS.TaintNoted("put an action on the bars") end
    CLOCK_T = 1100 HeadstartNS.TaintNoted("changed the bars the old way")
    TL = YippRouteDB.taintLog TL1, TL2 = TL[1], TL[2]""")
check(len(g.TL) == 2 and g.TL1.n == 3 and g.TL1.at == 1000 and g.TL2.at == 1100 and g.TL2.n is None,
      "the taint log: a burst of three in ten seconds is one line, counted; another thing later its own, each with when")
lua.execute("for i = 1, 45 do CLOCK_T = 2000 + i * 20 HeadstartNS.TaintNoted('thing ' .. i) end TLN = #YippRouteDB.taintLog")
check(g.TLN == 40, f"at most 40 kept ({g.TLN})")
lua.execute("YippRouteDB.taintLog = KEPT_TAINT time = KEPT_TIME")
kept = g.YippRouteDB.markerLog
kept = [str(kept[i]) for i in range(1, len(kept) + 1)] if kept else []
check(len(kept) >= len(texts) and any("hides its arrow" in t for t in kept) and any("the game shows the way to" in t for t in kept),
      f"and kept in the saved file, with when it showed and hid ({len(kept)} lines, at most 200)")
lua.execute("RXPCData = KEPT_RXPC RXP.currentGuide = nil UnitPosition = KEPT_POS_FOLLOW")
lua.execute("""LOG, C_QuestLog.GetLogIndexForQuestID, C_Timer.After = KEPT_LOG_WP, KEPT_LOGIDX_WP, KEPT_AFTER_FOLLOW
    YippRouteDB.waypointRXP = nil YippRouteDB.waypoint = nil NAV_ON = false HeadstartNS.ApplyParts()
    Enum.SuperTrackingType, Enum.SuperTrackingMapPinType = KEPT_STT_WP, KEPT_STMP_WP Enum = KEPT_ENUM_WP
    RXP = KEPT_RXP_WP
    for _, k in ipairs({ "SetUserWaypoint", "ClearUserWaypoint", "CanSetUserWaypointOnMap", "GetBestMapForUnit", "GetMapInfo" }) do
        C_Map[k] = KEPT_MAP_WP[k]
    end""")
check(not YR.WorldMarkerShown(), "turned off: nothing drawn")

# Put back everything Headstart changed (General page, Character setup, /headstart putback): asked first, and
# answered, quality of life and Character setup go off (each feature puts back its own as it goes)
lua.execute("""PUTBACK_ASKED = nil KEPT_SHOW = StaticPopup_Show
    StaticPopup_Show = function(w, ...) if w == "HEADSTART_PUTBACK" then PUTBACK_ASKED = w end if KEPT_SHOW then return KEPT_SHOW(w, ...) end end
    YippSetupCharDB = YippSetupCharDB or {} KEPT_FIRST = YippSetupCharDB.first YippSetupCharDB.first = nil
    KEPT_SETUPON = YippRouteDB.setupOn YippRouteDB.setupOn = true""")
g.SlashCmdList.HEADSTART("putback")
check(g.PUTBACK_ASKED == "HEADSTART_PUTBACK" and YR.QoLOn(), "/headstart putback: asked first, nothing changed yet")
lua.execute("StaticPopupDialogs.HEADSTART_PUTBACK.OnAccept()")
check(not YR.QoLOn() and not YR.SetupOn(), "answered: quality of life and Character setup off")
lua.execute("""HeadstartNS.SetQoLOn(true) YippRouteDB.setupOn = KEPT_SETUPON YippSetupCharDB.first = KEPT_FIRST
    StaticPopup_Show = KEPT_SHOW""")
# /headstart boats: the list of every boat and zeppelin, a button each (a tool to measure them for a timetable)
g.SlashCmdList.HEADSTART("boats")
check(g.HeadstartBoats is not None and g.HeadstartBoats.hidden is not True, "/headstart boats: the list of boats and zeppelins opens")
g.SlashCmdList.HEADSTART("boats")
check(g.HeadstartBoats.hidden is True, "and shuts again")
# one grouping for All features and the menu: every card stands in the group its page is in
wrong = lua.eval("""(function()
    local YR, out = HeadstartNS, {}
    local of = YR.SettingsMenuGroups()
    for _, group in ipairs(YR.HomeFeatures()) do
        for i = 2, #group do
            local f = group[i]
            if f.page and of[f.page] ~= group[1] then out[#out + 1] = f.name .. " (" .. tostring(of[f.page]) .. ")" end
        end
    end
    return table.concat(out, ", ") end)()""")
check(wrong == "", f"All features and the menu have one grouping: every card stands in its page's group ({wrong})")
# the tour over the window: every hint finds the part it points at, and the window stays on All features for
# the ones on the QoL tab
missing = lua.eval("""(function()
    local YR, out = HeadstartNS, {}
    for i, st in ipairs(YR.TourSteps()) do
        if st.at and not YR.TourTarget(st.at) then out[#out + 1] = st.at end
    end
    return table.concat(out, ", ") end)()""")
check(missing == "", f"the tour: every hint has the part of the window it points at ({missing})")
YR.WelcomeShow()
lua.execute("local b = HeadstartTour.next for i = 1, #HeadstartNS.TourSteps() - 1 do b.fn(b) end")   # (to the last hint)
check(g.HeadstartTour.title.text == "Quality of life" and YR.WindowTab() == "qol", "the tour runs through in the window, on the QoL tab")
lua.execute("local b = HeadstartTour.next b.fn(b)")
check(g.HeadstartTour.hidden, "and is gone at Done")
# The first login's card (Welcome.lua; Core.lua puts it up), against the real window: Show me around opens it on
# All features with the tour; Set up this character turns Character setup on and opens its tab.
_kept_welcome = (g.YippRouteDB.welcome, g.YippRouteDB.welcomeSeen, g.YippRouteDB.setupOn)
lua.execute("YippRouteDB.welcome, YippRouteDB.welcomeSeen = true, nil HeadstartWindow:Hide()")
YR.WelcomeCard()
lua.execute("local b = HeadstartWelcomeCard.tour b.fn(b)")
check(g.HeadstartWelcomeCard.hidden and not g.HeadstartTour.hidden and YR.WindowShowing("home") and g.YippRouteDB.welcomeSeen,
      "the first login's card: Show me around - the window on All features, with the tour")
lua.execute("local b = HeadstartTour.skip b.fn(b) HeadstartWindow:Hide()")
lua.execute("YippRouteDB.welcome, YippRouteDB.welcomeSeen = true, nil")
YR.WelcomeCard()
lua.execute("local b = HeadstartWelcomeCard.setup b.fn(b)")
check(g.HeadstartWelcomeCard.hidden and g.YippRouteDB.setupOn is True and YR.WindowPage() == "setup"
      and not g.HeadstartWindow.hidden and g.YippRouteDB.welcomeSeen,
      f"and Set up this character - Character setup on, its tab open ({YR.WindowPage()})")
g.YippRouteDB.welcome, g.YippRouteDB.welcomeSeen, g.YippRouteDB.setupOn = _kept_welcome
# the news on the first page names cards that exist; the XP bar's samples; the accents
news_missing = lua.eval("""(function()
    local YR = HeadstartNS
    local _, news = YR.HomeNews()
    local have, out = {}, {}
    for _, group in ipairs(YR.HomeFeatures()) do for i = 2, #group do have[group[i].name] = true end end
    for name in pairs(news) do if not have[name] then out[#out + 1] = name end end
    return table.concat(out, ", ") end)()""")
check(news_missing == "", f"every card under New in this version is a feature there is ({news_missing})")
accents = lua.eval("""(function()
    local S = HeadstartNS.Style
    local accent, out = S.C.accent, {}
    for _, a in ipairs(S.ACCENTS) do
        local got = S.Theme(a[1])
        if got ~= a[1] or S.C.accent ~= accent or type(S.C.accent[1]) ~= "number" then out[#out + 1] = a[1] end
    end
    if S.Theme("nonsense") ~= "ember" then out[#out + 1] = "unknown name" end
    S.Theme("ember")
    return table.concat(out, ", ") end)()""")
check(accents == "", f"every accent sets the look's colours in place, and an unknown one is Ember ({accents})")
# Layout that can be worked out without the game: the menu ends inside the window, the words on a card
# and in a card's head fit the room they have (11px narrow type is about 5.2px a letter, 13px about 6.2)
bottom, room = YR.SettingsMenuFits()
check(bottom is not None and bottom <= room - 4, f"the menu's last row ends inside the window ({bottom} of {room})")
tight = lua.eval("""(function()
    local YR, out = HeadstartNS, {}
    local w = math.floor((1140 - 210 - 40 - 16) / 3)
    for _, group in ipairs(YR.HomeFeatures()) do
        for i = 2, #group do
            local f = group[i]
            if #f.name * 6.2 > w - 46 - 62 then out[#out + 1] = f.name end
            if #f.desc * 5.2 > 2 * (w - 56) then out[#out + 1] = f.name .. " (line)" end
        end
    end
    for _, e in ipairs(YR.SettingsIndex()) do
        -- a card's head: icon, name, note, then "N changed - Reset" and the switch
        if e.card and 44 + #e.label * 6.8 + 10 + #(e.tip or "") * 5.2 > 680 - 170 then out[#out + 1] = e.label .. " (note)" end
    end
    return table.concat(out, ", ") end)()""")
check(tight == "", f"every card's name, line and note fits its room ({tight})")
contrast = lua.eval("""(function()
    local S, out = HeadstartNS.Style, {}
    local function Lum(c)
        local function f(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
        return 0.2126 * f(c[1]) + 0.7152 * f(c[2]) + 0.0722 * f(c[3])
    end
    local function Ratio(a, b) local x, y = Lum(a), Lum(b) if x < y then x, y = y, x end return (x + 0.05) / (y + 0.05) end
    for _, a in ipairs(S.ACCENTS) do
        if a[3] then
            S.Theme(a[1])
            if Ratio(S.C.onAccent, S.C.accent) < 4.5 then out[#out + 1] = a[1] .. " button text" end
            if Ratio(S.C.accent, S.C.card) < 3 then out[#out + 1] = a[1] .. " on a card" end
            if Ratio(S.C.text, S.C.card) < 7 or Ratio(S.C.muted, S.C.card) < 3 then out[#out + 1] = a[1] .. " text" end
        end
    end
    S.Theme("ember")
    return table.concat(out, ", ") end)()""")
check(contrast == "", f"text on the accent, the accent on a card and the text colours are readable in every look ({contrast})")
found = YR.SettingsSearch("button strip")
check(found is not None and len(found) == 1 and found[1].key == "chat", "the chat's buttons are on Chat")
found = YR.SettingsSearch("battle.net whispers")
check(found is not None and len(found) == 1 and found[1].key == "chat", "and so is the whisper sound")
YR.SettingsSearch("")
# a menu with a button on each line (the speaker on the whisper sounds): it acts on that line's value
# without picking it, and a line can go without one
heard = lua.eval("""function(YR)
    local heard, picked = {}, {}
    local list = { { "off", "None" }, { "a", "Bell" }, { "b", "Horn" } }
    YR.Style.OpenMenu(CreateFrame("Frame"), list, function(v) picked[#picked + 1] = v end, 200,
        { icon = "sound", tip = "Listen", shows = function(v) return v ~= "off" end, onClick = function(v) heard[#heard + 1] = v end })
    return heard, picked
end""")(YR)
check(heard is not None, "a menu with a speaker on its lines opens")
YR.Style.CloseMenu()
# the bar planner builds with the real Setup and Style, and the first-time window shows its button
YR.OpenPlanner()
check(g.HeadstartPlanner is not None and g.HeadstartPlanner.hidden is False, "the bar planner opens")
g.HeadstartPlanner.Hide(g.HeadstartPlanner)
YR.Setup.Toggle(YR.Setup)
check(g.YippSetupFrame is not None, "the first-time window builds with its Plan my bars button")
YR.Setup.Toggle(YR.Setup)
# the minimap button exists and the settings switch hides it
check(g.HeadstartMinimapButton is not None and g.HeadstartMinimapButton.hidden is not True, "minimap button shown")
YR.ShowMinimapButton(YR, False)
check(g.HeadstartMinimapButton.hidden is True and g.YippRouteDB.minimapButton is False, "minimap button can be hidden")
# its right-click menu: every window of ours whose feature is on, and Settings and the tour always (the test audit,
# 2026-10-20: the menu had no test)
lua.execute("KEPT_RECAP_M, KEPT_LOOT_M = YippRouteDB.chatLog, YippRouteDB.lootFeed YippRouteDB.chatLog, YippRouteDB.lootFeed = false, false")
_menu = [str(e[2]) for e in YR.WindowList().values()]
check("Settings" in _menu and "Headstart tour" in _menu and "Chat log" not in _menu and "Loot log" not in _menu,
      f"the minimap button's menu: Settings and the tour, and no window of a feature that is off ({_menu})")
lua.execute("YippRouteDB.chatLog, YippRouteDB.lootFeed = true, true")
_menu = [str(e[2]) for e in YR.WindowList().values()]
check("Chat log" in _menu and "Loot log" in _menu, f"a feature turned on: its window in the menu ({_menu})")
YR.WindowMenu(g.HeadstartMinimapButton)
_dm = g.HeadstartDropMenu
check(_dm is not None and _dm.IsShown(_dm) and len(_dm.options) == len(_menu),
      f"the menu opens by the button with every window in it ({len(_dm.options) if _dm else None} of {len(_menu)})")
YR.WindowMenu(g.HeadstartMinimapButton)
check(not _dm.IsShown(_dm), "and the button again closes it")
# the button itself: a click opens the window, a right-click the menu, and a drag carries it round the minimap
lua.execute("""local YR, b = HeadstartNS, HeadstartMinimapButton
    CLICKED = {}
    KEPT_TOGGLE, KEPT_MENU = YR.ToggleWindow, YR.WindowMenu
    YR.ToggleWindow = function() CLICKED[#CLICKED + 1] = "window" end
    YR.WindowMenu = function(at) CLICKED[#CLICKED + 1] = at == b and "menu" or "menu elsewhere" end
    b.scripts.OnClick(b, "LeftButton")
    b.scripts.OnClick(b, "RightButton")
    YR.ToggleWindow, YR.WindowMenu = KEPT_TOGGLE, KEPT_MENU
    KEPT_ANGLE = YippRouteDB.minimapAngle
    Minimap.GetCenter = function() return 100, 100 end
    Minimap.GetEffectiveScale = function() return 1 end
    function GetCursorPosition() return 100, 150 end          -- straight above the minimap's middle
    b.scripts.OnDragStart(b)
    DRAGGING = b.scripts.OnUpdate ~= nil
    b.scripts.OnUpdate(b)
    DRAGGED = YippRouteDB.minimapAngle
    b.scripts.OnDragStop(b)
    DROPPED = b.scripts.OnUpdate == nil
    YippRouteDB.minimapAngle = KEPT_ANGLE""")
check(list(g.CLICKED.values()) == ["window", "menu"], f"the minimap button: a click opens the window, a right-click the menu by it ({list(g.CLICKED.values())})")
check(g.DRAGGING and abs(g.DRAGGED - 90) < 0.001 and g.DROPPED,
      f"dragged: it follows the pointer round the minimap (90 degrees, straight up), and lets go at the drop ({g.DRAGGED})")

# The Characters window (/headstart alts; the test audit, 2026-10-20: its data had tests, the window none): your
# characters on the left, what the picked one has on the right as a bag shows it, its currencies, and Forget
lua.execute("""local YR = HeadstartNS
    KEPT_ALTS, KEPT_ALTS_ON, KEPT_BAGS_A, KEPT_NAME_A = HeadstartAlts, YippRouteDB.alts, BAGS, C_Item.GetItemNameByID
    BAGS = {}                                   -- (the one you're on carries nothing)
    C_Item.GetItemNameByID = function(id) return ({ [2589] = "Linen Cloth", [4306] = "Silk Cloth" })[id] end
    HeadstartAlts = { ["Bo-Realm"] = { name = "Bo", class = "WARRIOR", level = 8, money = 900, seen = CLOCK - 7200,
        bags = { [2589] = 5, [4306] = 3 }, bank = { [4306] = 10 }, cur = { { id = 77, name = "Honor", qty = 300, icon = 1 } } },
        ["Cy-Realm"] = { name = "Cy", class = "MAGE", level = 30, money = 100, seen = CLOCK - 86400 * 3, bags = { [2589] = 20 }, bank = {} } }
    ALT_FROM = #FRAMES
    local function T(f) return f and rawget(f, "text") or "" end
    function ALT_SHOWN(kind)
        local out = {}
        for i = ALT_FROM + 1, #FRAMES do
            local f = FRAMES[i]
            if rawget(f, "hidden") == false then
                if kind == "chars" and rawget(f, "money") and rawget(f, "sub") then out[#out + 1] = T(f.name) .. " / " .. T(f.sub)
                elseif kind == "cells" and rawget(f, "edge") and rawget(f, "e") then out[#out + 1] = f.e.item .. "=" .. T(f.count)
                elseif kind == "lines" and rawget(f, "count") and rawget(f, "icon") and not rawget(f, "edge") then out[#out + 1] = T(f.name) .. " " .. T(f.count) end
            end
        end
        table.sort(out)
        return out
    end
    function ALT_ROW(name)
        for i = ALT_FROM + 1, #FRAMES do
            local f = FRAMES[i]
            if rawget(f, "money") and rawget(f, "sub") and T(f.name):find(name, 1, true) then return f end
        end
    end
    YippRouteDB.alts = false
    PRINTS = {}
    ALT_OFF = YR.AltsToggle()
    ALT_OFF_SAID = PRINTS[1]
    YippRouteDB.alts = true
    ALT_OPEN = YR.AltsToggle()""")
_win = g.HeadstartAltsWindow
check(g.ALT_OFF is False and "Characters is off" in str(g.ALT_OFF_SAID),
      f"Characters off: no window, and says where to turn it on ({g.ALT_OFF_SAID})")
_chars = list(g.ALT_SHOWN("chars").values())
check(g.ALT_OPEN is True and _win is not None and _win.IsShown(_win) and len(_chars) == 4
      and any(c.startswith("All characters / 3 of them") for c in _chars) and any("Bo|r / level 8" in c and "2 h ago" in c for c in _chars)
      and any("Cy|r / level 30" in c and "3 d ago" in c for c in _chars) and any("/ level 1" in c and "you" in c for c in _chars),
      f"Characters on: the window opens, all of them and each with level and when last played - you too, as you are now ({_chars})")
_cells = list(g.ALT_SHOWN("cells").values())
check(_cells == ["2589=25", "4306=13"], f"all characters: each item once, its count summed over bags and banks ({_cells})")
check("2 different items" in str(_win.note.text), f"and says how many ({_win.note.text})")
_bo = g.ALT_ROW("Bo")
_bo.scripts.OnClick(_bo)
_cells = list(g.ALT_SHOWN("cells").values())
check(_cells == ["2589=5", "4306=13"] and _win.forget.hidden is False, f"Bo picked: Bo's alone, bags and bank, and Forget offered ({_cells})")
_win.cur.scripts.OnClick(_win.cur)
_lines = list(g.ALT_SHOWN("lines").values())
check(_lines == ["Honor 300"] and len(list(g.ALT_SHOWN("cells").values())) == 0 and _win.search.hidden is True,
      f"Currencies: Bo's, and no items or search ({_lines})")
_win["items"].scripts.OnClick(_win["items"])         # (.items: lupa's own, in Python)
lua.execute("POPUP = nil")
_win.forget.scripts.OnClick(_win.forget)
check(g.POPUP == "HEADSTART_FORGET_ALT", "Forget asks first")
g.StaticPopupDialogs.HEADSTART_FORGET_ALT.OnAccept()
_chars = list(g.ALT_SHOWN("chars").values())
check(g.HeadstartAlts["Bo-Realm"] is None and len(_chars) == 3 and any(c.startswith("All characters / 2 of them") for c in _chars)
      and list(g.ALT_SHOWN("cells").values()) == ["2589=20"] and _win.forget.hidden is True,
      f"forgotten: Bo is gone from the list and from what is shown, back on all characters ({_chars})")
check(YR.AltsToggle() is False and _win.hidden is True, "the same again closes it")
lua.execute("""HeadstartAlts, YippRouteDB.alts, BAGS, C_Item.GetItemNameByID = KEPT_ALTS, KEPT_ALTS_ON, KEPT_BAGS_A, KEPT_NAME_A""")

# Every key of ours (Bindings.xml, Key Bindings > AddOns): named in the list, and doing what its name says (the test
# audit, 2026-10-20: the keys had no test - one calling a function that isn't there fails only when pressed)
_bxml = re.sub(r"<!--.*?-->", "", open(os.path.join(ROOT, "Bindings.xml"), encoding="utf-8").read(), flags=re.S)
_binds = re.findall(r'<Binding name="(\w+)"([^>]*)>\s*(.*?)\s*</Binding>', _bxml, flags=re.S)
lua.execute("""local YR = HeadstartNS
    KEYS_DID = {}
    local function Did(what) return function(...) KEYS_DID[#KEYS_DID + 1] = what end end
    KEPT_KEYS = { YR.AltsToggle, YR.ChatLogToggle, YR.LootLogToggle, YR.WindowMenu, YR.ToggleWindow, YR.Setup, YR.InviteTarget, YR.LeaveGroup, YR.UseGearSet, YR.SetTrackSwap }
    YR.AltsToggle, YR.ChatLogToggle, YR.LootLogToggle = Did("alts"), Did("chat"), Did("loot")
    YR.WindowMenu = function(at) KEYS_DID[#KEYS_DID + 1] = at == nil and "menu at the pointer" or "menu elsewhere" end
    YR.ToggleWindow, YR.Setup = Did("window"), { LayoutNext = function() KEYS_DID[#KEYS_DID + 1] = "next profile" return true end }
    YR.InviteTarget, YR.LeaveGroup = Did("invite"), Did("leave")
    YR.UseGearSet = function(n) KEYS_DID[#KEYS_DID + 1] = "set " .. tostring(n) end
    YR.SetTrackSwap = function(on, say) KEYS_DID[#KEYS_DID + 1] = "tracking " .. tostring(on) .. (say and " said in chat" or "") end""")
_want = {"HEADSTART_WINDOW": "window", "HEADSTART_MENU": "menu at the pointer", "HEADSTART_LAYOUT": "next profile",
         "HEADSTART_ALTS": "alts", "HEADSTART_CHATLOG": "chat", "HEADSTART_LOOTLOG": "loot", "HEADSTART_INVITE": "invite",
         "HEADSTART_LEAVE": "leave", "HEADSTART_TRACKSWAP": "tracking true",
         **{f"HEADSTART_GEARSET{i}": f"set {i}" for i in range(1, 6)}}
_keys_bad = []
for _name, _attrs, _body in _binds:
    lua.execute("KEYS_DID = {}")
    _said = g["BINDING_NAME_" + _name]
    try:
        lua.execute(_body)
        _did = list(g.KEYS_DID.values())
    except Exception as e:      # (a function that isn't there)
        _did = [f"error: {e}"]
    if not (isinstance(_said, str) and _said) or _did != [_want.get(_name)]:
        _keys_bad.append(f"{_name}: {_said!r} {_did}")
    if 'header="HEADSTART"' in _attrs and not g.BINDING_HEADER_HEADSTART:
        _keys_bad.append("BINDING_HEADER_HEADSTART missing")
check(len(_binds) == len(_want) and not _keys_bad, f"every key: named in Key Bindings, and does what its name says ({len(_binds)} keys; {_keys_bad})")
lua.execute("""local YR, k = HeadstartNS, KEPT_KEYS
    YR.AltsToggle, YR.ChatLogToggle, YR.LootLogToggle, YR.WindowMenu, YR.ToggleWindow, YR.Setup, YR.InviteTarget, YR.LeaveGroup, YR.UseGearSet, YR.SetTrackSwap =
        k[1], k[2], k[3], k[4], k[5], k[6], k[7], k[8], k[9], k[10]""")
lua.execute("YippRouteDB.chatLog, YippRouteDB.lootFeed = KEPT_RECAP_M, KEPT_LOOT_M")
# /headstart perf: Headstart's memory, and its time a frame where the game's profiler is on
if YR.PerfLines is not None:
    lua.execute("""KEPT_PROF = C_AddOnProfiler
        KEPT_ENUM = Enum
        Enum = Enum or {}
        -- (the client's numbers, AddOnProfilerConstantsDocumentation, 70425)
        Enum.AddOnProfilerMetric = Enum.AddOnProfilerMetric or { SessionAverageTime = 0, RecentAverageTime = 1, PeakTime = 4,
            CountTimeOver1Ms = 5, CountTimeOver5Ms = 6 }
        KEPT_MEM, KEPT_ADDONS = GetAddOnMemoryUsage, C_AddOns
        C_AddOns = { IsAddOnLoaded = function(name) return name == "Headstart" end }   -- (ours loaded: Headstart alone)
        GetAddOnMemoryUsage = function() return 1234 end
        C_AddOnProfiler = { IsEnabled = function() return true end, GetAddOnMetric = function(name, m) return m == 1 and 0.05 or 0.02 end,
            GetTopKAddOnsForMetric = function() return { { addOnName = "RXPGuides", metricValue = 0.4 }, { addOnName = "Headstart", metricValue = 0.05 } } end,
            GetOverallMetric = function() return 0.5 end }""")
    _perf = [str(l) for l in YR.PerfLines().values()]
    check(_perf and _perf[0].startswith("Headstart in all: 1234 KB, 0.050 ms a frame now")
          and any("The most time a frame now (ms): RXPGuides 0.400, Headstart 0.050" in l for l in _perf)
          and any("Every addon together: 0.500 ms a frame; Headstart is 10.0%" in l for l in _perf),
          f"/headstart perf: memory, time a frame, beside the addons that take the most and all together ({_perf})")
    lua.execute("C_AddOnProfiler = nil")
    _perf = [str(l) for l in YR.PerfLines().values()]
    check(_perf and "profiler is off" in _perf[0], f"the game's profiler off: memory alone, and says so ({_perf[0] if _perf else None})")
    lua.execute("C_AddOnProfiler, Enum, GetAddOnMemoryUsage, C_AddOns = KEPT_PROF, KEPT_ENUM, KEPT_MEM, KEPT_ADDONS")
else:
    check(False, "/headstart perf: YR.PerfLines is there (Headstart_Options loaded)")
# with LibDBIcon there (it is, in the game: Libs/), the button is the library's - registered with
# where it stood before, and shown and hidden through the library
_opt = lua.eval("function(c, n) return assert(loadstring(c, n)) end")(open(os.path.join(ROOT, "Options.lua"), encoding="utf-8").read(), "Options.lua")
lua.execute("""DBI = { calls = {} }
    local broker = { NewDataObject = function(self, name, o) DBI.object = o return o end }
    local icon = { Register = function(self, name, o, db) DBI.db = db DBI.calls[#DBI.calls + 1] = "register" end,
        Show = function(self, name) DBI.calls[#DBI.calls + 1] = "show" end, Hide = function(self, name) DBI.calls[#DBI.calls + 1] = "hide" end,
        GetMinimapButton = function() return { lib = true } end }
    KEPT_STUB = LibStub
    LibStub = { GetLibrary = function(self, name) return name == "LibDataBroker-1.1" and broker or name == "LibDBIcon-1.0" and icon or nil end }
    YippRouteDB.minimapAngle, YippRouteDB.minimap = 480, nil""")
_show, _build = YR.ShowMinimapButton, YR.BuildMinimapButton
_opt("Headstart", YR)             # the file read again: its button isn't made yet
YR.ShowMinimapButton(YR, True)
check(list(g.DBI.calls.values()) == ["register", "show"] and g.DBI.db.minimapPos == 120 and g.DBI.db.hide is False
      and g.DBI.object.icon.endswith("logomark") and g.DBI.object.OnClick is not None and g.DBI.object.OnTooltipShow is not None,
      f"with LibDBIcon: the button is registered with it, where ours stood (480 degrees is 120), and shown ({list(g.DBI.calls.values())}, {g.DBI.db.minimapPos})")
YR.ShowMinimapButton(YR, False)
check(list(g.DBI.calls.values())[-1] == "hide" and g.DBI.db.hide is True and g.YippRouteDB.minimapButton is False,
      "turned off: hidden through the library, and kept so")
lua.execute("LibStub = KEPT_STUB YippRouteDB.minimap, YippRouteDB.minimapAngle = nil, nil")
YR.ShowMinimapButton, YR.BuildMinimapButton = _show, _build

# the split settings: size, lines and position
YR.ShowSplits(YR, True)
g.Fire("TIME_PLAYED_MSG", 100, 0)       # (the box draws its times once the server has answered /played)
lua.execute("YR_ST = nil")
stl = YR.SplitsStyle(YR)
stl.size = 18; stl.rate = False
YR.ApplySplitsStyle(YR)
YR.SetSplitsPosition(YR, 300, 150)
pos = g.YippRouteDB.splitsPos
check(pos[1] == "TOPLEFT" and pos[2] == 300 and pos[3] == -150, f"splits placed in pixels: {list(pos.values())}")
# long times: the short clock drops the seconds past an hour; columns can be hidden
sf = g.HeadstartSplitsFrame
run_rec = g.YippRouteDB.splits.runs[g.GUID]     # the record the box shows: this character's (keyed by its GUID; every
                                               # test character is called Tester-Realm, so the name picked one at random)
old_elapsed = run_rec.elapsed
run_rec.elapsed = 46 * 3600 + 55 * 60 + 53
YR.ApplySplitsStyle(YR)
full = sf.rows[1][3].text
stl.clock = "short"; YR.ApplySplitsStyle(YR)
short = sf.rows[1][3].text
check(re.search(r"\d+:\d\d:\d\d", full) and re.search(r"\d+h \d\dm", short) and not re.search(r"h \d\dm:", short),
      f"past an hour: {full!r} / {short!r}")
stl.levelCol = False; YR.ApplySplitsStyle(YR)
check(sf.rows[1][2].hidden is True and sf.rows[1][3].hidden is False, "the level column can be hidden, the total stays")
stl.clock, stl.levelCol, stl.size, stl.rate = "full", True, 14, True
run_rec.elapsed = old_elapsed
YR.ApplySplitsStyle(YR)
# /hs opens Settings, and closes the window when Settings is already showing
YR.ToggleWindow(YR, "setup")
g.SlashCmdList.HEADSTARTSETTINGS("")
check(g.HeadstartWindow is not None and g.HeadstartWindow.hidden is False, "/hs opens Settings")
g.SlashCmdList.HEADSTARTSETTINGS("")
check(g.HeadstartWindow.hidden is True, "/hs again closes it")
lua.execute('''
function FindButton(label)
    for _, f in ipairs(FRAMES) do
        local t = rawget(f, "text")
        if type(t) == "table" and rawget(t, "text") == label then return f end
    end
end
''')

# The first-time setup window's Set up doesn't set anything up yet: it opens the Character settings,
# for this character's class, so every choice is seen first.
YS = YR.Setup
lua.execute("YippSetupCharDB = YippSetupCharDB or {}")
YS.Toggle(YS)
n_prints = len(g.PRINTS)
g.YippSetupFrame.copy.fn(g.YippSetupFrame.copy)
said = [str(g.PRINTS[i]) for i in range(n_prints + 1, len(g.PRINTS) + 1)]
check(g.HeadstartWindow is not None and g.HeadstartWindow.hidden is not True and g.YippSetupFrame.hidden is True
      and not any("saved" in p_ for p_ in said), "the setup window's Copy opens the Character settings first instead of copying")
lua.execute("function InCombatLockdown() return false end")
n_prints = len(g.PRINTS)
g.YippSetupFrame.setup.fn(g.YippSetupFrame.setup)
said = [str(g.PRINTS[i]) for i in range(n_prints + 1, len(g.PRINTS) + 1)]
check(any("layout" in p_ for p_ in said), f"and its Set up layout sets up at once: {said[:1]}")

# Stop run (Level splits, on the Journey page): the clock and the levels stop; Resume carries on without counting the
# pause; a run can be kept out of "vs best"
YR.StopRun(YR)
_stopped = YR.RunStopped(YR)
YR.ResumeRun(YR)
check(_stopped and not YR.RunStopped(YR), "Stop this run, then Resume: stopped, and going again")
YR.SetRunCounts(YR, False)
check(not YR.RunCounts(YR), "a run can be kept out of vs best")
YR.SetRunCounts(YR, True)
YR.ShowSettingsTab(YR, "journey")
_splits_rows = [e.label for e in YR.SettingsIndex().values() if e.key == "journey" and e.of and e.of.title == "Level splits"]
check(all(w in _splits_rows for w in ("Level splits", "Compare with", "The run to compare with", "This character's run", "A run to beat")),
      f"the Level splits card on the Journey page: its switch, the comparison, Stop run and a run to beat ({len(_splits_rows)} rows)")
_stop_btn = [e.row for e in YR.SettingsIndex().values() if e.key == "journey" and e.label == "This character's run"]
check(len(_stop_btn) == 1, "Stop run is one row there")

# RestedXP's trainer automation, switched off by the auto trainer (taken out 2026-11-18) while it was on: given back once
lua.execute("""KEPT_RXP_T = RXP
    RXP = { settings = { profile = { enableTrainerAutomation = false } } }
    YippRouteDB.rxpTrainerWasOn = true
    HeadstartNS.GiveBackRxpTrainer()
    RXP_T_BACK, RXP_T_FLAG = RXP.settings.profile.enableTrainerAutomation, YippRouteDB.rxpTrainerWasOn
    RXP.settings.profile.enableTrainerAutomation = false
    HeadstartNS.GiveBackRxpTrainer()
    RXP_T_AGAIN = RXP.settings.profile.enableTrainerAutomation
    RXP = KEPT_RXP_T""")
check(g.RXP_T_BACK is True and g.RXP_T_FLAG is None and g.RXP_T_AGAIN is False,
      "RestedXP's trainer automation the auto trainer had switched off: on again, once; turned off after that, left off")

# The flight timer (its own fake API)
import smoke_flight
bad += smoke_flight.run()
import smoke_arrange
bad += smoke_arrange.run()
import smoke_journey
bad += smoke_journey.run()
import smoke_transfer
bad += smoke_transfer.run()

# The camp HUD (its own fake API)
import smoke_camp
bad += smoke_camp.run()

# The reminders (their own fake API)
import smoke_qol
bad += smoke_qol.run()

# The bar planner (its own fake API)
import smoke_planner
bad += smoke_planner.run()

import smoke_trinkets
bad += smoke_trinkets.run()
import smoke_boats
bad += smoke_boats.run()
import smoke_workout
bad += smoke_workout.run()
import smoke_xpbar
bad += smoke_xpbar.run()
import smoke_talentfade
bad += smoke_talentfade.run()
import smoke_dmgskin
bad += smoke_dmgskin.run()
import smoke_whisper
bad += smoke_whisper.run()
import smoke_swing
bad += smoke_swing.run()
import smoke_barhide
bad += smoke_barhide.run()
import smoke_window
bad += smoke_window.run()
# Naowh Forever's Glimmer is a part of NaowhForever_QoL since its 1.1.13: asked there whether it is on (ours looked for an
# addon NaowhForever_Glimmer that is gone - the review, 2026-10-21)
lua.execute("""KEPT_AO = C_AddOns
C_AddOns = { IsAddOnLoaded = function(name) return name == "NaowhForever_QoL" end }
NaowhForever = { Glimmer = { On = function() return NAOWH_GLIMMER end } }
NAOWH_GLIMMER = true""")
YR.EllesmereForget()
_naowh_on = YR.OtherHas("glimmer")
lua.execute("NAOWH_GLIMMER = false")
YR.EllesmereForget()
_naowh_off = YR.OtherHas("glimmer")
lua.execute("C_AddOns = KEPT_AO NaowhForever = nil")
YR.EllesmereForget()
check(_naowh_on == "Naowh Forever" and _naowh_off is None,
      f"Naowh Forever's Glimmer, in its QoL addon: named while it is on, not while it is off ({_naowh_on}, {_naowh_off})")
# Glimmer's quest givers while a RestedXP guide leads: the NPCs of the step under its arrow, by name or by ID (2026-10-21)
_route = lua.eval("""function(YR)
    local kept = { RXP, UnitName, UnitGUID, UnitIsPlayer }
    RXP = { arrowFrame = { element = { step = { elements = { { targets = { "Mountaineer Stormpike" } }, { tag = "goto" } } } } } }
    UnitIsPlayer = function() return false end
    UnitName = function(u) return u == "a" and "Mountaineer Stormpike" or "Someone Else" end
    UnitGUID = function(u) return "Creature-0-1-2-3-" .. (u == "a" and "1343" or "77") .. "-0000AB" end
    local a, b = YR.RouteStepNpc("a"), YR.RouteStepNpc("b")
    RXP.arrowFrame.element = nil
    local none = YR.RouteStepNpc("a")
    RXP, UnitName, UnitGUID, UnitIsPlayer = kept[1], kept[2], kept[3], kept[4]
    return a, b, none
end""")
_a, _b, _none = _route(YR)
check(_a is True and _b is False and _none is None,
      f"RestedXP's step: its NPC is it, another isn't, and with no step under the arrow nothing is said ({_a}, {_b}, {_none})")
import smoke_chatlog
bad += smoke_chatlog.run()
import smoke_lootfeed
bad += smoke_lootfeed.run()
import smoke_goldfarm
bad += smoke_goldfarm.run()
import smoke_nodepins
bad += smoke_nodepins.run()
import smoke_idle
bad += smoke_idle.run()
import smoke_welcome
bad += smoke_welcome.run()
import smoke_cinematic
bad += smoke_cinematic.run()
import smoke_questitems
bad += smoke_questitems.run()
import smoke_questtips
bad += smoke_questtips.run()
import smoke_talents
bad += smoke_talents.run()
import smoke_glimmer
bad += smoke_glimmer.run()
import smoke_tracking
bad += smoke_tracking.run()
import smoke_cooldowns
bad += smoke_cooldowns.run()
import smoke_npcmarkers
bad += smoke_npcmarkers.run()
import smoke_questlfg
bad += smoke_questlfg.run()
import smoke_alts
bad += smoke_alts.run()
import smoke_macrohelper
bad += smoke_macrohelper.run()
# The tests that are scripts of their own - Character setup's (Setup.lua, SetupUI.lua and Layouts.lua have no other)
# and the live move's - run here too, so one smoke run is all of it (the test audit, 2026-10-20: they were run by
# hand only).
bad += _apart()
sys.exit(1 if bad else 0)
