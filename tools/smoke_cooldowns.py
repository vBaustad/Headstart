"""Smoke test of Profession cooldowns (Cooldowns.lua), in Lua 5.1 (lupa).

    python tools/smoke_cooldowns.py      (exit code 1 on any failure; tools/smoke.py runs it too)

The Salt Shaker's, Mooncloth's and the transmutes' (one shared) cooldowns, read off the item or the recipe known, kept
as the server's time for each character and told on screen: off on a new install
(nothing listens, ticks or is made), at the login how long is left, 30 minutes before, and as it comes ready - on the
character that has it and on another one - gone once used or clicked away, never over a fight. The game's clock for a
cooldown is the computer's uptime, so a cooldown begun before the computer started (wrapped round 2^32 ms) is read too,
and "nothing running" in the first seconds after a login is not believed over a time kept. Then controls: the same checks
against Cooldowns.lua with a guard taken out, each of which must FAIL - a test that passes them all would pass anything.
Uses smoke.py's fake game.
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

SHAKER = 15846
DAY3 = 255600           # the shaker's cooldown in build 70959/71037 (CategoryRecoveryTime 255600000 ms)
WRAP = 4294967.296

FAKE = r"""
NOW, SERVER = 100, 1800000000          -- GetTime (the computer's uptime) and GetServerTime (seconds since 1970)
function GetServerTime() return SERVER end
-- C_Timer.After on a clock of its own: Step(seconds) moves both clocks and runs what has come due
LATER = {}
C_Timer.After = function(s, fn) LATER[#LATER + 1] = { NOW + (s or 0), fn } end
function Step(dt)
    NOW, SERVER = NOW + (dt or 0), SERVER + (dt or 0)
    for _ = 1, 50 do
        local due, keep = {}, {}
        for _, w in ipairs(LATER) do if w[1] <= NOW then due[#due + 1] = w else keep[#keep + 1] = w end end
        LATER = keep
        if #due == 0 then return end
        for _, w in ipairs(due) do w[2]() end
    end
end
-- the character, and its shaker: HAVE in bags and bank, its cooldown CD_START (GetTime's clock), CD_DUR
NAME, CLASS = "Tester", "ROGUE"
function UnitFullName() return NAME, "Realm" end
function UnitClass() return "Rogue", CLASS, 4 end
GUID = "Player-6938-0000AAAA"
HAVE, CD_START, CD_DUR = 1, 0, 0
C_Item = C_Item or {}
C_Item.GetItemCount = function(id) if id == 15846 then return HAVE end return 0 end
C_Item.GetItemCooldown = function(id) if id == 15846 then return CD_START, CD_DUR, true end return 0, 0, true end
C_Item.GetItemIconByID = function() return 132836 end
-- a recipe's cooldown: SPELLCD[spellID] = { start, duration } (the game's clock), as C_Spell gives it
SPELLCD = {}
C_Spell = C_Spell or {}
C_Spell.GetSpellCooldown = function(id)
    local c = SPELLCD[id] or { 0, 0 }
    return { startTime = c[1], duration = c[2], isEnabled = true, modRate = 1, isActive = c[2] > 0 }
end
RAID_CLASS_COLORS = { ROGUE = { r = 1, g = 0.96, b = 0.41 }, PALADIN = { r = 0.96, g = 0.55, b = 0.73 } }
COMBAT = false
function InCombatLockdown() return COMBAT end
-- what Cooldowns.lua itself listens for and ticks (its part's frame, its notice, its look at the clock)
local function Mine(fn) return type(fn) == "function" and debug.getinfo(fn, "S").short_src:find("Cooldowns%.lua") ~= nil end
function Count()
    local ev, ticks = 0, 0
    for _, f in ipairs(FRAMES) do if Mine(rawget(f, "fn")) then for _ in pairs(f.ev or {}) do ev = ev + 1 end end end
    for _, t in ipairs(TICKERS) do if Mine(t.fn) and not t.dead then ticks = ticks + 1 end end
    return ev, ticks
end
-- the notice: shown, and its lines
function Shown()
    local n = _G.HeadstartProfCDNotice
    return n ~= nil and not n.hidden
end
function Lines()
    local n, out = _G.HeadstartProfCDNotice, {}
    if not n or not n.lines then return "" end
    for _, fs in ipairs(n.lines) do if not fs.hidden then out[#out + 1] = (fs.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end end
    return table.concat(out, " / ")
end
function Tick() for _, t in ipairs(TICKERS) do if not t.dead and Mine(t.fn) then t.fn() end end end
"""


def files(folder, toc):
    return [os.path.join(folder, l.strip().replace(chr(92), "/"))
            for l in open(os.path.join(folder, toc), encoding="utf-8")
            if l.strip().endswith(".lua") and not l.startswith("#") and not l.startswith("Libs")]


def boot(saved="nil", patch=None, before=""):
    """A login with this saved table. patch: (old, new) applied to Cooldowns.lua (the controls); before: Lua run ahead of
    the login (who is logging in, what the shaker says)."""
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
        if patch and os.path.basename(f) == "Cooldowns.lua":
            assert code.count(patch[0]) == 1, "the control's line is not in Cooldowns.lua: " + patch[0]
            code = code.replace(patch[0], patch[1])
        load(code, os.path.basename(f))("Headstart", YR)
    g = lua.globals()
    g.Fire("ADDON_LOADED", "Headstart")
    g.Fire("PLAYER_LOGIN")
    g.Step(0)
    YR.Print = lua.eval("function(m) SAID = (SAID or '') .. m .. ' / ' end")
    return lua, YR


def at_of(g, key="Tester-Realm", entry="saltShaker"):
    """The time kept for a character's cooldown (the shaker unless said), or None."""
    all_ = g.YippRouteDB.profCD
    c = all_ and all_[key]
    return c and c.at and c.at[entry]


def scenario(patch=None):
    """Every check, in order: [(name, ok, detail)]. The controls run this with a guard taken out."""
    out = []

    def check(name, ok, detail=""):
        out.append((name, bool(ok), detail))

    # --- a new install: off, and free
    lua, YR = boot(patch=patch)
    g = lua.globals()
    count = lua.eval("function() return { Count() } end")
    ev, ticks = count()[1], count()[2]
    g.Step(20)
    check("off on a new install: nothing listens, ticks, is kept or shown",
          "profCooldowns" in YR.STARTS_OFF and ev == 0 and ticks == 0 and g.YippRouteDB.profCD is None
          and g.HeadstartProfCDNotice is None, f"events {ev}, tickers {ticks}")

    # --- on, at the login: the shaker used an hour ago
    used = "HAVE, CD_START, CD_DUR = 1, NOW - 3600, %d" % DAY3
    lua, YR = boot("{ profCooldowns = true, quiet = 5 }", patch, before=used)
    g = lua.globals()
    count = lua.eval("function() return { Count() } end")
    g.Step(9)
    want = g.SERVER - 9 + DAY3 - 3600
    got = at_of(g)
    check("at the login: the time it comes ready kept as the server's time",
          got is not None and abs(got - want) <= 2, f"kept {got}, want {want}")
    check("at the login: told on screen how long is left", g.Shown() and "Salt Shaker: ready in 2d 22h" in g.Lines(),
          g.Lines())
    check("on: one event and the look at the clock", count()[1] >= 1 and count()[2] == 1, f"{count()[1]}, {count()[2]}")
    g.Step(16)
    check("not ready: gone after a few seconds", not g.Shown(), g.Lines())

    # 30 minutes before
    g.Step((want - g.SERVER) - 29 * 60)
    g.Tick()
    check("30 minutes before: told", g.Shown() and "ready in 29 min" in g.Lines(), g.Lines())
    g.Step(16)
    check("and gone again after a few seconds", not g.Shown(), g.Lines())
    g.Tick()
    check("told once: the next look says nothing", not g.Shown(), g.Lines())

    # ready - in a fight: not over it, then told
    lua.execute("COMBAT = true")
    g.Fire("PLAYER_REGEN_DISABLED")
    g.Step(29 * 60 + 1)
    lua.execute("CD_START, CD_DUR = 0, 0")
    g.Tick()
    check("ready in a fight: not shown over it", not g.Shown(), g.Lines())
    lua.execute("COMBAT = false")
    g.Fire("PLAYER_REGEN_ENABLED")
    check("ready: told once the fight is over, and it stays", g.Shown() and "Salt Shaker is ready" in g.Lines(), g.Lines())
    g.Step(60)
    g.Tick()
    check("still there a minute later", g.Shown(), g.Lines())
    check("yours: no name after it", " on " not in g.Lines(), g.Lines())

    # never over a fight
    lua.execute("COMBAT = true")
    g.Fire("PLAYER_REGEN_DISABLED")
    check("a fight: put away", not g.Shown())
    g.Tick()
    check("still away while the fight lasts", not g.Shown())
    lua.execute("COMBAT = false")
    g.Fire("PLAYER_REGEN_ENABLED")
    check("the fight over: back", g.Shown(), g.Lines())

    # used: gone by itself
    lua.execute(used.replace("NOW - 3600", "NOW"))
    g.Fire("BAG_UPDATE_COOLDOWN")
    g.Fire("BAG_UPDATE_COOLDOWN")
    g.Step(1)
    got = at_of(g)
    check("used: the new time kept", got is not None and abs(got - (g.SERVER - 1 + DAY3)) <= 2, f"kept {got}")
    check("used: the notice goes by itself", not g.Shown(), g.Lines())

    # ready again, clicked away
    g.Step(DAY3)
    lua.execute("CD_START, CD_DUR = 0, 0")
    g.Tick()
    check("ready again: told again", g.Shown() and "is ready" in g.Lines(), g.Lines())
    g.HeadstartProfCDNotice.scripts.OnClick(g.HeadstartProfCDNotice)
    g.Tick()
    g.Step(60)
    g.Tick()
    check("clicked away: stays away", not g.Shown())

    # /headstart cd
    g.SlashCmdList.HEADSTART("cd")
    check("/headstart cd: shown now", g.Shown() and "is ready" in g.Lines(), g.Lines())

    # Arrange: a sample, gone with it
    g.Step(20)
    g.HeadstartProfCDNotice.scripts.OnClick(g.HeadstartProfCDNotice)
    f = YR.ProfCDFrame(True)
    check("Arrange: the notice with a sample line", f is not None and g.Shown() and "Salt Shaker is ready" in g.Lines())
    YR.ProfCDFrame(False)
    check("Arrange closed: the sample goes", not g.Shown())

    # turned off: nothing left
    g.YippRouteDB.profCooldowns = False
    YR.ApplyParts()
    check("turned off: nothing listens or ticks, nothing shown", count()[1] == 0 and count()[2] == 0 and not g.Shown(),
          f"events {count()[1]}, tickers {count()[2]}")
    g.SlashCmdList.HEADSTART("cd")
    check("/headstart cd while off: says so", "off" in (g.SAID or ""), g.SAID)

    # --- another character: the shaker is on Tester, and this one has none
    saved = "{ profCooldowns = true, quiet = 5, profCD = { ['Tester-Realm'] = { name = 'Tester', class = 'ROGUE', server = 6938, at = { saltShaker = %d } } } }"
    lua, YR = boot(saved % (1800000000 + 30 * 60 + 300), patch,
                   before="NAME, CLASS, HAVE, CD_START, CD_DUR = 'Alt', 'PALADIN', 0, 0, 0")
    g = lua.globals()
    g.Step(9)
    check("another character: told at its login, with whose it is", g.Shown() and "Salt Shaker on Tester: ready in" in g.Lines(),
          g.Lines())
    check("and it keeps nothing of its own", g.YippRouteDB.profCD["Alt-Realm"] is None)
    g.Step(16)
    g.Step(300)
    g.Tick()
    check("another character: 30 minutes before, told there", g.Shown() and "on Tester: ready in" in g.Lines(), g.Lines())
    g.Step(30 * 60 + 5)
    g.Tick()
    check("another character: ready, told there and it stays", g.Shown() and "Salt Shaker is ready on Tester" in g.Lines(),
          g.Lines())

    # --- a character that no longer has it is forgotten for it
    saved = "{ profCooldowns = true, quiet = 5, profCD = { ['Tester-Realm'] = { name = 'Tester', at = { saltShaker = 1800090000 } } } }"
    lua, YR = boot(saved, patch, before="HAVE = 0")
    g = lua.globals()
    g.Step(9)
    check("without the shaker (bags and bank): forgotten", g.YippRouteDB.profCD is None, str(at_of(g)))

    # --- "nothing running" right after the login: not believed over a time kept, until the game has surely told
    lua, YR = boot(saved, patch, before="HAVE, CD_START, CD_DUR = 1, 0, 0")
    g = lua.globals()
    g.Step(1)
    g.Fire("BAG_UPDATE_COOLDOWN")
    g.Step(1)
    check("nothing running, a second after the login: the time kept stays", at_of(g) == 1800090000, str(at_of(g)))
    g.Step(8)
    check("nothing running, still, 8 seconds on: believed (ready)", at_of(g) == 0, str(at_of(g)))

    # --- a cooldown begun before the computer started: its start wrapped round 2^32 ms
    lua, YR = boot("{ profCooldowns = true, quiet = 5 }", patch,
                   before="HAVE, CD_START, CD_DUR = 1, NOW - 3600 + %.3f, %d" % (WRAP, DAY3))
    g = lua.globals()
    g.Step(9)
    want = g.SERVER - 9 + DAY3 - 3600
    got = at_of(g)
    check("begun before the computer started: read right", got is not None and abs(got - want) <= 2, f"kept {got}, want {want}")

    # --- a start that can't be, even unwrapped: not believed (nothing kept)
    lua, YR = boot("{ profCooldowns = true, quiet = 5 }", patch, before="HAVE, CD_START, CD_DUR = 1, NOW + 5000, %d" % DAY3)
    g = lua.globals()
    g.Step(9)
    check("a start in the future: not believed", at_of(g) is None, str(at_of(g)))

    # --- the global cooldown is no cooldown; the same character under an older key is let go
    saved = "{ profCooldowns = true, quiet = 5, profCD = { ['Tester-'] = { name = 'Tester', at = { saltShaker = 1800090000 } } } }"
    lua, YR = boot(saved, patch, before="HAVE, CD_START, CD_DUR = 1, NOW, 1.5")
    g = lua.globals()
    g.Step(9)
    all_ = g.YippRouteDB.profCD
    check("the global cooldown: read as ready", at_of(g) == 0, str(at_of(g)))
    check("the same character under an older key: let go", all_ is not None and all_["Tester-"] is None)

    # --- recipes: a tailor and alchemist without a shaker - Mooncloth used an hour ago, a transmute known and free
    lua, YR = boot("{ profCooldowns = true, quiet = 5 }", patch,
                   before="HAVE = 0; KNOWN_SPELLS[18560] = true; KNOWN_SPELLS[17559] = true; SPELLCD[18560] = { NOW - 3600, 342000 }")
    g = lua.globals()
    g.Step(9)
    got, want = at_of(g, entry="mooncloth"), g.SERVER - 9 + 342000 - 3600
    check("Mooncloth known: its time kept", got is not None and abs(got - want) <= 2, f"kept {got}, want {want}")
    check("a transmute known, none running: kept as ready", at_of(g, entry="transmute") == 0, str(at_of(g, entry="transmute")))
    check("no shaker: none kept for it", at_of(g) is None, str(at_of(g)))
    check("both told at the login, the ready one first",
          g.Lines().startswith("Transmute is ready") and "Mooncloth: ready in 3d 22h" in g.Lines(), g.Lines())
    later = len(g.LATER)
    g.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 133)
    check("another spell cast: no look", len(g.LATER) == later, f"{len(g.LATER) - later} looks")
    # a transmute: the shared cooldown, read off the one known
    lua.execute("SPELLCD[17559] = { NOW, 82800 }")
    g.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 17559)
    g.Step(1)
    got, want = at_of(g, entry="transmute"), g.SERVER - 1 + 82800
    check("a transmute cast: the shared cooldown kept", got is not None and abs(got - want) <= 2, f"kept {got}, want {want}")
    return out


# Each control takes one guard out of Cooldowns.lua; the check named must then FAIL.
CONTROLS = [
    ("        start = start - WRAP\n", "",
     "begun before the computer started: read right"),
    ("(at > now and trust)", "(at > now)",
     "nothing running, a second after the login: the time kept stays"),
    ("        if n == 0 then\n            new = nil\n", "        if n == 0 then\n",
     "without the shaker (bags and bank): forgotten"),
    ("    if InCombatLockdown() and not sample then notice:Hide() return end\n", "",
     "ready in a fight: not shown over it"),
    ("    if not e.item then return FirstKnown(e) and 1 or 0 end\n", "",
     "Mooncloth known: its time kept"),
    ('    if event == "UNIT_SPELLCAST_SUCCEEDED" and not (Num(spellID) and CASTS[spellID]) then return end\n', "",
     "another spell cast: no look"),
]


def run():
    bad = 0
    for name, ok, detail in scenario():
        print(("ok  " if ok else "FAIL"), name + (f" ({detail})" if detail and not ok else ""))
        bad += not ok
    for old, new, name in CONTROLS:
        got = dict((n, ok) for n, ok, _ in scenario((old, new)))
        caught = got.get(name) is False
        print(("ok  " if caught else "FAIL"), f"control: with \"{old.strip()}\" taken out, \"{name}\" fails"
              + ("" if caught else " - it passed: the check can't see that guard"))
        bad += not caught
    return bad


if __name__ == "__main__":
    sys.exit(1 if run() else 0)
