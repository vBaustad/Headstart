"""Smoke test of Herb and ore tracking (Tracking.lua), in Lua 5.1 (lupa).

    python tools/smoke_tracking.py      (exit code 1 on any failure; tools/smoke.py runs it too)

Find Herbs and Find Minerals take turns on the minimap for a character that knows both: off on a new install, every
5 seconds while you travel, never where its global cooldown would stand in front of what you do, and turned off it
puts back what you had - also after a login, and when it was turned off on another character.
The fake minimap is the game's rule as far as we know it: the resource trackings put each other out (one aura), a
switch is a cast that starts a 1.5 second global cooldown, and a cast during one fails. Then three controls: the
same checks against Tracking.lua with a guard taken out, each of which must FAIL - a test that passes them all
would pass anything. Uses smoke.py's fake game.
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAKE = r"""
NOW = 100
-- C_Timer.After on a clock of its own: Step(seconds) moves the clock and runs what has come due
LATER = {}
C_Timer.After = function(s, fn) LATER[#LATER + 1] = { NOW + (s or 0), fn } end
function Step(dt)
    NOW = NOW + (dt or 0)
    for _ = 1, 50 do
        local due, keep = {}, {}
        for _, w in ipairs(LATER) do if w[1] <= NOW then due[#due + 1] = w else keep[#keep + 1] = w end end
        LATER = keep
        if #due == 0 then return end
        for _, w in ipairs(due) do w[2]() end
    end
end
-- the minimap's tracking: herbs on, as the owner had it; a town entry that is not a spell
KNOWN_SPELLS[2383], KNOWN_SPELLS[2580] = true, true
RESOURCE = { [2383] = true, [2580] = true, [2481] = true }
function Track(list)
    TRACK = {}
    for _, t in ipairs(list) do TRACK[#TRACK + 1] = { spellID = t[1], active = t[2] } end
end
Track({ { 2383, true }, { 2580, false }, { nil, true } })
CASTS, OFFS, FAILED, CD_UNTIL = {}, {}, 0, 0
function Active()
    local out = {}
    for _, t in ipairs(TRACK) do if t.active and t.spellID then out[#out + 1] = t.spellID end end
    table.sort(out)
    return table.concat(out, ",")
end
C_Minimap = {
    GetNumTrackingTypes = function() return #TRACK end,
    GetTrackingInfo = function(i)
        local t = TRACK[i]
        if not t then return nil end
        return { name = "x", texture = 1, active = t.active, type = t.spellID and "spell" or "other", subType = 0, spellID = t.spellID }
    end,
    SetTracking = function(i, on)
        local t = TRACK[i]
        if not on then OFFS[#OFFS + 1] = t.spellID t.active = false return end
        CASTS[#CASTS + 1] = t.spellID
        if NOW < CD_UNTIL then FAILED = FAILED + 1 return end          -- the game: "not ready yet", and its sound
        if RESOURCE[t.spellID] then for _, o in ipairs(TRACK) do if RESOURCE[o.spellID] then o.active = false end end end
        t.active = true
        CD_UNTIL = NOW + 1.5
    end,
}
C_Spell = C_Spell or {}
C_Spell.GetSpellCooldown = function() return { startTime = 0, duration = NOW < CD_UNTIL and 1.5 or 0, isEnabled = true, isActive = NOW < CD_UNTIL, modRate = 1 } end
-- the character
MOVING, TARGET, LOOT, STEALTH, CONTROLLED, VEHICLE, TARGETING, CASTING, DEAD, TAXI, INSTANCE, RESTING, COMBAT =
    false, nil, false, false, false, false, false, false, false, false, false, false, false
function IsPlayerMoving() return MOVING end
function UnitCanAttack(_, u) return u == "target" and TARGET ~= nil end
function UnitIsDeadOrGhost(u) if u == "player" then return DEAD end return u == "target" and TARGET == "dead" end
function GetNumLootItems() return LOOT and 2 or 0 end
function IsStealthed() return STEALTH end
function HasFullControl() return not CONTROLLED end
function UnitInVehicle() return VEHICLE end
function SpellIsTargeting() return TARGETING end
function UnitCastingInfo() if CASTING then return "Holy Light" end end
function UnitOnTaxi() return TAXI end
function IsInInstance() return INSTANCE end
function IsResting() return RESTING end
function InCombatLockdown() return COMBAT end
-- what Tracking.lua itself listens for and ticks: the frames whose handler and the tickers whose function are its own
-- (the other parts come and go as the clock moves: Journey's ticker, the cinematic's loading screen)
local function Mine(fn) return type(fn) == "function" and debug.getinfo(fn, "S").short_src:find("Tracking%.lua") ~= nil end
function Count()
    local ev, ticks = 0, 0
    for _, f in ipairs(FRAMES) do if Mine(rawget(f, "fn")) then for _ in pairs(f.ev or {}) do ev = ev + 1 end end end
    for _, t in ipairs(TICKERS) do if Mine(t.fn) and not t.dead then ticks = ticks + 1 end end
    return ev, ticks
end
"""


def files(folder, toc):
    return [os.path.join(folder, l.strip().replace(chr(92), "/"))
            for l in open(os.path.join(folder, toc), encoding="utf-8")
            if l.strip().endswith(".lua") and not l.startswith("#") and not l.startswith("Libs")]


def boot(saved="nil", patch=None, before=""):
    """A login with this saved table. patch: (old, new) applied to Tracking.lua (the controls); before: Lua run
    ahead of the login (the minimap as it is then)."""
    src = open(os.path.join(ROOT, "tools", "smoke.py"), encoding="utf-8").read()
    env = {"__name__": "smoke_head", "__file__": os.path.join(ROOT, "tools", "smoke.py")}
    exec(compile(src.split("YR = lua.table()")[0], "smoke.py (head)", "exec"), env)
    lua = env["lua"]
    lua.execute(FAKE)
    lua.execute("YippRouteDB = " + saved + "\n" + before)
    YR = lua.table()
    load = lua.eval("function(c, n) return assert(loadstring(c, n)) end")
    for f in files(ROOT, "Headstart.toc"):
        code = open(f, encoding="utf-8").read()
        if patch and os.path.basename(f) == "Tracking.lua":
            assert code.count(patch[0]) == 1, "the control's line is not in Tracking.lua: " + patch[0]
            code = code.replace(patch[0], patch[1])
        load(code, os.path.basename(f))("Headstart", YR)
    lua.globals().Fire("ADDON_LOADED", "Headstart")
    lua.globals().Fire("PLAYER_LOGIN")
    lua.globals().Step(0)
    return lua, YR


def scenario(patch=None):
    """Every check, in order: [(name, ok, detail)]. The controls run this with a guard taken out."""
    out = []

    def check(name, ok, detail=""):
        out.append((name, bool(ok), detail))

    lua, YR = boot(patch=patch)
    g = lua.globals()
    db = g.YippRouteDB
    YR.Print = lua.eval("function() end")
    count = lua.eval("function() return { Count() } end")

    def counted():
        c = count()
        return c[1], c[2]

    def look(dt=1):
        g.Step(dt)
        return YR.TrackSwapLook()

    def travel():
        """Moving long enough to be travelling, the interval passed and the global cooldown over: one look."""
        lua.execute("MOVING = true")
        look(0)
        return look(11)

    check("off on a new install", "trackSwap" in YR.STARTS_OFF and not YR.TrackSwapOn() and db.trackSwap is None)
    ev0, tick0 = counted()
    check("off: nothing listens, nothing ticks, nothing remembered", ev0 == 0 and tick0 == 0 and db.trackSwapHad is None,
          f"{ev0} events, {tick0} tickers")

    # on, for a character without Mining yet: one event, waiting for it
    lua.execute("KNOWN_SPELLS[2580] = nil")
    db.trackSwap = True
    YR.ApplyParts()
    ev, tick = counted()
    check("on without both: one event (the second one learned), no ticker", ev == ev0 + 1 and tick == tick0, f"{ev - ev0} events, {tick - tick0} tickers")
    lua.execute("KNOWN_SPELLS[2580] = true")
    g.Fire("SPELLS_CHANGED")
    g.Step(0)
    ev, tick = counted()
    check("Mining learned: the switching comes on (three events, one ticker)", ev == ev0 + 3 and tick == tick0 + 1, f"{ev - ev0} events, {tick - tick0} tickers")
    ticker = lua.eval("TICKERS[#TICKERS]")

    # when it switches
    lua.execute("MOVING = false")
    check("standing still: no switch", look(6) == "standing" and len(g.CASTS) == 0)
    lua.execute("MOVING = true")
    check("one look moving is a step, not travel: no switch", look(1) == "standing" and len(g.CASTS) == 0)
    g.NOW = g.NOW - 4                              # (back to a moment after it came on)
    lua.execute("MOVING = true")
    YR.ApplyParts()
    check("travelling, but sooner than 10 seconds after it came on: no switch", look(0) in ("soon", "standing"))
    r = look(8)
    check("travelling: herbs on, so minerals", r == "switched" and list(g.CASTS.values()) == [2580] and g.Active() == "2580", f"{r}, casts {list(g.CASTS.values())}, active {g.Active()}")
    check("what you had is remembered before the first switch", db.trackSwapHad is not None
          and list(db.trackSwapHad["Tester-Realm"].values()) == [2383])
    r = look(1)
    check("a second later: not yet (and the cooldown runs)", r == "soon" and len(g.CASTS) == 1, r)
    r = look(4)
    check("5 seconds after it: still not (it switches every 10: 5 was too quick to see the dots)", r == "soon" and len(g.CASTS) == 1, r)
    r = look(5)
    check("10 seconds on: herbs again", r == "switched" and g.Active() == "2383" and g.FAILED == 0, f"{r}, active {g.Active()}, failed {g.FAILED}")
    g.Step(11)
    ticker.fn()
    check("the ticker is what switches", g.Active() == "2580", g.Active())

    # where it doesn't
    def paused(setup, undo, reason, what):
        lua.execute(setup)
        r = travel()
        n = len(g.CASTS)
        lua.execute(undo)
        check(what, r == reason and len(g.CASTS) == n, r)

    paused("COMBAT = true", "COMBAT = false", "fight", "in a fight: no switch")
    paused("CASTING = true", "CASTING = false", "casting", "casting: no switch")
    paused("TARGET = 'alive'", "TARGET = nil", "target", "a living enemy targeted: no switch")
    paused("DEAD = true", "DEAD = false", "dead", "dead: no switch")
    paused("TAXI = true", "TAXI = false", "flight", "on a flight: no switch")
    paused("INSTANCE = true", "INSTANCE = false", "instance", "in a dungeon: no switch")
    paused("RESTING = true", "RESTING = false", "resting", "in a town or inn: no switch")
    paused("STEALTH = true", "STEALTH = false", "stealth", "stealthed: no switch")
    paused("LOOT = true", "LOOT = false", "loot", "the loot window open: no switch")
    paused("CONTROLLED = true", "CONTROLLED = false", "control", "stunned or feared: no switch")
    paused("VEHICLE = true", "VEHICLE = false", "control", "in a vehicle: no switch")
    paused("TARGETING = true", "TARGETING = false", "targeting", "a spell waiting for its target: no switch")
    lua.execute("TARGET = 'dead'")
    check("a dead enemy targeted: switches", travel() == "switched")
    lua.execute("TARGET = nil")
    # the global cooldown of a spell of yours: no switch, and no failed cast
    lua.execute("MOVING = true")
    look(0)
    g.Step(11)
    lua.execute("CD_UNTIL = NOW + 1.5")
    n = len(g.CASTS)
    r = YR.TrackSwapLook()
    check("your global cooldown running: no switch (it would fail, with the error sound)", r == "cooldown" and len(g.CASTS) == n and g.FAILED == 0, r)
    g.Step(2)
    # a spell of your own, a fight ending: a few seconds' peace
    g.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 19740)
    r = YR.TrackSwapLook()
    check("just after a spell of yours: no switch", r == "quiet", r)
    r = look(3)
    check("3 seconds after it: switches", r == "switched", r)
    g.Step(11)
    g.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid", 2580)
    r = look(0)
    check("its own switch is not a spell of yours", r == "switched", r)
    g.Step(11)
    g.Fire("PLAYER_REGEN_ENABLED")
    r = look(0)
    check("just after a fight: no switch", r == "quiet", r)
    # the entries found by spellID: another order
    lua.execute("TRACK[1], TRACK[2] = TRACK[2], TRACK[1]")
    before = g.Active()
    r = travel()
    check("the entries in another order: still the other one", r == "switched" and g.Active() != before, f"{before} -> {g.Active()}")

    # off: it stops, and what you had comes back
    lua.execute("MOVING = false")
    if g.Active() != "2580":
        travel()
    lua.execute("MOVING = false")
    check("(minerals on as it is turned off)", g.Active() == "2580", g.Active())
    casts = len(g.CASTS)
    db.trackSwap = False
    YR.ApplyParts()
    ev, tick = counted()
    check("off: nothing listens or ticks that did not before", ev == ev0 and tick == tick0, f"{ev - ev0} events, {tick - tick0} tickers")
    g.Step(0)
    check("off a moment after a switch: waits for the cooldown", len(g.CASTS) == casts and g.FAILED == 0)
    g.Step(2)
    check("then herbs back on, as you had them", g.Active() == "2383" and len(g.CASTS) == casts + 1, f"active {g.Active()}, casts {list(g.CASTS.values())}")
    g.Step(5)
    check("and forgotten once put back, with nothing more cast", db.trackSwapHad is None and len(g.CASTS) == casts + 1 and len(g.LATER) == 0,
          f"had {db.trackSwapHad}, casts {list(g.CASTS.values())}, later {len(g.LATER)}")

    # nothing tracked before: put back means none
    lua.execute("Track({ { 2580, false }, { 2383, false } }) CD_UNTIL = 0")
    db.trackSwap = True
    YR.ApplyParts()
    travel()
    check("(nothing tracked before; herbs now)", g.Active() == "2383", g.Active())
    db.trackSwap = False
    YR.ApplyParts()
    g.Step(2)
    g.Step(2)
    check("off: no tracking, as before, and none cast for it", g.Active() == "" and list(g.OFFS.values())[-1:] == [2383] and db.trackSwapHad is None,
          f"active {g.Active()}, offs {list(g.OFFS.values())}")

    # a dwarf's Find Treasure: the switching put it out, off puts it back
    lua.execute("Track({ { 2481, true }, { 2383, false }, { 2580, false } }) CD_UNTIL = 0")
    db.trackSwap = True
    YR.ApplyParts()
    travel()
    check("(Find Treasure put out by the switching)", g.Active() == "2383", g.Active())
    db.trackSwap = False
    YR.ApplyParts()
    g.Step(2)
    g.Step(2)
    check("off: Find Treasure back", g.Active() == "2481" and db.trackSwapHad is None, g.Active())

    # in a fight as it is turned off: put back when the fight is over
    lua.execute("Track({ { 2383, true }, { 2580, false } }) CD_UNTIL = 0")
    db.trackSwap = True
    YR.ApplyParts()
    travel()
    lua.execute("COMBAT = true")
    db.trackSwap = False
    YR.ApplyParts()
    n = len(g.CASTS)
    g.Step(5)
    check("off in a fight: nothing cast in it", len(g.CASTS) == n and g.Active() == "2580", g.Active())
    lua.execute("COMBAT = false")
    g.Step(1)
    check("the fight over: herbs back", g.Active() == "2383", g.Active())
    g.Step(3)

    # Mining forgotten while on: off, and put back
    db.trackSwap = True
    YR.ApplyParts()
    travel()
    lua.execute("KNOWN_SPELLS[2580] = nil")
    g.Fire("SPELLS_CHANGED")
    g.Step(0)
    ev, tick = counted()
    g.Step(2)
    g.Step(2)
    check("one of the two forgotten: the switching goes off (waits for it again), and herbs are back", g.Active() == "2383"
          and ev == ev0 + 1 and tick == tick0, f"active {g.Active()}, {ev - ev0} events, {tick - tick0} tickers")
    lua.execute("KNOWN_SPELLS[2580] = true")
    g.Fire("SPELLS_CHANGED")
    g.Step(0)
    # Quality of life switched off: off with it
    db.qolOff = True
    YR.ApplyParts()
    ev, tick = counted()
    check("Quality of life switched off: off with it", not YR.TrackSwapOn() and tick == tick0, f"{tick - tick0} tickers")
    db.qolOff = None
    db.trackSwap = None
    YR.ApplyParts()
    g.Step(3)

    # the slash command and the key
    said = lua.eval("function() local t = {} YR_SAID = t return t end")()
    YR.Print = lua.eval("function(m) table.insert(YR_SAID, m) end")
    g.SlashCmdList.HEADSTART("track on")
    check("/headstart track on: on, and said so", YR.TrackSwapOn() and len(said) == 1 and "on" in said[1], str(list(said.values())))
    g.SlashCmdList.HEADSTART("track")
    check("/headstart track alone: switched (off)", not YR.TrackSwapOn())
    g.Headstart_ToggleTrackSwap()
    check("the key binding: switched (on), said mid-screen, not in chat", YR.TrackSwapOn() and len(said) == 2)
    g.Headstart_ToggleTrackSwap()
    g.Step(3)
    return out, lua


def after_login():
    """What you had, kept over a logout: put back at the next login when it is off by then (turned off on another
    character), and kept as it was when still on."""
    out = []
    saved = "{ trackSwap = false, quiet = 5, trackSwapHad = { ['Tester-Realm'] = { 2383 } } }"
    lua, YR = boot(saved, before="Track({ { 2383, false }, { 2580, true } })")
    lua.globals().Step(2)
    lua.globals().Step(2)
    out.append(("turned off on another character: herbs back at this one's login, and forgotten",
                lua.globals().Active() == "2383" and lua.globals().YippRouteDB.trackSwapHad is None, lua.globals().Active()))
    saved = "{ trackSwap = true, quiet = 5, trackSwapHad = { ['Tester-Realm'] = { 2383 } } }"
    lua, YR = boot(saved, before="Track({ { 2383, false }, { 2580, true } })")
    g = lua.globals()
    lua.execute("MOVING = true")
    g.Step(1)
    YR.TrackSwapLook()
    g.Step(10)
    YR.TrackSwapLook()
    had = g.YippRouteDB.trackSwapHad
    out.append(("still on after a login: switching, and what you had before the logout still remembered",
                g.Active() == "2383" and had is not None and list(had["Tester-Realm"].values()) == [2383], g.Active()))
    return out


# Each control takes one guard out of Tracking.lua; the check named must then FAIL.
CONTROLS = [
    ('    if UnitCastingInfo("player") or UnitChannelInfo("player") then return "casting" end\n', "",
     "casting: no switch"),
    ('    if not (moving and was) then return "standing" end\n', "",
     "standing still: no switch"),
    ('        C_Minimap.SetTracking(todo[1].index, todo[2])\n', "",
     "then herbs back on, as you had them"),
]


def run():
    bad = 0
    results, _ = scenario()
    for name, ok, detail in results + after_login():
        print(("ok  " if ok else "FAIL"), name + (f" ({detail})" if detail and not ok else ""))
        bad += not ok
    for old, new, name in CONTROLS:
        got = dict((n, ok) for n, ok, _ in scenario((old, new))[0])
        caught = got.get(name) is False
        print(("ok  " if caught else "FAIL"), f"control: with \"{old.strip()}\" taken out, \"{name}\" fails"
              + ("" if caught else " - it passed: the check can't see that guard"))
        bad += not caught
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
