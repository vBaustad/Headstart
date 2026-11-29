"""Smoke test of trinkets and gear sets (Trinkets.lua) against a fake WoW API, in Lua 5.1 (lupa).

    python tools/smoke_trinkets.py      (exit code 1 on any failure; tools/smoke.py runs it too)

Swap trinkets for me: a used trinket gives way to the next ready one in the order, a higher one comes
back once ready, the 30 s a trinket gets as it goes on doesn't count as used, a trinket put on by hand
that isn't in the order is left alone, a slot switched off is left alone, nothing changes in a fight
(it waits for the end). Swap when mounted: the Carrot goes in and the trinket comes back. Gear sets:
by number or name, after the fight when asked in one.
"""
import os
import sys

import lupa.lua51 as lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def run():
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    lua.execute(r'''
FRAMES, AFTER, TICKS = {}, {}, {}
local F = {}
F.__index = F
function F:RegisterEvent(e) self.ev = self.ev or {} self.ev[e] = true end
function F:UnregisterEvent(e) if self.ev then self.ev[e] = nil end end
function F:UnregisterAllEvents() self.ev = nil end
function F:SetScript(_, fn) self.fn = fn end
function CreateFrame() local f = setmetatable({}, F) table.insert(FRAMES, f) return f end
function Fire(e) for _, f in ipairs(FRAMES) do if f.ev and f.ev[e] and f.fn then f.fn(f, e) end end end
C_Timer = { After = function(_, fn) table.insert(AFTER, fn) end,
            NewTicker = function(_, fn)
                local t = { fn = fn, Cancel = function(self) self.dead = true end }
                table.insert(TICKS, t)
                return t
            end }
-- A second passes. A setting changed just before it is one the settings window would have told the
-- addon about (YR.ApplyParts): the swaps tick only while one of them is on.
function Tick()
    if APPLY then APPLY() end
    for _, t in ipairs(TICKS) do if not t.dead then t.fn() end end
end
function Ticking() local n = 0 for _, t in ipairs(TICKS) do if not t.dead then n = n + 1 end end return n end
SlashCmdList = {}
strsplit = function() end
strtrim = function(s) return s end
floor = math.floor
YippRouteDB, YippSetupCharDB = {}, {}
PRINTS = {}
function print(m) table.insert(PRINTS, m) end
NOW, COMBAT, MOUNTED, SWIMMING = 1000, false, false, false
function GetTime() return NOW end
function InCombatLockdown() return COMBAT end
function UnitIsDeadOrGhost() return false end
function UnitCastingInfo() return nil end
function UnitChannelInfo() return nil end
function GetCursorInfo() return nil end
function IsMounted() return MOUNTED end
function IsSwimming() return SWIMMING end
PVP = false
function UnitIsPVP() return PVP end
NUM_BAG_SLOTS = 0
-- items: [id] = { equipLoc, on-use }
ITEMS = { [1] = { "INVTYPE_TRINKET", true }, [2] = { "INVTYPE_TRINKET", true }, [3] = { "INVTYPE_TRINKET", false },
          [4] = { "INVTYPE_TRINKET", true }, [11122] = { "INVTYPE_TRINKET", false } }
WORN, BAG, CD = { [13] = nil, [14] = nil }, {}, {}       -- CD[id] = { start, duration }
function GetInventoryItemID(_, s) return WORN[s] end
function GetInventoryItemCooldown(_, s) local c = WORN[s] and CD[WORN[s]] return c and c[1] or 0, c and c[2] or 0, 1 end
C_Container = {
    GetContainerNumSlots = function(bag) return bag == 0 and 8 or 0 end,
    GetContainerItemID = function(bag, slot) return BAG[slot] end,
    GetContainerItemCooldown = function(bag, slot) local c = BAG[slot] and CD[BAG[slot]] return c and c[1] or 0, c and c[2] or 0, 1 end,
}
EQUIPS = 0
C_Item = {
    GetItemInfoInstant = function(id) local i = ITEMS[id] return id, nil, nil, i and i[1] end,
    GetItemSpell = function(id) return ITEMS[id] and ITEMS[id][2] and "Use" or nil end,
    EquipItemByName = function(id, slot)
        for k, v in pairs(BAG) do
            if v == id then
                BAG[k] = WORN[slot] WORN[slot] = id EQUIPS = EQUIPS + 1
                if BAGS_CHANGED then BAGS_CHANGED() end        -- the game says so (BAG_UPDATE_DELAYED) when a bag changes
                CD[id] = CD[id] or {}
                -- going on: 30 s cooldown, unless it has a longer one running
                local c = CD[id]
                if ITEMS[id][2] and not ((c[1] or 0) + (c[2] or 0) - NOW > 30) then CD[id] = { NOW, 30 } end
                return
            end
        end
    end,
}
SETS = { { 7, "Tank" }, { 9, "Fishing" } }
USED_SET = nil
C_EquipmentSet = {
    GetEquipmentSetIDs = function() local o = {} for _, s in ipairs(SETS) do o[#o + 1] = s[1] end return o end,
    GetEquipmentSetInfo = function(id) for _, s in ipairs(SETS) do if s[1] == id then return s[2] end end end,
    UseEquipmentSet = function(id) USED_SET = id end,
}
''')
    YR = lua.table()
    for f in ("Core.lua", "Trinkets.lua"):
        chunk = lua.eval("function(c, n) return assert(loadstring(c, n)) end")(
            open(os.path.join(ROOT, f), encoding="utf-8").read(), f)
        chunk("Headstart", YR)
    YR.StartTrinkets()
    # what is on comes on at the login (YR.Part), and again whenever a setting changes
    YR.partsReady = True
    YR.ApplyParts()
    g = lua.globals()
    g.APPLY = YR.ApplyParts
    g.BAGS_CHANGED = YR.TrinketBagsChanged

    def ex(code):
        # a change to the bags made here is one the game would have told the addon about
        lua.execute(code)
        YR.TrinketBagsChanged()

    bad = 0

    def check(ok, what):
        nonlocal bad
        print(("ok  " if ok else "FAIL"), what)
        bad += not ok

    def worn():
        return (g.WORN[13], g.WORN[14])

    # nothing changes a trinket by itself (the swaps it made - by an order of yours, and when mounted or swimming -
    # were taken out on 2026-11-18): an account that had them on keeps nothing running
    g.YippRouteDB.trinketAuto, g.YippRouteDB.trinketMount, g.YippRouteDB.trinketSwim = True, True, True
    YR.ApplyParts()
    ex("WORN[13] = 1 WORN[14] = 2 BAG = { 3, 4, 11122 } CD[1] = { NOW, 120 } MOUNTED = true Tick()")
    check(worn() == (1, 2) and g.EQUIPS == 0, f"an old swap setting left on: nothing changes, used or mounted {worn()}")
    check(g.Ticking() == 0 and not any(f.ev and len(list(f.ev)) > 0 for f in list(g.FRAMES.values())[1:]),
          "and with the bar off nothing ticks and nothing is listened for")
    g.YippRouteDB.trinketAuto, g.YippRouteDB.trinketMount, g.YippRouteDB.trinketSwim = None, None, None
    ex("MOUNTED = false CD = {} BAG = { 3, 4 }")
    # a swap asked for by hand in a fight waits for the end
    ex("COMBAT = true")
    ex("SAID = {} local p = print print = function(m) SAID[#SAID + 1] = tostring(m) p(m) end")
    YR.TrinketEquip(4, 14)
    YR.TrinketEquip(4, 14)
    check(g.WORN[14] == 2, "Equip from the list in a fight: not yet")
    said = [m for m in g.SAID.values() if "when the fight ends" in m]
    check(YR.TrinketQueued(14) == 4 and len(said) == 1, f"it waits for the slot, and says so once however often you click ({len(said)})")
    ex("COMBAT = false Fire('PLAYER_REGEN_ENABLED')")
    check(g.WORN[14] == 4 and YR.TrinketQueued(14) is None, "the fight ends: on it goes at once, nothing left waiting")
    ex("COMBAT = true")
    YR.TrinketEquip(2, 14)
    YR.TrinketEquip(4, 14)
    check(YR.TrinketQueued(14) is None, "picked another, then the one you wear: nothing waits")
    ex("COMBAT = false")

    # how many buttons: one per trinket you have (worn or in your bags), at most two; off: always two
    def shown():
        t = YR.TrinketSlotsShown()
        return [t[i] for i in range(1, len(t) + 1)]
    ex("WORN[13] = nil WORN[14] = nil BAG = {}")
    check(shown() == [], "no trinkets: no buttons")
    ex("WORN[14] = 2")
    check(shown() == [14], f"one, worn in the bottom slot: its button only ({shown()})")
    ex("WORN[14] = nil BAG = { 4 }")
    check(shown() == [13], f"one in your bags: a button to put it on with ({shown()})")
    ex("WORN[13] = 1")
    check(shown() == [13, 14], f"two (worn and in the bags): both ({shown()})")
    g.YippRouteDB.trinketBarCount = False
    ex("WORN[13] = nil BAG = {}")
    check(shown() == [13, 14], "turned off: always both")
    g.YippRouteDB.trinketBarCount = None

    # gear sets: by number, by name, and after a fight
    YR.UseGearSet("2")
    check(g.USED_SET == 9, "set 2: Fishing")
    YR.UseGearSet("tank")
    check(g.USED_SET == 7, "by name, any case: Tank")
    ex("USED_SET = nil COMBAT = true")
    YR.UseGearSet("1")
    check(g.USED_SET is None, "in a fight: not yet")
    ex("COMBAT = false Fire('PLAYER_REGEN_ENABLED')")
    check(g.USED_SET == 7, "the fight ends: the set goes on")
    check(not any(f.ev and f.ev["PLAYER_REGEN_ENABLED"] for f in g.FRAMES.values()),
          "and with nothing waiting any more the end of a fight isn't listened for")
    YR.UseGearSet("nothing")
    check(any("You have: 1 Tank, 2 Fishing" in str(g.PRINTS[i]) for i in range(1, len(g.PRINTS) + 1)),
          "an unknown set: chat lists the ones you have")
    # one walk of the bags for every look in one moment
    ex("WALKS = 0 local n = C_Container.GetContainerNumSlots C_Container.GetContainerNumSlots = function(b) WALKS = WALKS + 1 return n(b) end")
    for _ in range(3):
        YR.TrinketSlotsShown()
    check(0 < g.WALKS <= 5, f"three looks in one moment: the bags are walked once ({g.WALKS} bag reads for 5 bags)")

    # the look, as set and within its limits
    g.YippRouteDB.trinketBarSize, g.YippRouteDB.trinketFlyDir, g.YippRouteDB.trinketBarLeft = 500, "sideways", "use"
    look = YR.TrinketLook()
    check(look.size == 64 and look.gap == 6 and look.dir == "up" and look.left == "use" and look.show == "always" and look.numbers is True,
          "the buttons' look: a size past the limit is the limit, an unknown direction is up, the rest as it was")
    g.YippRouteDB.trinketBarSize, g.YippRouteDB.trinketFlyDir, g.YippRouteDB.trinketBarLeft = None, None, None
    # the gap between the buttons, within its limits, and a button lighting up under the mouse - all there is to see
    # with tooltips off (the owner, 2026-11-13)
    g.YippRouteDB.trinketBarGap = 40
    hi = YR.TrinketLook().gap
    g.YippRouteDB.trinketBarGap = -3
    lo = YR.TrinketLook().gap
    g.YippRouteDB.trinketBarGap, g.YippRouteDB.trinketBarTips = None, False
    tips_off = YR.TrinketLook().tips
    g.YippRouteDB.trinketBarTips = None
    check(hi == 24 and lo == 0 and YR.TrinketLook().gap == 6 and tips_off is False and YR.TrinketLook().tips is True,
          f"the gap: 0 to 24, 6 unless set ({lo}, {hi}); tooltips on unless turned off")
    kept_style = YR.Style
    YR.Style = lua.eval("{ C = { accent = { 1, 0.56, 0.2, 1 }, accentD = { 1, 0.56, 0.2, 0.16 }, lineHi = { 1, 1, 1, 0.16 } } }")
    ex("""GLOW_B = { icon = {}, edges = { Color = function(self, c) self.c = c end } }
        function GLOW_B:CreateTexture() local t = { SetAllPoints = function() end,
            SetColorTexture = function(self, ...) self.col = { ... } end, SetShown = function(self, on) self.on = on end }
            return t end""")
    b = g.GLOW_B
    YR.TrinketGlow(b, True)
    lit = b.glow is not None and b.glow.on is True and b.edges.c[4] == 1 and b.edges.c[1] == 1 and b.edges.c[2] == 0.56
    YR.TrinketGlow(b, False)
    check(lit and b.glow.on is False and b.edges.c[2] == 1, "under the mouse: the edge in the accent colour and a soft fill; gone as it leaves")
    YR.Style = kept_style
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
