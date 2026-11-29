"""Smoke test of gold farm (GoldFarm.lua) against a fake WoW API, in Lua 5.1 (lupa).

    python tools/smoke_goldfarm.py      (exit code 1 on any failure; tools/smoke.py runs it too)

Off: nothing is listened for and no frame is made. On: your own loot and what you make are read from the
game's sentences ("You receive item" - mail, the auction house - is not farming), priced with TSM's price
or the vendor's where that is more, money looted is added; what a craft used is what left the bags as it
was made, so a smelted bar is not counted on top of its ore. The clock stops while paused and logged out,
and after a crash counts only to the last second it was seen.
"""
import os
import sys

import lupa.lua51 as lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAKE = r"""
FRAMES, SAID = {}, {}
local F = {}
F.__index = function(t, k)
    if F[k] then return F[k] end
    if type(k) == "string" and k:match("^%u") then return function() end end   -- any widget method: nothing
end
function F:RegisterEvent(e) local ev = rawget(self, "ev") or {} rawset(self, "ev", ev) ev[e] = true end
function F:UnregisterAllEvents() rawset(self, "ev", {}) end
function F:SetScript(what, fn) if what == "OnUpdate" and fn then ONUPDATES = ONUPDATES + 1 end rawset(self, what == "OnEvent" and "fn" or what, fn) end
function F:Show() rawset(self, "shown", true) end
function F:Hide() rawset(self, "shown", false) end
function F:IsShown() return rawget(self, "shown") == true end
function F:SetText(t) rawset(self, "said", t) end
function F:CreateFontString() return setmetatable({}, F) end
function F:CreateTexture() return setmetatable({}, F) end
function CreateFrame(_, name) local f = setmetatable({}, F) table.insert(FRAMES, f) if name then _G[name] = f end return f end
function Fire(e, ...) for _, f in ipairs(FRAMES) do local ev, fn = rawget(f, "ev"), rawget(f, "fn") if ev and ev[e] and fn then fn(f, e, ...) end end end
function Listening(e) for _, f in ipairs(FRAMES) do local ev = rawget(f, "ev") if ev and ev[e] then return true end end return false end
AFTER, ONUPDATES, TICKERS = {}, 0, {}
C_Timer = { After = function(_, fn) AFTER[#AFTER + 1] = fn end,
    NewTicker = function(_, fn) local t = { fn = fn } function t:Cancel() self.off = true end TICKERS[#TICKERS + 1] = t return t end }
function RunTickers() for _, t in ipairs(TICKERS) do if not t.off then t.fn() end end end
function Tick() for _ = 1, 4 do local l = AFTER AFTER = {} for _, fn in ipairs(l) do fn() end end end
UIParent = setmetatable({}, F)
GameTooltip = setmetatable({}, F)
SlashCmdList = {}
strsplit = function() end
strtrim = function(s) return s end
function print(...) SAID[#SAID + 1] = table.concat({ ... }, " ") end
NOW, CLOCK = 100, 50000
function GetTime() return NOW end
function time() return CLOCK end
function date() return "12:00" end
function UnitXP() return 0 end
function UnitXPMax() return 1000 end
function UnitLevel() return 10 end
function UnitGUID() return "Player-1-0001" end
LOOT_ITEM_SELF = "You receive loot: %s"
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d"
LOOT_ITEM_PUSHED_SELF = "You receive item: %s"
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d"
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d."
GOLD_AMOUNT, SILVER_AMOUNT, COPPER_AMOUNT = "%d Gold", "%d Silver", "%d Copper"
FACTION_STANDING_INCREASED = "Reputation with %s increased by %d."
-- items: [id] = { name, vendor price }
ITEMS = { [10] = { "Silk Cloth", 100 }, [20] = { "Grey Fang", 300 }, [30] = { "Copper Ore", 5 }, [40] = { "Copper Bar", 10 },
    [50] = { "Linen Cloth", 1 }, [60] = { "Small Barnacled Clam", 0 }, [70] = { "Clam Meat", 2 } }
C_Item = { GetItemInfo = function(id) local i = ITEMS[tonumber(id)] if not i then return nil end
        return i[1], "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. i[1] .. "]|h|r", 1, 1, 1, "", "", 1, "", 1, i[2] end,
    GetItemIconByID = function(id) return "icon" .. id end }
function L(id) return "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. ITEMS[id][1] .. "]|h|r" end
-- TSM: its price strings by their first source
TSM_PRICE = { dbrecent = { [10] = 500, [20] = 50, [30] = 40, [40] = 200, [60] = 120, [70] = 30 }, dbmarket = { [10] = 900, [30] = 60, [40] = 300 },
    dbminbuyout = {}, dbregionsaleavg = {} }
TSM_API = { GetCustomPriceValue = function(src, itemString)
    local first = src:match("^first%((%a+)") or src
    local id = tonumber(itemString:match("^i:(%d+)$"))
    return TSM_PRICE[first] and TSM_PRICE[first][id] or nil
end }
-- the bags: [bag] = { { itemID, stackCount }, ... }
BAGS = { [0] = {} }
C_Container = { GetContainerNumSlots = function(bag) return BAGS[bag] and #BAGS[bag] or 0 end,
    GetContainerItemInfo = function(bag, slot) return BAGS[bag] and BAGS[bag][slot] end }
NUM_BAG_SLOTS = 4
function Bags(list) BAGS[0] = {} for _, e in ipairs(list) do table.insert(BAGS[0], { itemID = e[1], stackCount = e[2], hasLoot = e[3] }) end end
HAS_BOTH = true
function IsPlayerSpell(id) return HAS_BOTH and (id == 2383 or id == 2580) end
SECRET = {}
function issecretvalue(v) return v == SECRET end
YippRouteDB = {}
local function W() return setmetatable({}, F) end
STYLE = { FONT = "f", C = { text = { 1, 1, 1, 1 }, muted = { 1, 1, 1, 1 }, sub = { 1, 1, 1, 1 }, field = { 0, 0, 0, 1 },
    window = { 0, 0, 0, 1 }, line = { 1, 1, 1, 0.1 }, lineHi = { 1, 1, 1, 0.2 }, danger = { 1, 0, 0, 1 } } }
for _, k in ipairs({ "Text", "Fill", "Border", "Icon", "Window", "Rounded" }) do STYLE[k] = W end
-- Headstart's button: its text, its label changed, its click kept where the test can press it
function STYLE.Button(_, label, onClick, kind)
    local b = W()
    b.text, b.kind = W(), kind
    b.text:SetText(label)
    rawset(b, "OnClick", onClick)
    function b:SetLabel(s) self.text:SetText(s) end
    return b
end
function F:SetShown(on) rawset(self, "shown", on and true or false) end
function STYLE.CloseX(_, onClick) local b = W() rawset(b, "OnClick", onClick) return b end
function STYLE.Window(name) local f = W() f.subtitle = W() if name then _G[name] = f end return f end
function F:AddMessage(s) local m = rawget(self, "msgs") or {} rawset(self, "msgs", m) m[#m + 1] = s end
function F:Clear() rawset(self, "msgs", {}) end
StaticPopupDialogs = {}
function StaticPopup_Show(which) local d = StaticPopupDialogs[which] if d and d.OnAccept then d.OnAccept() end end
function UnitName() return "Dingus" end
"""


def run():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(FAKE)
    g = lua.globals()

    def load():
        # a fresh client: the last load's frames and tickers are gone (the saved YippRouteDB stays)
        lua.execute("FRAMES, TICKERS, HeadstartGoldFarm = {}, {}, nil")
        YR = lua.table()
        for f in ("Core.lua", "Tracking.lua", "LootFeed.lua", "GoldFarm.lua"):
            lua.eval("function(c, n) return assert(loadstring(c, n)) end")(
                open(os.path.join(ROOT, f), encoding="utf-8").read(), f)("Headstart", YR)
        YR.Style = lua.eval("STYLE")
        YR.StartGoldFarm()
        YR.partsReady = True
        return YR

    YR = load()
    bad = 0

    def check(ok, what):
        nonlocal bad
        print(("ok  " if ok else "FAIL"), what)
        bad += not ok

    def said_track():
        return lua.eval("function() return rawget(HeadstartGoldFarm.track.text, 'said') or '' end")()

    def said(field):
        box = g.HeadstartGoldFarm
        return lua.eval("function(b, k) return rawget(b[k], 'said') or '' end")(box, field)

    YR.ApplyParts()
    check(not g.Listening("CHAT_MSG_LOOT") and not g.Listening("BAG_UPDATE_DELAYED") and g.HeadstartGoldFarm is None
          and len(g.TICKERS) == 0, "never turned on: nothing listened for, no ticker, no box")
    check(YR.OptionDefault("goldFarm") is False, "it starts off (a box of ours on the screen)")

    # the game's sentences
    def read(msg):
        r = YR.GoldFarmRead(msg)
        return tuple(r) if isinstance(r, tuple) else r
    check(read("You receive loot: " + g.L(10) + "x3") == ("loot", 10, 3), "your own loot, with how many")
    check(read("You receive loot: " + g.L(10)) == ("loot", 10, 1), "one when the sentence gives no number")
    check(read("You create: " + g.L(40) + "x2.") == ("made", 40, 2) and read("You create: " + g.L(40) + ".") == ("made", 40, 1),
          "what you make, with and without a number")
    check(read("You receive item: " + g.L(10) + "x5") is None, "\"You receive item\" (mail, auction house, quests) is not farming")
    check(read("Anna receives loot: " + g.L(10) + ".") is None, "somebody else's loot is not yours")

    # on
    lua.execute("Bags({ { 30, 10 } })")
    g.YippRouteDB.goldFarm = True
    YR.ApplyParts()
    check(g.Listening("CHAT_MSG_LOOT") and g.Listening("CHAT_MSG_MONEY") and g.Listening("BAG_UPDATE_DELAYED")
          and g.HeadstartGoldFarm.shown, "turned on: loot, money and the bags are listened for, and the box is up")
    lua.execute("""Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(10) .. "x2")
        Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(20))
        Fire("CHAT_MSG_LOOT", "You receive item: " .. L(10) .. "x20")
        Fire("CHAT_MSG_LOOT", SECRET)
        Fire("CHAT_MSG_MONEY", "You loot 5 Silver, 74 Copper")""")
    s = YR.GoldFarmSession()
    check(s.loot == 2 * 500 + 300, f"looted items at TSM's recent price, or the vendor's where that is more ({s.loot})")
    check(s.money == 574 and s.total == 1300 + 574, f"looted money added; mail and a secret line left out ({s.total})")

    # a craft: the materials left the bags, then the line came
    lua.execute("""NOW = NOW + 10 Bags({ { 30, 8 }, { 40, 1 } }) Fire("BAG_UPDATE_DELAYED")
        Fire("CHAT_MSG_LOOT", "You create: " .. L(40) .. ".")""")
    s = YR.GoldFarmSession()
    check(s.made == 200 and s.used == 2 * 40, f"a bar made: its worth, less the two ore it used ({s.made}, {s.used})")
    # the line first, then the bags
    lua.execute("""NOW = NOW + 10 Fire("CHAT_MSG_LOOT", "You create: " .. L(40) .. ".")
        NOW = NOW + 0.3 Bags({ { 30, 6 }, { 40, 2 } }) Fire("BAG_UPDATE_DELAYED")""")
    s = YR.GoldFarmSession()
    check(s.made == 400 and s.used == 4 * 40, f"the line before the bags changed: the same ({s.made}, {s.used})")
    # something sold (the bags lose it, nothing made): not a craft's materials
    lua.execute("""NOW = NOW + 10 Bags({ { 30, 1 }, { 40, 2 } }) Fire("BAG_UPDATE_DELAYED")
        NOW = NOW + 5 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(30))""")
    s = YR.GoldFarmSession()
    check(s.used == 160, f"ore that left the bags with nothing made is not counted as used ({s.used})")
    check(s.total == s.loot + s.money + s.made - s.used, "the total is loot, money and what was made, less its materials")

    # the box
    YR.ApplyParts()
    check("an hour" in said("unit") and "in total" in said("total") and "Loot" in said("from") and "Made" in said("from"),
          f"the box: gold an hour, the total, and where it came from ({said('from')!r})")
    rows = lua.eval("function() local n = 0 for _, r in ipairs(HeadstartGoldFarm.rows) do if rawget(r, 'shown') then n = n + 1 end end return n end")()
    best = YR.GoldFarmBest()
    check(rows == 4 and best[1].id == 10 and best[1].value == 1000, f"the best items, worth most first ({rows} rows)")
    g.YippRouteDB.goldFarmLines = 2
    YR.ApplyParts()
    rows = lua.eval("function() local n = 0 for _, r in ipairs(HeadstartGoldFarm.rows) do if rawget(r, 'shown') then n = n + 1 end end return n end")()
    check(rows == 2, "Items listed: two")

    # an hour's worth
    total = YR.GoldFarmSession().total
    lua.execute("CLOCK = CLOCK + 1800")
    s = YR.GoldFarmSession()
    check(abs(s.hour - total * 2) < 1 and s.secs == 1800, f"half an hour in: twice the total an hour ({s.hour})")

    # prices: another TSM price, vendor only, no TSM
    g.YippRouteDB.goldFarmPrice = "market"
    YR.ApplyParts()
    check(YR.GoldFarmSession().loot == 2 * 900 + 300 + 60, "another TSM price reaches the whole session")
    g.YippRouteDB.goldFarmPrice = "vendor"
    YR.ApplyParts()
    check(YR.GoldFarmSession().loot == 2 * 100 + 300 + 5, "vendor only: what a vendor pays")
    g.YippRouteDB.goldFarmPrice = None
    lua.execute("KEPT_TSM = TSM_API TSM_API = nil")
    YR.ApplyParts()
    check(YR.GoldFarmSession().loot == 2 * 100 + 300 + 5 and not YR.GoldFarmTSM(), "without TSM: the vendor's price")
    lua.execute("TSM_API = KEPT_TSM")
    YR.ApplyParts()

    # something you open: a clam and its meat are the meat's worth, not both
    before = YR.GoldFarmSession()
    lua.execute("""NOW = NOW + 10 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(60) .. "x2")
        Bags({ { 30, 1 }, { 40, 2 }, { 60, 2, true } }) Fire("BAG_UPDATE_DELAYED")
        NOW = NOW + 10 Bags({ { 30, 1 }, { 40, 2 }, { 60, 1, true } }) Fire("BAG_UPDATE_DELAYED")
        NOW = NOW + 0.2 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(70))
        NOW = NOW + 10 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(70))
        NOW = NOW + 0.2 Bags({ { 30, 1 }, { 40, 2 }, { 70, 2 } }) Fire("BAG_UPDATE_DELAYED")""")
    s = YR.GoldFarmSession()
    check(s.opened == 240 and s.loot - before.loot == 2 * 30, f"two clams opened, the meat first or the clam first: the meat's worth ({s.opened}, {s.loot - before.loot})")
    ids = [e.id for e in YR.GoldFarmBest().values()]
    check(70 in ids and 60 not in ids, "the best items: the meat, not the clams it came from")
    lua.execute("""NOW = NOW + 10 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(60))
        Bags({ { 30, 1 }, { 40, 2 }, { 70, 2 }, { 60, 1, true } }) Fire("BAG_UPDATE_DELAYED")
        NOW = NOW + 10 Bags({ { 30, 1 }, { 40, 2 }, { 70, 2 } }) Fire("BAG_UPDATE_DELAYED") NOW = NOW + 10""")
    check(YR.GoldFarmSession().opened == 240, "a clam that leaves the bags with no loot (sold, mailed) is still counted")

    # pause
    YR.GoldFarmPause(True)
    before = YR.GoldFarmSession()
    lua.execute("""CLOCK = CLOCK + 600 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(10)) Fire("CHAT_MSG_MONEY", "You loot 1 Gold")""")
    s = YR.GoldFarmSession()
    check(s.paused and s.secs == before.secs and s.total == before.total, "paused: the clock stands and nothing is counted")
    YR.GoldFarmPause(False)
    lua.execute("CLOCK = CLOCK + 60")
    check(YR.GoldFarmSession().secs == before.secs + 60, "resumed: the clock goes on from where it stood")

    # logged out: not counted; a crash: counted to the last second seen
    secs = YR.GoldFarmSession().secs
    lua.execute("""Fire("PLAYER_LOGOUT") CLOCK = CLOCK + 3600""")
    YR = load()
    YR.ApplyParts()
    check(YR.GoldFarmSession().secs == secs, f"logged out for an hour: none of it counted ({YR.GoldFarmSession().secs - secs})")
    lua.execute("CLOCK = CLOCK + 30 RunTickers() CLOCK = CLOCK + 5000")      # seen 30 s in, then the game shut
    YR = load()
    YR.ApplyParts()
    check(YR.GoldFarmSession().secs == secs + 30, "after a crash: up to the last second it was seen running")

    # Reset on the box: the first click turns it into a red "Click again", the second resets
    def shown(name):
        return lua.eval("function(k) return rawget(HeadstartGoldFarm[k], 'shown') == true end")(name)
    check(shown("reset") and not shown("sure") and YR.GoldFarmSession().total > 0, "Reset on the box, and something counted")
    lua.execute("rawget(HeadstartGoldFarm.reset, 'OnClick')()")
    check(not shown("reset") and shown("sure") and g.HeadstartGoldFarm.sure.kind == "danger" and YR.GoldFarmSession().total > 0,
          "one click: a red Click again in its place, nothing reset yet")
    before_total = YR.GoldFarmSession().total
    lua.execute("rawget(HeadstartGoldFarm.sure, 'OnClick')()")
    check(YR.GoldFarmSession().total == 0 and shown("reset") and not shown("sure"), "the second click: a new session, Reset back")
    log = YR.GoldFarmLog()
    check(len(log) == 1 and abs(log[1].total - before_total) <= 1 and log[1].name == "Dingus" and log[1]["items"][1] is not None,
          f"the session reset went into the log: its total, who, its best items ({len(log)})")
    YR.GoldFarmReset()
    check(len(YR.GoldFarmLog()) == 1, "a session with nothing counted is not put in the log")

    # the X: the session ends - into the log, cleared - and gold farm goes off; on again, a new one
    lua.execute("""NOW = NOW + 10 Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(10) .. "x3") CLOCK = CLOCK + 120""")
    lua.execute("rawget(HeadstartGoldFarm.close, 'OnClick')()")
    log = YR.GoldFarmLog()
    check(g.YippRouteDB.goldFarm is False and not g.HeadstartGoldFarm.shown and not g.Listening("CHAT_MSG_LOOT"),
          "the X: the box shut and gold farm off")
    check(len(log) == 2 and log[2].total == 1500 and log[2].secs == 120 and YR.GoldFarmSession().total == 0,
          f"and the session in the log (3 at 500, two minutes), then cleared ({log[2].total}, {log[2].secs})")
    g.YippRouteDB.goldFarm = True
    YR.ApplyParts()
    s = YR.GoldFarmSession()
    check(g.HeadstartGoldFarm.shown and s.total == 0 and s.secs == 0, "on again: a new session from naught")
    g.YippRouteDB.goldFarm = False
    YR.ApplyParts()
    check(len(YR.GoldFarmLog()) == 2, "turned off with nothing counted: nothing more in the log")
    g.YippRouteDB.goldFarm = True
    YR.ApplyParts()

    # the log's window
    YR.GoldFarmLogToggle()
    lines = list(lua.eval("function() return rawget(HeadstartGoldFarmLogWindow.list, 'msgs') end")().values())
    check(g.HeadstartGoldFarmLogWindow.shown and sum("in total" in l for l in lines) == 2 and any("Silk Cloth" in l for l in lines)
          and any("an hour" in l for l in lines), f"the log's window: a line a session, with gold an hour and its best items ({len(lines)} lines)")
    lua.execute("rawget(HeadstartGoldFarmLogWindow.empty, 'OnClick')()")
    lines = list(lua.eval("function() return rawget(HeadstartGoldFarmLogWindow.list, 'msgs') end")().values())
    check(len(YR.GoldFarmLog()) == 0 and len(lines) == 1 and "Nothing yet" in lines[0], "Empty: the log gone, and the window says what fills it")
    YR.GoldFarmLogToggle()
    check(not g.HeadstartGoldFarmLogWindow.shown, "and it shuts again")

    # reset, and off
    YR.GoldFarmReset()
    s = YR.GoldFarmSession()
    check(s.total == 0 and s.secs == 0 and len(YR.GoldFarmBest()) == 0, "Reset: a new session")
    # Herb and ore tracking (Tracking.lua): a button on the box while its setting is on, for a character with both
    def track_shown():
        return lua.eval("function() return rawget(HeadstartGoldFarm.track, 'shown') == true end")()
    YR.ApplyParts()
    check(not track_shown(), "Herb and ore tracking off: no button for it on the box")
    g.YippRouteDB.trackSwap = True
    YR.ApplyParts()
    check(track_shown() and "on" in said_track() and g.Listening("PLAYER_REGEN_ENABLED"),
          f"its setting on: the button says on, and the switching runs ({said_track()!r})")
    lua.execute("rawget(HeadstartGoldFarm.track, 'OnClick')() Tick()")
    check(YR.TrackSwapPaused() and g.YippRouteDB.trackSwap is True and not g.Listening("PLAYER_REGEN_ENABLED")
          and "off" in said_track() and track_shown(), "clicked: the switching stops, the setting stays on, the button says off")
    lua.execute("rawget(HeadstartGoldFarm.track, 'OnClick')() Tick()")
    check(not YR.TrackSwapPaused() and g.Listening("PLAYER_REGEN_ENABLED") and "on" in said_track(), "clicked again: switching")
    g.HAS_BOTH = False
    YR.ApplyParts()
    check(not track_shown(), "a character without both: no button")
    g.HAS_BOTH, g.YippRouteDB.trackSwap = True, None

    g.YippRouteDB.goldFarm = False
    YR.ApplyParts()
    check(not g.Listening("CHAT_MSG_LOOT") and not g.HeadstartGoldFarm.shown, "turned off: nothing listened for, the box gone")
    lua.execute("""Fire("CHAT_MSG_LOOT", "You receive loot: " .. L(10))""")
    check(YR.GoldFarmSession().total == 0, "and nothing counted")
    check(g.ONUPDATES == 0, "none of it runs a frame at a time")
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
