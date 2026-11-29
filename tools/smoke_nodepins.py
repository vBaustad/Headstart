"""Smoke test of minimap node pins (NodePins.lua) against a fake WoW API, in Lua 5.1 (lupa).

    python tools/smoke_nodepins.py      (exit code 1 on any failure; tools/smoke.py runs it too)

Off: no hook, no frame, no ticker. On: what the minimap says is under the mouse is read as the game hands it out
(C_TooltipInfo.GetMinimapMouseover), herb and ore names only, and pinned where the mouse is from the minimap's
middle - turned by your facing when the minimap turns. A pin is drawn at its place on the minimap, and goes when
you get to it, after 15 minutes, or with Clear.
"""
import math
import os
import sys

import lupa.lua51 as lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAKE = r"""
FRAMES, SAID = {}, {}
local F = {}
F.__index = function(t, k)
    if F[k] then return F[k] end
    if type(k) == "string" and k:match("^%u") then return function() end end
end
function F:RegisterEvent(e) local ev = rawget(self, "ev") or {} rawset(self, "ev", ev) ev[e] = true end
function F:UnregisterAllEvents() rawset(self, "ev", {}) end
function F:SetScript(what, fn) if what == "OnUpdate" and fn then ONUPDATES = ONUPDATES + 1 end rawset(self, what == "OnEvent" and "fn" or what, fn) end
function F:Show() rawset(self, "shown", true) end
function F:Hide() rawset(self, "shown", false) end
function F:IsShown() return rawget(self, "shown") == true end
function F:SetPoint(_, _, _, x, y) rawset(self, "at", { x or 0, y or 0 }) end
function F:CreateFontString() return setmetatable({}, F) end
function F:CreateTexture() return setmetatable({}, F) end
function CreateFrame(_, name, parent) local f = setmetatable({ parent = parent }, F) table.insert(FRAMES, f) if name then _G[name] = f end return f end
function Fire(e, ...) for _, f in ipairs(FRAMES) do local ev, fn = rawget(f, "ev"), rawget(f, "fn") if ev and ev[e] and fn then fn(f, e, ...) end end end
AFTER, ONUPDATES, TICKERS = {}, 0, {}
C_Timer = { After = function(_, fn) AFTER[#AFTER + 1] = fn end,
    NewTicker = function(_, fn) local t = { fn = fn } function t:Cancel() self.off = true end TICKERS[#TICKERS + 1] = t return t end }
function Ticking() local n = 0 for _, t in ipairs(TICKERS) do if not t.off then n = n + 1 end end return n end
function RunTickers() for _, t in ipairs(TICKERS) do if not t.off then t.fn() end end end
UIParent = setmetatable({}, F)
SlashCmdList = {}
strsplit = function() end
strtrim = function(s) return s end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
function print(...) SAID[#SAID + 1] = table.concat({ ... }, " ") end
NOW, CLOCK = 100, 50000
function GetTime() return NOW end
function time() return CLOCK end
function date() return "12:00" end
function UnitLevel() return 20 end
SECRET = {}
function issecretvalue(v) return v == SECRET end
YippRouteDB = {}
-- the minimap: 140 wide (70 to its edge), its middle at 500, 300, showing 140 yards to its edge: 2 yards a unit
Minimap = setmetatable({}, F)
function Minimap:GetWidth() return 140 end
function Minimap:GetEffectiveScale() return 1 end
function Minimap:GetCenter() return 500, 300 end
function Minimap:GetFrameLevel() return 2 end
C_Minimap = { GetViewRadius = function() return 140 end }
ROTATE, FACING = false, 0
C_CVar = { GetCVarBool = function(n) return n == "rotateMinimap" and ROTATE end }
function GetPlayerFacing() return FACING end
CX, CY = 500, 300
function GetCursorPosition() return CX, CY end
-- the maps: Elwynn (a zone, 3000 x 2000 yards), a cave inside it, a dungeon
MAPS = { [1429] = { mapType = 3, parentMapID = 13 }, [9999] = { mapType = 5, parentMapID = 1429 }, [300] = { mapType = 4, parentMapID = 1429 } }
MAP, PX, PY = 1429, 0.5, 0.5
C_Map = { GetBestMapForUnit = function() return MAP end, GetMapInfo = function(id) return MAPS[id] end,
    GetPlayerMapPosition = function(id) if id ~= 1429 then return nil end return { GetXY = function() return PX, PY end } end,
    GetMapWorldSize = function(id) if id == 1429 then return 3000, 2000 end end }
HOVER = nil
C_TooltipInfo = { GetMinimapMouseover = function() return HOVER end }
GameTooltip = setmetatable({}, F)
function GameTooltip:SetMinimapMouseover() end
ORIGINAL_SET = GameTooltip.SetMinimapMouseover
function hooksecurefunc(t, k, fn) local old = t[k] t[k] = function(...) old(...) fn(...) end end
C_Spell = { GetSpellTexture = function(id) return "tex" .. id end }
STYLE = { FONT = "f", ART = "art/", C = { text = { 1, 1, 1, 1 } } }
"""


def run():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(FAKE)
    g = lua.globals()

    def load():
        lua.execute("FRAMES, TICKERS = {}, {}")
        YR = lua.table()
        for f in ("Core.lua", "NodePins.lua"):
            lua.eval("function(c, n) return assert(loadstring(c, n)) end")(
                open(os.path.join(ROOT, f), encoding="utf-8").read(), f)("Headstart", YR)
        YR.Style = lua.eval("STYLE")
        YR.StartNodePins()
        YR.partsReady = True
        return YR

    YR = load()
    bad = 0

    def check(ok, what):
        nonlocal bad
        print(("ok  " if ok else "FAIL"), what)
        bad += not ok

    def pins():
        return [dict(p) for p in (g.YippRouteDB.nodePinList or lua.table()).values()]

    def drawn():
        """The pins on the minimap: their place from its middle, in its units."""
        t = lua.eval("""function() local out = {} for _, f in ipairs(FRAMES) do
            if f.parent and f.parent.parent == Minimap and rawget(f, "shown") and rawget(f, "at") then
                out[#out + 1] = { rawget(f, "at")[1], rawget(f, "at")[2] } end end return out end""")()
        return [(v[1], v[2]) for v in t.values()]

    def hover(text, dx, dy):
        lua.execute(f"HOVER = {{ lines = {{ {{ leftText = {text} }} }} }} CX, CY = 500 + {dx}, 300 + {dy} NOW = NOW + 1")
        lua.execute("GameTooltip:SetMinimapMouseover()")

    YR.ApplyParts()
    hooked = lua.eval("function() return GameTooltip.SetMinimapMouseover ~= ORIGINAL_SET end")
    check(not hooked() and g.Ticking() == 0 and g.YippRouteDB.nodePinList is None,
          "never turned on: no hook on the minimap's tooltip, no ticker, nothing kept")
    check(YR.OptionDefault("nodePins") is False, "it starts off (something of ours on the minimap)")

    # what is a node
    kinds = {n: YR.NodeKind(n) for n in ("Peacebloom", "Copper Vein", "Small Obsidian Chunk", "Ooze Covered Mithril Deposit",
                                         "Stunted Silverleaf", "Anna", "Flight Master", "Silverleaf Bush", "")}
    check(kinds["Peacebloom"] == "herb" and kinds["Stunted Silverleaf"] == "herb", "herbs: by the herb's name, and a word before it")
    check(kinds["Copper Vein"] == "ore" and kinds["Small Obsidian Chunk"] == "ore" and kinds["Ooze Covered Mithril Deposit"] == "ore",
          "ore: a Vein, a Deposit or a Chunk")
    check(kinds["Anna"] is None and kinds["Flight Master"] is None and kinds["Silverleaf Bush"] is None and kinds[""] is None,
          "anything else under the mouse is not a node")

    # on: a hover pins what is under the mouse, where the mouse is
    g.YippRouteDB.nodePins = True
    YR.ApplyParts()
    check(hooked() and g.Ticking() == 0, "on: the minimap's tooltip is listened to; no ticker without a pin")
    hover('"|cffffffffCopper Vein|r\\nAnna"', 20, 10)
    p = pins()
    check(len(p) == 1 and p[0]["name"] == "Copper Vein" and p[0]["kind"] == "ore", f"the vein under the mouse is pinned, the player under it is not ({len(p)})")
    check(abs(p[0]["x"] - (0.5 + 40 / 3000)) < 1e-9 and abs(p[0]["y"] - (0.5 - 20 / 2000)) < 1e-9,
          "20 units right and 10 up at 2 yards a unit: 40 yards east, 20 north of you")
    d = drawn()
    check(len(d) == 1 and abs(d[0][0] - 20) < 1e-6 and abs(d[0][1] - 10) < 1e-6 and g.Ticking() == 1,
          f"drawn on the minimap where it was hovered, and drawn on while there is a pin ({d})")
    hover('"Copper Vein"', 24, 12)
    check(len(pins()) == 1, "the same vein hovered again near its pin: moved, not a second pin")
    hover('"Anna"', -30, 0)
    lua.execute("HOVER = { lines = { { leftText = SECRET } } } NOW = NOW + 1 GameTooltip:SetMinimapMouseover()")
    check(len(pins()) == 1, "a name that is no node, and a line the game keeps secret: nothing pinned")
    lua.execute("NOW = NOW - 0.95")
    hover('"Peacebloom"', -30, 0)
    lua.execute("NOW = NOW + 0.05")
    check(len(pins()) == 1, "read a few times a second, not every frame")

    # a turning minimap: up is where you face
    lua.execute("ROTATE, FACING = true, math.pi / 2")       # facing west
    hover('"Peacebloom"', 0, 10)
    p = [q for q in pins() if q["name"] == "Peacebloom"]
    check(len(p) == 1 and abs(p[0]["x"] - (0.5 - 20 / 3000)) < 1e-9 and abs(p[0]["y"] - 0.5) < 1e-9,
          "the minimap turning, facing west: straight up on it is 20 yards west")
    lua.execute("RunTickers()")
    d = drawn()
    check(any(abs(a) < 1e-6 and abs(b - 10) < 1e-6 for a, b in d), f"and drawn straight up again ({d})")
    lua.execute("ROTATE, FACING = false, 0")

    # a cave climbs to its zone; a dungeon has none
    lua.execute("MAP = 9999")
    hover('"Tin Vein"', 0, -30)
    check(any(q["name"] == "Tin Vein" and q["map"] == 1429 for q in pins()), "in a cave inside the zone: kept on the zone's map")
    lua.execute("MAP = 300")
    hover('"Iron Deposit"', 0, -40)
    check(not any(q["name"] == "Iron Deposit" for q in pins()), "in a dungeon: nothing pinned")
    lua.execute("MAP = 1429")

    # gone when you get there, after 15 minutes, never more than 40
    n = len(pins())
    lua.execute(f"PX, PY = {0.5 + 40 / 3000 + 0.002}, {0.5 - 20 / 2000}")     # 6 yards from the vein
    lua.execute("RunTickers()")
    check(not any(q["name"] == "Copper Vein" for q in pins()) and len(pins()) == n - 1, "walked up to the vein: its pin goes")
    lua.execute("PX, PY = 0.5, 0.5 CLOCK = CLOCK + 901 RunTickers()")
    check(len(pins()) == 0 and g.Ticking() == 0, "15 minutes on: every pin gone, and the ticker with them")
    # 48 veins, 22 yards apart (11 units: more than the 20 that makes two hovers one node), round you
    spots = [(x, y) for x in range(-33, 34, 11) for y in range(-33, 34, 11) if (x, y) != (0, 0)]
    for x, y in spots:
        lua.execute("CLOCK = CLOCK + 1")
        hover('"Tin Vein"', x, y)
    p = pins()
    check(len(spots) == 48 and len(p) == 40 and min(q["t"] for q in p) == max(q["t"] for q in p) - 39,
          f"48 veins hovered: the newest 40 kept ({len(p)})")

    # kept over a reload; off; clear; off at a login
    kept = len(pins())
    YR = load()
    YR.ApplyParts()
    check(len(pins()) == kept and g.Ticking() == 1, "kept over a reload, and drawn again")
    g.YippRouteDB.nodePins = False
    YR.ApplyParts()
    check(g.Ticking() == 0 and len(pins()) == kept and YR.NodePinsHover() == 0, "turned off: not drawn or read; the pins wait")
    g.YippRouteDB.nodePins = True
    YR.ApplyParts()
    YR.NodePinsClear()
    check(YR.NodePinsCount() == 0 and g.Ticking() == 0, "Clear: every pin gone")
    hover('"Tin Vein"', 10, 30)
    g.YippRouteDB.nodePins = False
    YR = load()
    check(g.YippRouteDB.nodePinList is None, "off at a login: what was kept is dropped")
    check(g.ONUPDATES == 0, "none of it runs a frame at a time of its own")
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
