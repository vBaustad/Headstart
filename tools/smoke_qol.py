"""Smoke test of the reminders (Reminders.lua) and Quick group (QuickGroup.lua) against a fake WoW API, in Lua 5.1
(lupa). (Restock, Upgrades, Make it yourself, the gear sim and party quests had their tests here too, until they were
taken out of Headstart on 2026-11-18.)

    python tools/smoke_qol.py      (exit code 1 on any failure; tools/smoke.py runs it too)
"""
import os
import sys

import lupa.lua51 as lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAKE = r'''
FRAMES, AFTER, PRINTS, NOW = {}, {}, {}, 0
local Obj
Obj = { __call = function() return setmetatable({}, Obj) end }
Obj.__index = function(t, k)
    local v = rawget(Obj, k)
    if v then return v end
    -- only a method (a capital first letter) is made up: a field the addon never set is nil, as in the game
    if type(k) ~= "string" or not k:match("^%u") then return nil end
    local child = setmetatable({}, Obj); rawset(t, k, child); return child
end
function Obj.Show(self) rawset(self, "_shown", true) end
function Obj.Hide(self) rawset(self, "_shown", false) local h = rawget(self, "_OnHide") if h then h(self) end end
function Obj.IsShown(self) return rawget(self, "_shown") ~= false end
function Obj.SetScript(self, what, fn) rawset(self, "_" .. what, fn) end
function Obj.RegisterEvent(self, e) rawset(self, "_ev", rawget(self, "_ev") or {}) self._ev[e] = true end
function Obj.UnregisterEvent(self, e) local ev = rawget(self, "_ev") if ev then ev[e] = nil end end
function Obj.UnregisterAllEvents(self) rawset(self, "_ev", nil) end
function Obj.SetText(self, t) rawset(self, "_text", t) end
function Obj.SetShown(self, on) if on then self:Show() else self:Hide() end end
function Obj.SetSize(self, w, h) rawset(self, "_w", w) rawset(self, "_h", h) end
function CreateFrame(_, name) local f = setmetatable({}, Obj) table.insert(FRAMES, f) if name then _G[name] = f end return f end
UIParent = CreateFrame()
GameTooltip = CreateFrame()
UIErrorsFrame = CreateFrame()
function Fire(event, ...) for _, f in ipairs(FRAMES) do if rawget(f, "_ev") and f._ev[event] and rawget(f, "_OnEvent") then f._OnEvent(f, event, ...) end end end
C_Timer = { After = function(_, fn) table.insert(AFTER, fn) end, NewTicker = function() return { Cancel = function() end } end }
function RunAfter() for _ = 1, 5 do local l = AFTER AFTER = {} for _, fn in ipairs(l) do fn() end end end
function GetTime() return NOW end
COMBAT, SHIFT = false, false
function InCombatLockdown() return COMBAT end
function IsShiftKeyDown() return SHIFT end
bit = {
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
CLASS, RACE, LEVEL, MONEY = "MAGE", 3, 20, 100000
function UnitClass() return "Mage", CLASS end
function UnitRace() return "Dwarf", "Dwarf", RACE end
function UnitLevel() return LEVEL end
function GetMoney() return MONEY end
function GetCoinTextureString(c) return c .. "c" end
KNOWN = {}
function IsPlayerSpell(id) return KNOWN[id] == true end
-- items: [id] = { class, subclass, equipLoc, quality, stats }
ITEMS = {}
COUNT = {}
C_Item = {
    GetItemInfoInstant = function(id)
        local n = tonumber(type(id) == "string" and id:match("item:(%d+)") or id)
        local i = ITEMS[n]
        if not i then return nil end
        return n, nil, nil, i[3], 1, i[1], i[2]
    end,
    GetItemCount = function(id) return COUNT[id] or 0 end,
    GetItemNameByID = function(id) return "Item" .. id end,
    GetItemStats = function(link)
        local n = tonumber(link:match("item:(%d+)"))
        return ITEMS[n] and ITEMS[n][5] or {}
    end,
    GetItemQualityByID = function(link)
        local n = tonumber(link:match("item:(%d+)"))
        return ITEMS[n] and ITEMS[n][4]
    end,
    GetItemIconByID = function() return 1 end,
}
-- the vendor: { { id, price, stackCount, usable } }
VENDOR, BOUGHT = {}, {}
function GetMerchantNumItems() return #VENDOR end
function GetMerchantItemID(i) return VENDOR[i][1] end
-- Forever has C_MerchantFrame.GetItemInfo only (the global GetMerchantItemInfo is Vanilla UI, not there)
C_MerchantFrame = { GetItemInfo = function(i) local v = VENDOR[i] return { name = "x", texture = 1, price = v[2], stackCount = v[3], numAvailable = -1, isPurchasable = true, isUsable = v[4] ~= false, hasExtendedCost = false } end }
function GetMerchantItemMaxStack() return 200 end
function BuyMerchantItem(i, n) table.insert(BOUGHT, { VENDOR[i][1], n }) COUNT[VENDOR[i][1]] = (COUNT[VENDOR[i][1]] or 0) + n end
-- equipment: [slot] = link; durability [slot] = { cur, max }
WORN, DUR = {}, {}
function GetInventoryItemLink(_, s) return WORN[s] end
function GetInventoryItemID(_, s) local l = WORN[s] return l and tonumber(l:match("item:(%d+)")) end
function GetInventoryItemDurability(s) local d = DUR[s] if d then return d[1], d[2] end end
-- bags: [bag*100+slot] = { link, red tooltip }
BAGS = {}
NUM_BAG_SLOTS = 4
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
    GetContainerItemInfo = function(bag, slot) local b = BAGS[bag * 100 + slot] return b and { hyperlink = b[1] } end,
    GetContainerItemLink = function(bag, slot) local b = BAGS[bag * 100 + slot] return b and b[1] end,
}
-- your numbers (the sim reads them), talents, and item tooltips by link
STATS = { ap = 100, rap = 20, crit = 5, rcrit = 5, sp = 0, heal = 0, scrit = 5, hp = 500, armor = 300, spi = 40 }
function UnitAttackPower() return STATS.ap, 0, 0 end
function UnitRangedAttackPower() return STATS.rap, 0, 0 end
function GetCritChance() return STATS.crit end
function GetRangedCritChance() return STATS.rcrit end
function GetSpellBonusDamage() return STATS.sp end
function GetSpellBonusHealing() return STATS.heal end
function GetSpellCritChance() return STATS.scrit end
function UnitHealthMax() return STATS.hp end
function UnitArmor() return STATS.armor, STATS.armor end
function UnitStat(_, i) if i == 5 then return STATS.spi, STATS.spi end return 10 + i, 10 + i end
TABS = nil          -- { points tab 1, tab 2, tab 3 }
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
TIPS = {}
C_TooltipInfo = { GetHyperlink = function(link)
    local lines = { { leftText = "x" } }
    for _, t in ipairs(TIPS[link] or {}) do lines[#lines + 1] = { leftText = t } end
    return { lines = lines }
end }
POSTCALLS = {}
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) table.insert(POSTCALLS, fn) end }
Enum = { TooltipDataType = { Item = 0 } }
C_TooltipInfo.GetBagItem = function(bag, slot)
    local b = BAGS[bag * 100 + slot]
    return { lines = { { leftText = "x", leftColor = b and b[2] and { r = 1, g = 0.12, b = 0.12 } or { r = 1, g = 1, b = 1 } } } }
end
SHOTS = 0
function Screenshot() SHOTS = SHOTS + 1 end
RESTING = false
function IsResting() return RESTING end
-- talents
UNSPENT = 0
C_ClassTalents = { GetActiveConfigID = function() return 1 end }
C_Traits = { GetConfigInfo = function() return { treeIDs = { 9 } } end,
    GetTreeCurrencyInfo = function() return { { quantity = UNSPENT } } end,
    GetGroupDisplayInfoByTreeID = function() return { { groupID = 1, orderIndex = 0, displayName = "Holy" },
        { groupID = 2, orderIndex = 1, displayName = "Protection" }, { groupID = 3, orderIndex = 2, displayName = "Retribution" } } end,
    GetTreeNodes = function() return { 11, 12, 13 } end,
    GetNodeInfo = function(_, node) return { ranksPurchased = TABS and TABS[node - 10] or 0, groupIDs = { node - 10 } } end }
-- trainer window
SERVICES = {}
function GetNumTrainerServices() return #SERVICES end
function GetTrainerServiceInfo(i) local s = SERVICES[i] return s[1], s[2], "available" end
function GetTrainerServiceCost(i) return SERVICES[i][3] end
function IsTradeskillTrainer() return false end
-- party
PARTY, GUILD, FRIENDS, NPCNAME = {}, {}, {}, nil
function UnitName(u) if u == "npc" then return NPCNAME end return "Me" end
function Ambiguate(n) return n end
function UnitInParty(n) return PARTY[n] or false end
function UnitInRaid() return false end
function UnitIsInMyGuild(u) return u == "npc" and GUILD[NPCNAME] or false end
function UnitGUID(u) return u == "npc" and NPCNAME and ("Player-" .. NPCNAME) or nil end
C_FriendList = { IsFriend = function(guid) return FRIENDS[guid:gsub("^Player%-", "")] or false end,
    GetFriendInfo = function(n) return FRIENDS[n] and {} or nil end }
function IsInGuild() return false end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
-- the options that are off until turned on, on: the features are what is tested here
YippRouteDB = { restock = true, bankAuto = true, levelShot = true, trinketBar = true, groupBar = true, upgrades = true, talentMove = true, talentFadeSlider = true, acceptInvites = "friends", whisperInvite = "friends", acceptFrom = "friends", showSplits = true, logging = true, xpbar = { on = true } }
SlashCmdList = {}
strsplit = function() end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
-- quick group
TARGET, INGROUP, LEADER, MEMBERS, INVITED, LEFT, ACCEPTED, POPUP = nil, false, false, 1, {}, 0, 0, nil
function UnitExists(u) return u == "target" and TARGET ~= nil end
function UnitIsPlayer(u) return u == "target" and TARGET ~= nil and TARGET.player end
function UnitIsUnit(a, b) return a == "target" and b == "player" and TARGET and TARGET.me or false end
function GetUnitName() return TARGET and TARGET.name end
function IsInGroup() return INGROUP end
function IsInRaid() return false end
function UnitIsGroupLeader() return LEADER end
function UnitIsGroupAssistant() return false end
function GetNumGroupMembers() return MEMBERS end
C_PartyInfo = { InviteUnit = function(n) table.insert(INVITED, n) end, LeaveParty = function() LEFT = LEFT + 1 end }
function AcceptGroup() ACCEPTED = ACCEPTED + 1 end
function StaticPopup_FindVisible(which) return which == "PARTY_INVITE" and POPUP or nil end
function StaticPopup_Hide() if POPUP and not POPUP.inviteAccepted then DECLINED = true end POPUP = nil end
SECRET = {}
function issecretvalue(v) return SECRET[v] == true end
'''


def run():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(FAKE)
    YR = lua.table()
    for f in ("Core.lua", "Style.lua", "Data/TrainerSpells.lua", "Reminders.lua", "QuickGroup.lua"):
        chunk = lua.eval("function(c, n) return assert(loadstring(c, n)) end")(
            open(os.path.join(ROOT, f), encoding="utf-8").read(), f)
        chunk("Headstart", YR)
    g = lua.globals()
    lua.execute("function YR_PRINT(m) table.insert(PRINTS, m) end")
    YR.Print = g.YR_PRINT
    bad = 0

    def check(ok, what):
        nonlocal bad
        if not ok:
            bad += 1
            print("FAIL qol:", what)

    def YR_names(miss):
        return [(miss[i].name, miss[i].rank) for i in range(1, len(miss) + 1)]

    def prints():
        return [g.PRINTS[i] for i in range(1, len(g.PRINTS) + 1)]

    # ---- Reminders ---------------------------------------------------------------------------
    lua.execute("GetInventoryItemCount = nil WORN = {}")
    lua.execute("CLASS = 'PALADIN' KNOWN = {} PRINTS = {}")
    pal = YR.TrainerSpells.PALADIN
    by = {}
    for i in range(1, len(pal) + 1):
        e = pal[i]
        by.setdefault((e[3], e[4]), e[1])
    for key in (("Holy Light", 1), ("Devotion Aura", 1), ("Seal of Righteousness", 1), ("Blessing of Might", 1)):
        if key in by:
            g.KNOWN[by[key]] = True
    # a race variant of rank 1 the data may carry for another race: know every rank 1 of Holy Light
    for i in range(1, len(pal) + 1):
        if pal[i][3] == "Holy Light" and pal[i][4] == 1:
            g.KNOWN[pal[i][1]] = True
    miss = YR.TrainerMissing(6)
    names = sorted((miss[i].name, miss[i].rank) for i in range(1, len(miss) + 1))
    check(("Holy Light", 2) in names, f"level 6: Holy Light 2 is new: {names}")
    check(("Holy Light", 1) not in names and ("Blessing of Might", 1) not in names, "what you know isn't listed")
    check(not any(n == "Consecration" for n, _ in names), "a talent spell is never listed without the talent")
    # a client that forgets rank 1 once rank 2 is learned: rank 1 must not come back as missing
    for i in range(1, len(pal) + 1):
        if pal[i][3] == "Holy Light" and pal[i][4] == 1:
            g.KNOWN[pal[i][1]] = None
    g.KNOWN[by[("Holy Light", 2)]] = True
    miss = YR.TrainerMissing(6)
    names = sorted((miss[i].name, miss[i].rank) for i in range(1, len(miss) + 1))
    check(("Holy Light", 1) not in names and ("Holy Light", 2) not in names, f"rank 2 known, rank 1 dropped: neither listed: {names}")

    # a dwarf whose Holy Light 1 is a spell the data doesn't list for dwarves: rank 2 is still offered
    for i in range(1, len(pal) + 1):
        if pal[i][3] == "Holy Light":
            g.KNOWN[pal[i][1]] = None
    miss = YR.TrainerMissing(6)
    names = sorted((miss[i].name, miss[i].rank) for i in range(1, len(miss) + 1))
    check(("Holy Light", 2) in names, f"rank 1 another race's copy: rank 2 still offered: {names}")
    check(not any(n == "Holy Shock" for n, _ in YR_names(YR.TrainerMissing(60))), "talent: Holy Shock 2 not without rank 1")
    g.KNOWN[by[("Holy Light", 2)]] = True

    # prices from a trainer visit
    lua.execute("SERVICES = { { 'Holy Strike', 'Rank 1', 100 }, { 'Divine Protection', 'Rank 1', 150 } }")
    YR.TrainerService = lua.eval("function(i) return SERVICES[i][1], SERVICES[i][2], 'available' end")   # Trainer.lua's
    YR.StartReminders()
    YR.partsReady = True             # the login: what is wanted comes on
    YR.ApplyParts()
    g.Fire("TRAINER_SHOW")
    line = YR.TrainerLine(6)
    check(line and "Holy Strike 1" in line and "about" in line, f"the trainer line names spells and a price: {line}")

    lua.execute("PRINTS = {} UNSPENT = 2")
    g.Fire("PLAYER_LEVEL_UP", 12)
    lua.execute("RunAfter()")
    said = lambda: lua.eval("rawget(HeadstartTalentNotice.text, '_text')")
    up = lambda: lua.eval("rawget(HeadstartTalentNotice, '_shown') == true")
    hears = lambda: lua.eval("rawget(HeadstartTalentNotice, '_ev') ~= nil and next(rawget(HeadstartTalentNotice, '_ev')) ~= nil")
    check(g.HeadstartTalentNotice is not None and up() and said() == "2 talent points to spend"
          and not any("talent point" in p for p in prints()),
          f"unspent talent points are said on the screen - an icon and a line of words - not in chat ({said()})")
    lua.execute("UNSPENT = 1")
    g.Fire("TRAIT_CONFIG_UPDATED")
    check(up() and said() == "1 talent point to spend", "one spent: it says one")
    lua.execute("COMBAT = true")
    g.Fire("PLAYER_REGEN_DISABLED")
    check(not up(), "a fight: nothing of it on the screen")
    lua.execute("COMBAT = false")
    g.Fire("PLAYER_REGEN_ENABLED")
    check(up(), "and back when the fight is over")
    lua.execute("rawget(HeadstartTalentNotice, '_OnClick')(HeadstartTalentNotice)")
    g.Fire("PLAYER_TALENT_UPDATE")
    check(not up(), "a click puts it away, and it stays away while the number is the same")
    lua.execute("UNSPENT = 2")
    g.Fire("TRAIT_CONFIG_UPDATED")
    check(up() and said() == "2 talent points to spend", "another point (a new level): it is back")
    lua.execute("UNSPENT = 0")
    g.Fire("TRAIT_CONFIG_UPDATED")
    check(not up() and not hears(), "the last point spent: gone, and it listens for nothing any more")
    lua.execute("UNSPENT = 2 YippRouteDB.talentNotice = 'icon'")
    YR.TalentNotice()
    check(up() and lua.eval("rawget(HeadstartTalentNotice.count, '_text')") == 2 and lua.eval("rawget(HeadstartTalentNotice.text, '_shown') == false"),
          "as an icon alone: the number on the icon, no words")
    frame = YR.TalentNoticeFrame(True)
    check(frame is not None and up(), "Arrange has it to place, with sample points on it")
    YR.TalentNoticeFrame(False)
    lua.execute("UNSPENT = 0")
    YR.TalentNotice()
    check(not up(), "and the sample goes with the grid")
    # the line in chat it used to be, for those who want that
    lua.execute("PRINTS = {} UNSPENT = 2 YippRouteDB.talentNotice = 'chat'")
    g.Fire("PLAYER_LEVEL_UP", 12)
    lua.execute("RunAfter()")
    check(any("2 talent points to spend" in p for p in prints()) and not up() and YR.TalentNoticeFrame(True) is None,
          f"set to a line in chat: said there, nothing on the screen: {prints()}")
    lua.execute("YippRouteDB.talentNotice = nil UNSPENT = 2")
    check(not any("new at your class trainer" in p for p in prints()), "and no trainer line in chat (a window now: below)")
    g.YippRouteDB.remindTalents = False
    lua.execute("PRINTS = {}")
    g.Fire("PLAYER_LEVEL_UP", 13)
    lua.execute("RunAfter()")
    check(not any("talent" in p for p in prints()), "settings off: no talent line")

    # New at your trainer: a window at the ding with what came at that level and isn't trained - not a line in chat
    # (the owner, 2026-10-21: "a popup that comes every second level and says what is available this level")
    freedom, protection = by[("Blessing of Freedom", 0)], by[("Divine Protection", 2)]
    g.KNOWN[by[("Divine Protection", 1)]] = True
    lua.execute("PRINTS = {}")
    g.KNOWN[freedom], g.KNOWN[protection] = None, None
    g.Fire("PLAYER_LEVEL_UP", 18)
    lua.execute("RunAfter()")
    pop = g.HeadstartTrainerPopup
    is_up = lua.eval("function(f) return rawget(f, '_shown') == true end")
    shown = lambda: sorted(b.m.name for b in pop.icons.values() if is_up(b))
    check(pop is not None and is_up(pop) and shown() == ["Blessing of Freedom", "Divine Protection"] and not any("trainer" in p for p in prints()),
          f"a ding at 18: a window with what came at 18 and nothing else ({shown()}), nothing in chat")
    # thin: the heading and the icons, as wide as they are, no line of level and price (the owner, 2026-10-21: "make it
    # thinner. no need for price etc and make the X better")
    _w, _h = lua.eval("function(f) return rawget(f, '_w'), rawget(f, '_h') end")(pop)
    check(_w is not None and 200 <= _w <= 260 and _h <= 50 and lua.eval("function(f) return rawget(f, 'line') end")(pop) is None,
          f"one row - heading, icons, x - as low as an icon (the owner, 2026-10-22: 'mostly the height'): {_w} x {_h}, no line")
    g.KNOWN[protection] = True
    g.Fire("SPELLS_CHANGED")
    check(shown() == ["Blessing of Freedom"], f"a spell trained: it goes from the window ({shown()})")
    g.KNOWN[freedom] = True
    g.Fire("SPELLS_CHANGED")
    check(not is_up(pop), "the last one trained: the window goes")
    g.KNOWN[freedom] = None
    lua.execute("COMBAT = true")
    YR.TrainerPopup(18, 18)
    _during = is_up(pop)
    lua.execute("COMBAT = false")
    g.Fire("PLAYER_REGEN_ENABLED")
    check(not _during and is_up(pop), "levelled in a fight: the window comes when it ends")
    lua.execute("HeadstartTrainerPopup:Hide()")
    g.KNOWN[freedom] = True
    f = YR.TrainerPopupFrame(True)
    check(f is not None and is_up(pop) and len(shown()) > 0, "Arrange has it to place, with spells of yours on it")
    YR.TrainerPopupFrame(False)
    check(not is_up(pop), "and the sample goes with the grid")

    # (Headstart's own level-up lines are gone: Forever's chat writes them itself from build 1.60.1.70425)
    lua.execute("SAID = {} DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) SAID[#SAID + 1] = text end }")
    YR.ApplyParts()
    g.Fire("PLAYER_LEVEL_UP", 14, 19, 15, 0, 0, 1, 0, 2, 0)
    lua.execute("RunAfter()")
    check(len(g.SAID) == 0, f"a ding: no level-up lines of Headstart's, the game writes them ({list(g.SAID.values())})")

    # durability: once under the line, again only after a repair; "repair here" coming into town - mid-screen, on the
    # game's line for messages (in chat too until 2026-10-21): what goes there is counted with the prints here
    lua.execute("UIErrorsFrame = { AddMessage = function(_, m) table.insert(PRINTS, m) end }")
    lua.execute("PRINTS = {} DUR = { [1] = { 50, 100 }, [5] = { 20, 100 } }")
    lua.execute("READS = 0 local get = GetInventoryItemDurability"
                " GetInventoryItemDurability = function(slot) READS = READS + 1 return get(slot) end")
    g.Fire("UPDATE_INVENTORY_DURABILITY")
    g.Fire("UPDATE_INVENTORY_DURABILITY")
    check(g.READS == 0, "wear is looked at a moment after it is told, not at each piece's event")
    lua.execute("RunAfter()")
    check(g.READS == 18, f"two pieces' events at once: one look at the eighteen slots ({g.READS})")
    check(sum("down to 20%" in p for p in prints()) == 1, f"warned once at 20%: {prints()}")
    lua.execute("RESTING = true")
    g.Fire("PLAYER_UPDATE_RESTING")
    check(any("repair while you're here" in p for p in prints()), "coming into town under 50%: repair here")
    lua.execute("RESTING = false PRINTS = {} DUR = { [5] = { 100, 100 } }")
    g.Fire("UPDATE_INVENTORY_DURABILITY")
    lua.execute("RunAfter() DUR = { [5] = { 10, 100 } }")
    g.Fire("UPDATE_INVENTORY_DURABILITY")
    lua.execute("RunAfter()")
    check(sum("down to 10%" in p for p in prints()) == 1, "after a repair it warns again")

    # ---- Quick group --------------------------------------------------------------------------
    YR.StartQuickGroup()
    # the whispered word and the invites come on at the login (YR.Part): nothing listens before
    YR.partsReady = True
    YR.ApplyParts()
    check(g.HeadstartGroupBar is None, "no Invite / Leave bar: it was taken out (the owner, 2026-11-10)")
    def invited():
        return [g.INVITED[i] for i in range(1, len(g.INVITED) + 1)]
    lua.execute("TARGET = { player = true, name = 'Tagger' } INVITED = {} PARTY = {}")
    YR.InviteTarget()
    check(invited() == ["Tagger"], f"Invite asks the target: {invited()}")
    lua.execute("INVITED = {} INGROUP = true LEADER = false")
    YR.InviteTarget()
    check(invited() == [], "not the leader: no invite")
    lua.execute("LEADER = true MEMBERS = 5")
    YR.InviteTarget()
    check(invited() == [], "a full group: no invite")
    lua.execute("MEMBERS = 2 TARGET = { player = false, name = 'Boar' }")
    YR.InviteTarget()
    check(invited() == [], "a mob: no invite")
    YR.LeaveGroup()
    check(g.LEFT == 1, "Leave group leaves")
    lua.execute("INGROUP = false LEADER = false MEMBERS = 1")
    YR.LeaveGroup()
    check(g.LEFT == 1, "not in a group: nothing to leave")
    g.Headstart_InviteTarget()      # the key binding
    lua.execute("TARGET = { player = true, name = 'Tagger' } INVITED = {}")
    g.Headstart_InviteTarget()
    check(invited() == ["Tagger"], "the key binding invites too")

    # whispers: the word, from guildies and friends by default
    lua.execute("INVITED = {} GUILD = {} FRIENDS = { Friend = true }")
    def whisper(text, name):
        g.Fire("CHAT_MSG_WHISPER", text, name, "", "", "", "", 0, 0, "", 0, 1, "Player-" + name)
    whisper("inv", "Friend")
    whisper(" INV ", "Friend2")
    whisper("inv please", "Friend")
    whisper("inv", "Stranger")
    check(invited() == ["Friend"], f"only a friend's exact 'inv': {invited()}")
    g.YippRouteDB.whisperInvite = "anyone"
    lua.execute("INVITED = {}")
    whisper("inv", "Stranger")
    check(invited() == ["Stranger"], "anyone: the stranger too")
    g.YippRouteDB.whisperWord = "x"
    lua.execute("INVITED = {}")
    whisper("inv", "Stranger")
    whisper("X", "Stranger")
    check(invited() == ["Stranger"], "the word can be changed")
    g.YippRouteDB.whisperWord = None
    lua.execute("INVITED = {} SECRET['inv'] = true")
    whisper("inv", "Stranger")
    check(invited() == [], "a secret whisper (chat lockdown) is left alone")
    lua.execute("SECRET = {}")
    g.YippRouteDB.whisperInvite = None

    # invites: accepted from friends, the popup hidden as accepted (never declined)
    lua.execute("ACCEPTED = 0 POPUP = {} DECLINED = false")
    g.Fire("PARTY_INVITE_REQUEST", "Friend", False, False, True, True, False, "Player-Friend")
    check(g.ACCEPTED == 1 and g.POPUP is None and not g.DECLINED, "a friend's invite: joined, popup closed as accepted")
    lua.execute("ACCEPTED = 0 POPUP = {}")
    g.Fire("PARTY_INVITE_REQUEST", "Stranger", False, False, True, True, False, "Player-Stranger")
    check(g.ACCEPTED == 0 and g.POPUP is not None, "a stranger's invite: the game asks you")
    lua.execute("SHIFT = true")
    g.Fire("PARTY_INVITE_REQUEST", "Friend", False, False, True, True, False, "Player-Friend")
    lua.execute("SHIFT = false")
    check(g.ACCEPTED == 0, "Shift: asked anyway")
    g.YippRouteDB.acceptInvites = "anyone"
    g.Fire("PARTY_INVITE_REQUEST", "Stranger", False, False, True, True, False, "Player-Stranger")
    check(g.ACCEPTED == 1, "anyone: accepted")
    g.YippRouteDB.acceptInvites = None
    lua.execute("TARGET = nil PARTY = {} GUILD = {} FRIENDS = {}")

    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
